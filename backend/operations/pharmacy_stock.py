"""Receive genuine supplier lots through existing purchase, inspection and recall ledgers."""

import hashlib

from django.utils import timezone
from rest_framework.exceptions import NotFound, ValidationError

from catalog.dispensing_review import current_classification
from catalog.models import BatchRecall, InventoryBatch
from catalog.recalls import open_recall

from .models import StorageLocation, Supplier, Warehouse
from .pharmacy_catalogue import historic
from .services import (
    create_purchase_order,
    inspect_inventory_batch,
    receive_purchase_order,
    record_inventory_change,
    transition_purchase_order,
)


def code(prefix, value):
    digest = hashlib.sha256(value.casefold().encode()).hexdigest()
    return prefix + "-" + digest[:20].upper()


def _supplier(data):
    if "supplier_id" in data:
        entity = (
            Supplier.objects.select_for_update()
            .filter(
                pk=data["supplier_id"],
                is_active=True,
                is_verified=True,
                pharmacy_license_expires_on__gte=timezone.localdate(),
            )
            .first()
        )
        if not entity or not entity.pharmacy_license_number.strip():
            raise ValidationError(
                {"supplier_id": "Choose a supplier with a current verified license."}
            )
        return entity
    details = dict(data["supplier"])
    number = details["pharmacy_license_number"]
    if Supplier.objects.filter(pharmacy_license_number__iexact=number).exists():
        raise ValidationError(
            {"supplier": "Select the supplier already registered for this license."}
        )
    return Supplier.objects.create(
        code=code("SUP", number), is_verified=details.pop("verified"), **details
    )


def _location(data, branches):
    if "storage_location_id" in data:
        place = (
            StorageLocation.objects.select_related("warehouse")
            .select_for_update()
            .filter(
                pk=data["storage_location_id"],
                warehouse__branch_id__in=branches,
                is_active=True,
                warehouse__is_active=True,
            )
            .first()
        )
        if not place:
            raise ValidationError({"storage_location_id": "Choose an active assigned location."})
        return place

    new = data["location"]
    if new["branch_id"] not in branches:
        raise ValidationError({"location": "Choose an assigned branch."})
    name = new["warehouse_name"]
    warehouse = (
        Warehouse.objects.select_for_update()
        .filter(branch_id=new["branch_id"], name__iexact=name)
        .first()
    )
    if not warehouse:
        warehouse = Warehouse.objects.create(
            branch_id=new["branch_id"], code=code("WH", name), name=name
        )
    if not warehouse.is_active:
        raise ValidationError({"location": "Choose an active warehouse."})
    rack, shelf = new["rack"].upper(), new["shelf"].upper()
    place, _ = StorageLocation.objects.get_or_create(
        warehouse=warehouse,
        rack=rack,
        shelf=shelf,
        defaults={"code": code("LOC", f"{rack}/{shelf}")},
    )
    if not place.is_active:
        raise ValidationError({"location": "Choose an active location."})
    return place


def require_release(pack, profile):
    if (
        not profile.selling_unit
        or not pack.pack_size.strip()
        or not pack.manufacturer_id
        or (profile.kind == "medicine" and not pack.strength.strip())
    ):
        raise ValidationError(
            {"pack_size": "Confirm exact identity, strength, pack and selling unit first."}
        )
    if current_classification(pack) == "unverified":
        raise ValidationError({"classification": "Review the exact pack before releasing stock."})
    if pack.status != "ACTIVE":
        raise ValidationError({"status": "Release stock only for an active product."})


def receive(pack, profile, actor, branches, data):
    if not profile.selling_unit:
        raise ValidationError({"selling_unit": "Confirm the exact selling unit."})
    if data["quality_status"] == "APPROVED":
        require_release(pack, profile)
    location = _location(data, branches)
    branch = branches[location.warehouse.branch_id]
    if pack.batches.filter(branch=branch, batch_number__iexact=data["batch_number"]).exists():
        raise ValidationError(
            {"batch_number": "Use a new lot. Existing receipts cannot be overwritten."}
        )
    supplier = _supplier(data)
    invoice = data.get("invoice_number", "")
    order = create_purchase_order(
        supplier=supplier,
        branch=branch,
        ordered_by=actor,
        expected_delivery_on=timezone.localdate(),
        invoice_number=invoice,
        items=[
            dict(medicine=pack, quantity_ordered=data["quantity"], unit_cost=data["purchase_price"])
        ],
    )
    for status in ("SUBMITTED", "APPROVED"):
        order = transition_purchase_order(purchase_order=order, new_status=status, actor=actor)
    receive_purchase_order(
        purchase_order=order,
        actor=actor,
        invoice_number=invoice,
        receipt_items=[
            dict(
                purchase_order_item=order.items.get(),
                storage_location=location,
                quality_status="PENDING",
                **{
                    k: data[k]
                    for k in (
                        "batch_number",
                        "expiry_date",
                        "quantity",
                        "selling_price",
                        "inspection_notes",
                    )
                },
            )
        ],
    )
    lot = InventoryBatch.objects.get(
        medicine=pack, branch=branch, batch_number=data["batch_number"]
    )
    if data.get("manufactured"):
        from .models import LotDetails

        LotDetails.objects.create(batch=lot, manufactured=data["manufactured"])
    lot.received_date = timezone.localdate()
    lot.save(update_fields=["received_date", "updated_at"])
    if data["quality_status"] != "PENDING":
        inspect_inventory_batch(
            batch=lot, actor=actor, decision=data["quality_status"], notes=data["inspection_notes"]
        )
    return lot, order


def select_lot(pack, data):
    lot = next((row for row in pack.assigned_lots if row.pk == data["batch_id"]), None)
    if not lot:
        raise NotFound()
    if historic(lot):
        raise ValidationError({"batch_id": "Historical batches must remain unchanged."})
    return lot


def safety(pack, profile, actor, lot, data):
    action = data["action"]
    notes = data["notes"]
    if action in ("DAMAGE", "EXPIRY"):
        if action == "EXPIRY" and lot.expiry_date > timezone.localdate():
            raise ValidationError({"batch_id": "This lot has not expired."})
        record_inventory_change(
            batch=lot,
            actor=actor,
            transaction_type=action,
            direction="DEDUCTION",
            quantity=data["quantity"],
            notes=notes,
            unit_cost=lot.purchase_price,
            verified_by=actor,
            reference=data.get("reference", ""),
        )
        return
    if action == "RECALL":
        if BatchRecall.objects.filter(batch=lot, reference=data["reference"]).exists():
            raise ValidationError({"reference": "A recall already uses this reference."})
        open_recall(actor=actor, batch_id=lot.pk, reference=data["reference"], reason=notes)
        return
    if lot.recalled or lot.quality_status == "REJECTED":
        raise ValidationError({"batch_id": "This lot is blocked."})
    if action == "APPROVE":
        require_release(pack, profile)
        if lot.quality_inspections.filter(to_status="REJECTED").exists():
            raise ValidationError({"batch_id": "Rejected stock cannot be released."})
        if (
            lot.expiry_date <= timezone.localdate()
            or not lot.available_quantity
            or not lot.selling_price
        ):
            raise ValidationError({"batch_id": "Release requires priced, unexpired stock."})
    inspect_inventory_batch(
        batch=lot,
        actor=actor,
        notes=notes,
        decision={"APPROVE": "APPROVED", "QUARANTINE": "QUARANTINED", "REJECT": "REJECTED"}[action],
    )
