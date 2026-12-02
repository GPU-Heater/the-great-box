from __future__ import annotations

import os
import posixpath
import re
import threading
from pathlib import Path
from urllib.parse import quote, unquote, urlsplit, urlunsplit

from bs4 import BeautifulSoup
from flask import abort
from libzim.reader import Archive
from libzim.search import Query, Searcher

from config import ZIM_DIR

_archive_cache: dict[str, Archive] = {}
_archive_lock = threading.RLock()


def get_archive(filename: str) -> Archive:
    safe_name = os.path.basename(filename)
    if safe_name != filename or not safe_name.lower().endswith(".zim"):
        abort(404, description="ZIM file not found.")

    file_path = (ZIM_DIR / safe_name).resolve()
    try:
        file_path.relative_to(ZIM_DIR)
    except ValueError:
        abort(404, description="ZIM file not found.")

    if not file_path.is_file():
        abort(404, description="ZIM file not found.")

    with _archive_lock:
        if safe_name not in _archive_cache:
            _archive_cache[safe_name] = Archive(str(file_path))
        return _archive_cache[safe_name]


def get_all_zim_filenames() -> list[str]:
    existing_names = {file_path.name for file_path in ZIM_DIR.glob("*.zim") if file_path.is_file()}
    with _archive_lock:
        for cached_name in list(_archive_cache):
            if cached_name not in existing_names:
                del _archive_cache[cached_name]
    return sorted(existing_names, key=str.casefold)


def extract_metadata(archive: Archive, fallback_title: str) -> dict:
    metadata: dict[str, str] = {}
    try:
        keys = list(archive.metadata_keys)
    except Exception:
        keys = ["Title", "Description", "Language", "Creator", "Publisher", "Date"]

    for key in keys:
        try:
            raw_value = archive.get_metadata(key)
            value = (
                raw_value.decode("utf-8", errors="ignore").strip()
                if isinstance(raw_value, bytes)
                else str(raw_value).strip()
            )
            if value:
                metadata[key] = value
        except Exception:
            continue

    return {
        "title": metadata.get("Title") or metadata.get("Name") or fallback_title,
        "description": metadata.get("Description", ""),
        "language": metadata.get("Language", ""),
        "creator": metadata.get("Creator", ""),
        "publisher": metadata.get("Publisher", ""),
        "date": metadata.get("Date", ""),
        "all_metadata": metadata,
    }


def list_archives() -> list[dict]:
    files_data = []
    for filename in get_all_zim_filenames():
        file_path = ZIM_DIR / filename
        size_mb = round(file_path.stat().st_size / (1024 * 1024), 2)
        try:
            archive = get_archive(filename)
            metadata = extract_metadata(archive, file_path.stem)
            files_data.append(
                {
                    "filename": filename,
                    "title": metadata["title"],
                    "description": metadata["description"],
                    "language": metadata["language"],
                    "creator": metadata["creator"],
                    "publisher": metadata["publisher"],
                    "date": metadata["date"],
                    "metadata": metadata["all_metadata"],
                    "size_mb": size_mb,
                    "article_count": archive.article_count,
                }
            )
        except Exception as exc:
            files_data.append(
                {
                    "filename": filename,
                    "title": file_path.stem,
                    "description": f"Read error: {exc}",
                    "language": "",
                    "creator": "",
                    "publisher": "",
                    "date": "",
                    "metadata": {},
                    "size_mb": size_mb,
                    "article_count": 0,
                }
            )
    return files_data


def search_single_archive(filename: str, query_text: str, limit: int = 25) -> list[dict]:
    archive = get_archive(filename)
    searcher = Searcher(archive)
    search = searcher.search(Query().set_query(query_text))

    results = []
    for path in search.getResults(0, limit):
        entry = archive.get_entry_by_path(path)
        results.append(
            {
                "filename": filename,
                "title": entry.title or path,
                "path": entry.path,
            }
        )
    return results


def _archive_entry_url(filename: str, entry_path: str) -> str:
    archive_url = f"/zim/{quote(filename, safe='')}/"
    path_parts = [quote(part, safe="") for part in entry_path.split("/") if part]
    return archive_url + "/".join(path_parts)


def _rewrite_internal_link(href: str, filename: str, current_path: str) -> str | None:
    parsed = urlsplit(href)
    if parsed.scheme or parsed.netloc:
        return None

    link_path = unquote(parsed.path)
    if not link_path:
        target_path = current_path
    elif link_path.startswith("/"):
        target_path = link_path.lstrip("/")
    else:
        target_path = posixpath.join(posixpath.dirname(current_path), link_path)

    target_path = posixpath.normpath("/" + target_path).lstrip("/")
    if target_path == ".":
        target_path = ""

    target = _archive_entry_url(filename, target_path)
    return urlunsplit(("", "", target, parsed.query, parsed.fragment))


def prepare_archive_html(
    content: bytes,
    filename: str,
    mimetype: str,
    entry_path: str | None = None,
) -> bytes:
    if "html" not in (mimetype or "").lower():
        return content

    soup = BeautifulSoup(content, "html.parser")
    encoded_filename = quote(filename, safe="")
    current_path = entry_path or ""

    for tag in soup.find_all(True):
        if tag.name in {"a", "area"}:
            href = tag.get("href")
            if isinstance(href, str):
                rewritten_href = _rewrite_internal_link(href, filename, current_path)
                if rewritten_href is None:
                    tag.attrs.pop("href", None)
                    tag["aria-disabled"] = "true"
                    tag["tabindex"] = "-1"
                else:
                    tag["href"] = rewritten_href
                    tag.attrs.pop("aria-disabled", None)
                    tag.attrs.pop("tabindex", None)
                    tag.attrs.pop("target", None)

            tag.attrs.pop("onclick", None)
            tag.attrs.pop("onauxclick", None)

        for attribute in ("href", "src", "action", "poster", "data"):
            if attribute == "href" and tag.name in {"a", "area"}:
                continue
            value = tag.get(attribute)
            if not isinstance(value, str) or not value.startswith("/") or value.startswith("//"):
                continue

            parsed = urlsplit(value)
            if parsed.scheme or parsed.netloc or not parsed.path.startswith("/"):
                continue

            path_parts = [
                quote(unquote(part), safe="")
                for part in parsed.path.lstrip("/").split("/")
                if part
            ]
            archive_path = "/".join(path_parts)
            target = f"/zim/{encoded_filename}/"
            if archive_path:
                target += archive_path
            tag[attribute] = urlunsplit(("", "", target, parsed.query, parsed.fragment))

    return str(soup).encode("utf-8")


def read_zim_article_text(filename: str, entry_path: str, max_chars: int = 4000) -> dict:
    archive = get_archive(filename)
    entry = archive.get_entry_by_path(entry_path)
    if entry.is_redirect:
        entry = entry.get_redirect_entry()

    item = entry.get_item()
    html_text = bytes(item.content).decode("utf-8", errors="ignore")

    soup = BeautifulSoup(html_text, "html.parser")
    for tag in soup(["script", "style", "noscript"]):
        tag.decompose()

    clean_text = re.sub(r"\s+", " ", soup.get_text(separator=" ")).strip()
    return {
        "filename": filename,
        "path": entry_path,
        "title": entry.title or entry_path,
        "content": clean_text[:max_chars],
        "truncated": len(clean_text) > max_chars,
    }


def search_all_archives(query_text: str, per_archive_limit: int = 10, total_limit: int = 30) -> list[dict]:
    all_results = []
    for filename in get_all_zim_filenames():
        try:
            all_results.extend(search_single_archive(filename, query_text, limit=per_archive_limit))
        except Exception:
            continue
    return all_results[:total_limit]
