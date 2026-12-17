"""Synchronous ClamAV INSTREAM checks before any private upload is persisted."""

import socket
import struct

from django.conf import settings
from django.core.exceptions import ImproperlyConfigured
from rest_framework.exceptions import APIException, ValidationError

from accounts.private_keys import private_cipher


class DocumentUnavailable(APIException):
    status_code = 503
    default_code = "private_document_unavailable"
    default_detail = "Private document processing is temporarily unavailable."


def scan_private_upload(upload):
    if not settings.PRODUCTION and not settings.CLAMD_HOST:
        return
    if not settings.CLAMD_HOST:
        raise DocumentUnavailable()
    try:
        if settings.PRODUCTION:
            private_cipher("darmalton-private-file-v1")
        with socket.create_connection(
            (settings.CLAMD_HOST, settings.CLAMD_PORT), timeout=8
        ) as stream:
            stream.sendall(b"zINSTREAM\0")
            upload.seek(0)
            while block := upload.read(65536):
                stream.sendall(struct.pack("!I", len(block)) + block)
            stream.sendall(struct.pack("!I", 0))
            answer = b""
            while not answer.endswith(b"\0") and len(answer) < 512:
                chunk = stream.recv(512)
                if not chunk:
                    raise DocumentUnavailable()
                answer += chunk
    except (OSError, ImproperlyConfigured):
        raise DocumentUnavailable() from None
    finally:
        upload.seek(0)
    if answer.endswith(b" FOUND\0"):
        raise ValidationError("The file could not be accepted.", code="unsafe_upload")
    if answer != b"stream: OK\0":
        raise DocumentUnavailable()
