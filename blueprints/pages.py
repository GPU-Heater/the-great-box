from flask import Blueprint, render_template

from config import ZIM_DIR

pages_bp = Blueprint("pages", __name__)


@pages_bp.get("/")
def index():
    return render_template("index.html", zim_dir=str(ZIM_DIR))
