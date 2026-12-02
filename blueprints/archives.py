from urllib.parse import unquote

from flask import Blueprint, Response, abort, jsonify, request

from services.archive_service import (
    get_archive,
    list_archives,
    prepare_archive_html,
    search_all_archives,
    search_single_archive,
)

archives_bp = Blueprint("archives", __name__)


@archives_bp.get("/api/files")
def list_files():
    return jsonify(list_archives())


@archives_bp.get("/api/search")
def search_zim():
    query_text = request.args.get("q", "").strip()
    scope = request.args.get("scope", "selected")
    filename = request.args.get("filename", "").strip()

    if not query_text:
        return jsonify([])

    try:
        if scope == "all":
            return jsonify(search_all_archives(query_text, per_archive_limit=15, total_limit=50))

        if not filename:
            return jsonify(
                {"error": "Select a ZIM archive or choose 'Search All ZIM Archives'."}
            ), 400

        return jsonify(search_single_archive(filename, query_text, limit=30))
    except Exception as exc:
        return jsonify({"error": str(exc)}), 500


@archives_bp.route("/zim/<filename>/", defaults={"entry_path": None})
@archives_bp.route("/zim/<filename>/<path:entry_path>")
def serve_zim_content(filename: str, entry_path: str | None):
    archive = get_archive(filename)

    if not entry_path:
        if not archive.has_main_entry:
            return "The main page was not found in this ZIM archive.", 404
        entry = archive.main_entry
    else:
        decoded_path = unquote(entry_path)
        try:
            entry = archive.get_entry_by_path(decoded_path)
        except KeyError:
            abort(404, description="Entry not found in archive.")

    if entry.is_redirect:
        entry = entry.get_redirect_entry()

    item = entry.get_item()
    content = bytes(item.content)
    mimetype = item.mimetype or "application/octet-stream"
    content = prepare_archive_html(
        content, filename, mimetype, decoded_path if entry_path else None
    )

    return Response(content, mimetype=mimetype)
