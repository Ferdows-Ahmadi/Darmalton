import hashlib
import io
import json
import zipfile

import pytest
from django.core.management.base import CommandError

from pharmacy.recovery import check_checksum, extract_archive, safe_name


def test_recovery_refuses_inconsistent_members(tmp_path):
    raw = io.BytesIO()
    with zipfile.ZipFile(raw, "w") as archive:
        archive.writestr("database.dump", b"synthetic")
        archive.writestr(
            "manifest.json",
            json.dumps(
                {
                    "format": 1,
                    "sha256": {"database.dump": hashlib.sha256(b"different").hexdigest()},
                }
            ),
        )
    with pytest.raises(CommandError, match="checksum"):
        extract_archive(raw, tmp_path)


@pytest.mark.parametrize("value", ["../other", "/absolute", "private//file", "C:/file"])
def test_recovery_requires_relative_member_names(value):
    with pytest.raises(CommandError):
        safe_name(value)


def test_recovery_requires_matching_ciphertext_checksum(tmp_path):
    (tmp_path / "backup.gpg").write_bytes(b"new")
    (tmp_path / "sha256").write_text(hashlib.sha256(b"previous").hexdigest())
    with pytest.raises(CommandError, match="checksum"):
        check_checksum(tmp_path)
