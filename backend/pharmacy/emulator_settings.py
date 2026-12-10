"""Isolated workstation API used for Android emulator review."""

import os
from pathlib import Path

if os.environ.get("DJANGO_PRODUCTION", "").lower() == "true":
    raise RuntimeError("Emulator settings cannot be used in production")

from .settings import *  # noqa: E402,F403

REVIEW_ROOT = Path(__file__).resolve().parents[2] / "tmp" / "stitch-review"
REVIEW_ROOT.mkdir(parents=True, exist_ok=True)
DATABASES = {
    "default": {
        "ENGINE": "django.db.backends.sqlite3",
        "NAME": REVIEW_ROOT / "catalogue-review.sqlite3",
        "OPTIONS": {"timeout": 20},
    }
}
CONFIGURED_CATALOGUE_DATABASE = DATABASES["default"]["NAME"]
PRIVATE_MEDIA_ROOT = REVIEW_ROOT / "private"
EMAIL_BACKEND = "django.core.mail.backends.filebased.EmailBackend"
EMAIL_FILE_PATH = REVIEW_ROOT / "mail"
DEBUG = True
ALLOWED_HOSTS = ["localhost", "127.0.0.1", "10.0.2.2", "testserver"]
