"""Join existing custody, order and return events without a second cash balance."""

from django.db.models import Sum
from django.db.models.signals import post_save
from django.dispatch import receiver

from commerce.models import Order
from operations.models import DeliveryEvent, DeliveryMembership, PharmacyActivity, ReturnRequest
from prescriptions.models import Notification, Prescription

from .models import Attempt, Entry


def notice(user_id, event, fa, en, order=None):
    Notification.objects.create(
        user_id=user_id,
        kind="ORDER_STATUS_CHANGED",
        event_status=event,
        order=order,
        title=fa,
        title_en=en,
        message="برای دیدن جزئیات، درملتون را باز کنید.",
        message_en="Open Darmalton for details.",
    )


def staff(branch, event, fa, en, roles):
    recipients = DeliveryMembership.objects.filter(
        branch_id=branch,
        branch__status="ACTIVE",
        user__is_active=True,
        user__role__in=roles,
        duty__in=["FINANCE", "DISPATCH"],
    )
    for pk in recipients.values_list("user_id", flat=True).distinct():
        notice(pk, event, fa, en)


@receiver(post_save, sender=DeliveryEvent)
def delivery(sender, instance, created, raw=False, **kwargs):
    if not created or raw:
        return
    row = instance.delivery
    action = instance.action
    order = row.order
    if action == "ASSIGN":
        prior = row.events.filter(action="ASSIGN").exclude(pk=instance.pk).last()
        if prior and prior.reason != str(row.courier_id):
            notice(prior.reason, "REASSIGNED", "وظیفه تحویل تغییر کرد", "Assignment changed")
        notice(row.courier_id, action, "تحویل جدید", "New assignment")
    if action in {"SETTLE", "REJECT_HANDOVER", "CANCEL_DISPATCH", "ADJUST"}:
        notice(
            row.courier_id, action, "تغییر وضعیت تحویل یا تسویه", "Delivery or settlement update"
        )
    if (
        action in {"FAIL", "REFUSE", "HANDOVER_CASH", "ADJUST"}
        or (action == "DELIVER" and instance.amount != row.expected)
        or (action == "SETTLE" and row.settlement_difference)
    ):
        staff(order.branch_id, action, "بررسی تحویل یا تسویه", "Review delivery or cash", ["ADMIN"])
    if action in {"HANDOVER_CASH", "DELIVER", "ADJUST", "SETTLE", "REJECT_HANDOVER"}:
        Entry.objects.create(
            branch_id=order.branch_id,
            order=order,
            actor=instance.actor,
            action=action,
            amount=instance.amount,
            reference=f"custody-{instance.pk}",
        )


@receiver(post_save, sender=Order)
def order_update(sender, instance, created, raw=False, update_fields=None, **kwargs):
    if raw:
        return
    if created:
        staff(instance.branch_id, "NEW_ORDER", "سفارش جدید", "New order", ["ADMIN", "PHARMACIST"])
        return
    if update_fields and "payment_status" in update_fields:
        if instance.payment_status == "PAID":
            notice(
                instance.customer_id,
                "PAYMENT_RECEIVED",
                "پرداخت تأیید شد",
                "Payment confirmed",
                instance,
            )
            if instance.transfer_reference:
                Entry.objects.get_or_create(
                    order=instance,
                    branch_id=instance.branch_id,
                    reference=str(instance.pk),
                    action="MANUAL_RECEIPT",
                    defaults={
                        "actor_id": instance.payment_verified_by_id,
                        "amount": instance.grand_total,
                    },
                )
    if update_fields and "status" in update_fields and instance.status in {"CANCELLED", "REJECTED"}:
        Attempt.objects.filter(order=instance, state="PENDING").update(state="CANCELLED")
        Attempt.objects.filter(order=instance, state="PAID").update(state="REVIEW")
        staff(instance.branch_id, instance.status, "سفارش متوقف شد", "Order stopped", ["ADMIN"])


@receiver(post_save, sender=ReturnRequest)
def refund(sender, instance, created, raw=False, update_fields=None, **kwargs):
    if raw or created or not update_fields or "refund_status" not in update_fields:
        return
    order = instance.order
    notice(order.customer_id, "REFUND_UPDATE", "تغییر وضعیت بازپرداخت", "Refund updated", order)
    if instance.refund_status == "COMPLETED":
        Entry.objects.get_or_create(
            branch_id=order.branch_id,
            order=order,
            reference=str(instance.pk),
            action="REFUND",
            defaults={
                "actor_id": instance.refund_processed_by_id,
                "amount": instance.approved_refund_amount,
            },
        )
        total = order.return_requests.filter(refund_status="COMPLETED").aggregate(
            amount=Sum("approved_refund_amount")
        )["amount"]
        Attempt.objects.filter(order=order, state__in=["PAID", "PARTIAL"]).update(
            state="REFUNDED" if total == order.grand_total else "PARTIAL"
        )


@receiver(post_save, sender=Prescription)
def incoming(sender, instance, created, raw=False, **kwargs):
    if created and not raw and instance.status == "SUBMITTED":
        for pk in (
            DeliveryMembership.objects.filter(
                user__role="PHARMACIST",
                user__is_active=True,
                branch__status="ACTIVE",
                duty="DISPATCH",
            )
            .values_list("user_id", flat=True)
            .distinct()
        ):
            notice(pk, "RX_PENDING", "نسخه در انتظار بررسی", "Prescription awaiting review")


@receiver(post_save, sender=PharmacyActivity)
def stock_alert(sender, instance, created, raw=False, **kwargs):
    if (
        created
        and not raw
        and instance.batch_id
        and instance.action in {"RECALL", "QUARANTINE", "REJECT", "EXPIRY", "DAMAGE"}
    ):
        staff(
            instance.batch.branch_id,
            instance.action,
            "بررسی موجودی",
            "Review inventory",
            ["ADMIN", "PHARMACIST"],
        )
