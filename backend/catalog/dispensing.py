"""Dispensing eligibility is independent of merchandising and test scenarios."""

from django.conf import settings
from django.db.models import Q
from rest_framework.exceptions import ValidationError

from .dispensing_review import classified_workbooks, current_classification


def _unreviewed_imports():
    # The workbook's Yes/No column is an imported observation. Regulators in
    # other markets and locally simulated prices cannot establish local status.
    return (
        Q(source_inventory__has_key="Medicine Code / SKU")
        | Q(source_inventory__has_key="original_sku")
        | Q(source_inventory__has_key="test_fixture")
        | Q(source_inventory__has_key="phase3_synthetic")
    )


def dispensing_status(medicine):
    if medicine.current_dispensing_review_id:
        return current_classification(medicine)
    provenance = medicine.source_inventory or {}
    if any(
        key in provenance
        for key in ("Medicine Code / SKU", "original_sku", "test_fixture", "phase3_synthetic")
    ):
        return "unverified"
    return "prescription" if medicine.prescription_required else "non_prescription"


def confirmed_nonprescription(queryset):
    rows = queryset.filter(prescription_required=False)
    return rows.filter(
        (~_unreviewed_imports() & Q(current_dispensing_review__isnull=True))
        | Q(pk__in=classified_workbooks(rows, False).values("pk"))
    )


def needs_prescription(queryset):
    # The demo can show packs that exercise the prescription workflow while
    # the separate dispensing_status field still reports their review state.
    rows = queryset.filter(prescription_required=True)
    return (
        rows
        if getattr(settings, "CUSTOMER_DEMO", False) and not settings.PRODUCTION
        else rows.filter(
            (~_unreviewed_imports() & Q(current_dispensing_review__isnull=True))
            | Q(pk__in=classified_workbooks(rows, True).values("pk"))
        )
    )


def demo_purchase_mode(medicine):
    if (
        getattr(settings, "REVIEW_SIMULATE_PURCHASES", False)
        and settings.SETTINGS_MODULE == "pharmacy.emulator_settings"
        and not settings.PRODUCTION
        and dispensing_status(medicine) == "unverified"
    ):
        return "review_standard"
    if (
        getattr(settings, "CUSTOMER_DEMO", False)
        and not settings.PRODUCTION
        and (medicine.source_inventory or {}).get("phase3_synthetic") is True
    ):
        return "prescription" if medicine.prescription_required else "standard"
    return None


def purchase_requires_prescription(medicine):
    return medicine.prescription_required and demo_purchase_mode(medicine) != "review_standard"


def require_dispensing_clearance(medicine):
    if dispensing_status(medicine) == "unverified" and demo_purchase_mode(medicine) is None:
        raise ValidationError(
            {"medicine_id": "This pack is awaiting pharmacist verification and cannot be ordered."},
            code="unverified_dispensing",
        )
