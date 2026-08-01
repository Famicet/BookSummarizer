from fastapi import FastAPI, HTTPException, UploadFile, File, Form, Depends, BackgroundTasks
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel
from typing import Optional, List
import os
import uvicorn
import logging

from .database import engine, Base, get_db, _migrate
from .models import Series, Book, Chapter
from .ingestion import parse_epub
from .summarizer import process_book_summarization, generate_series_recap, get_available_models

logger = logging.getLogger(__name__)

app = FastAPI(title="Book Summarizer API", version="1.0.0")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

Base.metadata.create_all(bind=engine)
_migrate(engine)

# ── Data directory ─────────────────────────────────────────────────────────────
DATA_DIR = os.path.join(os.path.dirname(__file__), "..", "data", "books")
os.makedirs(DATA_DIR, exist_ok=True)


# ── Request schemas ────────────────────────────────────────────────────────────
class SeriesCreate(BaseModel):
    name: str
    description: Optional[str] = None


# ── Helpers ────────────────────────────────────────────────────────────────────
def _book_to_dict(b: Book, include_chapters: bool = False) -> dict:
    d = {
        "id": b.id,
        "series_id": b.series_id,
        "book_number": b.book_number,
        "title": b.title,
        "filename": b.filename,
        "status": b.status,
        "synopsis": b.synopsis,
        "error_message": b.error_message,
        "created_at": b.created_at.isoformat() if b.created_at else None,
    }
    if include_chapters:
        d["chapters"] = [
            {
                "id": ch.id,
                "chapter_number": ch.chapter_number,
                "title": ch.title,
                "summary": ch.summary,
            }
            for ch in sorted(b.chapters, key=lambda c: c.chapter_number)
        ]
    return d


# ── Root ───────────────────────────────────────────────────────────────────────
@app.get("/")
@app.get("/api")
@app.get("/api/")
async def root():
    return {"message": "Book Summarizer API is running", "status": "ok"}


# ── Series ─────────────────────────────────────────────────────────────────────
@app.post("/api/series", status_code=201)
async def create_series(payload: SeriesCreate, db=Depends(get_db)):
    existing = db.query(Series).filter(Series.name == payload.name).first()
    if existing:
        raise HTTPException(status_code=400, detail="A series with that name already exists")
    series = Series(name=payload.name, description=payload.description)
    db.add(series)
    db.commit()
    db.refresh(series)
    return {
        "id": series.id,
        "name": series.name,
        "description": series.description,
        "book_count": 0,
        "created_at": series.created_at.isoformat() if series.created_at else None,
    }


@app.get("/api/series")
async def list_series(db=Depends(get_db)):
    series_list = db.query(Series).all()
    return [
        {
            "id": s.id,
            "name": s.name,
            "description": s.description,
            "book_count": len(s.books),
            "created_at": s.created_at.isoformat() if s.created_at else None,
        }
        for s in series_list
    ]


@app.get("/api/series/{series_id}/books")
async def list_series_books(series_id: int, db=Depends(get_db)):
    series = db.query(Series).filter(Series.id == series_id).first()
    if not series:
        raise HTTPException(status_code=404, detail="Series not found")
    books = (
        db.query(Book)
        .filter(Book.series_id == series_id)
        .order_by(Book.book_number)
        .all()
    )
    return [_book_to_dict(b) for b in books]


# ── Books ──────────────────────────────────────────────────────────────────────
@app.post("/api/books/upload", status_code=201)
async def upload_book(
    series_id: int = Form(...),
    book_number: int = Form(...),
    file: UploadFile = File(...),
    db=Depends(get_db),
):
    series = db.query(Series).filter(Series.id == series_id).first()
    if not series:
        raise HTTPException(status_code=404, detail="Series not found")

    dup = db.query(Book).filter(
        Book.series_id == series_id, Book.book_number == book_number
    ).first()
    if dup:
        raise HTTPException(
            status_code=400,
            detail=f"Book number {book_number} already exists for this series",
        )

    if not file.filename or not file.filename.lower().endswith(".epub"):
        raise HTTPException(status_code=400, detail="Only .epub files are accepted")

    filename = f"{series_id}_{book_number}.epub"
    file_path = os.path.join(DATA_DIR, filename)

    contents = await file.read()
    with open(file_path, "wb") as f:
        f.write(contents)

    book = Book(
        series_id=series_id,
        book_number=book_number,
        title=f"Book {book_number}",
        filename=filename,
        status="pending",
    )
    db.add(book)
    db.commit()
    db.refresh(book)

    return {"message": "Book uploaded successfully", "book_id": book.id}


@app.post("/api/books/{book_id}/process")
async def process_book(book_id: int, background_tasks: BackgroundTasks, db=Depends(get_db)):
    book = db.query(Book).filter(Book.id == book_id).first()
    if not book:
        raise HTTPException(status_code=404, detail="Book not found")
    if book.status == "processing":
        raise HTTPException(status_code=400, detail="Book is already being processed")

    file_path = os.path.normpath(
        os.path.join(os.path.dirname(__file__), "..", "data", "books", book.filename)
    )
    if not os.path.exists(file_path):
        raise HTTPException(status_code=400, detail="EPUB file not found on disk")

    background_tasks.add_task(process_book_summarization, book_id)
    return {"message": "Processing started — check back soon for results"}


@app.get("/api/books/{book_id}")
async def get_book_details(book_id: int, db=Depends(get_db)):
    book = db.query(Book).filter(Book.id == book_id).first()
    if not book:
        raise HTTPException(status_code=404, detail="Book not found")
    return _book_to_dict(book, include_chapters=True)


# ── Recap ──────────────────────────────────────────────────────────────────────
@app.get("/api/recap")
async def get_recap(series_id: int, up_to_book_number: int, db=Depends(get_db)):
    if up_to_book_number < 2:
        raise HTTPException(
            status_code=400,
            detail="up_to_book_number must be at least 2 (need at least Book 1 to recap)",
        )

    series = db.query(Series).filter(Series.id == series_id).first()
    if not series:
        raise HTTPException(status_code=404, detail="Series not found")

    books = (
        db.query(Book)
        .filter(
            Book.series_id == series_id,
            Book.book_number < up_to_book_number,
            Book.status == "ready",
        )
        .order_by(Book.book_number)
        .all()
    )

    if not books:
        raise HTTPException(
            status_code=404,
            detail="No ready books found before the requested book number. "
                   "Process at least one book first.",
        )

    book_synopses = [
        {"book_number": b.book_number, "synopsis": b.synopsis or ""}
        for b in books
    ]

    try:
        recap_text = generate_series_recap(book_synopses)
    except RuntimeError as exc:
        raise HTTPException(status_code=500, detail=str(exc)) from exc

    return {
        "series_id": series_id,
        "up_to_book_number": up_to_book_number,
        "recap_text": recap_text,
    }


# ── Settings ───────────────────────────────────────────────────────────────────
@app.get("/api/settings/models")
async def list_models():
    try:
        models = get_available_models()
    except RuntimeError as exc:
        raise HTTPException(status_code=500, detail=str(exc)) from exc
    return {"models": models}


if __name__ == "__main__":
    uvicorn.run(app, host="0.0.0.0", port=8000)
