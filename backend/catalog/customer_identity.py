"""Audited identity changes for exact workbook records and the local customer demonstration."""

import hashlib
import json
from copy import copy
from functools import lru_cache
from pathlib import Path

from django.conf import settings
from django.db import connection, transaction
from django.utils.text import slugify

from .models import Category, Medicine, Pharmacy

DATA = Path(__file__).with_name("data")
IRON_CATEGORIES = ("iron-supplements", "iron-supplement")
CATEGORY_NAMES = {
    "iron-supplements": "Iron supplements",
    "appiteite": "Appetite support",
    "brain-improve": "Cognitive support",
    "anaerobic-bacteria": "Anaerobic antibacterials",
    "proton-pump-inhabitor-ppi": "Proton pump inhibitors",
    "calcium-channel-blockers-ccbs": "Calcium channel blockers",
    "herbal-and-nutracatical-dietary-suppelments": "Herbal and nutraceutical supplements",
    "netritional-and-mineral-suppelment-tonics": "Nutritional and mineral tonics",
}


@lru_cache
def inventory_identities():
    return json.loads((DATA / "reviewed_inventory_identities.json").read_text(encoding="utf-8"))


@lru_cache
def source_label_ingredients():
    return json.loads((DATA / "source_ingredients.json").read_text(encoding="utf-8"))


def detail_evidence(obj):
    if obj.sku.startswith("TEST-") and (obj.source_inventory or {}).get("test_fixture") == "phase2":
        return source_label_ingredients().get(obj.sku, {})
    source = obj.source_inventory or {}
    if obj.sku in inventory_identities()["records"] and (
        source.get("original_sku") == obj.sku or source.get("Medicine Code / SKU") == obj.sku
    ):
        registry = inventory_identities()
        row = registry["records"][obj.sku]
        return {
            "ingredients": [obj.generic_name] if obj.generic_name else [],
            "source_url": registry["sources"].get(row["name"]),
            "source_sha256": registry["workbook_sha256"],
            "original_names": [row["imported_brand"], row["imported_generic"]],
            "original_pack": source.get("original_pack_size")
            or source.get("Pack Size")
            or obj.pack_size,
        }
    return {}


def matched_identity(sku, imported_brand, imported_generic, manufacturer, form):
    row = inventory_identities()["records"].get(sku)
    if not row:
        return None
    if (imported_brand, imported_generic, manufacturer, form) != tuple(
        row[key] for key in ("imported_brand", "imported_generic", "maker", "form")
    ):
        return None
    # Only explicit reviewed identities cross dosage forms. Brand qualifiers and
    # the manufacturer's iron-only versus iron/folate formulation remain distinct.
    family = slugify("-".join((manufacturer, row["name"], row["identity_note"])))
    return {"brand_name": row["name"], "generic_name": row["ingredient"], "family_code": family}


@lru_cache
def workbook_family_hashes():
    """The previous importer included form and original header order in the key."""
    hashes = {}
    for sku, row in inventory_identities()["records"].items():
        key = "|".join(
            row[k].strip().casefold()
            for k in ("imported_brand", "imported_generic", "form", "maker")
        )
        hashes[sku] = "family-" + hashlib.sha256(key.encode()).hexdigest()[:16]
    return hashes


def legacy_identity(medicine):
    if medicine.family_code != workbook_family_hashes().get(medicine.sku):
        return None
    src = medicine.source_inventory or {}
    if src.get("Medicine Code / SKU") != medicine.sku and src.get("original_sku") != medicine.sku:
        return None
    return matched_identity(
        medicine.sku,
        medicine.brand_name,
        medicine.generic_name,
        medicine.manufacturer.name if medicine.manufacturer_id else "",
        medicine.dosage_form.name,
    )


def customer_copy(medicine):
    identity = legacy_identity(medicine)
    if not identity:
        return medicine
    visible = copy(medicine)
    for field, value in identity.items():
        setattr(visible, field, value)
    visible.pack_size = corrected_pack(visible.sku, visible.pack_size)
    return visible


def _source_signature(obj):
    return [obj.brand_name, obj.generic_name, obj.manufacturer.name, obj.dosage_form.name]


def corrected_pack(sku, imported_pack):
    # These exact photographed Getz cartons and the manufacturer's insert both
    # say 14 capsules. The workbook has the correct count and incorrect form.
    if sku in {"MED-0035", "MED-0036"} and imported_pack == "14 tablets":
        return "14 capsules"
    return imported_pack


def _integrated_demo_guard():
    expected = (Path(settings.BASE_DIR).parent / "tmp/phase3/customer-demo.sqlite3").resolve()
    if (
        connection.vendor != "sqlite"
        or Path(connection.settings_dict["NAME"]).resolve() != expected
        or not Pharmacy.objects.filter(license_number="PHASE3-SYNTHETIC-ONLY").exists()
    ):
        raise ValueError("Identity projection requires the marked, isolated customer demo.")


@transaction.atomic
def apply_demo_projection():
    """Repeatable; only catalog identities, display metadata and category assignments change."""
    from decimal import Decimal
    from uuid import NAMESPACE_URL, uuid5

    from .display_labels import CATEGORY_LABELS
    from .models import InventoryBatch
    from .package_derivatives import install_derivatives, workbook_facts
    from .retail_media import install_cached_photos

    _integrated_demo_guard()
    canonical = Category.objects.get(slug=IRON_CATEGORIES[0])
    records = Medicine.objects.select_related("manufacturer", "dosage_form").filter(
        status=Medicine.Status.ACTIVE
    )
    corrected = 0
    for obj in records.filter(sku__startswith="MED-"):
        src = dict(obj.source_inventory)
        signature = src.get("reviewed_import_names") or _source_signature(obj)
        update = matched_identity(obj.sku, *signature)
        if not update:
            continue
        src["reviewed_import_names"] = signature
        src["identity_evidence"] = "Darmalton inventory workbook and reviewed inventory mapping"
        for field, value in update.items():
            setattr(obj, field, value)
        pack = corrected_pack(obj.sku, obj.pack_size)
        if pack != obj.pack_size:
            src["original_pack_size"] = obj.pack_size
            obj.pack_size = pack
        obj.source_inventory = src
        obj.save(update_fields=[*update, "source_inventory", "pack_size"])
        corrected += 1
    for category in Category.objects.filter(slug__in=CATEGORY_NAMES):
        # Retain the original language labels when correcting the English name.
        translated = CATEGORY_LABELS.get(category.name.casefold(), ("", ""))
        category.name_dari = category.name_dari or translated[0]
        category.name_pashto = category.name_pashto or translated[1]
        category.name = CATEGORY_NAMES[category.slug]
        category.save(update_fields=("name", "name_dari", "name_pashto"))
    reassigned = records.filter(category__slug=IRON_CATEGORIES[1]).update(category=canonical)
    restored_prices = 0
    for batch in InventoryBatch.objects.filter(
        medicine__sku__in=workbook_facts(), source_inventory__test_only=True
    ).select_related("medicine"):
        sku = batch.medicine.sku
        metadata = dict(batch.source_inventory)
        if metadata.get("workbook_price_review") or batch.batch_number != "SIM-" + sku:
            continue
        seed = uuid5(NAMESPACE_URL, "urn:darmalton:phase2-catalogue:" + sku)
        if batch.selling_price != Decimal(50 + 5 * (seed.int % 81)):
            continue
        fact = workbook_facts()[sku]
        metadata["previous_simulated_price"] = str(batch.selling_price)
        metadata["workbook_price_review"] = (
            "historical workbook"
            if fact["workbook_selling_price"]
            else "prior synthetic review only"
        )
        batch.source_inventory = metadata
        batch.selling_price = Decimal(fact["prior_review_selling_price"])
        batch.save(update_fields=("source_inventory", "selling_price"))
        restored_prices += 1
    pictures = install_cached_photos()
    return {
        "workbook_identities": corrected,
        "iron_assignments_moved": reassigned,
        "retail_photos_installed": pictures,
        "sized_package_images": install_derivatives(),
        "inherited_review_prices_restored": restored_prices,
    }
