"""Stage an encrypted private volume without changing the source or any records."""

import os
from pathlib import Path

from django.conf import settings
from django.core.exceptions import ValidationError
from django.core.files.uploadedfile import SimpleUploadedFile
from django.core.management.base import BaseCommand, CommandError
from PIL import Image

from accounts.models import User
from accounts.private_keys import private_cipher
from accounts.security_models import RetentionReview
from care.models import Message
from prescriptions.models import Prescription
from prescriptions.storage import PREFIX
from prescriptions.validators import ALLOWED_TYPES, validate_prescription_document


def references():
    records = {}
    for model, field, mime, folder in (
        (Prescription, "document", "content_type", "prescriptions"),
        (Message, "document", "mime", "support"),
        (User, "avatar", None, "avatars"),
    ):
        columns = [field, mime] if mime else [field]
        query = model.objects.exclude(**{field: ""}).values_list(*columns)
        for row in query.iterator():
            name = row[0]
            relative = Path(name)
            content_type = row[1] if mime else "image/jpeg"
            if (
                relative.is_absolute()
                or ".." in relative.parts
                or relative.parts[0] != folder
                or ALLOWED_TYPES.get(relative.suffix.lower()) != content_type
                or name in records
            ):
                raise CommandError("Ambiguous private file references require operator review.")
            records[name] = content_type
    return records


def read_source(root, name):
    source = root / name
    if source.resolve(strict=True) != source:
        raise ValueError
    with source.open("rb") as handle:
        maximum = 2 * settings.PRESCRIPTION_MAX_UPLOAD_BYTES + 1024
        data = handle.read(maximum + 1)
        if not data or len(data) > maximum:
            raise ValueError
        return data


def validate_archived_document(upload):
    """Preserve pre-existing two-frame JPEGs without accepting new multi-frame uploads."""
    try:
        validate_prescription_document(upload)
        return
    except ValidationError as exc:
        # Only reached after the regular size, MIME, signature and malware checks.
        if (
            getattr(exc, "code", None) != "unsupported_dimensions"
            or upload.content_type != "image/jpeg"
        ):
            raise
    upload.seek(0)
    with Image.open(upload) as image:
        if image.format != "MPO" or image.n_frames != 2:
            raise ValueError
        total = 0
        for frame in range(2):
            image.seek(frame)
            total += image.width * image.height
            if total > 24_000_000:
                raise ValueError
            image.load()


def write_and_verify(target, stored, source, cipher):
    target.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    flags = os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, "O_BINARY", 0)
    with os.fdopen(os.open(target, flags, 0o600), "wb") as output:
        output.write(stored)
        output.flush()
        os.fsync(output.fileno())
    result = target.read_bytes()
    if not result.startswith(PREFIX) or cipher.decrypt(result[len(PREFIX) :]) != source:
        raise ValueError


class Command(BaseCommand):
    help = "Inventory referenced private files or stage a verified new volume under a write freeze."

    def add_arguments(self, parser):
        parser.add_argument("--stage", type=Path)

    def handle(self, stage=None, **options):
        if RetentionReview.objects.exclude(pending_file="").exists():
            raise CommandError("Resolve reviewed removal retries before staging private files.")
        root = Path(settings.PRIVATE_MEDIA_ROOT).resolve()
        files = references()
        if stage:
            if not settings.CLAMD_HOST:
                raise CommandError("The private scanner is required for staging.")
            cipher = private_cipher("darmalton-private-file-v1")
            stage = stage.resolve()
            public = Path(settings.MEDIA_ROOT).resolve()
            if any(stage.is_relative_to(path) for path in (root, public)):
                raise CommandError("Use a new, separate, private destination.")
            try:
                stage.mkdir(mode=0o700)
            except OSError:
                raise CommandError("A new writable private destination is required.") from None
        protected = 0
        for name, content_type in files.items():
            try:
                stored = read_source(root, name)
                encrypted = stored.startswith(PREFIX)
                protected += int(encrypted)
                if stage:
                    data = cipher.decrypt(stored[len(PREFIX) :]) if encrypted else stored
                    upload = SimpleUploadedFile(Path(name).name, data, content_type=content_type)
                    # Preserve the exact clinical record and related size metadata.
                    validate_archived_document(upload)
                    result = stored if encrypted else PREFIX + cipher.encrypt(data)
                    write_and_verify(stage / name, result, data, cipher)
            except Exception:
                raise CommandError(
                    "Private media validation failed. Do not activate any partial destination."
                ) from None
        if references() != files or RetentionReview.objects.exclude(pending_file="").exists():
            raise CommandError("Private references changed. Do not activate the destination.")
        return (
            f"Referenced files: {len(files)}, encrypted markers: {protected}, "
            f"verified staged files: {len(files) if stage else 0}."
        )
