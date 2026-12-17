from django.apps import apps
from django.conf import settings
from django.db import transaction
from django.utils import timezone
from rest_framework.exceptions import PermissionDenied, ValidationError

from catalog.dispensing import dispensing_status
from catalog.dispensing_review import review_token
from common.capabilities import require_pharmaceutical_authority

from .models import (
    Notification,
    Prescription,
    PrescriptionAuthorizedMedicine,
    PrescriptionHistory,
)

ALLOWED_TRANSITIONS = {
    Prescription.Status.SUBMITTED: {
        Prescription.Status.UNDER_REVIEW,
        Prescription.Status.CANCELLED,
    },
    Prescription.Status.UNDER_REVIEW: {
        Prescription.Status.CLARIFICATION_REQUESTED,
        Prescription.Status.APPROVED,
        Prescription.Status.REJECTED,
    },
    Prescription.Status.CLARIFICATION_REQUESTED: {
        Prescription.Status.UNDER_REVIEW,
        Prescription.Status.CANCELLED,
    },
    Prescription.Status.APPROVED: {Prescription.Status.EXPIRED},
    Prescription.Status.REJECTED: set(),
    Prescription.Status.EXPIRED: set(),
    Prescription.Status.CANCELLED: set(),
}

NOTIFICATION_COPY = {
    Prescription.Status.SUBMITTED: (
        Notification.Kind.PRESCRIPTION_SUBMITTED,
        "نسخه دریافت شد",
        "نسخه شما با موفقیت دریافت شد و در صف بررسی قرار دارد.",
        "Prescription received",
        "Your prescription was received and is waiting for review.",
    ),
    Prescription.Status.UNDER_REVIEW: (
        Notification.Kind.REVIEW_STARTED,
        "بررسی نسخه آغاز شد",
        "فارمسست بررسی نسخه شما را آغاز کرده است.",
        "Prescription review started",
        "A pharmacist has started reviewing your prescription.",
    ),
    Prescription.Status.CLARIFICATION_REQUESTED: (
        Notification.Kind.CLARIFICATION_REQUESTED,
        "معلومات بیشتر لازم است",
        "فارمسست درباره نسخه شما توضیح بیشتر خواسته است.",
        "More information is required",
        "A pharmacist requested more information about your prescription.",
    ),
    Prescription.Status.APPROVED: (
        Notification.Kind.PRESCRIPTION_APPROVED,
        "نسخه تأیید شد",
        "نسخه شما تأیید شد. دواهای مجاز آماده‌اند تا با یک اقدام امن به سبد افزوده شوند.",
        "Prescription approved",
        (
            "Your prescription was approved. Add all authorized medicines "
            "to your cart with one safe action."
        ),
    ),
    Prescription.Status.REJECTED: (
        Notification.Kind.PRESCRIPTION_REJECTED,
        "نسخه رد شد",
        "نسخه شما تأیید نشد. یادداشت فارمسست را بررسی کنید.",
        "Prescription rejected",
        "Your prescription was not approved. Review the pharmacist's note.",
    ),
    Prescription.Status.EXPIRED: (
        Notification.Kind.PRESCRIPTION_EXPIRED,
        "اعتبار نسخه پایان یافت",
        "مهلت استفاده از نسخه تأییدشده پایان یافته است.",
        "Prescription expired",
        "The approved prescription has expired.",
    ),
    Prescription.Status.CANCELLED: (
        Notification.Kind.PRESCRIPTION_CANCELLED,
        "نسخه لغو شد",
        "درخواست نسخه لغو شد.",
        "Prescription cancelled",
        "The prescription request was cancelled.",
    ),
}

ORDER_STATUS_COPY = {
    "PENDING": (
        "سفارش ثبت شد",
        "سفارش شما ثبت شد و منتظر تأیید داروخانه است.",
        "Order placed",
        "Your order was placed and is waiting for pharmacy confirmation.",
    ),
    "CONFIRMED": (
        "سفارش تأیید شد",
        "داروخانه سفارش شما را تأیید کرده است.",
        "Order confirmed",
        "The pharmacy confirmed your order.",
    ),
    "PREPARING": (
        "سفارش در حال آماده‌سازی است",
        "داروهای سفارش شما در حال آماده‌سازی است.",
        "Order is being prepared",
        "The pharmacy is preparing your medicines.",
    ),
    "READY_FOR_DELIVERY": (
        "سفارش آماده تحویل است",
        "سفارش شما برای مرحله تحویل آماده شده است.",
        "Order ready for delivery",
        "Your order is ready for the delivery stage.",
    ),
    "OUT_FOR_DELIVERY": (
        "سفارش ارسال شد",
        "سفارش شما برای تحویل از داروخانه خارج شده است.",
        "Order dispatched",
        "Your order has left the pharmacy for delivery.",
    ),
    "DELIVERED": (
        "سفارش تحویل شد",
        "سفارش شما تحویل‌شده ثبت شد.",
        "Order delivered",
        "Your order was recorded as delivered.",
    ),
    "CANCELLED": (
        "سفارش لغو شد",
        "سفارش شما لغو شده است. جزئیات سفارش را بررسی کنید.",
        "Order cancelled",
        "Your order was cancelled. Review the order details.",
    ),
    "REJECTED": (
        "سفارش رد شد",
        "داروخانه نتوانست سفارش شما را تأیید کند. جزئیات را بررسی کنید.",
        "Order rejected",
        "The pharmacy could not confirm your order. Review the details.",
    ),
}


def _notify(prescription, status):
    kind, title, message, title_en, message_en = NOTIFICATION_COPY[status]
    Notification.objects.create(
        user=prescription.customer,
        prescription=prescription,
        kind=kind,
        event_status=status,
        title=title,
        message=message,
        title_en=title_en,
        message_en=message_en,
    )


def _notify_clarification_received(prescription):
    Notification.objects.create(
        user=prescription.customer,
        prescription=prescription,
        kind=Notification.Kind.CLARIFICATION_RECEIVED,
        title="پاسخ شما دریافت شد",
        message="پاسخ توضیحی شما دریافت شد و نسخه دوباره در حال بررسی است.",
        title_en="Your response was received",
        message_en=(
            "Your clarification response was received and the prescription is under review again."
        ),
    )


def notify_order(order, *, placed=False):
    title, message, title_en, message_en = ORDER_STATUS_COPY[order.status]
    Notification.objects.create(
        user=order.customer,
        order=order,
        kind=(Notification.Kind.ORDER_PLACED if placed else Notification.Kind.ORDER_STATUS_CHANGED),
        event_status=order.status,
        title=title,
        message=message,
        title_en=title_en,
        message_en=message_en,
    )


@transaction.atomic
def submit_prescription(*, customer, document, **details):
    prescription = Prescription.objects.create(
        customer=customer,
        document=document,
        original_filename=document.name[:255],
        content_type=(getattr(document, "content_type", "") or "")[:100],
        size_bytes=document.size,
        **details,
    )
    PrescriptionHistory.objects.create(
        prescription=prescription,
        from_status="",
        to_status=Prescription.Status.SUBMITTED,
        action="submitted",
        actor=customer,
        customer_visible_note="نسخه برای بررسی ارسال شد.",
    )
    _notify(prescription, Prescription.Status.SUBMITTED)
    return prescription


@transaction.atomic
def transition_prescription(
    *,
    prescription,
    actor,
    new_status,
    action,
    customer_visible_note="",
    internal_staff_note="",
    clarification_request="",
    customer_response="",
    expires_at=None,
    authorized_items=None,
):
    locked = (
        Prescription.objects.select_for_update()
        # PostgreSQL cannot lock the nullable side of the OUTER JOIN produced by
        # select_related("reviewer"). The reviewer is not read before this row
        # is updated, so keep the lock scoped to the prescription/customer row.
        .select_related("customer")
        .get(pk=prescription.pk)
    )
    owner_action = (
        actor
        and actor.pk == locked.customer_id
        and (
            (new_status == Prescription.Status.CANCELLED and action == "cancelled_by_customer")
            or (
                new_status == Prescription.Status.UNDER_REVIEW
                and locked.status == Prescription.Status.CLARIFICATION_REQUESTED
                and action == "clarification_responded"
            )
        )
    )
    if not owner_action:
        require_pharmaceutical_authority(actor)
        if actor.pk == locked.customer_id:
            raise PermissionDenied()
        if locked.reviewer_id and locked.reviewer_id != actor.pk:
            raise PermissionDenied()
    if new_status not in ALLOWED_TRANSITIONS.get(locked.status, set()):
        raise ValidationError(
            f"Cannot transition prescription from {locked.status} to {new_status}."
        )

    now = timezone.now()
    previous = locked.status
    locked.status = new_status
    update_fields = ["status", "updated_at"]

    if new_status == Prescription.Status.UNDER_REVIEW:
        if previous == Prescription.Status.SUBMITTED:
            locked.review_started_at = now
            update_fields.append("review_started_at")
            locked.reviewer = actor
            update_fields.append("reviewer")
        if previous == Prescription.Status.CLARIFICATION_REQUESTED:
            locked.customer_response = customer_response.strip()
            update_fields.append("customer_response")

    if new_status in {
        Prescription.Status.CLARIFICATION_REQUESTED,
        Prescription.Status.APPROVED,
        Prescription.Status.REJECTED,
        Prescription.Status.EXPIRED,
    }:
        locked.reviewer = actor
        update_fields.append("reviewer")

    if new_status == Prescription.Status.CLARIFICATION_REQUESTED:
        if not clarification_request.strip():
            raise ValidationError({"clarification_request": "درخواست توضیح نمی‌تواند خالی باشد."})
        locked.clarification_request = clarification_request.strip()
        update_fields.append("clarification_request")

    if new_status == Prescription.Status.APPROVED:
        if not expires_at or expires_at <= now:
            raise ValidationError({"expires_at": "زمان اعتبار باید در آینده باشد."})
        if not authorized_items:
            raise ValidationError({"authorized_items": "حداقل یک دوای نسخه‌ای را انتخاب کنید."})
        for item in authorized_items:
            pack = item["medicine"]
            expected = review_token(pack)
            supplied = item.get("review_token")
            if (
                pack.status != pack.Status.ACTIVE
                or dispensing_status(pack) != "prescription"
                or ((settings.PRODUCTION or supplied is not None) and supplied != expected)
            ):
                raise ValidationError(
                    "Recheck the exact pack before authorizing it.", code="clinical_pack_changed"
                )
        locked.expires_at = expires_at
        locked.reviewed_at = now
        update_fields.extend(["expires_at", "reviewed_at"])

    if new_status == Prescription.Status.REJECTED:
        if not customer_visible_note.strip():
            raise ValidationError(
                {"customer_visible_note": "دلیل قابل مشاهده برای مشتری لازم است."}
            )
        locked.reviewed_at = now
        update_fields.append("reviewed_at")

    if new_status == Prescription.Status.CANCELLED:
        locked.cancelled_at = now
        update_fields.append("cancelled_at")

    if customer_visible_note:
        locked.customer_visible_note = customer_visible_note.strip()
        update_fields.append("customer_visible_note")
    if internal_staff_note:
        locked.internal_staff_note = internal_staff_note.strip()
        update_fields.append("internal_staff_note")

    locked.save(update_fields=tuple(dict.fromkeys(update_fields)))

    if new_status == Prescription.Status.APPROVED:
        PrescriptionAuthorizedMedicine.objects.filter(prescription=locked).delete()
        PrescriptionAuthorizedMedicine.objects.bulk_create(
            [
                PrescriptionAuthorizedMedicine(
                    prescription=locked,
                    medicine=item["medicine"],
                    pack_fingerprint=review_token(item["medicine"]),
                    max_quantity=item["max_quantity"],
                    instructions=item.get("instructions", "").strip(),
                )
                for item in authorized_items
            ]
        )

    PrescriptionHistory.objects.create(
        prescription=locked,
        from_status=previous,
        to_status=new_status,
        action=action,
        actor=actor,
        customer_visible_note=customer_visible_note.strip(),
        internal_staff_note=internal_staff_note.strip(),
    )
    if action == "clarification_responded":
        _notify_clarification_received(locked)
    else:
        _notify(locked, new_status)
    return locked


@transaction.atomic
def add_authorized_medicines_to_cart(
    *, prescription, customer, medicine_id=None, branch=None, channel="web"
):
    """Add the selected authorized SKU or one unit of each authorized medicine.

    This deliberately does not create an order or reserve inventory. The normal
    cart serializer still enforces ownership, approval, expiry, stock, medicine
    activity, and authorization limits before any item is written.
    """
    from commerce.serializers import CartItemSerializer
    from commerce.services import get_or_create_cart

    cart = get_or_create_cart(customer, lock=True)
    locked = (
        Prescription.objects.select_for_update()
        .prefetch_related("authorized_medicines__medicine")
        .get(pk=prescription.pk)
    )
    if locked.customer_id != customer.id:
        raise ValidationError("This prescription does not belong to you.")
    if locked.status != Prescription.Status.APPROVED:
        raise ValidationError("An approved prescription is required.")
    if not locked.expires_at or locked.expires_at <= timezone.now():
        raise ValidationError("The selected prescription has expired.")

    Order = apps.get_model("commerce", "Order")
    CounterTransaction = apps.get_model("operations", "CounterTransaction")
    if (
        Order.objects.filter(prescription=locked).exists()
        or CounterTransaction.objects.filter(prescription=locked).exists()
    ):
        raise ValidationError("This prescription has already been used for an order.")

    authorizations = list(locked.authorized_medicines.all())
    if medicine_id is not None:
        authorizations = [item for item in authorizations if item.medicine_id == medicine_id]
        if not authorizations:
            raise ValidationError({"medicine_id": "This exact medicine is not authorized."})
    if not authorizations:
        raise ValidationError("No medicines are authorized by this prescription.")

    if branch is not None and cart.branch_id != branch.pk:
        raise ValidationError({"branch": "The requested branch does not match your current Cart."})
    other_prescription_items = list(
        cart.items.select_for_update()
        .filter(prescription__isnull=False)
        .exclude(prescription=locked)
        .select_related("medicine")
    )
    if other_prescription_items:
        raise ValidationError(
            {
                "cart": (
                    "Complete or remove the cart items from the other approved "
                    "prescription before adding this bundle."
                )
            }
        )
    existing_by_medicine = {
        item.medicine_id: item
        for item in cart.items.select_for_update().filter(
            medicine_id__in=[item.medicine_id for item in authorizations]
        )
    }
    conflicts = [
        authorization.medicine.brand_name
        for authorization in authorizations
        if (existing := existing_by_medicine.get(authorization.medicine_id))
        and existing.prescription_id != locked.id
    ]
    if conflicts:
        raise ValidationError(
            {
                "cart": (
                    "Remove the existing cart item before adding its approved "
                    f"prescription version: {', '.join(conflicts)}."
                )
            }
        )

    added = 0
    already_present = 0
    for authorization in authorizations:
        require_authorized_pack(authorization, authorization.medicine)
        if authorization.medicine_id in existing_by_medicine:
            already_present += 1
            continue
        serializer = CartItemSerializer(
            data={
                "medicine_id": str(authorization.medicine_id),
                "prescription_id": str(locked.id),
                "quantity": 1,
            },
            context={"cart": cart, "channel": channel},
        )
        serializer.is_valid(raise_exception=True)
        serializer.save(cart=cart)
        added += 1
    return cart, added, already_present


def respond_to_clarification(*, prescription, customer, response):
    if prescription.customer_id != customer.id:
        raise ValidationError("This prescription does not belong to you.")
    if not response.strip():
        raise ValidationError({"response": "پاسخ نمی‌تواند خالی باشد."})
    return transition_prescription(
        prescription=prescription,
        actor=customer,
        new_status=Prescription.Status.UNDER_REVIEW,
        action="clarification_responded",
        customer_visible_note="پاسخ مشتری برای بررسی دوباره ارسال شد.",
        customer_response=response,
    )


def cancel_prescription(*, prescription, customer):
    if prescription.customer_id != customer.id:
        raise ValidationError("This prescription does not belong to you.")
    return transition_prescription(
        prescription=prescription,
        actor=customer,
        new_status=Prescription.Status.CANCELLED,
        action="cancelled_by_customer",
        customer_visible_note="نسخه توسط مشتری لغو شد.",
    )


def customer_authorization_status(prescription):
    if prescription.status == Prescription.Status.APPROVED:
        if hasattr(prescription, "authorization_order"):
            return "USED"
        if not prescription.expires_at or prescription.expires_at <= timezone.now():
            return "EXPIRED"
    return prescription.status


def require_authorized_pack(authorization, pack):
    if not authorization.pack_fingerprint or authorization.pack_fingerprint != review_token(pack):
        raise ValidationError(
            "Recheck the exact pack before authorizing it.", code="clinical_pack_changed"
        )


@transaction.atomic
def validate_prescription_authorization(*, prescription, customer, medicine, quantity, lock=False):
    queryset = Prescription.objects
    if lock:
        queryset = queryset.select_for_update()
    locked = queryset.get(pk=prescription.pk)
    if locked.customer_id != customer.id:
        raise ValidationError("The selected prescription does not belong to this customer.")
    now = timezone.now()
    if locked.status == Prescription.Status.APPROVED and (
        not locked.expires_at or locked.expires_at <= now
    ):
        locked.status = Prescription.Status.EXPIRED
        locked.save(update_fields=("status", "updated_at"))
        PrescriptionHistory.objects.create(
            prescription=locked,
            from_status=Prescription.Status.APPROVED,
            to_status=Prescription.Status.EXPIRED,
            action="expired_automatically",
            actor=None,
            customer_visible_note="اعتبار نسخه پایان یافته است.",
        )
        _notify(locked, Prescription.Status.EXPIRED)

    if locked.status != Prescription.Status.APPROVED:
        raise ValidationError("An approved prescription is required for this medicine.")
    if not locked.expires_at or locked.expires_at <= now:
        raise ValidationError("The selected prescription has expired.")

    Order = apps.get_model("commerce", "Order")
    CounterTransaction = apps.get_model("operations", "CounterTransaction")
    if (
        Order.objects.filter(prescription=locked).exists()
        or CounterTransaction.objects.filter(prescription=locked).exists()
    ):
        raise ValidationError("This prescription has already been used for an order.")

    authorization = locked.authorized_medicines.filter(medicine=medicine).first()
    if not authorization:
        raise ValidationError("This medicine is not authorized by the selected prescription.")
    require_authorized_pack(authorization, medicine)
    if quantity > authorization.max_quantity:
        limit = authorization.max_quantity
        message = f"Only {limit} units are authorized by this prescription."
        raise ValidationError({"quantity": message})
    return locked
