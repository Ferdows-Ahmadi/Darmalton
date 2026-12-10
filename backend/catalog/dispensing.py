"""Dispensing eligibility is independent of merchandising and test scenarios."""

from django.conf import settings
from django.db.models import Q
from rest_framework.exceptions import ValidationError


def _unreviewed_imports():
    # The workbook's Yes/No column is an imported observation. Regulators in
    # other markets and locally simulated prices cannot establish local status.
    return (
        Q(source_inventory__has_key="Medicine Code / SKU")
        | Q(source_inventory__has_key="original_sku")
        | Q(source_inventory__has_key="test_fixture")
    )


def dispensing_status(medicine):
    provenance = medicine.source_inventory or {}
    if any(key in provenance for key in ("Medicine Code / SKU", "original_sku", "test_fixture")):
        return "unverified"
    return "prescription" if medicine.prescription_required else "non_prescription"


def confirmed_nonprescription(queryset):
    return queryset.filter(prescription_required=False).exclude(_unreviewed_imports())


def needs_prescription(queryset):
    # The demo can show packs that exercise the prescription workflow while
    # the separate dispensing_status field still reports their review state.
    rows = queryset.filter(prescription_required=True)
    return (
        rows if getattr(settings, "CUSTOMER_DEMO", False) else rows.exclude(_unreviewed_imports())
    )


def demo_purchase_mode(medicine):
    if getattr(settings, "CUSTOMER_DEMO", False) and (medicine.source_inventory or {}).get(
        "phase3_synthetic"
    ):
        return "prescription" if medicine.prescription_required else "standard"
    return None


def require_dispensing_clearance(medicine):
    if dispensing_status(medicine) == "unverified" and demo_purchase_mode(medicine) is None:
        raise ValidationError(
            {"medicine_id": "This pack is awaiting pharmacist verification and cannot be ordered."},
            code="unverified_dispensing",
        )
