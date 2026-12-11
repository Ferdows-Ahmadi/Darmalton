"""Isolated workstation API used for Android emulator review."""

import os
import secrets
from pathlib import Path

if os.environ.get("DJANGO_PRODUCTION", "").lower() == "true":
    raise RuntimeError("Emulator settings cannot be used in production")

from .settings import *  # noqa: E402,F403

REVIEW_ROOT = Path(__file__).resolve().parents[2] / "tmp" / "stitch-review"
REVIEW_ROOT.mkdir(parents=True, exist_ok=True)
# Isolate review JWTs and upload paths even when the host shell has service settings.
_key_file = REVIEW_ROOT / "django-signing-key"
try:
    with _key_file.open("x", encoding="ascii") as _key:
        _key.write(secrets.token_urlsafe(64))
except FileExistsError:
    pass
SECRET_KEY = _key_file.read_text(encoding="ascii").strip()
if len(SECRET_KEY) < 64:
    raise RuntimeError("Invalid isolated review signing key")
DATABASES = {
    "default": {
        "ENGINE": "django.db.backends.sqlite3",
        "NAME": REVIEW_ROOT / "catalogue-review.sqlite3",
        "OPTIONS": {"timeout": 20},
    }
}
CONFIGURED_CATALOGUE_DATABASE = DATABASES["default"]["NAME"]
MEDIA_ROOT = REVIEW_ROOT / "public"
PRIVATE_MEDIA_ROOT = REVIEW_ROOT / "private"
ROOT_URLCONF = "pharmacy.emulator_urls"
REVIEW_PRODUCT_PHOTO_ROOT = (
    Path(__file__).resolve().parents[2] / "design" / "stitch-review-product-photos"
)
REVIEW_SIMULATE_PURCHASES = os.getenv("DARMALTON_REVIEW_SIMULATE_PURCHASES") == "true"
EMAIL_BACKEND = "django.core.mail.backends.filebased.EmailBackend"
EMAIL_FILE_PATH = REVIEW_ROOT / "mail"
DEBUG = True
ALLOWED_HOSTS = ["localhost", "127.0.0.1", "10.0.2.2", "testserver"]
