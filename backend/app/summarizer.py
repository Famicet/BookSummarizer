import logging
import os
from concurrent.futures import ThreadPoolExecutor, as_completed
from typing import List

import ollama

from .database import SessionLocal
from .models import Book, Chapter
from .ingestion import parse_epub

logger = logging.getLogger(__name__)

OLLAMA_HOST = os.getenv("OLLAMA_HOST", "http://localhost:11434")
OLLAMA_MODEL = os.getenv("OLLAMA_MODEL", "llama3.1:8b")
OLLAMA_TEMPERATURE = float(os.getenv("OLLAMA_TEMPERATURE", "0.7"))
OLLAMA_NUM_CTX = int(os.getenv("OLLAMA_NUM_CTX", "4096"))
# How many chapters to summarize in parallel (set >1 only if Ollama has OLLAMA_NUM_PARALLEL set)
OLLAMA_PARALLEL_CHAPTERS = int(os.getenv("OLLAMA_PARALLEL_CHAPTERS", "1"))
# Max chars of chapter text to send — smaller = faster per call
CHAPTER_TEXT_LIMIT = int(os.getenv("CHAPTER_TEXT_LIMIT", "4000"))


def _client() -> ollama.Client:
    return ollama.Client(host=OLLAMA_HOST)


def _chat(prompt: str) -> str:
    """Send a prompt to Ollama and return the response text."""
    response = _client().chat(
        model=OLLAMA_MODEL,
        messages=[{"role": "user", "content": prompt}],
        options={"temperature": OLLAMA_TEMPERATURE, "num_ctx": OLLAMA_NUM_CTX},
    )
    # Support both attribute-style (ollama >= 0.2) and dict-style (older) response
    try:
        return response.message.content.strip()
    except AttributeError:
        return response["message"]["content"].strip()


def generate_chapter_summary(content: str, chapter_title: str) -> str:
    prompt = (
        f"Summarize this chapter in about 200 words. Focus on:\n"
        f"- Key plot beats and events\n"
        f"- Character movements, decisions, and motivations\n"
        f"- Any deaths, betrayals, or major revelations\n"
        f"- Unresolved cliffhangers at the chapter's end\n\n"
        f"Chapter title: {chapter_title}\n\n"
        f"Chapter content:\n{content[:CHAPTER_TEXT_LIMIT]}"
    )
    return _chat(prompt)


def generate_book_synopsis(chapter_summaries: List[str]) -> str:
    combined = "\n\n".join(
        f"[Chapter {i + 1}]\n{s}" for i, s in enumerate(chapter_summaries)
    )
    prompt = (
        "You are a literary synthesizer. Using these chapter summaries, write a "
        "comprehensive ~1500-word Master Book Synopsis structured as:\n"
        "1. **Overview** – Setting, main characters, core conflict\n"
        "2. **Act I – Setup** – How the story begins\n"
        "3. **Act II – Rising Action** – Major developments and turning points\n"
        "4. **Act III – Climax & Resolution** – Climax and how conflicts resolve\n"
        "5. **Key Character Arcs** – How major characters changed\n"
        "6. **Ending & Hooks** – How the book ends, anything left unresolved\n\n"
        f"CHAPTER SUMMARIES:\n{combined[:14000]}"
    )
    return _chat(prompt)


def generate_series_recap(book_synopses: List[dict]) -> str:
    """
    book_synopses: list of {'book_number': int, 'synopsis': str}
    """
    synopses_text = "\n\n".join(
        f"--- BOOK {b['book_number']} SYNOPSIS ---\n{b['synopsis']}"
        for b in sorted(book_synopses, key=lambda x: x["book_number"])
    )
    prompt = (
        "You are preparing a reader who is about to start the next book in a series. "
        "Write a cohesive, engaging catch-up recap with exactly these three sections:\n\n"
        "## The Story So Far\n"
        "A flowing narrative covering all key events across every book.\n\n"
        "## Current Character Fates & Locations\n"
        "Bullet-pointed list of every named character: status (alive/dead/missing), "
        "location, and one-sentence situation summary.\n\n"
        "## Active Plot Hooks & Cliffhangers\n"
        "Bullet-pointed list of every unresolved mystery, threat, and dangling storyline.\n\n"
        f"{synopses_text[:12000]}"
    )
    return _chat(prompt)


def get_available_models() -> List[str]:
    try:
        result = _client().list()
        try:
            # ollama >= 0.2: result.models is a list of Model objects
            return [m.model for m in result.models]
        except AttributeError:
            # older client: result is a dict
            return [m.get("name", "") for m in result.get("models", [])]
    except Exception as exc:
        logger.error("Failed to list Ollama models: %s", exc)
        raise RuntimeError(f"Cannot reach Ollama at {OLLAMA_HOST}: {exc}") from exc


def _summarize_chapter_task(ch: dict) -> dict:
    """Worker: summarize one chapter and return result dict."""
    summary = generate_chapter_summary(ch["content"], ch["title"])
    return {"chapter_number": ch["chapter_number"], "title": ch["title"], "summary": summary}


def process_book_summarization(book_id: int) -> None:
    """
    Full pipeline: parse EPUB → summarize chapters (parallel) → generate synopsis.
    Raw chapter text is NOT stored in the DB to keep it lean.
    """
    db = SessionLocal()
    try:
        book = db.query(Book).filter(Book.id == book_id).first()
        if not book:
            raise ValueError(f"Book {book_id} not found")

        book.status = "processing"
        db.commit()

        file_path = os.path.normpath(os.path.join(
            os.path.dirname(__file__), "..", "data", "books", book.filename
        ))
        if not os.path.exists(file_path):
            raise FileNotFoundError(f"EPUB file not found: {file_path}")

        # 1. Parse EPUB
        chapters_data = parse_epub(file_path)
        total = len(chapters_data)
        logger.info("Book %d: %d chapters, workers=%d", book_id, total, OLLAMA_PARALLEL_CHAPTERS)

        # 2. Delete old chapters
        db.query(Chapter).filter(Chapter.book_id == book_id).delete()
        db.commit()

        # 3. Summarize in parallel (order preserved via index)
        results: List[dict] = [None] * total
        with ThreadPoolExecutor(max_workers=OLLAMA_PARALLEL_CHAPTERS) as pool:
            future_to_idx = {
                pool.submit(_summarize_chapter_task, ch): i
                for i, ch in enumerate(chapters_data)
            }
            for future in as_completed(future_to_idx):
                idx = future_to_idx[future]
                results[idx] = future.result()
                done = sum(1 for r in results if r is not None)
                logger.info("Book %d: %d/%d chapters done", book_id, done, total)

        # 4. Persist summaries (no raw content)
        for res in results:
            db.add(Chapter(
                book_id=book_id,
                chapter_number=res["chapter_number"],
                title=res["title"],
                summary=res["summary"],
            ))
        db.commit()

        # 5. Book synopsis
        logger.info("Book %d: generating synopsis…", book_id)
        synopsis = generate_book_synopsis([r["summary"] for r in results])
        book.synopsis = synopsis
        book.status = "ready"
        db.commit()
        logger.info("Book %d: done", book_id)

    except Exception as exc:
        logger.exception("Error processing book %d: %s", book_id, exc)
        try:
            book = db.query(Book).filter(Book.id == book_id).first()
            if book:
                book.status = "error"
                book.error_message = str(exc)
                db.commit()
        except Exception:
            pass
        raise
    finally:
        db.close()