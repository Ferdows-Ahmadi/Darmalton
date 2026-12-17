from decimal import Decimal

from django.db import transaction
from django.db.models import Q
from django.utils import timezone
from rest_framework.exceptions import NotFound, PermissionDenied, ValidationError

from catalog.fulfillment import require_eligible_lots
from commerce.models import Order
from commerce.services import _apply_order_transition
from common.capabilities import require_pharmaceutical_authority

from .models import CourierLocation, Delivery, DeliveryEvent, DeliveryMembership

Duty = DeliveryMembership.Duty
State = Delivery.State


def duties(user, duty):
    if not user.is_authenticated or not user.is_active:
        return DeliveryMembership.objects.none()
    if duty == Duty.COURIER and (user.role != "COURIER" or user.is_staff or user.is_superuser):
        return DeliveryMembership.objects.none()
    if duty != Duty.COURIER and user.role not in {"ADMIN", "STAFF", "PHARMACIST"}:
        return DeliveryMembership.objects.none()
    return DeliveryMembership.objects.filter(user=user, duty=duty, branch__status="ACTIVE")


def visible_deliveries(user):
    assigned_branches = duties(user, Duty.COURIER).values("branch")
    dispatcher = duties(user, Duty.DISPATCH).values("branch")
    finance = duties(user, Duty.FINANCE).values("branch")
    return Delivery.objects.filter(
        Q(courier=user, order__branch__in=assigned_branches)
        | Q(order__branch__in=dispatcher)
        | Q(order__branch__in=finance)
    )


def require_duty(user, branch_id, duty):
    if not duties(user, duty).filter(branch_id=branch_id).exists():
        raise PermissionDenied()


def record(delivery, actor, action, reference, amount=None, reason=""):
    DeliveryEvent.objects.create(
        delivery=delivery,
        actor=actor,
        action=action,
        reference=reference,
        amount=amount,
        reason=reason,
    )


def same_event(delivery, actor, action, reference, amount, reason):
    existing = delivery.events.filter(reference=reference).first()
    if not existing:
        return False
    if (existing.actor_id, existing.action, existing.amount, existing.reason) != (
        actor.pk,
        action,
        amount,
        reason,
    ):
        raise ValidationError("Reference already belongs to a different event.")
    return True


@transaction.atomic
def assign_delivery(*, order_id, courier_id, actor, reference):
    branch_ids = duties(actor, Duty.DISPATCH).values("branch")
    order = Order.objects.select_for_update().filter(pk=order_id, branch__in=branch_ids).first()
    if not order:
        raise NotFound()
    if str(order.customer_id) == str(courier_id) or actor.pk == order.customer_id:
        raise PermissionDenied()
    delivery = Delivery.objects.select_for_update().filter(order=order).first()
    reason = str(courier_id)
    if delivery and same_event(delivery, actor, "ASSIGN", reference, None, reason):
        return delivery
    if order.status != Order.Status.READY_FOR_DELIVERY or (
        delivery and delivery.state not in {State.ASSIGNED, State.DECLINED}
    ):
        raise ValidationError("Order is ineligible for assignment.")
    require_eligible_lots(order)
    membership = (
        DeliveryMembership.objects.select_for_update()
        .filter(
            branch_id=order.branch_id,
            user_id=courier_id,
            user__is_active=True,
            user__is_staff=False,
            user__is_superuser=False,
            user__role="COURIER",
            duty=Duty.COURIER,
            available=True,
        )
        .first()
    )
    if not membership:
        raise ValidationError("Choose an available courier in this branch.")
    from .pilot import check_assignment

    check_assignment(order, courier_id)
    if (
        order.payment_method != Order.PaymentMethod.CASH_ON_DELIVERY
        and order.payment_status != Order.PaymentStatus.PAID
    ):
        raise ValidationError("Prepaid orders require verified payment before dispatch.")
    if delivery:
        delivery.courier_id = courier_id
        delivery.state = State.ASSIGNED
        delivery.save(update_fields=("courier", "state", "updated_at"))
    else:
        expected = (
            order.grand_total
            if order.payment_method == Order.PaymentMethod.CASH_ON_DELIVERY
            else Decimal("0")
        )
        delivery = Delivery.objects.create(order=order, courier_id=courier_id, expected=expected)
    record(delivery, actor, "ASSIGN", reference, reason=reason)
    return delivery


@transaction.atomic
def delivery_event(*, delivery_id, actor, action, reference, amount=None, reason=""):
    # Match the order-first locking used by fulfillment and assignment.
    order_id = (
        visible_deliveries(actor).filter(pk=delivery_id).values_list("order_id", flat=True).first()
    )
    if not order_id:
        raise NotFound()
    order = Order.objects.select_for_update().get(pk=order_id)
    delivery = Delivery.objects.select_for_update().get(pk=delivery_id)
    if actor.pk == order.customer_id:
        raise PermissionDenied()
    if action in {"SETTLE", "ADJUST", "REJECT_HANDOVER"}:
        require_duty(actor, order.branch_id, Duty.FINANCE)
        if actor.pk in {delivery.courier_id, order.customer_id}:
            raise PermissionDenied()
        if action in {"SETTLE", "REJECT_HANDOVER"} and actor.role != "ADMIN":
            raise PermissionDenied()
    elif action in {"RECEIVE_RETURN", "CANCEL_DISPATCH", "DISPOSE"}:
        require_duty(actor, order.branch_id, Duty.DISPATCH)
        if action == "DISPOSE":
            require_pharmaceutical_authority(actor)
    else:
        require_duty(actor, order.branch_id, Duty.COURIER)
        if actor.pk != delivery.courier_id:
            raise NotFound()
    if same_event(delivery, actor, action, reference, amount, reason):
        return delivery
    if action not in {"DELIVER", "ADJUST", "SETTLE", "HANDOVER_CASH"} and amount is not None:
        raise ValidationError("This event has no cash amount.")
    last = delivery.events.filter(action__in=["HANDOVER_CASH", "REJECT_HANDOVER", "SETTLE"]).last()
    pending = last is not None and last.action == "HANDOVER_CASH"
    if (
        action in {"ACCEPT", "DECLINE"}
        and delivery.state == State.ASSIGNED
        and order.status == "READY_FOR_DELIVERY"
    ):
        assignment = delivery.events.filter(action="ASSIGN").last()
        if not assignment or delivery.events.filter(action="ACCEPT", pk__gt=assignment.pk).exists():
            raise ValidationError("Assignment already accepted.")
        if action == "DECLINE":
            if not reason.strip() or len(reason) > 240:
                raise ValidationError("Explain why this assignment needs another courier.")
            delivery.state = State.DECLINED
    elif (
        action == "START"
        and delivery.state == State.IN_TRANSIT
        and order.status == "OUT_FOR_DELIVERY"
    ):
        if delivery.events.filter(action="START").exists():
            raise ValidationError("Already started.")
    elif action == "HANDOVER_CASH" and delivery.state == State.DELIVERED:
        if (
            pending
            or delivery.settled_at
            or amount is None
            or amount <= 0
            or amount != delivery.collected
            or delivery.collected != delivery.expected
            or order.payment_method != "CASH_ON_DELIVERY"
            or order.payment_status != "PAID"
        ):
            raise ValidationError("Reconcile the collection before submitting it.")
    elif action == "REJECT_HANDOVER":
        if not pending or not reason.strip():
            raise ValidationError("Reject only a pending handover and explain the discrepancy.")
    elif (
        action == "PICKUP"
        and delivery.state == State.ASSIGNED
        and order.status == Order.Status.READY_FOR_DELIVERY
    ):
        require_eligible_lots(order)
        delivery.state = State.IN_TRANSIT
        _apply_order_transition(order, Order.Status.OUT_FOR_DELIVERY, actor, "courier_pickup")
    elif (
        action == "DELIVER"
        and delivery.state == State.IN_TRANSIT
        and order.status == Order.Status.OUT_FOR_DELIVERY
    ):
        require_eligible_lots(order)
        if amount is None or amount < 0 or (delivery.expected == 0 and amount != 0):
            raise ValidationError("Supply a valid amount collected.")
        if amount != delivery.expected and not reason:
            raise ValidationError("Record the reason for the collection discrepancy.")
        delivery.state = State.DELIVERED
        delivery.collected = amount
        _apply_order_transition(order, Order.Status.DELIVERED, actor, "courier_delivered")
        if (
            order.payment_method == Order.PaymentMethod.CASH_ON_DELIVERY
            and amount == delivery.expected
        ):
            order.payment_status = Order.PaymentStatus.PAID
            order.payment_verified_by = actor
            order.payment_verified_at = timezone.now()
            order.save(
                update_fields=(
                    "payment_status",
                    "payment_verified_by",
                    "payment_verified_at",
                    "updated_at",
                )
            )
    elif (
        action == "CANCEL_DISPATCH"
        and delivery.state in {State.ASSIGNED, State.DECLINED}
        and order.status == Order.Status.READY_FOR_DELIVERY
        and order.payment_method == Order.PaymentMethod.CASH_ON_DELIVERY
        and order.payment_status == Order.PaymentStatus.UNPAID
        and reason
    ):
        delivery.state = State.CANCELLED
        _apply_order_transition(order, Order.Status.CANCELLED, actor, "cancelled_before_pickup")
    elif action in {"FAIL", "REFUSE"} and delivery.state == State.IN_TRANSIT and reason:
        delivery.state = State.FAILED if action == "FAIL" else State.REFUSED
    elif action == "RECEIVE_RETURN" and delivery.state in {State.FAILED, State.REFUSED} and reason:
        delivery.state = State.QUARANTINED
        # The inventory deductions continue until physical inspection/disposition.
        _apply_order_transition(order, Order.Status.CANCELLED, actor, "returned_to_quarantine")
    elif action == "DISPOSE" and delivery.state == State.QUARANTINED and reason:
        delivery.state = State.DISPOSED
    elif action == "ADJUST" and delivery.state == State.DELIVERED and delivery.settled_at is None:
        if (
            pending
            or not reason.strip()
            or amount is None
            or not amount
            or delivery.collected + amount < 0
            or delivery.collected + amount > Decimal("999999999999.99")
            or order.return_requests.filter(refund_status="COMPLETED").exists()
            or delivery.expected == 0
        ):
            raise ValidationError("A justified nonzero correction is required.")
        delivery.collected += amount
        order.payment_status = (
            Order.PaymentStatus.PAID
            if delivery.collected == delivery.expected
            else Order.PaymentStatus.UNPAID
        )
        order.payment_verified_by = (
            actor if order.payment_status == Order.PaymentStatus.PAID else None
        )
        order.payment_verified_at = (
            timezone.now() if order.payment_status == Order.PaymentStatus.PAID else None
        )
        order.save(
            update_fields=(
                "payment_status",
                "payment_verified_by",
                "payment_verified_at",
                "updated_at",
            )
        )
    elif action == "SETTLE" and delivery.state == State.DELIVERED and delivery.settled_at is None:
        # Older deliveries can still submit HANDOVER_CASH. Their missing journey
        # events never establish that the assigned courier handed in the money.
        if not pending or last.actor_id != delivery.courier_id or last.amount != amount:
            raise ValidationError("Confirm a matching pending handover from the assigned courier.")
        if (
            order.payment_method != Order.PaymentMethod.CASH_ON_DELIVERY
            or delivery.collected != delivery.expected
            or order.payment_status != Order.PaymentStatus.PAID
            or amount is None
            or amount <= 0
            or amount != delivery.collected
        ):
            raise ValidationError("Reconcile the collection before confirming the handover.")
        delivery.remitted = amount
        delivery.settled_at = timezone.now()
    else:
        raise ValidationError("Invalid delivery transition or missing evidence.")
    delivery.save()
    if delivery.state != State.IN_TRANSIT:
        CourierLocation.objects.filter(delivery=delivery).delete()
    record(delivery, actor, action, reference, amount, reason)
    return delivery
