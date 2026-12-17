"""Reviewed product pictures are separate from regulatory evidence and generated artwork."""

import hashlib
import json
from functools import lru_cache
from io import BytesIO
from pathlib import Path

from django.conf import settings
from django.core.files.base import ContentFile
from PIL import Image, ImageOps

from .customer_identity import DATA, inventory_identities
from .models import Medicine, MedicineImage

DOCUMENTED_PACKS = {
    "Manufacturer pack photograph",
    "Supplier pack photograph",
    "Manufacturer pack depiction",
    "Supplier pack depiction",
}


@lru_cache
def package_receipts():
    return json.loads((DATA / "retail_package_images.json").read_text(encoding="utf-8"))


def illustration_identity(medicine):
    """Bind temporary artwork to the exact record, independent of any review decision."""
    from .dispensing_review import pack_snapshot

    snapshot = pack_snapshot(medicine)
    snapshot.pop("source")
    snapshot["id"] = medicine.pk
    return hashlib.sha256(json.dumps(snapshot, sort_keys=True, default=str).encode()).hexdigest()


def _catalogue_illustration(obj, images, source, image_url_for):
    # Generated illustrations are never a verified photo or a dispensing decision.
    entry = source.get("catalogue_illustration")
    if not entry:
        return None
    primary = next((item for item in images if item.is_primary), None)
    if not isinstance(entry, dict) or not primary:
        return "fallback", None
    if entry.get("image_id") != str(primary.pk):
        return None  # An independently supplied replacement follows the usual policy.
    if (
        source.get("Medicine Code / SKU") != obj.sku
        or source.get("test_fixture")
        or source.get("phase3_synthetic")
        or source.get("sourced_catalogue")
        or not primary.image
        or entry.get("file") != primary.image.name
        or entry.get("identity") != illustration_identity(obj)
        or not primary.image.storage.exists(primary.image.name)
    ):
        return "fallback", None
    return "catalogue illustration", image_url_for(primary)


def retail_image(obj, image_url_for):
    from .package_derivatives import (
        demo_illustration_source,
        derivative_path,
        storefront_pack_source,
    )

    source = obj.source_inventory or {}
    images = list(obj.images.all())
    from .pharmacy_availability import report

    record = report().get(str(obj.pk), {})
    primary = next((item for item in images if item.is_primary), None)
    profile = getattr(obj, "pharmacy_product", None)
    if profile and profile.photo_id:
        if (
            not primary
            or primary.pk != profile.photo_id
            or profile.photo_identity != illustration_identity(obj)
            or not primary.image
            or primary.image.name != profile.photo_file
            or not primary.image.storage.exists(primary.image.name)
        ):
            return "fallback", None
        return "Pharmacist pack photograph", image_url_for(primary)
    if primary and str(primary.pk) == record.get("photo_id"):
        if (
            obj.sku != record["sku"]
            or illustration_identity(obj) != record["identity"]
            or not primary.image
            or primary.image.name != record.get("photo_file")
            or not primary.image.storage.exists(primary.image.name)
        ):
            return "fallback", None
        return record["kind"], image_url_for(primary)
    if primary and str(primary.pk) == record.get("withdrawn_id"):
        return "fallback", None
    exact_id = source.get("verified_retail_image_id")
    approved = storefront_pack_source(obj)
    if approved and images and derivative_path(approved[1], "thumbnail").is_file():
        selected = next((i for i in images if str(i.pk) == exact_id), images[0])
        return approved[0], image_url_for(selected) + "?size=detail&v=" + approved[1]
    if exact_id:
        image = next((i for i in images if str(i.pk) == exact_id), None)
        if image:
            return source.get("retail_photo_kind", "Manufacturer package image"), image_url_for(
                image
            )
    kind = source.get("image_type")
    if kind in DOCUMENTED_PACKS and images:
        return kind, image_url_for(images[0])
    # A real supplier replacement takes precedence. Illustrations never acquire
    # verified_retail_image_id, commercial eligibility, or photographic provenance.
    artwork = _catalogue_illustration(obj, images, source, image_url_for)
    if artwork:
        return artwork
    illustration = demo_illustration_source(obj)
    if illustration and derivative_path(illustration[1], "thumbnail").is_file():
        primary = next((i for i in images if i.is_primary), None)
        if primary:
            return illustration[0], image_url_for(primary) + "?size=detail&v=" + illustration[1]
    inherited_art = obj.sku in inventory_identities()["records"] and (
        source.get("original_sku") == obj.sku or source.get("Medicine Code / SKU") == obj.sku
    )
    if source.get("test_fixture") == "phase2" or inherited_art:
        return "fallback", None
    # Newly staff-uploaded catalog media continues through the established upload flow.
    return ("catalogue upload", image_url_for(images[0])) if images else ("fallback", None)


def install_cached_photos():
    """Install prevalidated local bytes only inside the guarded demo projection."""
    from .customer_identity import _integrated_demo_guard

    _integrated_demo_guard()
    cache = Path(settings.BASE_DIR).parent / "tmp/phase3/photos"
    installed = 0
    for receipt in package_receipts():
        obj = Medicine.objects.get(sku=receipt["sku"])
        src = dict(obj.source_inventory)
        if (
            src.get("retail_photo_sha256") == receipt["source_sha256"]
            and obj.images.filter(pk=src.get("verified_retail_image_id")).exists()
        ):
            installed += 1
            continue
        raw = (cache / (receipt["source_sha256"] + ".original")).read_bytes()
        if hashlib.sha256(raw).hexdigest() != receipt["source_sha256"]:
            raise ValueError(f"Source picture checksum mismatch for {obj.sku}.")
        with Image.open(BytesIO(raw)) as source:
            pack = ImageOps.exif_transpose(source).convert("RGBA")
            if receipt.get("package_crop"):
                pack = pack.crop(tuple(receipt["package_crop"]))
            pack.thumbnail((608, 536), Image.Resampling.LANCZOS)
            canvas = Image.new("RGB", (640, 568), "white")
            canvas.paste(pack, ((640 - pack.width) // 2, (568 - pack.height) // 2), pack)
            out = BytesIO()
            canvas.save(out, format="WEBP", quality=90)
        picture = MedicineImage(medicine=obj, is_primary=False, alt_text=obj.brand_name[:180])
        picture.image.save(f"{obj.sku}-retail.webp", ContentFile(out.getvalue()), save=True)
        src["verified_retail_image_id"] = str(picture.pk)
        src["retail_photo_sha256"] = receipt["source_sha256"]
        src["retail_photo_kind"] = receipt["kind"]
        obj.source_inventory = src
        obj.save(update_fields=("source_inventory",))
        installed += 1
    return installed
