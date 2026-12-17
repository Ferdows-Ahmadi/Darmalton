"""Counter operations, sharing exact packs, movement history, and authorization with checkout."""

import hashlib
import json
from datetime import date
from decimal import Decimal
from uuid import uuid4

from django.conf import settings
from django.db import IntegrityError, connection, transaction
from django.db.models import Exists, F, OuterRef
from django.utils import timezone
from rest_framework.exceptions import NotFound, PermissionDenied, ValidationError

from accounts.models import User
from catalog.models import AutomaticPromotion, BatchRecall, InventoryBatch, Medicine, PharmacyBranch
from catalog.pricing import quote_price
from commerce.models import Order
from common.capabilities import has_pharmaceutical_authority
from payments.finance import finance_branches
from payments.models import Entry
from prescriptions.models import Prescription, PrescriptionHistory
from prescriptions.services import validate_prescription_authorization

from .delivery import Duty, duties
from .models import (
    CounterLine,
    CounterOffer,
    CounterTransaction,
    PharmacyActivity,
    StorageLocation,
    Warehouse,
)
from .pharmacy_catalogue import assignments
from .pharmacy_stock import require_release
from .services import inspect_inventory_batch, record_inventory_change

MAX_AMOUNT = Decimal("999999999999.99")


def reserve_transfer(reference):
    """Serialize reuse of bank proofs across online and in-store workflows."""
    if connection.vendor == "postgresql":
        with connection.cursor() as cursor:
            cursor.execute(
                "SELECT pg_advisory_xact_lock(hashtextextended(%s, 0))",
                ["darmalton:payment:" + reference.upper()],
            )
    if CounterTransaction.objects.filter(
        method="BANK", payment_reference__iexact=reference
    ).exists():
        raise ValidationError({"reference": "This transfer has already been recorded."})


def _bank_reference(reference):
    reference = reference.strip().upper()
    if not reference or len(reference) > 100:
        raise ValidationError({"payment_reference": "Enter a verified bank reference."})
    reserve_transfer(reference)
    if Order.objects.filter(transfer_reference__iexact=reference).exists():
        raise ValidationError({"payment_reference": "Use a new verified transfer reference."})
    return reference


def open_for_sales():
    # Independent of the online checkout gate. An absent flag is always closed.
    return getattr(settings, "COUNTER_SALES_OPEN", False) is True


def scope(actor):
    clinical = {}
    if has_pharmaceutical_authority(actor):
        try:
            clinical = assignments(actor)
        except PermissionDenied:
            pass
    finance = set()
    if actor.role == "ADMIN" and duties(actor, Duty.FINANCE).exists():
        finance = set(finance_branches(actor))
    return clinical, finance


def products():
    return Medicine.objects.select_related(
        "pharmacy_product",
        "manufacturer",
        "dosage_form",
        "current_dispensing_review",
    )


def released(pack):
    profile = getattr(pack, "pharmacy_product", None)
    if not profile:
        return False
    try:
        require_release(pack, profile)
    except ValidationError:
        return False
    return True


def eligible(branch):
    return (
        InventoryBatch.objects.filter(
            branch=branch,
            is_active=True,
            available_quantity__gt=0,
            expiry_date__gt=timezone.localdate(),
            quality_status="APPROVED",
        )
        .exclude(
            Exists(BatchRecall.objects.filter(batch_id=OuterRef("pk"), resolved_at__isnull=True))
        )
        .order_by("expiry_date", "created_at", "id")
    )


def approved_offers(branch):
    now = timezone.now()
    return AutomaticPromotion.objects.filter(
        branch=branch,
        channel="web",
        enabled=True,
        starts_at__lte=now,
        ends_at__gt=now,
        is_development_test=False,
        counteroffer__enabled=True,
        counteroffer__version=F("updated_at"),
    )


def _default_location(branch):
    place = (
        StorageLocation.objects.select_for_update()
        .filter(warehouse__branch=branch, warehouse__is_active=True, is_active=True)
        .order_by("created_at", "pk")
        .first()
    )
    if place:
        return place
    # A branch without any storage setup gets a shelf in the actual pharmacy.
    warehouse, _ = Warehouse.objects.get_or_create(
        branch=branch, code="COUNTER", defaults={"name": branch.name[:160]}
    )
    if not warehouse.is_active:
        raise ValidationError({"branch": "Select an active storage location."})
    location, _ = StorageLocation.objects.get_or_create(
        warehouse=warehouse, code="DEFAULT", defaults={"rack": "1", "shelf": "1"}
    )
    if not location.is_active:
        raise ValidationError({"branch": "The default shelf is disabled."})
    return location


def _fingerprint(data):
    return hashlib.sha256(json.dumps(data, sort_keys=True, default=str).encode()).hexdigest()


def _start(actor, branch_id, key, kind, data):
    # Serialize same-user retries before touching stock, including a retry after lost responses.
    user = User.objects.select_for_update().get(pk=actor.pk)
    if not user.is_active or user.role != actor.role:
        raise PermissionDenied()
    if kind == "REFUND":
        if branch_id not in finance_branches(user):
            raise PermissionDenied()
        branch = PharmacyBranch.objects.get(pk=branch_id)
    else:
        branch = assignments(user).get(branch_id)
        if not branch:
            raise PermissionDenied()
    digest = _fingerprint(data)
    existing = CounterTransaction.objects.filter(key=key).first()
    if existing and (
        existing.kind != kind
        or existing.actor_id != actor.pk
        or existing.branch_id != branch_id
        or existing.fingerprint != digest
    ):
        raise ValidationError({"key": "This submission was already used. Review the receipt."})
    return existing, dict(actor=actor, key=key, branch=branch, kind=kind, fingerprint=digest)


def _post(**fields):
    if fields["total"] <= 0 or fields["total"] > MAX_AMOUNT or fields["received"] > MAX_AMOUNT:
        raise ValidationError({"total": "Check the amounts."})
    kind = fields["kind"]
    try:
        with transaction.atomic():
            receipt = CounterTransaction.objects.create(
                reference={"PURCHASE": "P", "SALE": "S", "REFUND": "R"}[kind]
                + "-"
                + uuid4().hex[:16].upper(),
                **fields,
            )
    except IntegrityError as exc:
        raise ValidationError({"reference": "This payment or receipt is already posted."}) from exc
    Entry.objects.create(
        branch=receipt.branch,
        actor=receipt.actor,
        action=f"COUNTER_{kind}",
        reference=receipt.reference,
        amount=receipt.total,
        day=receipt.date,
        description=receipt.method,
    )
    return receipt


def _packs(items, sale=False):
    if not items or len(items) > 100:
        raise ValidationError({"items": "Add between one and 100 lines."})
    ids = {item["product"] for item in items}
    if sale and len(ids) != len(items):
        raise ValidationError({"quantity": "Enter each product once."})
    rows = {
        p.pk: p
        for p in products().filter(pk__in=ids).select_for_update(of=("self",)).order_by("pk")
    }
    if len(rows) != len(ids):
        raise NotFound()
    for item in items:
        profile = getattr(rows[item["product"]], "pharmacy_product", None)
        if not profile or not profile.selling_unit or item["unit"] != profile.selling_unit:
            raise ValidationError({"unit": "Choose the product's exact selling unit."})
        if type(item["quantity"]) is not int or not 1 <= item["quantity"] <= 1_000_000:
            raise ValidationError({"quantity": "Enter a positive quantity."})
    return rows


def _receive(line, pack, actor, *, no_expiry=False):
    doc = line.transaction
    profile = pack.pharmacy_product
    if no_expiry:
        if profile.kind != "other" or line.expiry_date:
            raise ValidationError({"expiry_date": "Confirm whether the item expires."})
        # Existing stock requires a date. Only an explicitly non-expiring non-medicine
        # uses this sentinel; it is never displayed as a printed expiration date.
        line.expiry_date = date.max
    elif line.expiry_date == date.max:
        raise ValidationError({"expiry_date": "Use the printed expiry date."})
    if profile.kind == "other" and not line.batch_number:
        line.batch_number = "INT-" + line.pk.hex.upper()
    if not line.expiry_date or not line.batch_number:
        return
    if line.unit != profile.selling_unit:
        raise ValidationError({"unit": "The selling unit has changed."})
    sale_price = pack.list_price or Decimal(0)
    lot = (
        InventoryBatch.objects.select_for_update()
        .filter(medicine=pack, branch=doc.branch, batch_number__iexact=line.batch_number)
        .first()
    )
    release = bool(line.expiry_date > timezone.localdate() and sale_price > 0 and released(pack))
    if lot:
        # No blending of different prices, suppliers, quarantine states or expiry dates.
        if (
            not release
            or not lot.is_active
            or lot.quality_status != "APPROVED"
            or lot.expiry_date != line.expiry_date
            or lot.purchase_price != line.unit_cost
            or lot.selling_price != sale_price
            or (lot.source_supplier or "") != doc.supplier
            or lot.available_quantity is None
            or lot.available_quantity + line.quantity > 2147483647
            or BatchRecall.objects.filter(batch=lot, resolved_at__isnull=True).exists()
        ):
            raise ValidationError(
                {"batch_number": "This batch differs or is on hold. Check it before receiving."}
            )
    else:
        lot = InventoryBatch.objects.create(
            branch=doc.branch,
            medicine=pack,
            batch_number=line.batch_number,
            expiry_date=line.expiry_date,
            purchase_price=line.unit_cost,
            selling_price=sale_price,
            quality_status="PENDING",
            is_active=False,
            storage_location=_default_location(doc.branch),
            source_supplier=doc.supplier,
            received_date=doc.date,
        )
        if release:
            inspect_inventory_batch(
                batch=lot, decision="APPROVED", actor=actor, notes=doc.reference
            )
        elif line.expiry_date <= timezone.localdate():
            inspect_inventory_batch(
                batch=lot, decision="QUARANTINED", actor=actor, notes=doc.reference
            )
    line.movement = record_inventory_change(
        batch=lot,
        transaction_type="PURCHASE",
        direction="ADDITION",
        quantity=line.quantity,
        actor=actor,
        unit_cost=line.unit_cost,
        reference=doc.reference,
        verified_by=actor if release else None,
    )
    PharmacyActivity.objects.create(
        medicine=pack,
        actor=actor,
        batch=lot,
        action="PURCHASE",
        notes=doc.reference,
        changes={"quantity": line.quantity, "released": release},
    )


@transaction.atomic
def purchase(
    *,
    actor,
    branch_id,
    key,
    items,
    purchased_on=None,
    supplier="",
    invoice="",
    notes="",
    method="CASH",
):
    existing, fields = _start(
        actor, branch_id, key, "PURCHASE", [items, purchased_on, supplier, invoice, notes, method]
    )
    if existing:
        return existing
    day = purchased_on or timezone.localdate()
    if day > timezone.localdate() or method not in ("CASH", "CREDIT"):
        raise ValidationError({"purchased_on": "Check the purchase date and payment status."})
    rows = _packs(items)
    if any(i["unit_cost"] <= 0 or i["unit_cost"] != round(i["unit_cost"], 2) for i in items):
        raise ValidationError({"unit_cost": "Enter the purchase cost per selling unit."})
    total = sum(i["quantity"] * i["unit_cost"] for i in items)
    doc = _post(
        **fields,
        date=day,
        supplier=supplier,
        invoice=invoice,
        notes=notes,
        method=method,
        total=total,
        subtotal=total,
        cost=total,
        received=total if method == "CASH" else 0,
    )
    for item in items:
        pack = rows[item["product"]]
        line = CounterLine(
            transaction=doc,
            medicine=pack,
            name=str(pack),
            unit=item["unit"],
            quantity=item["quantity"],
            unit_price=item["unit_cost"],
            unit_cost=item["unit_cost"],
            amount=item["unit_cost"] * item["quantity"],
            expiry_date=item.get("expiry_date"),
            batch_number=item.get("batch_number", "").strip(),
        )
        _receive(line, pack, actor, no_expiry=item.get("no_expiry", False))
        line.save()
    return doc


@transaction.atomic
def finish_receipt(*, actor, line_id, batch_number, expiry_date):
    line = (
        CounterLine.objects.select_for_update(of=("self",))
        .select_related("transaction")
        .filter(
            pk=line_id, transaction__branch_id__in=assignments(actor), transaction__kind="PURCHASE"
        )
        .first()
    )
    if not line:
        raise NotFound()
    if (line.batch_number and line.batch_number != batch_number) or (
        line.expiry_date and line.expiry_date != expiry_date
    ):
        raise ValidationError({"batch_number": "Do not replace the original batch or expiry."})
    if not line.movement_id:
        pack = products().select_for_update(of=("self",)).get(pk=line.medicine_id)
        line.batch_number = batch_number
        line.expiry_date = expiry_date
        _receive(line, pack, actor)
        line.save(update_fields=["batch_number", "expiry_date", "movement", "updated_at"])
    return line.transaction


def _rx_check(prescription, customer, pack, qty):
    if not customer or not prescription:
        raise ValidationError(
            {"prescription": "Select an approved prescription for this customer."}
        )
    try:
        validate_prescription_authorization(
            prescription=prescription, customer=customer, medicine=pack, quantity=qty, lock=True
        )
    except ValidationError as exc:
        raise ValidationError(
            {"prescription": "Check pack, customer, quantity and prescription validity."}
        ) from exc


@transaction.atomic
def sale(
    *,
    actor,
    branch_id,
    key,
    items,
    method="CASH",
    received=None,
    payment_reference="",
    customer_id=None,
    prescription_id=None,
):
    existing, fields = _start(
        actor,
        branch_id,
        key,
        "SALE",
        [items, method, received, payment_reference, customer_id, prescription_id],
    )
    if existing:
        return existing
    if not open_for_sales():
        raise PermissionDenied("Walk-in sales are closed.")
    if method not in ("CASH", "BANK"):
        raise ValidationError({"method": "Choose a payment method."})
    if method == "BANK":
        if not duties(actor, Duty.FINANCE).filter(branch_id=branch_id).exists():
            raise PermissionDenied()
        payment_reference = _bank_reference(payment_reference)
    elif payment_reference:
        raise ValidationError({"payment_reference": "Cash sales have no bank reference."})
    rows = _packs(items, sale=True)
    customer = None
    if customer_id:
        customer = User.objects.filter(pk=customer_id, is_active=True, role="CUSTOMER").first()
        if not customer:
            raise ValidationError({"customer": "Select an active customer."})
    rx = any(pack.prescription_required for pack in rows.values())
    if prescription_id and not rx:
        raise ValidationError({"prescription": "This sale does not need a prescription."})
    prescription = (
        Prescription.objects.filter(pk=prescription_id, customer=customer).first()
        if rx and customer
        else None
    )
    branch = fields["branch"]
    allocations = []
    subtotal = total = cost = Decimal("0.00")
    for item in items:
        pack = rows[item["product"]]
        qty = item["quantity"]
        if not released(pack):
            raise ValidationError({"product": "This pack needs pharmacist verification."})
        if pack.prescription_required:
            _rx_check(prescription, customer, pack, qty)
        lots = list(eligible(branch).select_for_update().filter(medicine=pack))
        if sum(lot.available_quantity for lot in lots) < qty:
            raise ValidationError({"stock": "There is not enough eligible stock."})
        price = regular = lots[0].selling_price
        offer_id = item.get("offer")
        if offer_id:
            if (
                not approved_offers(branch)
                .select_for_update()
                .filter(pk=offer_id, medicine=pack)
                .exists()
            ):
                raise ValidationError({"offer": "Review the current discount."})
            quote = quote_price(pack, branch=branch, channel="web", quantity=qty, lock=True)
            if quote["promotion_id"] != str(offer_id) or quote["regular_price"] != f"{regular:.2f}":
                raise ValidationError({"offer": "Discount not available for this pack."})
            price = Decimal(quote["selling_price"])
        if price <= 0 or price != item["expected_price"]:
            raise ValidationError({"price": "The price changed. Recheck the basket."})
        subtotal += regular * qty
        total += price * qty
        for lot in lots:
            used = min(qty, lot.available_quantity)
            cost += lot.purchase_price * used
            allocations.append((pack, item, lot, used, price, regular))
            qty -= used
            if qty == 0:
                break
    if method == "BANK" or received is None:
        received = total
    if received < total:
        raise ValidationError({"received": "Cash received is less than the sale total."})
    doc = _post(
        **fields,
        date=timezone.localdate(),
        customer=customer,
        prescription=prescription,
        method=method,
        payment_reference=payment_reference,
        subtotal=subtotal,
        discount=subtotal - total,
        total=total,
        cost=cost,
        received=received,
        change=received - total,
    )
    for pack, item, lot, qty, price, regular in allocations:
        movement = record_inventory_change(
            batch=lot,
            transaction_type="SALE",
            direction="DEDUCTION",
            quantity=qty,
            actor=actor,
            reference=doc.reference,
            unit_cost=lot.purchase_price,
            verified_by=actor,
        )
        CounterLine.objects.create(
            transaction=doc,
            medicine=pack,
            name=str(pack),
            unit=item["unit"],
            quantity=qty,
            unit_cost=lot.purchase_price,
            unit_price=price,
            amount=price * qty,
            discount=(regular - price) * qty,
            promotion_id=item.get("offer"),
            movement=movement,
            batch_number=lot.batch_number,
            expiry_date=lot.expiry_date,
        )
    if prescription:
        PrescriptionHistory.objects.create(
            prescription=prescription,
            actor=actor,
            from_status="APPROVED",
            to_status="APPROVED",
            action="counter_dispensed",
            internal_staff_note=doc.reference,
        )
    return doc


@transaction.atomic
def refund(*, actor, branch_id, key, original_id, notes, payment_reference=""):
    existing, fields = _start(
        actor, branch_id, key, "REFUND", [original_id, notes, payment_reference]
    )
    if existing:
        return existing
    if not open_for_sales():
        raise PermissionDenied("Walk-in refunds are closed.")
    original = (
        CounterTransaction.objects.select_for_update()
        .filter(pk=original_id, branch_id=branch_id, kind="SALE")
        .first()
    )
    if not original:
        raise NotFound()
    if hasattr(original, "refund"):
        raise ValidationError({"original": "This receipt was already refunded."})
    if original.method == "BANK":
        payment_reference = _bank_reference(payment_reference)
    if not notes.strip() or (original.method == "BANK" and not payment_reference.strip()):
        raise ValidationError(
            {"notes": "Record the return reason and bank refund reference if applicable."}
        )
    doc = _post(
        **fields,
        date=timezone.localdate(),
        original=original,
        customer=original.customer,
        method=original.method,
        total=original.total,
        subtotal=original.subtotal,
        discount=original.discount,
        cost=original.cost,
        received=original.total,
        notes=notes,
        payment_reference=payment_reference,
    )
    # Retain provenance in a separate lot. No addition to the original saleable batch.
    for line in original.lines.select_related("movement__batch").all():
        source = line.movement.batch
        lot = InventoryBatch.objects.create(
            branch_id=branch_id,
            medicine_id=line.medicine_id,
            batch_number="RETURN-" + line.pk.hex.upper(),
            quality_status="QUARANTINED",
            is_active=False,
            expiry_date=line.expiry_date,
            selling_price=line.unit_price,
            purchase_price=line.unit_cost,
            received_date=doc.date,
            storage_location=source.storage_location,
            inspection_notes=doc.reference,
            source_inventory={"returned_lot": str(source.pk)},
        )
        movement = record_inventory_change(
            batch=lot,
            transaction_type="CUSTOMER_RETURN",
            direction="ADDITION",
            quantity=line.quantity,
            actor=actor,
            reference=doc.reference,
            unit_cost=line.unit_cost,
        )
        CounterLine.objects.create(
            transaction=doc,
            medicine_id=line.medicine_id,
            name=line.name,
            unit=line.unit,
            quantity=line.quantity,
            unit_price=line.unit_price,
            unit_cost=line.unit_cost,
            amount=line.amount,
            discount=line.discount,
            promotion_id=line.promotion_id,
            batch_number=line.batch_number,
            expiry_date=line.expiry_date,
            movement=movement,
        )
    return doc


@transaction.atomic
def extend_offer(*, actor, offer_id, branch_id, enabled, version):
    if branch_id not in finance_branches(actor):
        raise PermissionDenied()
    promo = (
        AutomaticPromotion.objects.select_for_update()
        .filter(pk=offer_id, branch_id=branch_id, channel="web", is_development_test=False)
        .first()
    )
    if not promo:
        raise NotFound()
    if promo.updated_at != version:
        raise ValidationError({"offer": "The discount has changed."})
    CounterOffer.objects.update_or_create(
        promotion=promo, defaults={"version": version, "actor": actor, "enabled": enabled}
    )
    Entry.objects.create(
        branch_id=branch_id,
        actor=actor,
        action="COUNTER_OFFER",
        reference=uuid4().hex,
        description=f"{promo.pk} {enabled}",
    )
