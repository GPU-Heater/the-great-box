from __future__ import annotations

import json
import logging

from flask import Blueprint, jsonify, request

from config import AGENT_MAX_STEPS
from services.archive_service import (
    read_zim_article_text,
    search_all_archives,
)
from services.ollama_service import (
    chat as ollama_chat,
    get_selected_model,
    list_local_models,
    select_model,
)
from services.translation_service import get_language_index, translate_text

logger = logging.getLogger(__name__)
research_bp = Blueprint("research", __name__)


AGENT_TOOLS = [
    {
        "type": "function",
        "function": {
            "name": "search_all_zims",
            "description": "Search all local ZIM archives using English keywords.",
            "parameters": {
                "type": "object",
                "properties": {
                    "query": {
                        "type": "string",
                        "description": "English search keywords",
                    }
                },
                "required": ["query"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "read_zim_article",
            "description": "Read an article from a local ZIM archive.",
            "parameters": {
                "type": "object",
                "properties": {
                    "filename": {"type": "string"},
                    "path": {"type": "string"},
                    "max_chars": {"type": "integer", "default": 2500},
                },
                "required": ["filename", "path"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "translate_from_english",
            "description": "Translate selected English passages into the requested language.",
            "parameters": {
                "type": "object",
                "properties": {
                    "text": {"type": "string"},
                    "target_lang": {"type": "string"},
                },
                "required": ["text", "target_lang"],
            },
        },
    },
]


@research_bp.get("/api/ollama/models")
def api_ollama_models():
    try:
        models = list_local_models()
        return jsonify(
            {
                "available": True,
                "models": models,
                "selected_model": get_selected_model(models),
            }
        )
    except Exception as exc:
        return jsonify(
            {
                "available": False,
                "models": [],
                "selected_model": "",
                "error": str(exc),
            }
        ), 503


@research_bp.post("/api/ollama/model")
def api_select_ollama_model():
    body = request.get_json(silent=True) or {}
    model_name = body.get("model", "")
    try:
        selected = select_model(str(model_name))
        return jsonify({"selected_model": selected})
    except Exception as exc:
        return jsonify({"error": str(exc)}), 400


def _execute_agent_tool(name: str, arguments: dict, target_lang: str) -> dict | list:
    if name == "search_all_zims":
        query_text = str(arguments.get("query", "")).strip()
        if not query_text:
            return {"error": "A search query is required."}
        return search_all_archives(query_text, per_archive_limit=8, total_limit=20)

    if name == "read_zim_article":
        filename = str(arguments.get("filename", ""))
        entry_path = str(arguments.get("path", ""))
        max_chars = min(max(int(arguments.get("max_chars", 2500)), 200), 6000)
        return read_zim_article_text(filename, entry_path, max_chars=max_chars)

    if name == "translate_from_english":
        text = str(arguments.get("text", ""))
        requested_lang = str(arguments.get("target_lang") or target_lang)
        return {
            "target_lang": requested_lang,
            "translated_text": translate_text(text, "en", requested_lang, via_english=True),
        }

    return {"error": f"Unknown tool: {name}"}


def _build_step_messages(
    system_prompt: str,
    user_prompt: str,
    collected_notes: list[str],
    step: int,
    max_steps: int,
) -> list[dict]:
    if not collected_notes:
        content = user_prompt
    else:
        notes_block = "\n\n".join(collected_notes[-8:])
        closing_hint = ""
        if step >= max_steps - 2:
            closing_hint = (
                "\nYou have enough evidence or are near the final step. "
                "Provide the final answer directly without calling more tools unless strictly necessary."
            )
        content = (
            f"User request:\n{user_prompt}\n\n"
            f"Collected tool findings so far:\n{notes_block}"
            f"{closing_hint}"
        )

    return [
        {"role": "system", "content": system_prompt},
        {"role": "user", "content": content},
    ]


def run_ollama_research_agent(
    user_prompt: str,
    target_lang: str,
    max_steps: int = AGENT_MAX_STEPS,
) -> str:
    if not target_lang:
        raise ValueError("A target language code is required.")

    system_prompt = (
        "You are a research agent that searches local ZIM archives. "
        f"The requested output language code is '{target_lang}'.\n"
        "Follow these steps:\n"
        "1. Translate the user's topic into concise English search keywords and call search_all_zims.\n"
        "2. Read the most relevant results with read_zim_article. Scan the text and select only useful evidence.\n"
        "3. When the requested output language is not English, translate selected English passages using "
        "translate_from_english.\n"
        "4. Answer in the requested output language. Cite each factual point with the archive filename "
        "and article title. Clearly state when the archives do not contain enough evidence."
    )

    collected_notes: list[str] = []

    for step in range(max_steps):
        logger.info("Archive research step %s/%s (target language: %s)", step + 1, max_steps, target_lang)
        messages = _build_step_messages(
            system_prompt=system_prompt,
            user_prompt=user_prompt,
            collected_notes=collected_notes,
            step=step,
            max_steps=max_steps,
        )

        # Son adımda tool çağrısını kapatarak modeli kesin yanıt üretmeye zorla
        tools_for_step = [] if step == max_steps - 1 else AGENT_TOOLS
        response = ollama_chat(messages, tools_for_step)
        message = response.get("message") or {}
        if not isinstance(message, dict):
            raise RuntimeError("Ollama returned a message in an unexpected format.")

        tool_calls = message.get("tool_calls") or []
        if not tool_calls:
            answer = (message.get("content") or "").strip()
            if not answer:
                raise RuntimeError("The model finished without returning an answer.")
            return answer

        for tool_call in tool_calls:
            function = tool_call.get("function") or {}
            tool_name = function.get("name", "")
            arguments = function.get("arguments") or {}

            if isinstance(arguments, str):
                try:
                    arguments = json.loads(arguments)
                except json.JSONDecodeError as exc:
                    tool_result = {"error": f"Tool arguments contain invalid JSON: {exc}"}
                    collected_notes.append(
                        f"[Step {step + 1} | {tool_name}] {json.dumps(tool_result, ensure_ascii=False)}"
                    )
                    continue
            if not isinstance(arguments, dict):
                arguments = {}

            try:
                tool_result = _execute_agent_tool(tool_name, arguments, target_lang)
            except Exception as exc:
                logger.exception("Research tool failed: %s", tool_name)
                tool_result = {"error": f"{tool_name} failed: {type(exc).__name__}: {exc}"}

            serialized = json.dumps(tool_result, ensure_ascii=False)
            if len(serialized) > 3500:
                serialized = serialized[:3500] + "... [truncated]"
            collected_notes.append(f"[Step {step + 1} | {tool_name}({arguments})] {serialized}")

    raise TimeoutError(
        f"The research agent did not finish within {max_steps} steps. "
        "Increase AGENT_MAX_STEPS or try a more focused prompt."
    )


@research_bp.post("/api/agent-search")
def api_agent_search():
    body = request.get_json(silent=True) or {}
    prompt = str(body.get("prompt", "")).strip()
    target_lang = str(body.get("target_lang", "")).strip().lower()

    if not prompt:
        return jsonify({"error": "A research prompt is required."}), 400
    if not target_lang:
        return jsonify({"error": "A target language code is required."}), 400

    supported_languages = set(get_language_index()) | {"en"}
    if target_lang not in supported_languages:
        return jsonify({"error": f"Unsupported target language: {target_lang}"}), 400

    try:
        answer = run_ollama_research_agent(prompt, target_lang=target_lang)
        return jsonify(
            {
                "prompt": prompt,
                "target_lang": target_lang,
                "answer": answer,
                "selected_model": get_selected_model(),
            }
        )
    except Exception as exc:
        logger.exception("Archive research request failed.")
        return jsonify({"error": f"{type(exc).__name__}: {exc}"}), 500