from io import BytesIO, StringIO
from unittest.mock import patch
from uuid import uuid4

import pytest
from cryptography.fernet import Fernet
from django.core.exceptions import ValidationError
from django.core.files.uploadedfile import SimpleUploadedFile
from django.core.management import call_command
from django.core.management.base import CommandError
from PIL import Image

from accounts.management.commands.protect_private_media import validate_archived_document
from care.services import start_conversation
from prescriptions.models import Prescription
from prescriptions.scanning import DocumentUnavailable
from prescriptions.storage import PREFIX
from prescriptions.validators import validate_prescription_document
from tests.test_prescriptions import image_upload, submit


def test_private_legacy_volume_staging_preserves_records_and_verifies_clean_bytes(
    settings, tmp_path, authenticated_client, user
):
    root = tmp_path / "legacy"
    settings.PRIVATE_MEDIA_ROOT = root
    assert submit(authenticated_client).status_code == 201
    rx = Prescription.objects.get()
    legacy = (root / rx.document.name).read_bytes()
    assert legacy.startswith(b"\x89PNG")
    photo = BytesIO()
    Image.new("RGB", (20, 20), "white").save(photo, format="JPEG")
    user.avatar.save(
        "test.jpg", SimpleUploadedFile("test.jpg", photo.getvalue(), content_type="image/jpeg")
    )
    settings.PRIVATE_KEY_FILE = tmp_path / "synthetic"
    settings.PRIVATE_KEY_FILE.write_bytes(Fernet.generate_key())
    thread = start_conversation(
        customer=user, topic="order", client_id=uuid4(), document=image_upload()
    )
    doc = thread.messages.get().document
    protected = (root / doc.name).read_bytes()
    assert protected.startswith(PREFIX)
    target = tmp_path / "new"
    report = StringIO()
    call_command("protect_private_media", stdout=report)
    assert (
        "Referenced files: 3, encrypted markers: 1, verified staged files: 0" in report.getvalue()
    )
    with pytest.raises(CommandError):
        call_command("protect_private_media", stage=target)
    settings.CLAMD_HOST = "scanner.invalid"
    settings.PRODUCTION = True
    with pytest.raises(OSError):
        rx.document.storage.open(rx.document.name)
    with patch("prescriptions.scanning.socket.create_connection") as scan:
        stream = scan.return_value.__enter__.return_value
        stream.recv.return_value = b"stream: OK\0"
        call_command("protect_private_media", stage=target, stdout=report)
        assert scan.call_count == 3
        with pytest.raises(CommandError):
            call_command("protect_private_media", stage=target)
        with pytest.raises(CommandError):
            call_command("protect_private_media", stage=root / "another")
        stream.recv.return_value = b"stream: ERROR\0"
        with pytest.raises(CommandError):
            call_command("protect_private_media", stage=tmp_path / "rejected")
    assert "verified staged files: 3" in report.getvalue()
    assert (root / rx.document.name).read_bytes() == legacy
    assert (target / doc.name).read_bytes() == protected
    assert (target / rx.document.name).read_bytes().startswith(PREFIX)
    settings.PRIVATE_MEDIA_ROOT = target
    with rx.document.storage.open(rx.document.name) as source:
        assert source.read() == legacy
    with user.avatar.storage.open(user.avatar.name) as source:
        assert source.read() == photo.getvalue()


@pytest.mark.parametrize("count", [2, 3])
def test_scanned_historical_mpo_only_during_conversion(settings, count, tmp_path):
    settings.PRIVATE_KEY_FILE = tmp_path / "test_key"
    settings.PRIVATE_KEY_FILE.write_bytes(Fernet.generate_key())
    settings.CLAMD_HOST = "scanner.invalid"
    settings.PRODUCTION = True
    photo = BytesIO()
    first = Image.new("RGB", (80, 50), "white")
    first.save(
        photo,
        format="MPO",
        save_all=True,
        append_images=[Image.new("RGB", (20, 10), "grey") for _ in range(count - 1)],
    )
    data = photo.getvalue()

    def upload():
        return SimpleUploadedFile("photo.jpg", data, content_type="image/jpeg")

    with patch("prescriptions.scanning.socket.create_connection") as scan:
        stream = scan.return_value.__enter__.return_value
        stream.recv.return_value = b"stream: OK\0"
        with pytest.raises(ValidationError, match="still image"):
            validate_prescription_document(upload())
        if count == 2:
            original = upload()
            validate_archived_document(original)
            original.seek(0)
            assert original.read() == data
        else:
            with pytest.raises(ValueError):
                validate_archived_document(upload())
        assert scan.call_count == 2
        stream.recv.return_value = b"stream: ERROR\0"
        with pytest.raises(DocumentUnavailable):
            validate_archived_document(upload())
