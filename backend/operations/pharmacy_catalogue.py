"""Staff-only catalogue projection. Only an assigned professional can see lot costs."""

import hashlib
import json

from django.db.models import Exists, OuterRef, Prefetch
from django.urls import reverse
from django.utils import timezone
from rest_framework.exceptions import PermissionDenied

from catalog.dispensing_review import current_classification, review_token
from catalog.models import (
    BatchRecall,
    Category,
    DosageForm,
    InventoryBatch,
    Manufacturer,
    Medicine,
    PharmacyBranch,
)
from catalog.pharmacy_availability import report, reported, with_batch_history
from catalog.recalls import clinical_branches
from catalog.retail_media import retail_image

from .models import StorageLocation, Supplier

PRODUCT_FIELDS = (
    "brand_name",
    "brand_name_dari",
    "generic_name",
    "country_of_manufacture",
    "strength",
    "pack_size",
    "description",
    "storage_instructions",
    "status",
)
REFERENCES = {"manufacturer": Manufacturer, "dosage_form": DosageForm, "category": Category}


def assignments(actor):
    allowed = list(
        PharmacyBranch.objects.filter(
            pk__in=clinical_branches(actor),
            status="ACTIVE",
            pharmacy__status="ACTIVE",
        ).order_by("name")
    )
    if not allowed:
        raise PermissionDenied("An active clinical branch assignment is required.")
    return {branch.pk: branch for branch in allowed}


def references(actor):
    branches = assignments(actor)
    available = StorageLocation.objects.filter(
        is_active=True,
        warehouse__is_active=True,
        warehouse__branch_id__in=branches,
    ).select_related("warehouse")
    suppliers = Supplier.objects.filter(
        is_active=True,
        is_verified=True,
        pharmacy_license_expires_on__gte=timezone.localdate(),
    ).exclude(pharmacy_license_number__regex=r"^\s*$")
    return {
        "branches": [{"id": key, "name": value.name} for key, value in branches.items()],
        "locations": [
            {
                "id": place.pk,
                "branch_id": place.warehouse.branch_id,
                "name": f"{place.warehouse.name} / {place.rack} / {place.shelf}",
            }
            for place in available
        ],
        "suppliers": [{"id": entity.pk, "name": entity.company_name} for entity in suppliers],
        "manufacturers": list(Manufacturer.objects.filter(status="ACTIVE").values("id", "name")),
        "categories": list(Category.objects.filter(status="ACTIVE").values("id", "name")),
        "dosage_forms": list(DosageForm.objects.order_by("name").values("id", "name")),
    }


def catalogue(branches, *, lock=False):
    lots = (
        InventoryBatch.objects.filter(branch_id__in=branches)
        .annotate(
            recalled=Exists(
                BatchRecall.objects.filter(batch_id=OuterRef("pk"), resolved_at__isnull=True)
            )
        )
        .order_by("expiry_date", "created_at", "id")
    )
    rows = Medicine.objects.select_related(
        "pharmacy_product",
        "current_dispensing_review",
        *REFERENCES,
    )
    if lock:
        rows = rows.select_for_update(of=("self",))
        lots = lots.select_for_update(of=("self",))
    return (
        with_batch_history(rows)
        .prefetch_related("images", Prefetch("batches", queryset=lots, to_attr="assigned_lots"))
        .order_by("brand_name", "sku")
    )


def version(pack):
    profile = getattr(pack, "pharmacy_product", None)
    data = [
        review_token(pack),
        pack.updated_at,
        pack.list_price,
        pack.status,
        getattr(profile, "updated_at", None),
        sorted((image.pk, image.updated_at, image.is_primary) for image in pack.images.all()),
        [
            (
                batch.pk,
                batch.updated_at,
                batch.available_quantity,
                batch.recalled,
                batch.quality_status,
                batch.is_active,
                batch.purchase_price,
                batch.selling_price,
                batch.expiry_date,
                batch.storage_location_id,
            )
            for batch in pack.assigned_lots
        ],
    ]
    return hashlib.sha256(json.dumps(data, default=str).encode()).hexdigest()


def historic(lot):
    prior = report().get(str(lot.medicine_id), {}).get("prior_expired") or {}
    return str(lot.pk) == prior.get("id") or bool(
        lot.source_import_key and lot.expiry_date <= timezone.localdate()
    )


def saleable(lot):
    return (
        lot.is_active
        and lot.available_quantity > 0
        and not lot.recalled
        and lot.quality_status == "APPROVED"
        and lot.expiry_date > timezone.localdate()
    )


def batch_data(lot):
    return {
        "id": lot.pk,
        "branch_id": lot.branch_id,
        "storage_location_id": lot.storage_location_id,
        "batch_number": lot.batch_number,
        "quantity": lot.available_quantity,
        "available_quantity": lot.available_quantity,
        "quality_status": lot.quality_status,
        "is_active": lot.is_active,
        "recalled": lot.recalled,
        "historical": historic(lot),
        "expiry_date": lot.expiry_date,
        "expired": lot.expiry_date <= timezone.localdate(),
        "purchase_price": str(lot.purchase_price),
        "selling_price": str(lot.selling_price),
    }


def product_data(pack, request):
    profile = getattr(pack, "pharmacy_product", None)
    kind = profile.kind if profile else "medicine"
    unit = profile.selling_unit if profile else ""
    classification = current_classification(pack)
    eligible = [lot for lot in pack.assigned_lots if saleable(lot)]
    quantity = sum(lot.available_quantity for lot in eligible)

    def url(picture):
        path = reverse("medicine-image-content", kwargs={"pk": picture.pk})
        return request.build_absolute_uri(path)

    photo_kind, photo_url = retail_image(pack, url)
    complete = {
        "photo": photo_url
        and not any(
            mark in photo_kind.lower() for mark in ("illustration", "depiction", "synthetic")
        ),
        "unit": unit,
        "pack": pack.pack_size.strip(),
        "classification": classification != "unverified",
        "stock": quantity,
        "price": pack.list_price or (eligible and eligible[0].selling_price),
        "description": pack.description.strip(),
        "manufacturer": pack.manufacturer_id,
        "strength": kind == "other" or pack.strength.strip(),
        "category": pack.category_id,
    }
    details = {
        **{field: getattr(pack, field) for field in PRODUCT_FIELDS},
        "id": pack.pk,
        "sku": pack.sku,
        "version": version(pack),
        "kind": kind,
        "selling_unit": unit,
        "selling_price": str(pack.list_price)
        if pack.list_price
        else (str(eligible[0].selling_price) if eligible else None),
        "photo_url": photo_url,
        "photo_kind": photo_kind,
        "classification": classification,
        "prescription_required": pack.prescription_required,
        "pharmacy_in_stock": reported(pack),
        "available_quantity": quantity,
        "completion": [key for key, present in complete.items() if not present],
        "batches": [batch_data(lot) for lot in pack.assigned_lots],
    }
    for key in REFERENCES:
        details[key + "_id"] = getattr(pack, key + "_id")
        details[key + "_name"] = getattr(getattr(pack, key), "name", "")
    return details
