"""Coordinated PostgreSQL and local storage recovery for the single-branch deployment."""

import hashlib
import json
import os
import re
import shutil
import subprocess
import tempfile
import uuid
import zipfile
from datetime import UTC, datetime
from pathlib import Path, PurePosixPath

from django.apps import apps
from django.conf import settings
from django.core.management.base import CommandError
from django.db import connection, models, transaction

CHUNK = 1024 * 1024
FORMAT = 1


def storage_roots():
    return {
        "public": Path(settings.MEDIA_ROOT).resolve(),
        "private": Path(settings.PRIVATE_MEDIA_ROOT).resolve(),
    }


def database_env():
    if connection.vendor != "postgresql":
        raise CommandError("Recovery requires PostgreSQL.")
    config = connection.settings_dict
    env = os.environ.copy()
    for field, key in (
        ("HOST", "PGHOST"),
        ("PORT", "PGPORT"),
        ("USER", "PGUSER"),
        ("PASSWORD", "PGPASSWORD"),
        ("NAME", "PGDATABASE"),
    ):
        if config.get(field):
            env[key] = str(config[field])
    for option, key in (("sslmode", "PGSSLMODE"), ("sslrootcert", "PGSSLROOTCERT")):
        if option in config.get("OPTIONS", {}):
            env[key] = str(config["OPTIONS"][option])
    return env


def safe_name(name):
    parts = name.split("/")
    if not name or any(p in {"", ".", ".."} for p in parts) or "\\" in name or ":" in name:
        raise CommandError("Archive contains an invalid path.")
    return PurePosixPath(name)


def media_references():
    roots = {path: label for label, path in storage_roots().items()}
    references = set()
    for model in apps.get_models():
        for field in model._meta.local_fields:
            if not isinstance(field, models.FileField):
                continue
            label = roots.get(Path(field.storage.location).resolve())
            if label is None:
                raise CommandError("An application file field uses storage outside the bundle.")
            names = model._base_manager.values_list(field.name, flat=True).iterator()
            for name in names:
                if name:
                    references.add(f"{label}/{safe_name(name)}")
    return references


def copy_digest(source, target):
    digest = hashlib.sha256()
    while chunk := source.read(CHUNK):
        target.write(chunk)
        digest.update(chunk)
    return digest.hexdigest()


def file_digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def add_snapshot(archive, release):
    hashes = {}
    with transaction.atomic():
        with connection.cursor() as cursor:
            cursor.execute("SET TRANSACTION ISOLATION LEVEL REPEATABLE READ, READ ONLY")
            cursor.execute("SELECT pg_export_snapshot(), current_setting('server_version')")
            snapshot, postgres_version = cursor.fetchone()
        required = media_references()
        with subprocess.Popen(
            ["pg_dump", "-Fc", "--no-owner", "--no-privileges", "--snapshot", snapshot],
            env=database_env(),
            stdout=subprocess.PIPE,
        ) as dump:
            with archive.open("database.dump", "w", force_zip64=True) as target:
                hashes["database.dump"] = copy_digest(dump.stdout, target)
            if dump.wait():
                raise CommandError("PostgreSQL snapshot export failed.")
    for label, root in storage_roots().items():
        if not root.is_dir():
            raise CommandError(f"The {label} media root must be mounted.")
        for path in root.rglob("*"):
            if path.is_symlink() or getattr(path, "is_junction", lambda: False)():
                raise CommandError("Media roots must contain only ordinary files and directories.")
            if path.is_dir():
                continue
            if not path.is_file():
                raise CommandError("Unsupported media entry.")
            name = f"{label}/{safe_name(path.relative_to(root).as_posix())}"
            before = path.stat()
            with path.open("rb") as source, archive.open(name, "w", force_zip64=True) as target:
                hashes[name] = copy_digest(source, target)
            after = path.stat()
            if (before.st_size, before.st_mtime_ns) != (after.st_size, after.st_mtime_ns):
                raise CommandError("Media changed during backup. Retry after writers finish.")
    if required.difference(hashes):
        raise CommandError("Database references missing media. Backup was withheld.")
    manifest = {
        "format": FORMAT,
        "postgres_version": postgres_version,
        "release": release,
        "created_utc": datetime.now(UTC).isoformat(),
        "referenced_files": len(required),
        "sha256": hashes,
    }
    archive.writestr("manifest.json", json.dumps(manifest, sort_keys=True))


def check_checksum(bundle):
    archive = bundle / "backup.gpg"
    expected = (bundle / "sha256").read_text(encoding="ascii").strip()
    if not re.fullmatch(r"[0-9a-f]{64}", expected) or file_digest(archive) != expected:
        raise CommandError("Encrypted archive checksum mismatch.")
    return archive


class EncryptionPipe:
    """Expose write-only semantics even on platforms that report a pipe offset of zero."""

    def __init__(self, stream):
        self.stream = stream

    def write(self, data):
        return self.stream.write(data)

    def flush(self):
        self.stream.flush()


def create_bundle(output_root, recipient_file, release, mirror=None):
    if not re.fullmatch(r"[a-f0-9]{7,64}", release):
        raise CommandError("Specify the Git commit used to build the release.")
    roots = list(storage_roots().values())
    destinations = [output_root.resolve()]
    if mirror:
        destinations.append(mirror.resolve())
    if len(set(destinations)) != len(destinations) or any(
        path.is_relative_to(root) or root.is_relative_to(path)
        for path in destinations
        for root in roots
    ):
        raise CommandError("Backup locations must be distinct and separate from media.")
    name = datetime.now(UTC).strftime("darmalton-%Y%m%dT%H%M%SZ-") + uuid.uuid4().hex[:8]
    if mirror and not mirror.is_dir():
        raise CommandError("The configured mirror must already be mounted.")
    output_root.mkdir(mode=0o700, parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output_root, prefix=".writing-") as tmp:
        stage = Path(tmp)
        with subprocess.Popen(
            [
                "gpg",
                "--batch",
                "--trust-model",
                "always",
                "--recipient-file",
                recipient_file.resolve().as_posix(),
                "--output",
                (stage / "backup.gpg").resolve().as_posix(),
                "--encrypt",
            ],
            stdin=subprocess.PIPE,
        ) as encrypt:
            try:
                with zipfile.ZipFile(
                    EncryptionPipe(encrypt.stdin), "w", allowZip64=True
                ) as archive:
                    add_snapshot(archive, release)
            finally:
                encrypt.stdin.close()
            if encrypt.wait():
                raise CommandError("Backup encryption failed.")
        (stage / "sha256").write_text(file_digest(stage / "backup.gpg"), encoding="ascii")
        if mirror:
            with tempfile.TemporaryDirectory(dir=mirror, prefix=".copying-") as replica:
                replica = Path(replica)
                for filename in ("backup.gpg", "sha256"):
                    shutil.copyfile(stage / filename, replica / filename)
                check_checksum(replica)
                replica.rename(mirror / name)
        stage.rename(output_root / name)
    return name


def extract_archive(source, stage):
    with zipfile.ZipFile(source) as archive:
        manifest = json.loads(archive.read("manifest.json"))
        hashes = manifest["sha256"]
        names = archive.namelist()
        if (
            manifest.get("format") != FORMAT
            or len(names) != len(set(names))
            or set(names) != {*hashes, "manifest.json"}
            or "database.dump" not in hashes
        ):
            raise CommandError("Invalid recovery manifest.")
        for name, expected in hashes.items():
            parts = safe_name(name).parts
            if name != "database.dump" and (
                len(parts) < 2 or parts[0] not in ("public", "private")
            ):
                raise CommandError("Unknown recovery member.")
            path = stage.joinpath(*parts)
            path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
            with archive.open(name) as src, path.open("xb") as dst:
                if copy_digest(src, dst) != expected:
                    raise CommandError("Recovery member checksum mismatch.")
    return manifest


def restore_bundle(bundle, new_db, output):
    if not re.fullmatch(r"[a-z][a-z0-9_]{2,62}", new_db):
        raise CommandError("Choose a new PostgreSQL database name.")
    env = database_env()
    if new_db == env["PGDATABASE"] or output.exists():
        raise CommandError("Recovery requires a new database and a new media directory.")
    encrypted = check_checksum(bundle)
    # Decrypt on the recovery host only. Private-key custody is separate from backup.
    with tempfile.TemporaryDirectory(dir=output.parent, prefix=".restoring-") as tmp:
        stage = Path(tmp)
        clear = stage / "archive.zip"
        subprocess.run(
            [
                "gpg",
                "--batch",
                "--output",
                clear.resolve().as_posix(),
                "--decrypt",
                encrypted.resolve().as_posix(),
            ],
            check=True,
        )
        extract_archive(clear, stage)
        clear.unlink()
        for label in storage_roots():
            (stage / label).mkdir(mode=0o700, exist_ok=True)
        subprocess.run(
            ["pg_restore", "--list", str(stage / "database.dump")],
            check=True,
            stdout=subprocess.DEVNULL,
        )
        # createdb fails on an existing database. Never reuse, overwrite or drop a target.
        subprocess.run(
            ["createdb", "--maintenance-db", env["PGDATABASE"], new_db], env=env, check=True
        )
        subprocess.run(
            [
                "pg_restore",
                "--single-transaction",
                "--exit-on-error",
                "--no-owner",
                "--no-privileges",
                "--dbname",
                new_db,
                str(stage / "database.dump"),
            ],
            env=env,
            check=True,
        )
        (stage / "database.dump").unlink()
        original = connection.settings_dict["NAME"]
        connection.close()
        try:
            connection.settings_dict["NAME"] = new_db
            refs = media_references()
            if any(not (stage / name).is_file() for name in refs):
                raise CommandError("Restored database references missing media.")
        finally:
            connection.close()
            connection.settings_dict["NAME"] = original
        stage.rename(output)
    return len(refs)
