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


def retail_image(obj, image_url_for):
    from .package_derivatives import (
        demo_illustration_source,
        derivative_path,
        storefront_pack_source,
    )

    source = obj.source_inventory or {}
    images = list(obj.images.all())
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
