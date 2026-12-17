"""Read-only operational counts. No customer or document identifiers leave this module."""

import os
from datetime import timedelta

from django.core.exceptions import ImproperlyConfigured
from django.db.models import Count, F, OuterRef, Q, Subquery
from django.utils import timezone

from accounts.models import EmailAction
from catalog.models import InventoryBatch
from prescriptions.models import PushDelivery

from .models import Delivery, InventoryTransaction


def threshold(name, default, maximum):
    try:
        value = int(os.getenv(name, default))
    except ValueError:
        raise ImproperlyConfigured(f"{name} must be a positive integer.") from None
    if not 1 <= value <= maximum:
        raise ImproperlyConfigured(f"{name} must be between 1 and {maximum}.")
    return value


def low_stock_units():
    return threshold("DARMALTON_LOW_STOCK_UNITS", 5, 1_000_000)


def near_expiry_deadline(today):
    return today + timedelta(days=threshold("DARMALTON_EXPIRY_ALERT_DAYS", 30, 3650))


def operational_counts():
    now = timezone.now()
    today = timezone.localdate(now)
    latest = (
        InventoryTransaction.objects.filter(batch_id=OuterRef("pk"))
        .order_by("-created_at", "-pk")
        .values("resulting_quantity")[:1]
    )
    quantities = InventoryBatch.objects.annotate(latest_quantity=Subquery(latest))
    stocked = Q(available_quantity__gt=0)
    sellable_lot = stocked & Q(
        quality_status=InventoryBatch.QualityStatus.APPROVED,
        is_active=True,
        expiry_date__gt=today,
        branch__status="ACTIVE",
    )
    counts = quantities.aggregate(
        low_stock_batches=Count(
            "id", filter=sellable_lot & Q(available_quantity__lte=low_stock_units())
        ),
        near_expiry_batches=Count(
            "id", filter=sellable_lot & Q(expiry_date__lte=near_expiry_deadline(today))
        ),
        expired_batches=Count("id", filter=stocked & Q(expiry_date__lte=today)),
        quarantined_batches=Count("id", filter=stocked & Q(quality_status="QUARANTINED")),
        ledger_mismatches=Count(
            "id",
            filter=Q(latest_quantity__isnull=False) & ~Q(latest_quantity=F("available_quantity")),
        ),
        untracked_stock_batches=Count("id", filter=stocked & Q(latest_quantity__isnull=True)),
    )
    counts["delivery_exceptions"] = Delivery.objects.filter(state__in=("FAILED", "REFUSED")).count()
    counts["push_failures"] = PushDelivery.objects.filter(state="failed").count()
    counts["push_overdue"] = PushDelivery.objects.filter(
        state="pending", due_at__lt=now - timedelta(minutes=15)
    ).count()
    if hasattr(EmailAction, "delivery_failed"):
        counts["mail_failures"] = EmailAction.objects.filter(
            delivery_failed=True, expires_at__gt=now
        ).count()
        counts["mail_overdue"] = EmailAction.objects.filter(
            next_delivery_at__lte=now - timedelta(minutes=5), expires_at__gt=now
        ).count()
    return counts
