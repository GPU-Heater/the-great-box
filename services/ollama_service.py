from __future__ import annotations

import json
import logging
import urllib.error
import urllib.request

from config import (
    OLLAMA_CHAT_URL,
    OLLAMA_KEEP_ALIVE,
    OLLAMA_MODEL_ENV,
    OLLAMA_NUM_CTX,
    OLLAMA_SETTINGS_PATH,
    OLLAMA_TAGS_URL,
    OLLAMA_TIMEOUT,
)

logger = logging.getLogger(__name__)


def _request_json(url: str, payload: dict | None = None) -> dict:
    data = None
    headers = {"Accept": "application/json"}
    method = "GET"
    if payload is not None:
        data = json.dumps(payload, ensure_ascii=False).encode("utf-8")
        headers["Content-Type"] = "application/json; charset=utf-8"
        method = "POST"

    request = urllib.request.Request(url, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(request, timeout=OLLAMA_TIMEOUT) as response:
            result = json.loads(response.read().decode("utf-8"))
    except urllib.error.HTTPError as exc:
        body = ""
        try:
            body = exc.read().decode("utf-8", errors="replace").strip()
        except Exception:
            pass
        detail = f"HTTP {exc.code} {exc.reason}"
        if body:
            detail = f"{detail} - {body}"
        logger.error("Ollama HTTP error at %s: %s", url, detail)
        raise RuntimeError(f"Ollama returned an error ({detail}).") from exc
    except urllib.error.URLError as exc:
        raise RuntimeError(
            f"Could not connect to Ollama at {url}. Make sure Ollama is running. "
            f"Details: {exc}"
        ) from exc
    except Exception as exc:
        logger.exception("Ollama request failed: %s", url)
        raise RuntimeError(f"Ollama request failed: {type(exc).__name__}: {exc}") from exc

    if not isinstance(result, dict):
        raise RuntimeError("Ollama returned an unexpected response.")
    return result


def list_local_models() -> list[dict]:
    response = _request_json(OLLAMA_TAGS_URL)
    raw_models = response.get("models", [])
    models = []

    for item in raw_models:
        if not isinstance(item, dict):
            continue
        name = item.get("name") or item.get("model")
        if name:
            models.append(
                {
                    "name": str(name),
                    "size": item.get("size"),
                    "modified_at": item.get("modified_at"),
                    "details": item.get("details", {}),
                }
            )

    return sorted(models, key=lambda item: item["name"].casefold())


def _read_saved_model() -> str:
    try:
        settings = json.loads(OLLAMA_SETTINGS_PATH.read_text(encoding="utf-8"))
        return str(settings.get("model", "")).strip() if isinstance(settings, dict) else ""
    except FileNotFoundError:
        return ""
    except Exception:
        logger.exception("Could not read saved Ollama model selection.")
        return ""


def get_selected_model(models: list[dict] | None = None) -> str:
    available = models if models is not None else list_local_models()
    names = {item["name"] for item in available}

    saved_model = _read_saved_model()
    if saved_model in names:
        return saved_model
    if OLLAMA_MODEL_ENV in names:
        return OLLAMA_MODEL_ENV
    return available[0]["name"] if available else ""


def select_model(model_name: str) -> str:
    requested = (model_name or "").strip()
    if not requested:
        raise ValueError("A model name is required.")

    models = list_local_models()
    available_names = {item["name"] for item in models}
    if requested not in available_names:
        raise ValueError(
            f"Model '{requested}' is not installed in Ollama. "
            "Choose a model from the available model list."
        )

    OLLAMA_SETTINGS_PATH.parent.mkdir(parents=True, exist_ok=True)
    temporary_path = OLLAMA_SETTINGS_PATH.with_suffix(".tmp")
    temporary_path.write_text(
        json.dumps({"model": requested}, indent=2),
        encoding="utf-8",
    )
    temporary_path.replace(OLLAMA_SETTINGS_PATH)
    return requested


def chat(messages: list[dict], tools: list[dict]) -> dict:
    models = list_local_models()
    model_name = get_selected_model(models)
    if not model_name:
        raise RuntimeError(
            "No Ollama models are installed. Pull a model with 'ollama pull <model>' "
            "and refresh the model list."
        )

    payload = {
        "model": model_name,
        "messages": messages,
        "tools": tools,
        "stream": False,
        "keep_alive": OLLAMA_KEEP_ALIVE,
        "options": {"temperature": 0.2, "num_ctx": OLLAMA_NUM_CTX},
    }

    response = _request_json(OLLAMA_CHAT_URL, payload)
    if "message" not in response:
        raise RuntimeError("Ollama returned a response without a message.")
    return response