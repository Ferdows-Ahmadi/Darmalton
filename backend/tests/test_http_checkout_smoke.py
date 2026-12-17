"""Exercise the existing customer smoke harness over HTTP against a disposable database."""

import importlib.util
from pathlib import Path

import pytest

from accounts.models import User


@pytest.mark.django_db(transaction=True)
def test_verified_customer_to_cod_confirmation_over_http(
    live_server, settings, monkeypatch, tmp_path, medicine
):
    script = Path(__file__).resolve().parents[2] / "scripts" / "smoke_flow.py"
    spec = importlib.util.spec_from_file_location("darmalton_http_smoke", script)
    smoke = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(smoke)
    settings.EMAIL_BACKEND = "django.core.mail.backends.filebased.EmailBackend"
    settings.EMAIL_FILE_PATH = str(tmp_path / "mail")
    settings.ACCOUNT_LINK_URL = f"{live_server.url}/account/action"
    settings.ACCOUNT_EMAIL_QUEUED = False
    settings.MEDIA_ROOT = tmp_path / "media"
    settings.PRIVATE_MEDIA_ROOT = tmp_path / "private"
    monkeypatch.setenv("DJANGO_EMAIL_BACKEND", settings.EMAIL_BACKEND)
    monkeypatch.setenv("DJANGO_EMAIL_FILE_PATH", settings.EMAIL_FILE_PATH)
    monkeypatch.setenv("SMOKE_MEDICINE_ID", str(medicine.pk))
    monkeypatch.setenv("DEMO_ADMIN_EMAIL", "smoke-operator@example.test")
    smoke.BASE = f"{live_server.url}/api/v1"
    User.objects.create_user(email="smoke-operator@example.test", role=User.Role.ADMIN)
    smoke.main()
