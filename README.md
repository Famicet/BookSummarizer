# 📚 BookSummarizer — Self-Hosted Ebook Series Catch-Up Engine

A fully self-hosted mobile app + local AI backend that ingests your EPUB files, generates chapter-by-chapter summaries, and produces a cohesive "catch-up" recap before you start the next book in a series — all powered by your own local LLMs via [Ollama](https://ollama.com).

No cloud. No subscriptions. Your books stay on your machine.

---

## ✨ Features

- 📖 **EPUB Ingestion** — Upload any `.epub` file from your phone directly to your local server
- 🧠 **Hierarchical AI Summarization** — Three-stage map-reduce pipeline:
  1. Chapter summaries (~200 words each, focused on plot & characters)
  2. Master Book Synopsis (~1,500 words per book)
  3. Series Catch-Up Recap (before reading Book N, get a cohesive recap of Books 1–N-1)
- 🚀 **Local LLMs via Ollama** — Works with any model you have installed (llama3, qwen2.5, deepseek-r1, mistral, etc.)
- 📱 **Flutter Mobile App** — Clean Material 3 UI, dark/light theme, works on Android & iOS
- ⚙️ **Fully Configurable** — Choose your model, temperature, and context length from the Settings screen
- 🔒 **100% Private** — Everything runs on your LAN. No data leaves your machine.

---

## 🖼️ Architecture

```
 ┌─────────────────────┐         LAN          ┌──────────────────────────┐
 │   Flutter Mobile    │  ◄──────────────────► │   FastAPI Backend        │
 │   App (Android/iOS) │    HTTP REST API       │   Python 3.10+           │
 └─────────────────────┘                        │                          │
                                                │  ┌──────────────────┐   │
                                                │  │  SQLite DB       │   │
                                                │  │  books.db        │   │
                                                │  └──────────────────┘   │
                                                │                          │
                                                │  ┌──────────────────┐   │
                                                │  │  Ollama          │   │
                                                │  │  Local LLMs      │   │
                                                │  └──────────────────┘   │
                                                └──────────────────────────┘
```

---

## 🗂️ Project Structure

```
BookSummarizer/
├── backend/
│   ├── app/
│   │   ├── main.py         # FastAPI app, all endpoints
│   │   ├── database.py     # SQLAlchemy engine, session, auto-migration
│   │   ├── models.py       # SQLAlchemy ORM models
│   │   ├── ingestion.py    # EPUB parser (ebooklib + BeautifulSoup)
│   │   └── summarizer.py   # Ollama orchestration, parallel chapter processing
│   ├── data/
│   │   └── books/          # Uploaded EPUBs stored here
│   └── requirements.txt
└── mobile_app/
    ├── lib/
    │   ├── main.dart
    │   ├── services/
    │   │   ├── api_service.dart       # REST client
    │   │   └── settings_service.dart  # SharedPreferences wrapper
    │   └── screens/
    │       ├── library_screen.dart    # Series grid, upload flow
    │       ├── series_detail_screen.dart  # Books list, chapter expansion
    │       ├── recap_screen.dart      # Generate & display catch-up recap
    │       └── settings_screen.dart   # Backend URL, model, sliders
    └── pubspec.yaml
```

---

## 🛠️ Prerequisites

| Requirement | Version |
|---|---|
| Python | 3.10+ |
| Flutter SDK | 3.0+ |
| Ollama | Latest |
| Android SDK | API 36+ |

Install at least one Ollama model before starting:
```bash
ollama pull llama3.1:8b       # fast, good quality
ollama pull qwen2.5:7b        # very fast
ollama pull deepseek-r1:14b   # slower, higher quality
```

---

## 🚀 Quick Start

### 1. Backend

```bash
cd backend
pip install -r requirements.txt
uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
```

The server starts at `http://0.0.0.0:8000`. Open `http://localhost:8000/docs` to explore the API.

### 2. Flutter App

```bash
cd mobile_app
flutter pub get
flutter run
```

Then open **Settings** in the app and set the **Backend Host URL**:

| Where you run the app | URL |
|---|---|
| Android Emulator | `http://10.0.2.2:8000` |
| Physical device (same WiFi) | `http://<your-PC-LAN-IP>:8000` |
| Windows/macOS desktop | `http://localhost:8000` |

> 💡 **Tip:** Tap **Test Connection** in Settings to auto-detect the working URL.

---

## ⚡ Performance Tuning

By default, chapters are processed one at a time (safe for all setups). You can speed things up:

```bash
# Use a faster model
OLLAMA_MODEL=qwen2.5:7b uvicorn app.main:app --host 0.0.0.0 --port 8000

# Reduce chapter text sent to LLM (default: 4000 chars)
CHAPTER_TEXT_LIMIT=3000 uvicorn app.main:app --host 0.0.0.0 --port 8000

# Enable parallel chapter processing (requires Ollama parallel support)
OLLAMA_NUM_PARALLEL=2 ollama serve   # in a separate terminal
OLLAMA_PARALLEL_CHAPTERS=2 uvicorn app.main:app --host 0.0.0.0 --port 8000
```

### Environment Variables

| Variable | Default | Description |
|---|---|---|
| `OLLAMA_HOST` | `http://localhost:11434` | Ollama server URL |
| `OLLAMA_MODEL` | `llama3.1:8b` | Model to use for all summarization |
| `OLLAMA_TEMPERATURE` | `0.7` | Generation temperature |
| `OLLAMA_NUM_CTX` | `4096` | Context window size |
| `OLLAMA_PARALLEL_CHAPTERS` | `1` | Parallel chapter workers |
| `CHAPTER_TEXT_LIMIT` | `4000` | Max chars per chapter sent to LLM |

---

## 📡 API Reference

| Method | Endpoint | Description |
|---|---|---|
| `GET` | `/api/series` | List all series |
| `POST` | `/api/series` | Create a series |
| `GET` | `/api/series/{id}/books` | List books in a series |
| `POST` | `/api/books/upload` | Upload an EPUB (multipart) |
| `POST` | `/api/books/{id}/process` | Start background summarization |
| `GET` | `/api/books/{id}` | Get book details + chapter summaries |
| `GET` | `/api/recap?series_id=&up_to_book_number=` | Generate series catch-up |
| `GET` | `/api/settings/models` | List installed Ollama models |

Full interactive docs available at `http://localhost:8000/docs`.

---

## 📱 App Screens

| Screen | Description |
|---|---|
| **Library** | Grid of all series with book counts. FAB to add series or upload EPUB. |
| **Series Detail** | Books in order with status chips. Expand to see synopsis & chapter summaries. Tap ▶ to process. Auto-polls every 5s while processing. |
| **Recap** | Pick which book you're about to read. Generates a Markdown recap of all prior books with character fates and plot hooks. Copy to clipboard. |
| **Settings** | Backend URL with connection test. Model dropdown (live from Ollama). Temperature & context length sliders. |

---

## 🔧 How the Summarization Pipeline Works

```
EPUB File
    │
    ▼
[ebooklib + BeautifulSoup]
    │  Extract chapters, strip HTML, filter <500 chars
    ▼
[Chapter Summaries]  ◄── Ollama (~200 words each)
    │  Focus: plot beats, character moves, deaths, cliffhangers
    ▼
[Master Book Synopsis]  ◄── Ollama (~1,500 words)
    │  Structure: Overview → Act I → Act II → Climax → Character Arcs → Hooks
    ▼
[Series Catch-Up Recap]  ◄── Ollama (on demand)
    │  Sections: The Story So Far | Character Fates | Active Plot Hooks
    ▼
Rendered as Markdown in the Flutter app
```

---

## 🤝 Contributing

Pull requests are welcome! Some ideas for contributions:

- [ ] Progress bar / chapter count during processing
- [ ] Re-process individual chapters
- [ ] Export recap as PDF
- [ ] Support for multiple reading sessions / notes
- [ ] OPDS catalog integration

---

## 📄 License

MIT License — see [LICENSE](LICENSE) for details.
