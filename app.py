from __future__ import annotations

import logging
import os

from flask import Flask

from blueprints.archives import archives_bp
from blueprints.pages import pages_bp
from blueprints.research import research_bp
from blueprints.translation import translation_bp
from config import DEBUG, HOST, PORT, PACKAGES_DIR, ZIM_DIR
from services.translation_service import load_language_index, register_local_packages

logging.basicConfig(
    level=os.environ.get("LOG_LEVEL", "INFO").upper(),
    format="%(asctime)s %(levelname)s %(name)s: %(message)s",
)
logger = logging.getLogger(__name__)


def create_app() -> Flask:
    application = Flask(__name__)
    application.register_blueprint(pages_bp)
    application.register_blueprint(archives_bp)
    application.register_blueprint(translation_bp)
    application.register_blueprint(research_bp)

    try:
        load_language_index()
        loaded_packages = register_local_packages(PACKAGES_DIR)
        if loaded_packages:
            logger.info("Registered %s local Argos model package(s).", len(loaded_packages))
    except Exception:
        logger.exception("Argos Translate initialization failed.")

    return application


app = create_app()


if __name__ == "__main__":
    print(f"ZIM archive directory: {ZIM_DIR}")
    print(f"Argos package directory: {PACKAGES_DIR}")
    print(f"Listening on {HOST}:{PORT}")
    print(f"Open locally at http://127.0.0.1:{PORT}")
    app.run(host=HOST, port=PORT, debug=DEBUG)
