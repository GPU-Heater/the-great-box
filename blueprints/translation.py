from flask import Blueprint, jsonify, request

from config import PACKAGES_DIR
from services.translation_service import (
    get_language_index,
    load_language_index,
    register_local_packages,
    translate_text,
)

translation_bp = Blueprint("translation", __name__)


@translation_bp.get("/api/languages")
def api_languages():
    if request.args.get("reload", "0") == "1":
        load_language_index()
        register_local_packages()

    return jsonify(
        {
            "languages": get_language_index(),
            "models": sorted(path.name for path in PACKAGES_DIR.glob("*.argosmodel")),
        }
    )


@translation_bp.post("/api/translate")
def api_translate():
    body = request.get_json(silent=True) or {}
    text = body.get("text", "")
    source = str(body.get("source", "en")).strip().lower()
    target = str(body.get("target", "en")).strip().lower()
    via_english = bool(body.get("via_english", True))

    if not isinstance(text, str):
        return jsonify({"error": "The text field must be a string."}), 400
    if not source or not target:
        return jsonify({"error": "Source and target language codes are required."}), 400

    try:
        translated = translate_text(text, source, target, via_english=via_english)
        return jsonify(
            {
                "source": source,
                "target": target,
                "via_english": via_english,
                "translated_text": translated,
            }
        )
    except Exception as exc:
        return jsonify({"error": str(exc)}), 400
