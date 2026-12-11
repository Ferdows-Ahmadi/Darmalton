"""Explicit pharmacist classification for partnership workbook packs."""

import hashlib
import json
from uuid import UUID

from django.db import transaction
from django.db.models import Exists, OuterRef, Value
from django.db.models.functions import Coalesce
from rest_framework.exceptions import PermissionDenied, ValidationError

from accounts.models import User

from .models import DispensingReview, Medicine

_IDENTITY = (
    "sku",
    "brand_name",
    "brand_name_dari",
    "brand_name_pashto",
    "generic_name",
    "generic_name_dari",
    "generic_name_pashto",
    "strength",
    "pack_size",
    "country_of_manufacture",
)
_RELATED = {
    "form_code": ("dosage_form", "code"),
    "form_name": ("dosage_form", "name"),
    "form_name_dari": ("dosage_form", "name_dari"),
    "form_name_pashto": ("dosage_form", "name_pashto"),
    "maker_name": ("manufacturer", "name"),
    "maker_name_dari": ("manufacturer", "name_dari"),
    "maker_name_pashto": ("manufacturer", "name_pashto"),
    "maker_country": ("manufacturer", "country_code"),
}
_ZERO = UUID(int=0)


def pack_snapshot(m):
    return {
        **{key: getattr(m, key) for key in _IDENTITY},
        **{
            key: getattr(getattr(m, relation), name, "")
            for key, (relation, name) in _RELATED.items()
        },
        "source": m.source_inventory or {},
        "barcode": m.barcode or "",
        "manufacturer_key": m.manufacturer_id or _ZERO,
        "dosage_form_key": m.dosage_form_id,
    }


def review_eligible(m):
    source = m.source_inventory or {}
    if not isinstance(source, dict):
        return False
    identity = [source[k] for k in ("Medicine Code / SKU", "original_sku") if k in source]
    return (
        not m.sku.upper().startswith(("TEST-", "DEMO-"))
        and not any(k in source for k in ("test_fixture", "phase3_synthetic", "sourced_catalogue"))
        and bool(identity)
        and all(v == m.sku for v in identity)
    )


def review_token(m):
    snapshot = {
        **pack_snapshot(m),
        "review": m.current_dispensing_review_id,
        "current_rx": m.prescription_required,
    }
    return hashlib.sha256(
        json.dumps(snapshot, sort_keys=True, default=str, ensure_ascii=False).encode()
    ).hexdigest()


def current_classification(m):
    if not m.current_dispensing_review_id or not review_eligible(m):
        return "unverified"
    record = m.current_dispensing_review
    if (
        record.medicine_id != m.pk
        or any(getattr(record, k) != v for k, v in pack_snapshot(m).items())
        or record.classification
        != ("prescription" if m.prescription_required else "non_prescription")
    ):
        return "unverified"
    return record.classification


def classified_workbooks(queryset, required):
    matches = DispensingReview.objects.filter(
        pk=OuterRef("current_dispensing_review_id"),
        medicine_id=OuterRef("pk"),
        classification="prescription" if required else "non_prescription",
        source=OuterRef("source_inventory"),
        manufacturer_key=Coalesce(OuterRef("manufacturer_id"), Value(_ZERO)),
        dosage_form_key=OuterRef("dosage_form_id"),
        barcode=Coalesce(OuterRef("barcode"), Value("")),
        **{key: OuterRef(key) for key in _IDENTITY},
        **{
            key: Coalesce(OuterRef(f"{relation}__{name}"), Value(""))
            for key, (relation, name) in _RELATED.items()
        },
    )
    return queryset.filter(Exists(matches))


def require_pharmacist(actor):
    if not (
        actor and actor.is_authenticated and actor.is_active and actor.role == User.Role.PHARMACIST
    ):
        raise PermissionDenied("Only a pharmacist may record a dispensing classification.")


@transaction.atomic
def classify_workbook_pack(*, actor, medicine_id, classification, evidence, token):
    require_pharmacist(actor)
    medicine = Medicine.objects.select_for_update().get(pk=medicine_id)
    if not review_eligible(medicine):
        raise ValidationError("This workflow requires an exact partnership workbook pack.")
    if token != review_token(medicine):
        raise ValidationError(
            {"review_token": "The pack changed. Review its current identity again."}
        )
    if not isinstance(classification, str) or classification not in {
        "prescription",
        "non_prescription",
        "unverified",
    }:
        raise ValidationError({"classification": "Choose an explicit classification."})
    if not isinstance(evidence, str) or not 1 <= len(evidence.strip()) <= 300:
        raise ValidationError(
            {"evidence": "Provide the local dispensing authority or withdrawal reason."}
        )
    review = DispensingReview.objects.create(
        medicine=medicine,
        reviewer=actor,
        classification=classification,
        evidence=evidence.strip(),
        **pack_snapshot(medicine),
    )
    medicine.current_dispensing_review = review
    fields = ["current_dispensing_review", "updated_at"]
    if classification != "unverified":
        medicine.prescription_required = classification == "prescription"
        fields.append("prescription_required")
    medicine.save(update_fields=fields)
    return medicine
