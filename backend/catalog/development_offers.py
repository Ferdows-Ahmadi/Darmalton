"""Strictly designated, reversible development fixtures; never production seeding."""

from pathlib import Path

from django.conf import settings
from django.core.management.base import CommandError
from django.db import connection

DEVELOPMENT_MARKER = "darmalton-isolated-development-offers-v1"
DEVELOPMENT_TAG = "home-discounts-checkpoint-v1"


def verify_development_database():
    if not settings.DEBUG or getattr(settings, "PRODUCTION", False):
        raise CommandError("Development offers require DEBUG and a non-production runtime.")
    if getattr(settings, "DEV_PROMOTION_DATABASE_MARKER", "") != DEVELOPMENT_MARKER:
        raise CommandError("The explicit development promotion database marker is missing.")
    approved = getattr(settings, "DEV_PROMOTION_DATABASE_PATH", "")
    if not approved or connection.vendor != "sqlite":
        raise CommandError("Configure the exact isolated SQLite DEV_PROMOTION_DATABASE_PATH.")
    actual = Path(connection.settings_dict["NAME"]).resolve()
    expected = Path(approved).resolve()
    backend = Path(settings.BASE_DIR).resolve()
    if actual != expected or actual.name != "catalogue.sqlite3" or actual.is_relative_to(backend):
        raise CommandError(
            "The active database is not the designated isolated catalogue.sqlite3 outside backend/."
        )
    if not actual.is_file():
        raise CommandError("The designated isolated catalogue database does not exist.")
    return actual
