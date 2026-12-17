from datetime import timedelta

from django.db import transaction
from django.utils import timezone

from commerce.models import Order
from commerce.services import transition_order_status
from prescriptions.models import Prescription, PrescriptionHistory
from prescriptions.services import _notify

from .models import ScheduledJobRun


def expire_orders(cutoff, limit):
    # Only unpaid COD and unconfirmed transfers are eligible. Verified payments
    # require financial review even if staff have not confirmed fulfillment.
    eligible = Order.objects.filter(
        status=Order.Status.PENDING,
        placed_at__lte=cutoff,
        payment_status__in=(Order.PaymentStatus.UNPAID, Order.PaymentStatus.PENDING),
        payment_verified_at__isnull=True,
    )
    count = 0
    for pk in list(eligible.order_by("placed_at", "pk").values_list("pk", flat=True)[:limit]):
        with transaction.atomic():
            order = eligible.select_for_update().filter(pk=pk).first()
            if order:
                transition_order_status(
                    order=order,
                    new_status=Order.Status.CANCELLED,
                    actor=None,
                    note="pending_order_expired",
                )
                count += 1
    return count


def expire_prescriptions(now, limit):
    eligible = Prescription.objects.filter(status=Prescription.Status.APPROVED, expires_at__lte=now)
    count = 0
    for pk in list(eligible.order_by("expires_at", "pk").values_list("pk", flat=True)[:limit]):
        with transaction.atomic():
            prescription = eligible.select_for_update().filter(pk=pk).first()
            if prescription:
                prescription.status = Prescription.Status.EXPIRED
                prescription.save(update_fields=("status", "updated_at"))
                PrescriptionHistory.objects.create(
                    prescription=prescription,
                    from_status=Prescription.Status.APPROVED,
                    to_status=Prescription.Status.EXPIRED,
                    action="expired_at_authorized_deadline",
                )
                _notify(prescription, Prescription.Status.EXPIRED)
                count += 1
    return count


def run_jobs(hours, limit):
    now = timezone.now()
    counts = {
        "orders_expired": expire_orders(now - timedelta(hours=hours), limit)
        if hours is not None
        else 0,
        "prescriptions_expired": expire_prescriptions(now, limit),
    }
    ScheduledJobRun.objects.update_or_create(
        name="pharmacy_expiration", defaults={"last_success_at": timezone.now(), "counts": counts}
    )
    return counts
