"""Exercise real PostgreSQL and media recovery with fresh loopback-only synthetic databases."""

import base64
import hashlib
import hmac
import io
import os
import shutil
import subprocess
import sys
import tempfile
import uuid
from pathlib import Path
from urllib.parse import urlsplit, urlunsplit

from cryptography.fernet import Fernet
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
MANAGE = [sys.executable, str(ROOT / "backend" / "manage.py")]


def run(*args, **kwargs):
    return subprocess.run(args, check=True, **kwargs)


def main():
    server = urlsplit(os.environ["DATABASE_URL"])
    if server.scheme != "postgresql" or server.hostname not in {
        "localhost",
        "127.0.0.1",
        "::1",
    }:
        raise SystemExit(
            "Supply a loopback-only PostgreSQL 17 QA maintenance database."
        )
    suffix = uuid.uuid4().hex[:12]
    source_db = "darmalton_drill_" + suffix
    target_db = "darmalton_restored_" + suffix
    maintenance = server.path.lstrip("/")
    env = os.environ.copy()
    env.update(
        PGHOST=server.hostname,
        PGPORT=str(server.port or 5432),
        PGUSER=server.username,
        DJANGO_USE_SQLITE="false",
        DJANGO_PRODUCTION="false",
        DJANGO_SETTINGS_MODULE="pharmacy.settings",
        DATABASE_URL=urlunsplit(server._replace(path="/" + source_db)),
    )
    if server.password:
        raise SystemExit("Use a QA PGPASSFILE for client tools.")
    created = []
    with tempfile.TemporaryDirectory() as directory:
        root = Path(directory)
        for name in ("public", "private", "mirror", "gpg"):
            (root / name).mkdir(mode=0o700)
        key_path = root / "private.key"
        key_path.write_bytes(Fernet.generate_key())
        key_path.chmod(0o600)
        env.update(
            DARMALTON_PRIVATE_KEY_FILE=str(key_path),
            DJANGO_MEDIA_ROOT=str(root / "public"),
            DJANGO_PRIVATE_MEDIA_ROOT=str(root / "private"),
            GNUPGHOME=(root / "gpg").as_posix(),
        )
        if (
            os.name == "nt"
            and Path(shutil.which("gpg")).with_name("cygpath.exe").exists()
        ):
            env["GNUPGHOME"] = subprocess.check_output(
                ["cygpath", "-u", env["GNUPGHOME"]], text=True
            ).strip()
        try:
            run("createdb", "--maintenance-db", maintenance, source_db, env=env)
            created.append(source_db)
            run(*MANAGE, "migrate", "--noinput", "--verbosity", "0", env=env)
            image = io.BytesIO()
            Image.new("RGB", (128, 128), "white").save(image, "PNG")
            # Write private files through the application's real storage backend.
            (root / "public/category.png").write_bytes(image.getvalue())
            fixture = (
                "from uuid import uuid4\n"
                "from django.conf import settings\n"
                "from django.core.files.base import ContentFile\n"
                "from prescriptions.storage import private_prescription_storage as files\n"
                "data=(settings.MEDIA_ROOT / 'category.png').read_bytes()\n"
                "for name in ['prescription.png','support.png']:\n"
                "    assert files.save(name, ContentFile(data)) == name\n"
                "from accounts.models import User\n"
                "from catalog.models import Category\n"
                "from prescriptions.models import Prescription\n"
                "from care.models import Conversation, Message\n"
                "u=User.objects.create_user(email='recovery@example.invalid')\n"
                "Category.objects.create(name='Synthetic',slug='synthetic',image='category.png')\n"
                f"Prescription.objects.create(customer=u,document='prescription.png',size_bytes={len(image.getvalue())})\n"
                "c=Conversation.objects.create(customer=u,topic='order',client_id=uuid4())\n"
                "Message.objects.create(conversation=c,author=u,document='support.png',client_id=uuid4())\n"
            )
            run(*MANAGE, "shell", "-c", fixture, env=env, stdout=subprocess.DEVNULL)
            uid = "Darmalton QA <drill@example.invalid>"
            key = ["gpg", "--batch", "--pinentry-mode", "loopback", "--passphrase", ""]
            run(*key, "--quick-generate-key", uid, "rsa2048", "encr", "1d", env=env)
            recipient = root / "recipient.pgp"
            with recipient.open("wb") as public:
                run("gpg", "--batch", "--export", uid, stdout=public, env=env)
            run(
                *MANAGE,
                "recovery_bundle",
                "create",
                str(root / "bundles"),
                "--release",
                "0000000",
                "--recipient-file",
                str(recipient),
                "--mirror",
                str(root / "mirror"),
                env=env,
            )
            (bundle,) = (root / "mirror").iterdir()
            run(
                *MANAGE,
                "recovery_bundle",
                "restore",
                str(bundle),
                target_db,
                str(root / "out"),
                env=env,
            )
            created.append(target_db)
            for name in (
                "public/category.png",
                "private/prescription.png",
                "private/support.png",
            ):
                restored = (root / "out" / name).read_bytes()
                if restored != (root / name).read_bytes():
                    raise RuntimeError("Restored media differs from the snapshot.")
                if name.startswith("private/"):
                    prefix = b"DARMALTON-PRIVATE-V1\n"
                    if not restored.startswith(prefix):
                        raise RuntimeError("Private file was not encrypted at rest.")
                    raw = base64.urlsafe_b64decode(key_path.read_bytes())
                    derived = hmac.digest(
                        raw, b"darmalton-private-file-v1", hashlib.sha256
                    )
                    restored = Fernet(base64.urlsafe_b64encode(derived)).decrypt(
                        restored[len(prefix) :]
                    )
                if restored != image.getvalue():
                    raise RuntimeError("Synthetic media did not round-trip.")
            print(
                "Verified PostgreSQL restore, mirrored ciphertext and all three media references."
            )
        finally:
            for database in reversed(created):
                run("dropdb", "--maintenance-db", maintenance, database, env=env)
            subprocess.run(["gpgconf", "--kill", "all"], env=env, check=False)


if __name__ == "__main__":
    main()
