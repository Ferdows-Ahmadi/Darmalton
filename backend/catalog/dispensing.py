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
    # A legacy default Boolean alone cannot establish live sale eligibility.
    if settings.PRODUCTION:
        return "unverified"
    provenance = medicine.source_inventory or {}
    if any(
        key in provenance
        for key in ("Medicine Code / SKU", "original_sku", "test_fixture", "phase3_synthetic")
    ):
        return "unverified"
    return "prescription" if medicine.prescription_required else "non_prescription"


def confirmed_nonprescription(queryset):
    rows = queryset.filter(prescription_required=False)
    if settings.PRODUCTION:
        return classified_workbooks(rows, False)
    return rows.filter(
        (~_unreviewed_imports() & Q(current_dispensing_review__isnull=True))
        | Q(pk__in=classified_workbooks(rows, False).values("pk"))
    )


def needs_prescription(queryset):
    rows = queryset.filter(prescription_required=True)
    if settings.PRODUCTION:
        return classified_workbooks(rows, True)
    return rows.filter(
        (~_unreviewed_imports() & Q(current_dispensing_review__isnull=True))
        | Q(pk__in=classified_workbooks(rows, True).values("pk"))
    )


def purchase_requires_prescription(medicine):
    return medicine.prescription_required


def require_dispensing_clearance(medicine):
    if dispensing_status(medicine) == "unverified":
        raise ValidationError(
            {"medicine_id": "This pack is awaiting pharmacist verification and cannot be ordered."},
            code="unverified_dispensing",
        )
