import os
import re
import logging
from typing import List, Dict, Any

import ebooklib
from ebooklib import epub
from bs4 import BeautifulSoup

logger = logging.getLogger(__name__)

MIN_CHAPTER_CHARS = 500


def _extract_title(soup: BeautifulSoup, fallback: str) -> str:
    for tag in ("h1", "h2", "h3"):
        el = soup.find(tag)
        if el and el.get_text(strip=True):
            return el.get_text(strip=True)
    title_el = soup.find("title")
    if title_el and title_el.get_text(strip=True):
        return title_el.get_text(strip=True)
    return fallback


def parse_epub(file_path: str) -> List[Dict[str, Any]]:
    """
    Parse an EPUB file and return a list of chapters as plain text.
    Each item: {chapter_number, title, content}
    Only chapters with >= MIN_CHAPTER_CHARS characters are included.
    """
    try:
        book = epub.read_epub(file_path)
    except Exception as exc:
        raise ValueError(f"Failed to read EPUB '{file_path}': {exc}") from exc

    # Get book title from metadata for logging
    meta_title = "Unknown"
    try:
        titles = book.get_metadata("DC", "title")
        if titles:
            meta_title = titles[0][0]
    except Exception:
        pass
    logger.info("Parsing EPUB: %s", meta_title)

    chapters: List[Dict[str, Any]] = []
    chapter_counter = 0

    for item in book.get_items_of_type(ebooklib.ITEM_DOCUMENT):
        try:
            raw_html = item.get_content()
            if not raw_html:
                continue

            soup = BeautifulSoup(raw_html, "lxml")

            # Remove non-content tags
            for tag in soup(["script", "style", "nav"]):
                tag.decompose()

            text = soup.get_text(separator="\n")
            # Collapse excessive blank lines
            text = re.sub(r"\n{3,}", "\n\n", text)
            text = re.sub(r" {2,}", " ", text)
            text = text.strip()

            if len(text) < MIN_CHAPTER_CHARS:
                continue

            chapter_counter += 1
            title = _extract_title(soup, f"Chapter {chapter_counter}")

            chapters.append({
                "chapter_number": chapter_counter,
                "title": title,
                "content": text,
            })
        except Exception as exc:
            logger.warning("Skipping item due to parse error: %s", exc)
            continue

    if not chapters:
        raise ValueError(
            "No readable chapters found in the EPUB "
            "(all items were too short or failed to parse)."
        )

    return chapters