"""Small product form. A pending identity is private until an explicit clinical decision."""

from decimal import Decimal
from hashlib import sha256
from uuid import uuid4

from django.core.exceptions import ValidationError as InvalidModel
from django.db import IntegrityError, connection, transaction
from django.db.models import Q
from rest_framework import serializers
from rest_framework.exceptions import NotFound, PermissionDenied, ValidationError

from operations.models import PharmacyActivity
from operations.pharmacy_catalogue import catalogue, historic, saleable, version
from operations.pharmacy_workflow import _reference, save_product
from operations.services import verify_inventory_count

from . import working_catalogue as work
from .dispensing_review import current_classification
from .models import CatalogueProposal, Medicine
from .supplier import norm
from .unified import TYPES, fields_for, gallery, permitted, signature


class ProductInput(serializers.Serializer):
    action = serializers.ChoiceField(
        choices=("save", "archive", "restore", "stock", "refresh"), default="save"
    )
    key = serializers.UUIDField(required=False)
    signature = serializers.CharField(required=False, max_length=64)
    branch = serializers.UUIDField(required=False, allow_null=True)
    fields = serializers.DictField(required=False)
    product_type = serializers.ChoiceField(choices=TYPES, required=False)
    classification = serializers.ChoiceField(
        choices=("prescription", "non_prescription", "unverified"), required=False
    )
    verify = serializers.BooleanField(required=False, default=False)
    evidence = serializers.CharField(required=False, allow_blank=True, max_length=300)
    quantity = serializers.IntegerField(min_value=0, max_value=10000000, default=0)
    batch_number = serializers.CharField(max_length=100, allow_blank=True, default="")
    expiry_date = serializers.DateField(required=False, allow_null=True)
    batch_id = serializers.UUIDField(required=False)
    operation = serializers.ChoiceField(
        required=False,
        choices=("COUNT", "APPROVE", "DAMAGE", "EXPIRY", "RECALL", "QUARANTINE", "REJECT"),
    )
    reserved = serializers.IntegerField(required=False, min_value=0)
    notes = serializers.CharField(required=False, max_length=460)
    reference = serializers.CharField(required=False, max_length=100, allow_blank=True)


def identity(fields):
    return tuple(
        norm(fields.get(key))
        for key in ("brand_name", "strength", "pack_size", "manufacturer", "dosage_form")
    )


def reject_duplicate(fields, proposal):
    name = identity(fields)
    barcode = norm(fields.get("barcode"))
    if not name[0]:
        raise ValidationError({"brand_name": "Enter the product name."})
    candidates = CatalogueProposal.objects.exclude(pk=proposal.pk).values_list("fields", flat=True)
    packs = Medicine.objects.exclude(pk=proposal.medicine_id).values(
        "barcode", "brand_name", "strength", "pack_size", "manufacturer__name", "dosage_form__name"
    )

    def check(other):
        if barcode and norm(other.get("barcode")) == barcode:
            raise ValidationError({"barcode": "This barcode is in use."})
        if name == identity(other) or (
            not any(name[1:]) and name[0] == norm(other.get("brand_name"))
        ):
            raise ValidationError({"duplicate": "A matching product exists. Open it to edit."})

    for row in candidates:
        check(row)
    for row in packs:
        check(
            {
                **row,
                "manufacturer": row["manufacturer__name"],
                "dosage_form": row["dosage_form__name"],
            }
        )


def lock_item(actor, key, branch, token):
    branches = permitted(actor, branch)
    row = (
        CatalogueProposal.objects.select_for_update().filter(Q(pk=key) | Q(medicine_id=key)).first()
    )
    pack = None
    if not row or row.medicine_id:
        mid = row.medicine_id if row else key
        if not Medicine.objects.select_for_update().filter(pk=mid).exists():
            raise NotFound()
        pack = catalogue(branches, lock=True).get(pk=mid)
    if token != signature(pack, row):
        raise ValidationError({"signature": "The product changed. Reload it before saving."})
    if not row:
        row = work.sync(actor, pack.sku)
    row.medicine = pack
    row.last_action = (
        row.decisions.order_by("-created_at", "-pk").values_list("action", flat=True).first()
    )
    return row, pack, branches


def stock(actor, pack, branches, data):
    if not pack or not branches:
        raise PermissionDenied()
    lot = next((b for b in pack.assigned_lots if b.pk == data.get("batch_id")), None)
    if not lot or historic(lot) or not data.get("notes") or not data.get("operation"):
        raise ValidationError({"notes": "Select an editable batch and enter a reason."})
    action = data["operation"]
    if action == "COUNT":
        if "reserved" not in data or lot.available_quantity is None or lot.recalled:
            raise ValidationError({"quantity": "Recheck the reservations and batch."})
        verify_inventory_count(
            batch=lot,
            actor=actor,
            physical_quantity=data["quantity"],
            notes=data["notes"],
            expected_reserved_quantity=data["reserved"],
            expected_available_quantity=lot.available_quantity,
        )
    else:
        if action == "APPROVE" and not lot.selling_price and pack.list_price:
            lot.selling_price = pack.list_price
            lot.save(update_fields=("selling_price",))
        payload = dict(version=version(pack), action=action, batch_id=lot.pk, notes=data["notes"])
        if action in ("DAMAGE", "EXPIRY"):
            payload["quantity"] = data["quantity"]
        if action == "RECALL":
            payload["reference"] = data.get("reference", "")
        # The legacy safety service checks a signature across *all* assigned branches.
        payload["version"] = version(catalogue(work.access(actor), lock=True).get(pk=pack.pk))
        save_product(actor=actor, operation="safety", payload=payload, pack_id=pack.pk)


def apply_nonclinical(row, pack, actor, branches, fields):
    """No reclassification for plain description, category or price edits."""
    if not branches or not pack or pack.status != "ACTIVE":
        return
    if row.base != work.fingerprint(pack):
        raise ValidationError({"signature": "The listed product changed. Recheck its details."})
    changes = {}
    for name in ("description", "description_dari", "description_pashto", "storage_instructions"):
        if name in fields and fields[name] != getattr(pack, name):
            changes[name] = getattr(pack, name)
            setattr(pack, name, fields[name])
    if fields.get("category") and fields["category"] != getattr(pack.category, "name", ""):
        changes["category"] = str(pack.category_id)
        pack.category = _reference("category", {"category_name": fields["category"]})
    if fields.get("selling_price") and Decimal(fields["selling_price"]) != pack.list_price:
        value = Decimal(fields["selling_price"])
        if value <= 0:
            raise ValidationError({"selling_price": "Use a positive price for a listed product."})
        changes["list_price"] = str(pack.list_price)
        pack.list_price = value
        for lot in catalogue(branches, lock=True).get(pk=pack.pk).assigned_lots:
            if saleable(lot):
                changes[str(lot.pk)] = str(lot.selling_price)
                lot.selling_price = value
                lot.save(update_fields=("selling_price", "updated_at"))
    if changes:
        work.scope(pack, branches)
        pack.save(
            update_fields=[
                k
                for k in changes
                if k
                in (
                    "list_price",
                    "category",
                    "description",
                    "description_dari",
                    "description_pashto",
                    "storage_instructions",
                )
            ]
        )
        PharmacyActivity.objects.create(medicine=pack, actor=actor, action="EDIT", changes=changes)
        row.base = work.fingerprint(pack)


def lock_product_writes():
    if connection.vendor == "postgresql":
        # Serialize identity checks even when two employees create the same new pack at once.
        with connection.cursor() as cursor:
            cursor.execute("SELECT pg_advisory_xact_lock(%s)", [710183922])


def update(actor, key, data, photos, files):
    rights = work.access(actor)
    lock_product_writes()
    branch = data.get("branch")
    if key:
        row, pack, branches = lock_item(actor, key, branch, data.get("signature"))
    else:
        if data["action"] != "save":
            raise ValidationError("Select a product first.")
        branches = permitted(actor, branch)
        seed = f"{actor.pk}:{data.get('key') or uuid4()}"
        sku = "PH-" + sha256(seed.encode()).hexdigest()[:24].upper()
        existing = CatalogueProposal.objects.filter(sku=sku).first()
        if existing:
            return existing
        row = work.new(actor, sku, {})
        row.last_action = "CREATE"
        pack = None
    if data["action"] == "stock":
        was_current = bool(pack and row.base == work.fingerprint(pack))
        stock(actor, pack, branches, data)
        if was_current:
            # A safety decision updates the profile timestamp. Retain any private edits.
            pack.refresh_from_db()
            row.base = work.fingerprint(pack)
            row.save(update_fields=("base", "updated_at"))
        return row
    if data["action"] in ("archive", "restore", "refresh"):
        if data["action"] == "refresh":
            work.scope(pack, rights)
        if data["action"] == "restore" and pack and not row.archived:
            # Legacy inactive packs can predate the private proposal.
            if pack.status == "INACTIVE" and not row.pending:
                work.scope(pack, rights)
                row.archived = True
        if data["action"] == "archive" and pack and row.base != work.fingerprint(pack):
            # The lock covers the current pack. Preserve the pending data, even on archive.
            row.base = work.fingerprint(pack)
        work.change(row, actor, rights, data["action"], {}, files)
        return row
    if row.archived:
        raise ValidationError({"inactive": "Restore this item before editing."})
    prior = fields_for(pack, row)
    changed = work.validated_fields(data.get("fields", {}))
    if ("purchase_cost" in changed or data["quantity"]) and not branches:
        raise PermissionDenied()
    fields = {**prior, **changed}
    product_type = (
        data.get("product_type") or fields.get("product_type") or fields.get("kind") or "medicine"
    )
    fields["product_type"] = product_type
    fields["kind"] = "other" if product_type not in ("medicine", "supplement") else "medicine"
    if fields["kind"] == "other" and not fields.get("dosage_form"):
        fields["dosage_form"] = "Other"
    if not fields.get("brand_name"):
        raise ValidationError({"brand_name": "Enter the name."})
    if (
        not key
        or identity(fields) != identity(prior)
        or norm(fields.get("barcode")) != norm(prior.get("barcode"))
    ):
        reject_duplicate(fields, row)
    if branches:
        for field in ("manufacturer", "category"):
            if fields.get(field) and fields[field] != prior.get(field):
                fields[field] = _reference(field, {field + "_name": fields[field]}).name
    old = {"fields": row.fields, "photos": row.photos}
    if pack and not row.pending:
        row.base = work.fingerprint(pack)
    if data.get("classification"):
        fields["requested_rx"] = data["classification"]
    row.fields = fields
    row.photos = gallery(pack, row)
    for photo in reversed(photos):
        work.add_photo(row, actor, photo)
        row.photos.insert(0, row.photos.pop())
    if data["verify"]:
        if not rights:
            raise PermissionDenied()
        if not data.get("evidence") or data.get("classification") not in (
            "non_prescription",
            "prescription",
        ):
            raise ValidationError(
                {"classification": "Confirm the exact item and its prescription status."}
            )
        if pack and pack.status == "ACTIVE":
            apply_nonclinical(row, pack, actor, rights, changed)
        work.change(
            row,
            actor,
            rights,
            "publish",
            {"notes": data["evidence"], "classification": data["classification"], "verified": True},
            files,
        )
        pack = row.medicine
    else:
        if pack and pack.status == "ACTIVE" and rights:
            live = work.product_fields(pack)
            # Do not publish pending identity changes or silently apply prior proposals.
            if (
                not row.pending
                and all(
                    fields.get(k, "") == v
                    for k, v in live.items()
                    if k
                    not in (
                        "description",
                        "description_dari",
                        "description_pashto",
                        "storage_instructions",
                        "category",
                        "selling_price",
                    )
                )
                and not photos
            ):
                apply_nonclinical(row, pack, actor, rights, changed)
        complete = all(fields.get(k) for k in work.REQUIRED)
        unresolved = row.source_id and row.source.scope == "new" and not fields.get("resolution")
        if rights and not pack and complete and not unresolved:
            # A private operational identity enables purchasing, but never enables dispensing.
            work.change(
                row, actor, rights, "convert", {"notes": "Internal product registration"}, files
            )
            pack = row.medicine
        elif (
            rights
            and not unresolved
            and complete
            and pack
            and pack.status == "DRAFT"
            and not pack.batches.exists()
        ):
            work.scope(pack, rights)
            if row.base != work.fingerprint(pack):
                raise ValidationError({"signature": "Recheck the saved pack before editing."})
            pack, _ = work.attributes(row, pack, publishing=False)
            row.medicine = pack
            row.base = work.fingerprint(pack)
        row.pending = bool(
            not pack
            or pack.status != "ACTIVE"
            or photos
            or set(row.photos) != {f"live:{pic.pk}" for pic in pack.images.all()}
            or any(fields.get(k, "") != v for k, v in work.product_fields(pack).items())
            or (
                fields.get("requested_rx")
                and fields["requested_rx"] != current_classification(pack)
            )
        )
        work.log(row, actor, "SAVE", changes=old)
    if data["quantity"]:
        from operations.counter import purchase

        if not pack or not fields.get("selling_unit") or not fields.get("purchase_cost"):
            raise ValidationError(
                {"quantity": "Confirm the pack, selling unit and purchase price to receive stock."}
            )
        if not data.get("key") or len(branches) != 1:
            raise ValidationError({"branch": "Select one branch and retry."})
        profile = getattr(pack, "pharmacy_product", None)
        if (
            not profile
            or profile.selling_unit != fields["selling_unit"]
            or identity(work.product_fields(pack)) != identity(fields)
        ):
            raise ValidationError({"quantity": "Verify the pack and unit before receiving stock."})
        purchase(
            actor=actor,
            branch_id=next(iter(branches)),
            key=data["key"],
            items=[
                dict(
                    product=pack.pk,
                    quantity=data["quantity"],
                    unit=fields["selling_unit"],
                    unit_cost=Decimal(fields["purchase_cost"]),
                    batch_number=data["batch_number"],
                    expiry_date=data.get("expiry_date"),
                )
            ],
        )
    return row


def submit(actor, key, payload, photos):
    serializer = ProductInput(data=payload)
    serializer.is_valid(raise_exception=True)
    files = []
    try:
        with transaction.atomic():
            row = update(actor, key, serializer.validated_data, photos, files)
            return row.medicine_id or row.pk
    except Exception as exc:
        for stored in files:
            stored.storage.delete(stored.name)
        if isinstance(exc, InvalidModel):
            raise ValidationError(getattr(exc, "message_dict", exc.messages)) from exc
        if isinstance(exc, IntegrityError):
            raise ValidationError({"duplicate": "A matching product already exists."}) from exc
        raise
