"""Atomic pharmacist writes shared by JSON and multipart staff endpoints."""

import json
from io import BytesIO
from uuid import uuid4

from django.core.exceptions import ValidationError as ModelValidationError
from django.core.files.base import ContentFile
from django.db import IntegrityError, transaction
from django.utils import timezone
from django.utils.text import slugify
from PIL import Image, ImageOps
from rest_framework.exceptions import NotFound, PermissionDenied, ValidationError

from catalog.dispensing_review import classify_workbook_pack, current_classification, review_token
from catalog.models import Category, DosageForm, Medicine, MedicineImage
from catalog.retail_media import illustration_identity
from catalog.serializers import MedicineImageSerializer

from .models import PharmacyActivity, PharmacyProduct
from .pharmacy_catalogue import (
    PRODUCT_FIELDS,
    REFERENCES,
    assignments,
    batch_data,
    catalogue,
    saleable,
    version,
)
from .pharmacy_inputs import PricesForm, ProductForm, SafetyForm, StockForm
from .pharmacy_stock import code, receive, safety, select_lot


def _reference(key, data):
    model = REFERENCES[key]
    if key + "_id" in data:
        obj = model.objects.select_for_update().filter(pk=data[key + "_id"]).first()
    else:
        name = data[key + "_name"]
        obj = model.objects.select_for_update().filter(name__iexact=name).first()
        if not obj:
            fields = {"name": name}
            if model is Category:
                fields["slug"] = slugify(name) or code("CAT", name).lower()
            elif model is DosageForm:
                fields["code"] = code("FORM", name)
            obj = model.objects.create(**fields)
    if not obj or getattr(obj, "status", "ACTIVE") != "ACTIVE":
        raise ValidationError({key: "Choose an active reference."})
    return obj


def _profile(pack, data):
    profile, created = PharmacyProduct.objects.get_or_create(
        medicine=pack,
        defaults={"kind": data.get("kind", "medicine")},
    )
    if not created and data.get("kind", profile.kind) != profile.kind:
        raise ValidationError({"kind": "Product type cannot be changed."})
    if "selling_unit" in data:
        if profile.selling_unit and profile.selling_unit != data["selling_unit"]:
            raise ValidationError({"selling_unit": "Use a new SKU for a different selling unit."})
        profile.selling_unit = data["selling_unit"]
    profile.save()
    pack.pharmacy_product = profile
    return profile


def _lock(pack_id, data, branches):
    # Refresh related rows after any concurrent writer finishes, before checking the token.
    if not Medicine.objects.select_for_update().filter(pk=pack_id).first():
        raise NotFound()
    pack = catalogue(branches, lock=True).get(pk=pack_id)
    if version(pack) != data.get("version"):
        raise ValidationError({"version": "This record changed. Reload and review before saving."})
    return pack


def _snapshot(pack):
    profile = getattr(pack, "pharmacy_product", None)
    return {
        **{field: getattr(pack, field) for field in PRODUCT_FIELDS},
        **{key + "_id": getattr(pack, key + "_id") for key in REFERENCES},
        "sku": pack.sku,
        "selling_price": pack.list_price,
        "review_id": pack.current_dispensing_review_id,
        "selling_unit": getattr(profile, "selling_unit", ""),
        "photo_id": getattr(profile, "photo_id", None),
        "kind": getattr(profile, "kind", "medicine"),
    }


def _change_product(pack, data, actor, *, creating):
    previous = _snapshot(pack)
    if creating:
        required = {
            "kind",
            "brand_name",
            "pack_size",
            "selling_unit",
            "selling_price",
            "classification",
        }
        missing = required.difference(data)
        missing.update(
            key for key in REFERENCES if key + "_id" not in data and key + "_name" not in data
        )
        if data.get("kind") == "medicine" and not data.get("strength"):
            missing.add("strength")
        if missing:
            raise ValidationError({key: "Required for a new product." for key in missing})
        pack.sku = (data.get("sku") or f"PH-{uuid4().hex[:16]}").upper()
        if Medicine.objects.filter(sku__iexact=pack.sku).exists():
            raise ValidationError({"sku": "Choose an unused SKU."})
    elif data.get("kind", previous["kind"]) != previous["kind"]:
        raise ValidationError({"kind": "Product type cannot be changed."})
    elif data.get("sku", pack.sku) != pack.sku:
        raise ValidationError({"sku": "The SKU cannot be changed."})

    current = "unverified" if creating else current_classification(pack)
    identity = None if creating else review_token(pack)
    for key in PRODUCT_FIELDS:
        if key in data:
            setattr(pack, key, data[key])
    for key in REFERENCES:
        if key + "_id" in data or key + "_name" in data:
            setattr(pack, key, _reference(key, data))
    if "selling_price" in data:
        pack.list_price = data["selling_price"]

    changed = creating or identity != review_token(pack)
    requested = data.get("classification", current)
    if changed:
        if not creating and pack.batches.exists():
            for key in ("brand_name", "strength", "pack_size", "manufacturer_id", "dosage_form_id"):
                if previous[key] and previous[key] != getattr(pack, key):
                    raise ValidationError(
                        {key: "Preserve this stocked pack. Register a separate SKU."}
                    )
        if (
            Medicine.objects.filter(
                brand_name__iexact=pack.brand_name,
                manufacturer_id=pack.manufacturer_id,
                dosage_form_id=pack.dosage_form_id,
                strength__iexact=pack.strength,
                pack_size__iexact=pack.pack_size,
            )
            .exclude(pk=pack.pk)
            .exists()
        ):
            raise ValidationError({"brand_name": "This pack already exists. Use Add Stock."})
        if not creating and current != "unverified" and "classification" not in data:
            raise ValidationError(
                {"classification": "Review the current pack before changing identity."}
            )
    review = changed or current != requested or bool(data.get("evidence"))
    if review and (not data.get("evidence") or "classification" not in data):
        raise ValidationError(
            {"evidence": "Confirm the classification and local evidence or review reason."}
        )
    if creating:
        pack.full_clean()
        pack.save()
    else:
        fields = [key for key in PRODUCT_FIELDS if key in data]
        fields.extend(key for key in REFERENCES if key + "_id" in data or key + "_name" in data)
        if "selling_price" in data:
            fields.append("list_price")
        # A price/description edit alone does not invalidate an exact owner stock attestation.
        if changed or previous["status"] != pack.status:
            fields.append("updated_at")
        pack.save(update_fields=fields)

    profile = _profile(pack, data)
    if review:
        pack = classify_workbook_pack(
            actor=actor,
            medicine_id=pack.pk,
            classification=requested,
            evidence=data["evidence"],
            token=review_token(pack),
        )
    return pack, profile


def _update_price(pack, price):
    pack.list_price = price
    pack.save(update_fields=["list_price"])


def _photo(pack, profile, upload, files):
    content_type = upload.content_type
    form = MedicineImageSerializer(
        data={
            "medicine_id": pack.pk,
            "is_primary": True,
            "image": upload,
            "alt_text": pack.brand_name,
        }
    )
    form.is_valid(raise_exception=True)
    # Normalize orientation, remove EXIF/GPS metadata, and never store user-supplied filenames.
    upload.seek(0)
    output = BytesIO()
    try:
        with Image.open(upload) as image:
            expected = {"image/jpeg": "JPEG", "image/png": "PNG", "image/webp": "WEBP"}
            if image.format != expected.get(content_type) or getattr(image, "is_animated", False):
                raise ValidationError(
                    {"photo": "Use one static photograph with matching image type."}
                )
            still = ImageOps.exif_transpose(image).convert("RGBA")
            still.thumbnail((2400, 2400), Image.Resampling.LANCZOS)
            still.save(output, format="WEBP", quality=92)
    except (Image.DecompressionBombError, OSError, ValueError) as exc:
        raise ValidationError({"photo": "Unable to decode the photograph."}) from exc
    photo = MedicineImage(medicine=pack, is_primary=True, alt_text=pack.brand_name)
    photo.image.save(f"{uuid4().hex}.webp", ContentFile(output.getvalue()), save=False)
    files.append(photo.image)
    photo.save()
    profile.photo, profile.photo_identity, profile.photo_file = (
        photo,
        illustration_identity(pack),
        photo.image.name,
    )
    profile.save()


def _save(actor, operation, pack_id, data, branches, photo, files):
    creating = operation == "create"
    pack = Medicine() if creating else _lock(pack_id, data, branches)
    if pack.status == Medicine.Status.RECALLED and operation != "safety":
        raise ValidationError(
            {"status": "Resolve the product recall through the clinical workflow."}
        )
    if (
        not creating
        and operation == "edit"
        and pack.batches.exclude(branch_id__in=branches).exists()
    ):
        raise PermissionDenied("This shared pack needs authority for all affected branches.")
    changes = {"before": None if creating else _snapshot(pack)}
    lots = [] if creating else pack.assigned_lots
    notes = data.get("notes", "")
    lot = None

    if operation in ("create", "edit"):
        pack, profile = _change_product(pack, data, actor, creating=creating)
        if (
            not creating
            and "selling_price" in data
            and pack.list_price != changes["before"]["selling_price"]
        ):
            changes["previous_lot_prices"] = {}
            for row in lots:
                if saleable(row):
                    changes["previous_lot_prices"][str(row.pk)] = row.selling_price
                    row.selling_price = pack.list_price
                    row.save(update_fields=["selling_price", "updated_at"])
    else:
        profile = _profile(pack, data)

    receipt = data if operation == "stock" else data.get("stock")
    if receipt:
        lot, order = receive(pack, profile, actor, branches, receipt)
        changes.update(purchase_order=order.pk, supplier=order.supplier_id)
        notes = receipt["inspection_notes"]
        if operation == "stock" and (
            receipt["quality_status"] == "APPROVED" or not pack.list_price
        ):
            _update_price(pack, receipt["selling_price"])
    elif operation in ("safety", "prices"):
        lot = select_lot(pack, data)
        changes["before_lot"] = batch_data(lot)
        if operation == "safety":
            safety(pack, profile, actor, lot, data)
        else:
            if (
                lot.recalled
                or lot.quality_status == "REJECTED"
                or lot.expiry_date <= timezone.localdate()
                or not lot.available_quantity
            ):
                raise ValidationError({"batch_id": "Choose a current, unblocked lot."})
            lot.purchase_price, lot.selling_price = data["purchase_price"], data["selling_price"]
            lot.save(update_fields=["purchase_price", "selling_price", "updated_at"])
            _update_price(pack, lot.selling_price)
    if photo is not None:
        _photo(pack, profile, photo, files)
    if lot:
        lot.refresh_from_db()
        lot.recalled = lot.batchrecall_set.filter(resolved_at__isnull=True).exists()
        changes["after_lot"] = batch_data(lot)
    pack.pharmacy_product = profile
    changes["after"] = _snapshot(pack)
    PharmacyActivity.objects.create(
        medicine=pack,
        actor=actor,
        batch=lot,
        action=data.get("action", operation.upper()),
        notes=notes,
        changes=json.loads(json.dumps(changes, default=str)),
    )
    return pack.pk


def save_product(*, actor, operation, payload, pack_id=None, photo=None):
    branches = assignments(actor)
    form_type = {
        "create": ProductForm,
        "edit": ProductForm,
        "stock": StockForm,
        "prices": PricesForm,
        "safety": SafetyForm,
    }[operation]
    form = form_type(data=payload)
    form.is_valid(raise_exception=True)
    data = form.validated_data
    if data.get("photo_confirmed") and photo is None:
        raise ValidationError({"photo": "Select a photograph."})
    if operation == "edit" and set(data) <= {"version", "photo_confirmed"} and photo is None:
        raise ValidationError({"detail": "Enter a change before saving."})
    if photo is not None and not data.get("photo_confirmed"):
        raise ValidationError({"photo_confirmed": "Confirm the image is of this exact pack."})
    files = []
    try:
        with transaction.atomic():
            return _save(actor, operation, pack_id, data, branches, photo, files)
    except Exception as exc:
        # Database rollback does not undo object-storage writes.
        for field in files:
            field.storage.delete(field.name)
        if isinstance(exc, IntegrityError):
            raise ValidationError(
                {"detail": "Duplicate or conflicting record. Reload and review."}
            ) from exc
        if isinstance(exc, ModelValidationError):
            raise ValidationError(getattr(exc, "message_dict", exc.messages)) from exc
        raise
