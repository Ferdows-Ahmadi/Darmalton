import secrets
from decimal import Decimal

from django.conf import settings
from django.db import transaction
from django.utils import timezone
from rest_framework.exceptions import ValidationError

from catalog.dispensing import purchase_requires_prescription, require_dispensing_clearance
from catalog.models import InventoryBatch, Medicine, PharmacyBranch
from operations.models import InventoryTransaction
from operations.services import record_inventory_change
from prescriptions.services import notify_order, validate_prescription_authorization

from .checkout import CheckoutChanged, delivery_quote
from .models import Cart, CustomerAddress, Order, OrderItem, OrderItemAllocation, OrderStatusHistory
from .packs import customer_pack
from .pricing import PricingChanged, cart_pricing

ALLOWED_TRANSITIONS = {
    Order.Status.PENDING: {Order.Status.CONFIRMED, Order.Status.CANCELLED, Order.Status.REJECTED},
    Order.Status.CONFIRMED: {Order.Status.PREPARING, Order.Status.CANCELLED},
    Order.Status.PREPARING: {Order.Status.READY_FOR_DELIVERY, Order.Status.CANCELLED},
    Order.Status.READY_FOR_DELIVERY: {Order.Status.OUT_FOR_DELIVERY, Order.Status.CANCELLED},
    Order.Status.OUT_FOR_DELIVERY: {Order.Status.DELIVERED},
    Order.Status.DELIVERED: set(),
    Order.Status.CANCELLED: set(),
    Order.Status.REJECTED: set(),
}


def get_or_create_cart(customer, *, lock=False):
    carts = Cart.objects.select_for_update() if lock else Cart.objects
    active = carts.filter(customer=customer, status=Cart.Status.ACTIVE).first()
    if active:
        return active
    branch = (
        PharmacyBranch.objects.filter(status=PharmacyBranch.Status.ACTIVE)
        .order_by("created_at", "id")
        .first()
    )
    if not branch:
        raise ValidationError("No active pharmacy branch is available.")
    cart, _ = carts.get_or_create(
        customer=customer, status=Cart.Status.ACTIVE, defaults={"branch": branch}
    )
    return cart


def address_snapshot(address):
    return {
        "address_id": str(address.pk),
        "label": address.label,
        "recipient_name": address.recipient_name,
        "recipient_phone": address.recipient_phone,
        "country_code": address.country_code,
        "province": address.province,
        "city": address.city,
        "district": address.district,
        "street_address": address.street_address,
        "landmark": address.landmark,
        "delivery_instructions": address.delivery_instructions,
        "latitude": str(address.latitude) if address.latitude is not None else "",
        "longitude": str(address.longitude) if address.longitude is not None else "",
    }


def _order_number():
    return f"OP-{timezone.localdate():%Y%m%d}-{secrets.token_hex(4).upper()}"


@transaction.atomic
def create_order(
    *,
    customer,
    address,
    pricing_version=None,
    checkout_version=None,
    channel="web",
    preview=False,
    replay=False,
    delivery_method="STANDARD",
    payment_method="CASH_ON_DELIVERY",
):
    address = (
        CustomerAddress.objects.select_for_update().filter(pk=address.pk, user=customer).first()
    )
    if not address:
        raise ValidationError("The selected address does not belong to this customer.")

    if replay and not preview:
        if not checkout_version:
            raise ValidationError({"checkout_version": "A reviewed checkout quote is required."})
        # All submissions of this quote lock its same owned address first.
        previous = Order.objects.filter(customer=customer, receipt_key=checkout_version).first()
        if previous is not None:
            if (
                previous.payment_method != payment_method
                or previous.delivery_method != delivery_method
                or previous.delivery_address.get("address_id") != str(address.pk)
            ):
                raise ValidationError("The request does not match the accepted checkout quote.")
            return previous

    cart = (
        Cart.objects.select_for_update()
        .select_related("branch")
        .filter(customer=customer, status=Cart.Status.ACTIVE)
        .first()
    )
    if not cart:
        raise ValidationError("Your cart is empty.")
    if cart.branch.status != PharmacyBranch.Status.ACTIVE:
        raise ValidationError("The fulfillment branch is not currently active.")

    cart_items = list(
        cart.items.select_for_update(of=("self",))
        .select_related("medicine__dosage_form", "prescription")
        .order_by("created_at", "pk")
    )
    if not cart_items:
        raise ValidationError("Your cart is empty.")

    # Deterministic exact-SKU locks coordinate with administrative promotion edits
    # and avoid opposite cart ordering causing a multi-SKU lock deadlock.
    locked_medicines = {
        medicine.pk: medicine
        for medicine in Medicine.objects.select_for_update(of=("self",))
        .select_related("dosage_form")
        .filter(pk__in=[item.medicine_id for item in cart_items])
        .order_by("pk")
    }
    for item in cart_items:
        item.medicine = locked_medicines[item.medicine_id]
    prices = cart_pricing(cart, channel=channel, items=cart_items, lock=True)

    prepared = []
    today = timezone.localdate()
    authorized_prescription = None

    for cart_item in cart_items:
        medicine = cart_item.medicine
        require_dispensing_clearance(medicine)
        if medicine.status != Medicine.Status.ACTIVE:
            raise ValidationError(f"{medicine.brand_name} is no longer available.")
        if purchase_requires_prescription(medicine) or (
            medicine.prescription_required and cart_item.prescription_id
        ):
            if not cart_item.prescription:
                raise ValidationError(f"{medicine.brand_name} requires an approved prescription.")
            validated = validate_prescription_authorization(
                prescription=cart_item.prescription,
                customer=customer,
                medicine=medicine,
                quantity=cart_item.quantity,
                lock=True,
            )
            if authorized_prescription and authorized_prescription.pk != validated.pk:
                raise ValidationError(
                    "One order cannot use more than one prescription authorization."
                )
            authorized_prescription = validated

        batches = list(
            InventoryBatch.objects.select_for_update()
            .filter(
                branch=cart.branch,
                medicine=medicine,
                is_active=True,
                quality_status=InventoryBatch.QualityStatus.APPROVED,
                expiry_date__gt=today,
                available_quantity__gt=0,
            )
            .order_by("expiry_date", "created_at")
        )
        total_available = sum(batch.available_quantity for batch in batches)
        if total_available < cart_item.quantity:
            raise ValidationError(f"Insufficient stock for {medicine.brand_name}.")

        quote = prices["quotes"][str(cart_item.pk)]
        if quote["selling_price"] is None:
            raise ValidationError(f"Price is not available for {medicine.brand_name}.")
        unit_price = Decimal(quote["selling_price"])
        line_total = unit_price * cart_item.quantity
        remaining = cart_item.quantity
        allocations = []
        for batch in batches:
            allocated = min(batch.available_quantity, remaining)
            if allocated:
                allocations.append((batch, allocated))
                remaining -= allocated
            if remaining == 0:
                break
        prepared.append((cart_item, unit_price, line_total, allocations, quote))

    snapshot = address_snapshot(address)
    payable = delivery_quote(
        address=address,
        snapshot=snapshot,
        prices=prices,
        delivery_method=delivery_method,
        payment_method=payment_method,
    )
    if preview:
        return payable
    if checkout_version is not None and checkout_version != payable["checkout_version"]:
        raise CheckoutChanged(payable)
    if (pricing_version is not None and pricing_version != prices["pricing_version"]) or (
        pricing_version is None and prices["requires_acceptance"]
    ):
        # No order, allocation or notification exists yet. The rejected request
        # contains current authority so the customer can review and confirm again.
        from .serializers import CartSerializer

        raise PricingChanged(
            CartSerializer(cart, context={"channel": channel, "cart_pricing": prices}).data
        )

    # The pre-quote clients only supported free delivery. A nonzero fee always
    # needs explicit acceptance of an address-bound checkout quote.
    if checkout_version is None and (
        Decimal(payable["delivery_fee"]) != 0
        or payment_method != "CASH_ON_DELIVERY"
        or delivery_method != "STANDARD"
    ):
        raise CheckoutChanged(payable)

    order = Order.objects.create(
        order_number=_order_number(),
        receipt_key=checkout_version if replay else None,
        delivery_method=delivery_method,
        payment_method=payment_method,
        transfer_instructions=settings.BANK_TRANSFER_INSTRUCTIONS
        if payment_method == "BANK_TRANSFER"
        else "",
        payment_status=Order.PaymentStatus.PENDING
        if payment_method == "BANK_TRANSFER"
        else Order.PaymentStatus.UNPAID,
        customer=customer,
        branch=cart.branch,
        subtotal=Decimal(payable["subtotal"]),
        delivery_fee=Decimal(payable["delivery_fee"]),
        discount_total=Decimal(payable["discount_total"]),
        grand_total=Decimal(payable["total"]),
        delivery_address=snapshot,
        prescription=authorized_prescription,
        prescription_status_snapshot=(
            authorized_prescription.status if authorized_prescription else ""
        ),
        prescription_expires_at_snapshot=(
            authorized_prescription.expires_at if authorized_prescription else None
        ),
    )

    for cart_item, unit_price, line_total, allocations, quote in prepared:
        medicine = cart_item.medicine
        pack = customer_pack(medicine)
        order_item = OrderItem.objects.create(
            order=order,
            medicine=medicine,
            medicine_name=pack["name_en"],
            strength=pack["strength"],
            dosage_form=pack["dosage_form"],
            quantity=cart_item.quantity,
            unit_price=unit_price,
            line_total=line_total,
            pricing_snapshot={
                **quote,
                "pack": pack,
                "quantity": cart_item.quantity,
                "line_total": f"{line_total:.2f}",
                "line_discount_total": (
                    f"{(Decimal(quote['regular_price']) - unit_price) * cart_item.quantity:.2f}"
                ),
                "cart_pricing_version": prices["pricing_version"],
            },
        )
        for batch, quantity in allocations:
            record_inventory_change(
                batch=batch,
                transaction_type=InventoryTransaction.TransactionType.SALE,
                direction=InventoryTransaction.Direction.DEDUCTION,
                quantity=quantity,
                actor=customer,
                order=order,
                reference=order.order_number,
                unit_cost=batch.purchase_price,
                notes=f"Allocated to {order_item.medicine_name}",
            )
            OrderItemAllocation.objects.create(
                order_item=order_item, batch=batch, quantity=quantity
            )

    OrderStatusHistory.objects.create(
        order=order,
        from_status="",
        to_status=Order.Status.PENDING,
        changed_by=customer,
        note="Order placed",
    )
    notify_order(order, placed=True)
    cart.items.all().delete()
    cart.status = Cart.Status.CONVERTED
    cart.save(update_fields=("status", "updated_at"))
    return order


@transaction.atomic
def transition_order_status(*, order, new_status, actor, note=""):
    locked = Order.objects.select_for_update().get(pk=order.pk)
    if new_status == locked.status:
        return locked
    if new_status not in ALLOWED_TRANSITIONS.get(locked.status, set()):
        raise ValidationError(f"Cannot transition order from {locked.status} to {new_status}.")
    if new_status in {Order.Status.CANCELLED, Order.Status.REJECTED}:
        release_reservations(locked, actor)
    previous = locked.status
    locked.status = new_status
    locked.save(update_fields=("status", "updated_at"))
    OrderStatusHistory.objects.create(
        order=locked,
        from_status=previous,
        to_status=new_status,
        changed_by=actor,
        note=note,
    )
    notify_order(locked)
    return locked


@transaction.atomic
def cancel_pending_order(*, order_id, customer):
    order = Order.objects.select_for_update().get(pk=order_id, customer=customer)
    if order.status == Order.Status.CANCELLED:
        return order
    if order.status != Order.Status.PENDING:
        raise ValidationError("Only a pending order can be cancelled by its customer.")
    return transition_order_status(order=order, new_status=Order.Status.CANCELLED, actor=customer)


def release_reservations(order, actor):
    # Return only quantities reserved by this checkout. Keep the exact batch
    # allocations and order lines as historical records.
    for allocation in (
        OrderItemAllocation.objects.filter(order_item__order=order)
        .select_related("batch")
        .order_by("batch_id", "id")
    ):
        record_inventory_change(
            batch=allocation.batch,
            transaction_type=InventoryTransaction.TransactionType.ADJUSTMENT,
            direction=InventoryTransaction.Direction.ADDITION,
            quantity=allocation.quantity,
            actor=actor,
            order=order,
            reference=order.order_number,
            notes="Reservation released on order cancellation or rejection.",
        )


@transaction.atomic
def confirm_bank_transfer(*, order, actor, reference):
    return record_manual_payment(order=order, actor=actor, reference=reference, bank=True)


@transaction.atomic
def record_manual_payment(*, order, actor, reference, bank=False):
    from django.db import IntegrityError
    from rest_framework.exceptions import PermissionDenied

    if not actor.has_perm("commerce.change_order"):
        raise PermissionDenied()
    if not isinstance(reference, str) or not 1 <= len(reference.strip()) <= 120:
        raise ValidationError(
            {"reference": "Enter the verified transaction or collection reference."}
        )
    reference = reference.strip()
    locked = Order.objects.select_for_update().get(pk=order.pk)
    method = Order.PaymentMethod.BANK_TRANSFER if bank else Order.PaymentMethod.CASH_ON_DELIVERY
    if not bank and locked.status != Order.Status.DELIVERED:
        raise ValidationError("Cash collection can only be recorded for a delivered order.")
    if locked.payment_method != method or locked.status in {
        Order.Status.REJECTED,
        Order.Status.CANCELLED,
    }:
        raise ValidationError("This order is not eligible for that payment confirmation.")
    if locked.payment_status == Order.PaymentStatus.PAID and locked.transfer_reference == reference:
        return locked
    if locked.payment_status != (
        Order.PaymentStatus.PENDING if bank else Order.PaymentStatus.UNPAID
    ):
        raise ValidationError("Payment for this order is already settled.")
    locked.payment_status = Order.PaymentStatus.PAID
    locked.transfer_reference = reference
    locked.payment_verified_by = actor
    locked.payment_verified_at = timezone.now()
    try:
        locked.save(
            update_fields=(
                "payment_status",
                "transfer_reference",
                "payment_verified_by",
                "payment_verified_at",
                "updated_at",
            )
        )
    except IntegrityError as e:
        raise ValidationError({"reference": "This payment reference is already recorded."}) from e
    return locked
