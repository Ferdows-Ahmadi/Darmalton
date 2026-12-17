import base64
import hashlib
import hmac
from pathlib import Path

from cryptography.fernet import Fernet
from django.conf import settings
from django.core.exceptions import ImproperlyConfigured


def private_cipher(purpose):
    try:
        raw = Path(settings.PRIVATE_KEY_FILE).read_bytes().strip()
        key = base64.b64decode(raw, altchars=b"-_", validate=True)
        if len(key) != 32:
            raise ValueError
    except (OSError, ValueError) as exc:
        raise ImproperlyConfigured("Private storage key unavailable or invalid.") from exc
    return Fernet(base64.urlsafe_b64encode(hmac.digest(key, purpose.encode(), hashlib.sha256)))
