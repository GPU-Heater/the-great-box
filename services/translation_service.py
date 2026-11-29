from __future__ import annotations

import json
import logging
import os
import threading
from pathlib import Path

from config import INDEX_JSON_PATH, PACKAGES_DIR

os.environ["ARGOS_PACKAGES_DIR"] = str(PACKAGES_DIR)

import argostranslate.package
import argostranslate.translate

logger = logging.getLogger(__name__)

_language_index: dict[str, dict[str, str]] = {}
_index_lock = threading.RLock()
_translation_lock = threading.RLock()


def load_language_index(index_path: Path = INDEX_JSON_PATH) -> dict[str, dict[str, str]]:
    global _language_index

    if not index_path.exists():
        with _index_lock:
            _language_index = {}
        logger.warning("Argos language index was not found at %s", index_path)
        return {}

    raw_data = json.loads(index_path.read_text(encoding="utf-8"))
    parsed: dict[str, dict[str, str]] = {}
    if isinstance(raw_data, dict):
        for code, info in raw_data.items():
            if isinstance(info, dict):
                parsed[str(code)] = {
                    "langname": str(info.get("langname", code)),
                    "to_english_model": str(info.get("to_english_model", "")),
                    "from_english_model": str(info.get("from_english_model", "")),
                }

    with _index_lock:
        _language_index = parsed
    return parsed


def get_language_index() -> dict[str, dict[str, str]]:
    with _index_lock:
        return {code: dict(info) for code, info in _language_index.items()}


def register_local_packages(packages_dir: Path = PACKAGES_DIR) -> list[str]:
    loaded = []
    installed_names = {
        Path(getattr(package, "package_path", "")).name
        for package in argostranslate.package.get_installed_packages()
    }

    for model_file in sorted(packages_dir.glob("*.argosmodel")):
        try:
            if model_file.name not in installed_names:
                argostranslate.package.install_from_path(str(model_file.resolve()))
            loaded.append(model_file.name)
        except Exception:
            logger.exception("Failed to install Argos model package: %s", model_file.name)
    return loaded


def _required_model_files(source_lang: str, target_lang: str, via_english: bool) -> list[str]:
    with _index_lock:
        index = dict(_language_index)

    if source_lang == target_lang or not source_lang or not target_lang:
        return []

    required = []

    def add_to_english(code: str) -> None:
        if code != "en" and code in index:
            filename = index[code].get("to_english_model", "")
            if filename:
                required.append(filename)

    def add_from_english(code: str) -> None:
        if code != "en" and code in index:
            filename = index[code].get("from_english_model", "")
            if filename:
                required.append(filename)

    if target_lang == "en":
        add_to_english(source_lang)
    elif source_lang == "en":
        add_from_english(target_lang)
    elif via_english:
        add_to_english(source_lang)
        add_from_english(target_lang)
    else:
        add_to_english(source_lang)
        add_from_english(target_lang)

    return list(dict.fromkeys(required))


def ensure_models_installed_for_pair(
    source_lang: str, target_lang: str, via_english: bool = True
) -> list[str]:
    required_files = _required_model_files(source_lang, target_lang, via_english)
    installed_names = {
        Path(getattr(package, "package_path", "")).name
        for package in argostranslate.package.get_installed_packages()
    }

    missing_files = [
        filename
        for filename in required_files
        if not (PACKAGES_DIR / filename).is_file() and filename not in installed_names
    ]
    if missing_files:
        missing_list = ", ".join(missing_files)
        raise FileNotFoundError(
            "Required Argos Translate model package files are missing from "
            f"'{PACKAGES_DIR}': {missing_list}"
        )

    installed = []
    for filename in required_files:
        model_path = PACKAGES_DIR / filename
        if model_path.is_file() and filename not in installed_names:
            argostranslate.package.install_from_path(str(model_path.resolve()))
            installed.append(filename)
    return installed


def translate_text(
    text: str,
    source_lang: str,
    target_lang: str,
    via_english: bool = True,
) -> str:
    if not isinstance(text, str):
        raise ValueError("The text field must be a string.")
    if not text.strip() or source_lang == target_lang:
        return text

    with _translation_lock:
        ensure_models_installed_for_pair(source_lang, target_lang, via_english)

        if target_lang == "en":
            return argostranslate.translate.translate(text, source_lang, "en")
        if source_lang == "en":
            return argostranslate.translate.translate(text, "en", target_lang)
        if via_english:
            intermediate_english = argostranslate.translate.translate(text, source_lang, "en")
            return argostranslate.translate.translate(intermediate_english, "en", target_lang)
        return argostranslate.translate.translate(text, source_lang, target_lang)
