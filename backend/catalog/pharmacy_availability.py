"""Owner reports are scoped to an exact pack, independent of online inventory."""

import json
from functools import lru_cache
from pathlib import Path

from django.db.models import Exists, OuterRef, Q
from django.utils import timezone

from .models import InventoryBatch, Medicine


@lru_cache
def report():
    # The operator generates this private, read-only manifest in the image.
    path = Path(__file__).with_name("pharmacy_report.json")
    return json.loads(path.read_text(encoding="utf8")) if path.is_file() else {}


def _historical_match(pk, record):
    # Only the exact expired row inspected before a separate owner confirmation.
    # A new lot, quantity edit, quarantine, deactivation or removal revokes it.
    old = record.get("prior_expired")
    if not old or record.get("separate_stock_confirmed") is not True:
        return Q(pk__in=[])
    return Q(
        medicine_id=pk,
        pk=old["id"],
        updated_at=old["updated_at"],
        expiry_date=old["expiry_date"],
        expiry_date__lt=timezone.localdate(),
        available_quantity=old["quantity"],
        available_quantity__gt=0,
        is_active=True,
        quality_status=InventoryBatch.QualityStatus.APPROVED,
    )


def with_batch_history(qs):
    if not report():
        return qs
    historical = Q(pk__in=[])
    for pk, record in report().items():
        historical |= _historical_match(pk, record)
    batches = InventoryBatch.objects.filter(medicine_id=OuterRef("pk"))
    return qs.annotate(
        has_inventory_history=Exists(batches),
        inventory_conflict=Exists(batches.exclude(historical)),
    )


def reported_filter():
    conditions = Q(pk__in=[])
    for pk, record in report().items():
        conditions |= Q(
            pk=pk,
            sku=record["sku"],
            has_inventory_history=bool(record.get("prior_expired")),
            updated_at=record["updated_at"],
            **record.get("pack_fields", {}),
        )
    return conditions & Q(status=Medicine.Status.ACTIVE, inventory_conflict=False)


def report_label(medicine, body):
    entry = report().get(str(medicine.pk), {})
    # A review or stock receipt does not erase an exact-pack name correction.
    # Physical availability retains its independent revision and history checks below.
    if not entry.get("display") or medicine.sku != entry.get("sku"):
        return
    from .retail_media import illustration_identity

    if entry["identity"] != illustration_identity(medicine):
        return
    changes = entry["display"]
    if "brand" in changes:
        body["brand_name"] = changes["brand"]
        body["retail"]["name"].update(en=changes["brand"], ps=changes["brand"])
    if "pack" in changes:
        body["pack_size"] = changes["pack"]["en"]
        body["retail"]["pack"] = changes["pack"]


def reported(medicine):
    entry = report().get(str(medicine.pk))
    if (
        not entry
        or medicine.status != Medicine.Status.ACTIVE
        or medicine.sku != entry["sku"]
        or medicine.updated_at.isoformat() != entry["updated_at"]
    ):
        return False
    from .retail_media import illustration_identity

    if entry["identity"] != illustration_identity(medicine):
        return False
    history = getattr(medicine, "has_inventory_history", None)
    if history is None:
        if not entry.get("prior_expired"):
            return not medicine.batches.exists()
        matches = _historical_match(medicine.pk, entry)
        return (
            medicine.batches.filter(matches).exists()
            and not medicine.batches.exclude(matches).exists()
        )
    return history == bool(entry.get("prior_expired")) and not medicine.inventory_conflict
