"""Copy the local catalogue into the emulator's private review database."""

import os
from pathlib import Path
import sqlite3
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "backend"))
os.environ["DJANGO_SETTINGS_MODULE"] = "pharmacy.emulator_settings"
os.environ["DJANGO_USE_SQLITE"] = "true"
import django  # noqa: E402

django.setup()
from django.conf import settings  # noqa: E402
from django.core.management import call_command  # noqa: E402
from accounts.models import User  # noqa: E402


def main():
    path = settings.DATABASES["default"]["NAME"]
    if (
        path.resolve()
        != (ROOT / "tmp/stitch-review/catalogue-review.sqlite3").resolve()
    ):
        raise RuntimeError("The emulator must use the dedicated review database.")
    call_command("migrate", interactive=False, verbosity=0)
    tables = (
        "pharmacy",
        "pharmacybranch",
        "manufacturer",
        "dosageform",
        "category",
        "medicine",
        "medicineimage",
        "inventorybatch",
    )
    source = (ROOT / "backend" / "db.sqlite3").as_uri() + "?mode=ro"
    with sqlite3.connect(source, uri=True) as src, sqlite3.connect(path) as dst:
        if not dst.execute("select count(*) from catalog_medicine").fetchone()[0]:
            for entity in tables:
                name = "catalog_" + entity
                omit = {
                    "verified_by_id",
                    "inspected_by_id",
                    "storage_location_id",
                    "current_dispensing_review_id",
                }
                cols = [
                    r[1]
                    for r in src.execute("pragma table_info(" + name + ")")
                    if r[1] not in omit
                ]
                columns = ",".join(cols)
                dst.executemany(
                    f"insert into {name} ({columns}) values ({','.join(['?'] * len(cols))})",
                    src.execute(f"select {columns} from {name}"),
                )
            if dst.execute("pragma foreign_key_check").fetchone():
                raise RuntimeError("Unresolved catalogue reference")
        print(
            "Catalogue SKUs in review copy:",
            dst.execute("select count(*) from catalog_medicine").fetchone()[0],
        )
    if not User.objects.filter(email="admin@example.test").exists():
        User.objects.create_user(
            "admin@example.test", role=User.Role.ADMIN, is_staff=True
        )


if __name__ == "__main__":
    main()
