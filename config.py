from __future__ import annotations

import os
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent

ZIM_DIR = Path(os.environ.get("ZIM_DIR", BASE_DIR / "zim_files")).expanduser().resolve()
PACKAGES_DIR = Path(
    os.environ.get("ARGOS_PACKAGES_DIR", BASE_DIR / "translate")
).expanduser().resolve()
INDEX_JSON_PATH = PACKAGES_DIR / "index.json"

DATA_DIR = BASE_DIR / "data"
OLLAMA_SETTINGS_PATH = DATA_DIR / "ollama_settings.json"

OLLAMA_BASE_URL = os.environ.get("OLLAMA_BASE_URL", "http://localhost:11434").rstrip("/")
OLLAMA_CHAT_URL = os.environ.get(
    "OLLAMA_URL", f"{OLLAMA_BASE_URL}/api/chat"
)
OLLAMA_TAGS_URL = os.environ.get(
    "OLLAMA_TAGS_URL",
    OLLAMA_CHAT_URL.rsplit("/api/chat", 1)[0] + "/api/tags",
)
OLLAMA_MODEL_ENV = os.environ.get("OLLAMA_MODEL", "").strip()
OLLAMA_TIMEOUT = int(os.environ.get("OLLAMA_TIMEOUT", "600"))
OLLAMA_KEEP_ALIVE = os.environ.get("OLLAMA_KEEP_ALIVE", "30m")
OLLAMA_NUM_CTX = int(os.environ.get("OLLAMA_NUM_CTX", "8192"))
AGENT_MAX_STEPS = int(os.environ.get("AGENT_MAX_STEPS", "6"))

HOST = os.environ.get("HOST", "0.0.0.0")
PORT = int(os.environ.get("PORT", "2015"))
DEBUG = os.environ.get("FLASK_DEBUG", "0").lower() in {"1", "true", "yes"}

ZIM_DIR.mkdir(parents=True, exist_ok=True)
PACKAGES_DIR.mkdir(parents=True, exist_ok=True)
DATA_DIR.mkdir(parents=True, exist_ok=True)
