"""Checksum-pinned public package imagery for the two local storefronts."""

import hashlib
import json
import os
from functools import lru_cache
from io import BytesIO
from pathlib import Path
from tempfile import NamedTemporaryFile
from urllib.parse import parse_qs, urlsplit

from django.conf import settings
from django.db import connection
from PIL import Image, ImageOps

from .customer_identity import DATA, inventory_identities

ROOT = DATA.parents[2]
OUTPUT = ROOT / "tmp/phase4/retail-media"
SIZES = {"thumbnail": (320, 284), "detail": (960, 852)}
ART_KIND = "owner-directed prelaunch pack artwork"
ART = {
    "MED-0015": (
        "agipcin-500mg-6-tablets.png",
        "1f067b15ccf829c237ba5518a60d1aee1152937b0145f91e6aadcb4da723ed90",
    ),
    "MED-0016": (
        "agipcin-250mg-6-capsules.png",
        "814936d0da3cf38bfd193d517332089664873a44636f242a99bd33a77fdc6ecd",
    ),
}
# These new illustrations are separate from both verified photographs and
# the two withdrawn revisions in ART, which still identify historical receipts.
DEMO_ILLUSTRATION_KIND = "local demo pack illustration"
DEMO_ILLUSTRATIONS = {
    "MED-0015": (
        "agipcin-500mg-6-tablets.webp",
        "8e6aedc1b275ea4b35c07e89fb20dc2df48d6d6706c98daff177630876637519",
    ),
    "MED-0016": (
        "agipcin-250mg-6-capsules.webp",
        "4fc4e18dfcb4e25aeac3893e3e5b1d9ba5a671b26eb39e8bf892822022a18957",
    ),
}


@lru_cache
def workbook_facts():
    return json.loads((DATA / "workbook_pack_facts.json").read_bytes())["records"]


@lru_cache
def indexed_sources():
    from .retail_media import DOCUMENTED_PACKS, package_receipts

    result = {r["sku"]: (r["kind"], r["source_sha256"]) for r in package_receipts()}
    for r in json.loads((ROOT / "scripts/fixtures/phase2-catalogue.json").read_bytes())["records"]:
        if r["image_kind"] in DOCUMENTED_PACKS and r.get("image"):
            result["TEST-" + r["id"]] = (r["image_kind"], r["image"]["sha256"])
    for sku, (_, checksum) in ART.items():
        result[sku] = (ART_KIND, checksum)
    return result


@lru_cache
def local_storefront(database, customer_demo):
    db = Path(database).resolve()
    if db == ROOT / "tmp/phase3/customer-demo.sqlite3" and customer_demo:
        return "demo"
    if db == ROOT / "tmp/home-discounts-checkpoint/catalogue.sqlite3":
        return "ordinary"
    return None


def local_review_store():
    if getattr(settings, "PRODUCTION", False) or connection.vendor != "sqlite":
        return None
    return local_storefront(
        str(connection.settings_dict["NAME"]), getattr(settings, "CUSTOMER_DEMO", False)
    )


def local_pack_source(medicine):
    store = local_review_store()
    if not store:
        return None
    item = indexed_sources().get(medicine.sku)
    if not item or (item[0] == ART_KIND and store != "demo"):
        return None
    src = medicine.source_inventory or {}
    if medicine.sku.startswith("TEST-"):
        return item if store == "demo" and src.get("source_id") == medicine.sku[5:] else None
    return item if matches_workbook_pack(medicine) else None


def matches_workbook_pack(medicine):
    src = medicine.source_inventory or {}
    record = inventory_identities()["records"].get(medicine.sku)
    facts = workbook_facts().get(medicine.sku)
    if (
        not record
        or not facts
        or (src.get("original_sku") or src.get("Medicine Code / SKU")) != medicine.sku
    ):
        return False
    if not medicine.manufacturer_id or medicine.manufacturer.name != record["maker"]:
        return False
    if not medicine.dosage_form_id or medicine.dosage_form.name != record["form"]:
        return False
    if medicine.strength != facts["source_strength"] or medicine.pack_size not in {
        facts["source_pack"],
        "14 capsules" if medicine.sku in {"MED-0035", "MED-0036"} else facts["source_pack"],
    }:
        return False
    names = (medicine.brand_name, medicine.generic_name)
    return names in {
        (record["imported_brand"], record["imported_generic"]),
        (record["name"], record["ingredient"]),
    }


def demo_illustration_source(medicine):
    entry = DEMO_ILLUSTRATIONS.get(medicine.sku)
    if not entry or local_review_store() != "demo":
        return None
    src = medicine.source_inventory or {}
    if src.get("phase3_synthetic") is not True or not matches_workbook_pack(medicine):
        return None
    return DEMO_ILLUSTRATION_KIND, entry[1]


def storefront_pack_source(medicine):
    """Only source-matched retail packaging is eligible for customer display."""
    source = local_pack_source(medicine)
    return source if source and source[0] != ART_KIND else None


def retired_review_thumbnail(url):
    """Identify the two archived artwork revisions even on pre-redesign receipts."""
    if not isinstance(url, str) or not url:
        return False
    try:
        parts = urlsplit(url)
    except ValueError:
        return False
    if "/medicine-images/" not in parts.path or not parts.path.endswith("/content/"):
        return False
    revisions = parse_qs(parts.query).get("v", ())
    return any(checksum in revisions for _, checksum in ART.values())


def derivative_path(checksum, size):
    return OUTPUT / checksum / (size + ".webp")


def write_derivatives(raw, checksum, crop=None):
    if hashlib.sha256(raw).hexdigest() != checksum:
        raise ValueError("Unverified package image bytes.")
    with Image.open(BytesIO(raw)) as im:
        original = ImageOps.exif_transpose(im).convert("RGBA")
    if crop:
        original = original.crop(tuple(crop))
    for kind, (width, height) in SIZES.items():
        path = derivative_path(checksum, kind)
        if path.is_file():
            continue
        pack = original.copy()
        pack.thumbnail((round(width * 0.96), round(height * 0.96)), Image.Resampling.LANCZOS)
        canvas = Image.new("RGB", (width, height), "white")
        canvas.paste(pack, ((width - pack.width) // 2, (height - pack.height) // 2), pack)
        path.parent.mkdir(parents=True, exist_ok=True)
        with NamedTemporaryFile(dir=path.parent, suffix=".webp", delete=False) as f:
            canvas.save(f, format="WEBP", quality=86 if kind == "detail" else 81)
        os.replace(f.name, path)


def install_demo_illustrations():
    from .customer_identity import _integrated_demo_guard

    if local_review_store() != "demo":
        raise ValueError("Pack illustrations require the isolated customer demo.")
    _integrated_demo_guard()
    folder = ROOT / "design/phase4/demo-pack-illustrations"
    for name, checksum in DEMO_ILLUSTRATIONS.values():
        write_derivatives((folder / name).read_bytes(), checksum)


def install_derivatives():
    from .customer_identity import _integrated_demo_guard
    from .retail_media import package_receipts

    _integrated_demo_guard()
    cache = ROOT / "tmp/phase3/photos"
    for row in package_receipts():
        checksum = row["source_sha256"]
        write_derivatives(
            (cache / (checksum + ".original")).read_bytes(), checksum, row.get("package_crop")
        )
    for name, checksum in ART.values():
        write_derivatives((ROOT / "design/phase4/pack-art" / name).read_bytes(), checksum)
    manifest = json.loads((ROOT / "scripts/fixtures/phase2-catalogue.json").read_bytes())["records"]
    for row in manifest:
        if not indexed_sources().get("TEST-" + row["id"]) or row["image_kind"] not in {
            "Manufacturer pack photograph",
            "Supplier pack photograph",
            "Manufacturer pack depiction",
            "Supplier pack depiction",
        }:
            continue
        evidence = row["image"]
        cache_id = hashlib.sha256(evidence["url"].encode()).hexdigest()
        crop = evidence.get("crop")
        bounds = (
            tuple(
                round(n * evidence["width" if i % 2 == 0 else "height"]) for i, n in enumerate(crop)
            )
            if crop
            else None
        )
        write_derivatives(
            (ROOT / "tmp/phase2/catalogue/sources" / (cache_id + ".bin")).read_bytes(),
            evidence["sha256"],
            bounds,
        )
    return len(indexed_sources())
