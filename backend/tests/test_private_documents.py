from io import BytesIO
from unittest.mock import patch

import pytest
from cryptography.fernet import Fernet
from django.core.exceptions import ValidationError
from django.core.files.uploadedfile import SimpleUploadedFile
from pypdf import PdfWriter

from accounts.models import User
from accounts.security_models import SecurityEvent
from prescriptions.models import Prescription
from prescriptions.storage import PREFIX
from prescriptions.validators import prepare_document
from tests.test_prescriptions import image_upload, submit

pytestmark = pytest.mark.django_db


def pdf_upload():
    target = BytesIO()
    writer = PdfWriter()
    writer.add_blank_page(width=160, height=220)
    writer.write(target)
    return SimpleUploadedFile("qa.pdf", target.getvalue(), content_type="application/pdf")


def test_encrypted_pdf_download_requires_assignment_and_is_audited(
    settings, tmp_path, authenticated_client, user, other_user
):
    settings.PRIVATE_MEDIA_ROOT = tmp_path / "documents"
    settings.PRIVATE_KEY_FILE = tmp_path / "synthetic-key"
    settings.PRIVATE_KEY_FILE.write_bytes(Fernet.generate_key())
    result = submit(authenticated_client, document=pdf_upload())
    assert result.status_code == 201
    item = Prescription.objects.get()
    stored = (settings.PRIVATE_MEDIA_ROOT / item.document.name).read_bytes()
    assert stored.startswith(PREFIX) and b"%PDF-" not in stored
    with pytest.raises(ValueError):
        _ = item.document.url
    owner = authenticated_client.get(f"/api/v1/prescriptions/{item.pk}/file/")
    assert owner.status_code == 200 and owner["Content-Disposition"].startswith("attachment")
    assert "no-store" in owner["Cache-Control"] and "sandbox" in owner["Content-Security-Policy"]
    assert b"".join(owner.streaming_content).startswith(b"%PDF-")
    other_user.role = User.Role.PHARMACIST
    other_user.save()
    authenticated_client.force_authenticate(other_user)
    url = f"/api/v1/staff/prescriptions/{item.pk}/"
    waiting = authenticated_client.get(url).data
    assert not waiting["patient_name"] and not waiting["customer_email"]
    assert not waiting["history"] and "customer" not in waiting and "contact_phone" not in waiting
    assert authenticated_client.get(url + "file/").status_code == 404
    started = authenticated_client.post(url + "start-review/", {}, format="json")
    assert started.status_code == 200 and "document" not in started.data
    assert started.data["customer_email"] == user.email and started.data["history"]
    staff = authenticated_client.get(url + "file/")
    assert staff.status_code == 200
    assert b"".join(staff.streaming_content).startswith(b"%PDF-")
    colleague = User.objects.create_user(email="different@example.test", role=User.Role.PHARMACIST)
    authenticated_client.force_authenticate(colleague)
    assert authenticated_client.get(url).status_code == 404
    assert authenticated_client.get(url + "file/").status_code == 404
    assert authenticated_client.get("/api/v1/staff/prescriptions/").data["count"] == 0
    events = SecurityEvent.objects.filter(resource_id=item.pk)
    assert events.filter(action="download", actor=user, purpose="owner").exists()
    assert events.filter(action="denied", actor=other_user).exists()
    assert events.filter(action="download", actor=other_user, purpose="assigned_review").exists()


def test_required_scan_rejects_unavailable_service_and_no_document_is_created(
    settings, tmp_path, authenticated_client
):
    settings.PRIVATE_MEDIA_ROOT = tmp_path / "documents"
    settings.PRIVATE_KEY_FILE = tmp_path / "qa-key"
    settings.PRIVATE_KEY_FILE.write_bytes(Fernet.generate_key())
    settings.PRODUCTION = True
    settings.REST_FRAMEWORK = {
        **settings.REST_FRAMEWORK,
        "DEFAULT_THROTTLE_RATES": {"user": "600/min", "anon": "120/min"},
    }
    settings.CLAMD_HOST = ""
    assert submit(authenticated_client).status_code == 503
    settings.CLAMD_HOST = "localhost"
    with patch("prescriptions.scanning.socket.create_connection", side_effect=TimeoutError):
        assert submit(authenticated_client).status_code == 503
    assert not Prescription.objects.exists()
    assert not settings.PRIVATE_MEDIA_ROOT.exists()


def test_document_reencode_drops_trailing_data_and_rejects_incomplete_pdf():
    src = image_upload()
    body = src.read() + b"untrusted extra content"
    result = prepare_document(SimpleUploadedFile("qa.png", body, content_type="image/png"))
    assert b"untrusted extra content" not in result.read()
    with pytest.raises(ValidationError):
        prepare_document(
            SimpleUploadedFile("qa.pdf", b"%PDF-1.4\n%%EOF", content_type="application/pdf")
        )


def test_scan_accepts_only_explicit_clean_result(settings, tmp_path, authenticated_client, user):
    settings.PRIVATE_MEDIA_ROOT = tmp_path / "documents"
    settings.CLAMD_HOST = "scanner.invalid"
    with patch("prescriptions.scanning.socket.create_connection") as scan:
        stream = scan.return_value.__enter__.return_value
        stream.recv.return_value = b"stream: test signature FOUND\0"
        for language, text in (("fa", "این فایل"), ("ps", "دا فایل"), ("en", "This file")):
            user.preferred_language = language
            rejected = submit(authenticated_client)
            assert rejected.status_code == 400
            assert text in rejected.data["error"]["message"]
        stream.recv.return_value = b"stream: ERROR\0"
        assert submit(authenticated_client).status_code == 503
        stream.recv.return_value = b"stream: OK\0"
        assert submit(authenticated_client).status_code == 201
    assert Prescription.objects.count() == 1
