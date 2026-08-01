from sqlalchemy import create_engine, Column, Integer, String, Text, DateTime, ForeignKey, Boolean, inspect, text
from sqlalchemy.ext.declarative import declarative_base
from sqlalchemy.orm import sessionmaker
import os

# Resolve data dir relative to this file so it works regardless of cwd
DATA_DIR = os.path.join(os.path.dirname(__file__), "..", "data")
os.makedirs(DATA_DIR, exist_ok=True)

DATABASE_URL = f"sqlite:///{os.path.normpath(os.path.join(DATA_DIR, 'book_summarizer.db'))}"
engine = create_engine(DATABASE_URL, connect_args={"check_same_thread": False})
SessionLocal = sessionmaker(autocommit=False, autoflush=False, bind=engine)

Base = declarative_base()


def _migrate(eng):
    """Add any columns that exist in the model but are missing from the DB."""
    migrations = [
        ("series",  "description",    "TEXT"),
        ("books",   "title",          "TEXT"),
        ("books",   "synopsis",       "TEXT"),
        ("books",   "error_message",  "TEXT"),
    ]
    inspector = inspect(eng)
    for table, column, col_type in migrations:
        if table not in inspector.get_table_names():
            continue
        existing = [c["name"] for c in inspector.get_columns(table)]
        if column not in existing:
            with eng.begin() as conn:
                conn.execute(text(f"ALTER TABLE {table} ADD COLUMN {column} {col_type}"))


def get_db():
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()