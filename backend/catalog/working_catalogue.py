"""Private, editable pack proposals. No proposal writes inventory or authorizes dispensing."""

import hashlib
import json
import re
from decimal import Decimal, InvalidOperation
from io import BytesIO
from uuid import uuid4

from django.core.files.base import ContentFile
from django.db.models import OuterRef, Q, Subquery
from PIL import Image, ImageOps
from rest_framework.exceptions import NotFound, PermissionDenied, ValidationError

from accounts.models import User
from common.capabilities import has_pharmaceutical_authority
from operations.models import PharmacyActivity, StoreControls
from operations.pharmacy_catalogue import assignments
from operations.pharmacy_workflow import _profile, _reference

from .dispensing_review import classify_workbook_pack, review_token
from .models import CatalogueDecision, CataloguePicture, CatalogueProposal, Medicine, MedicineImage
from .retail_media import illustration_identity
from .supplier import norm, snapshot

TEXT = {
    "brand_name": 180,
    "brand_name_dari": 180,
    "brand_name_pashto": 180,
    "generic_name": 180,
    "generic_name_dari": 180,
    "generic_name_pashto": 180,
    "description": 4000,
    "description_dari": 4000,
    "description_pashto": 4000,
    "strength": 100,
    "pack_size": 100,
    "storage_instructions": 1500,
    "country_of_manufacture": 120,
}
REFERENCES = {"dosage_form": 80, "category": 120, "manufacturer": 180}
LIMITS = {
    **TEXT,
    **REFERENCES,
    "barcode": 64,
    "selling_unit": 100,
    "selling_price": 20,
    "purchase_cost": 20,
    "kind": 8,
    "resolution": 460,
}
REQUIRED = ("brand_name", "dosage_form", "manufacturer", "pack_size")
PUBLISH = ("category", "selling_unit", "selling_price")
COLUMNS = tuple(LIMITS)


def access(actor):
    if not actor.is_authenticated or not actor.is_active:
        raise PermissionDenied()
    if has_pharmaceutical_authority(actor):
        try:
            return assignments(actor)
        except PermissionDenied:
            if actor.role != User.Role.ADMIN:
                raise
    if actor.role == User.Role.ADMIN:
        return {}
    raise PermissionDenied()


def fingerprint(pack):
    if not pack:
        return ""
    profile = getattr(pack, "pharmacy_product", None)
    values = [snapshot(pack), getattr(profile, "updated_at", None), review_token(pack)]
    return hashlib.sha256(json.dumps(values, default=str).encode()).hexdigest()


def product_fields(pack):
    profile = getattr(pack, "pharmacy_product", None)
    return {
        **{name: getattr(pack, name) or "" for name in TEXT},
        **{key: getattr(getattr(pack, key), "name", "") for key in REFERENCES},
        "barcode": pack.barcode or "",
        "selling_unit": getattr(profile, "selling_unit", ""),
        "selling_price": str(pack.list_price) if pack.list_price is not None else "",
        "kind": getattr(profile, "kind", "medicine"),
    }


def supplier_fields(row):
    original = row.get("source") or {}
    return {
        key: str(value or "").strip()
        for key, value in {
            "brand_name": row["brand"],
            "brand_name_dari": row["dari"],
            "generic_name": row["generic"],
            "manufacturer": row["maker"],
            "dosage_form": row["form"],
            "pack_size": row["pack"],
            "strength": row["strength"],
            "barcode": row["barcode"],
            "selling_unit": row["unit"],
            "category": original.get("G"),
            "country_of_manufacture": original.get("I"),
            "description": original.get("O"),
            "storage_instructions": original.get("P"),
        }.items()
    }


def validated_fields(data):
    if not isinstance(data, dict) or set(data).difference(LIMITS):
        raise ValidationError("Use the catalogue form to save fields.")
    result = {}
    for key, value in data.items():
        if not isinstance(value, str) or len(value.strip()) > LIMITS[key] or "\0" in value:
            raise ValidationError({key: "Please check this value or shorten it."})
        value = value.strip()
        if key == "kind" and value not in ("medicine", "other", ""):
            raise ValidationError({"kind": "Choose a product type."})
        if value and key in ("selling_price", "purchase_cost"):
            try:
                amount = Decimal(value)
                if (
                    not amount.is_finite()
                    or amount < 0
                    or amount >= Decimal("1000000000000")
                    or not re.fullmatch(r"\d+(?:\.\d{1,2})?", value)
                ):
                    raise InvalidOperation
                value = f"{amount:.2f}"
            except InvalidOperation as exc:
                raise ValidationError(
                    {key: "Enter a nonnegative AFN amount with at most two decimals."}
                ) from exc
        result[key] = value
    return result


def missing(proposal):
    keys = [*REQUIRED, *PUBLISH, "kind"]
    if proposal.fields.get("kind") != "other":
        keys.append("strength")
    if proposal.source_id and proposal.source.scope == "new":
        keys.append("resolution")
    result = [key for key in keys if not proposal.fields.get(key)]
    if proposal.fields.get("selling_price") and Decimal(proposal.fields["selling_price"]) <= 0:
        result.append("selling_price")
    return result


def collection():
    latest = CatalogueDecision.objects.filter(proposal=OuterRef("pk")).order_by(
        "-created_at", "-pk"
    )
    return (
        CatalogueProposal.objects.select_related(
            "source",
            "medicine",
            "medicine__pharmacy_product",
            "medicine__dosage_form",
            "medicine__manufacturer",
            "medicine__category",
            "medicine__current_dispensing_review",
        )
        .prefetch_related("medicine__images")
        .annotate(last_action=Subquery(latest.values("action")[:1]))
        .order_by("sku")
    )


def checked(key, revision):
    proposal = collection().select_for_update(of=("self",)).filter(pk=key).first()
    if not proposal:
        raise NotFound()
    if type(revision) is not int or revision != proposal.revision:
        raise ValidationError(
            {"revision": "Another person updated this draft. Reload before continuing."}
        )
    return proposal


def log(proposal, actor, action, notes="", changes=None):
    proposal.revision += 1
    proposal.save()
    CatalogueDecision.objects.create(
        proposal=proposal,
        actor=actor,
        action=action,
        notes=notes,
        changes=changes or {},
    )


def load_live(proposal, *, allow_changed=False):
    if not proposal.medicine_id:
        return None
    pack = Medicine.objects.select_for_update().get(pk=proposal.medicine_id)
    if not allow_changed and proposal.base != fingerprint(pack):
        raise ValidationError({"base": "The live pack changed. Reconcile it before publishing."})
    return pack


def scope(pack, branches):
    if not branches:
        raise PermissionDenied("Assigned pharmaceutical authority required.")
    if pack and pack.batches.exclude(branch_id__in=branches).exists():
        raise PermissionDenied("All affected branches must be assigned to you.")
    if pack and pack.status == Medicine.Status.RECALLED:
        raise ValidationError("Resolve the recall in clinical safety first.")


def plain_photo(attachment):
    # Re-encode to strip embedded metadata and never serve an arbitrary file.
    try:
        with Image.open(attachment) as im:
            if (
                im.format not in {"JPEG", "PNG", "WEBP", "AVIF"}
                or min(im.size) < 128
                or max(im.size) > 6000
                or im.width * im.height > 20_000_000
            ):
                raise ValidationError({"photo": "Select a clear product photo up to 6000 pixels."})
            still = ImageOps.exif_transpose(im).convert("RGB")
            still.thumbnail((2400, 2400), Image.Resampling.LANCZOS)
            out = BytesIO()
            still.save(out, "WEBP", quality=94)
            if out.tell() > 5 * 1024 * 1024:
                raise ValidationError({"photo": "Select a smaller photograph."})
            return out.getvalue()
    except (Image.DecompressionBombError, OSError, ValueError) as exc:
        raise ValidationError({"photo": "Unable to read this photograph."}) from exc


def valid_photos(proposal, refs):
    if (
        not isinstance(refs, list)
        or len(refs) > 20
        or not all(isinstance(k, str) for k in refs)
        or len(set(refs)) != len(refs)
    ):
        raise ValidationError({"photos": "Choose up to twenty different images."})
    allowed = set(
        CataloguePicture.objects.filter(
            Q(proposal=proposal)
            | Q(
                batch__isnull=False,
                reference=proposal.source.evidence.get("photo_id") if proposal.source else "",
            ),
            reference__in=refs,
        ).values_list("reference", flat=True)
    )
    if proposal.medicine_id:
        allowed.update("live:" + str(pic.pk) for pic in proposal.medicine.images.all())
    if set(refs) - allowed:
        raise ValidationError({"photos": "These images are no longer available."})
    return refs


def new(actor, sku, fields):
    sku = sku or f"PH-{uuid4().hex[:16].upper()}"
    if not isinstance(sku, str) or not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_./-]{0,63}", sku):
        raise ValidationError({"sku": "Use a short product code."})
    if sku.upper().startswith(("DEMO-", "TEST-", "REVIEW-")):
        raise ValidationError({"sku": "Choose a non-test product code."})
    if CatalogueProposal.objects.filter(sku__iexact=sku).exists():
        raise ValidationError({"sku": "Open the existing draft."})
    pack = Medicine.objects.filter(sku__iexact=sku).first()
    if pack:
        raise ValidationError({"sku": "This code already belongs to an existing medicine."})
    proposal = CatalogueProposal.objects.create(sku=sku, fields=validated_fields(fields))
    log(proposal, actor, "CREATE")
    return proposal


def sync(actor, sku):
    pack = Medicine.objects.select_for_update().filter(sku=sku).first()
    if not pack or pack.sku.upper().startswith(("DEMO-", "TEST-", "REVIEW-")):
        raise NotFound()
    proposal, created = CatalogueProposal.objects.get_or_create(
        sku=pack.sku,
        defaults={
            "medicine": pack,
            "fields": product_fields(pack),
            "photos": ["live:" + str(pic.pk) for pic in pack.images.all()],
            "base": fingerprint(pack),
            "pending": False,
        },
    )
    if created:
        log(proposal, actor, "OPEN")
    return proposal


def save(proposal, actor, fields, photos=None):
    if proposal.archived:
        raise ValidationError("Restore this draft before editing.")
    changed = validated_fields(fields)
    previous = {"fields": proposal.fields, "photos": proposal.photos}
    proposal.fields = {**proposal.fields, **changed}
    if proposal.medicine_id and proposal.medicine.status != "DRAFT" and not proposal.pending:
        # A separate staff editor may have updated a live item since initial intake.
        if proposal.base != fingerprint(proposal.medicine):
            raise ValidationError({"base": "Refresh from the live catalogue before editing."})
    if photos is not None:
        proposal.photos = valid_photos(proposal, photos)
    proposal.pending = True
    log(proposal, actor, "SAVE", changes=previous)


def add_photo(proposal, actor, image):
    if (
        not image
        or image.size > 5 * 1024 * 1024
        or image.content_type not in {"image/jpeg", "image/png", "image/webp"}
    ):
        raise ValidationError({"photo": "Select a JPEG, PNG or WebP photo up to 5 MB."})
    if proposal.archived or len(proposal.photos) >= 20:
        raise ValidationError("Open an active draft with space for another photo.")
    pic = CataloguePicture.objects.create(
        proposal=proposal,
        reference="UP" + uuid4().hex,
        title=proposal.sku,
        mime_type="image/webp",
        photo=plain_photo(image),
    )
    proposal.photos = [*proposal.photos, pic.reference]
    proposal.pending = True
    log(proposal, actor, "UPLOAD")


def exact(pack):
    keys = (pack.brand_name, pack.strength, pack.pack_size)
    others = (
        Medicine.objects.filter(
            manufacturer=pack.manufacturer,
            dosage_form=pack.dosage_form,
        )
        .exclude(pk=pack.pk)
        .values_list("brand_name", "strength", "pack_size")
    )
    if any(tuple(map(norm, row)) == tuple(map(norm, keys)) for row in others):
        raise ValidationError(
            {"brand_name": "A matching pack already exists. Review the existing SKU."}
        )
    if pack.barcode and Medicine.objects.filter(barcode=pack.barcode).exclude(pk=pack.pk).exists():
        raise ValidationError({"barcode": "This barcode is already assigned."})


def attributes(proposal, pack, *, publishing):
    fields = proposal.fields
    if (
        publishing
        and not proposal.photos
        and StoreControls.objects.filter(pk=1, require_photo=True).exists()
    ):
        raise ValidationError(
            {"photos": "A confirmed pack photograph is required by this pharmacy."}
        )
    required = list(REQUIRED)
    if publishing:
        required = missing(proposal)
    if proposal.source_id and proposal.source.scope == "new":
        required.append("resolution")
    if not fields.get("kind"):
        required.append("kind")
    absent = [key for key in required if not fields.get(key)]
    if absent or (publishing and missing(proposal)):
        raise ValidationError(
            {k: "Complete this field before approval." for k in absent or missing(proposal)}
        )
    adding = not pack
    if adding:
        if Medicine.objects.filter(sku__iexact=proposal.sku).exists():
            raise ValidationError({"sku": "This product code is in use."})
        pack = Medicine(
            sku=proposal.sku,
            status=Medicine.Status.DRAFT,
            source_inventory={
                "original_sku": proposal.sku,
                "supplier_batch": proposal.source.workbook_sha256
                if proposal.source_id
                else "staff",
            },
        )
    prior = product_fields(pack) if not adding else {}
    if not adding and pack.batches.exists():
        for key in (
            "brand_name",
            "generic_name",
            "strength",
            "pack_size",
            "manufacturer",
            "dosage_form",
            "barcode",
        ):
            if prior[key] and prior[key] != fields.get(key):
                raise ValidationError(
                    {key: "Preserve the stocked pack identity. Use a separate SKU."}
                )
    for key in TEXT:
        setattr(pack, key, fields.get(key, ""))
    pack.barcode = fields.get("barcode") or None
    for key in REFERENCES:
        name = fields.get(key)
        if name:
            setattr(pack, key, _reference(key, {key + "_name": name}))
    if fields.get("selling_price"):
        pack.list_price = Decimal(fields["selling_price"])
    if (
        not adding
        and prior["selling_price"] != fields.get("selling_price")
        and pack.batches.filter(
            available_quantity__gt=0, is_active=True, quality_status="APPROVED"
        ).exists()
    ):
        raise ValidationError(
            {"selling_price": "Adjust active lot prices in the pharmacy workspace first."}
        )
    exact(pack)
    provisional = (
        not adding
        and pack.status == Medicine.Status.DRAFT
        and (pack.source_inventory or {}).get("supplier_batch")
        and not pack.current_dispensing_review_id
        and not pack.batches.exists()
    )
    pack.status = Medicine.Status.DRAFT
    pack.full_clean(exclude=("category",) if not pack.category_id else ())
    pack.save()
    # Only a provisional supplier shell may have an initial type corrected.
    if provisional and hasattr(pack, "pharmacy_product"):
        profile = pack.pharmacy_product
        profile.kind = fields["kind"]
        profile.selling_unit = fields.get("selling_unit", "")
        profile.save()
    profile_data = {"kind": fields["kind"]}
    if fields.get("selling_unit"):
        profile_data["selling_unit"] = fields["selling_unit"]
    profile = _profile(pack, profile_data)
    return pack, profile


def apply_gallery(proposal, pack, profile, files):
    valid_photos(proposal, proposal.photos)
    existing = {"live:" + str(pic.pk): pic for pic in pack.images.select_for_update()}
    pictures = []
    for reference in proposal.photos:
        if reference.startswith("live:"):
            photo = existing.pop(reference)
            if not photo.image or not photo.image.storage.exists(photo.image.name):
                raise ValidationError({"photos": "Replace or remove the unavailable image."})
        else:
            content = CataloguePicture.objects.get(reference=reference)
            if content.batch_id and content.reference not in (
                proposal.source.evidence.get("photo_id") if proposal.source else "",
            ):
                raise ValidationError(
                    {"photos": "Upload the verified pack. Comparison images stay private."}
                )
            photo = MedicineImage(medicine=pack, alt_text=pack.brand_name)
            photo.image.save(
                uuid4().hex + ".webp", ContentFile(plain_photo(BytesIO(content.photo))), save=False
            )
            files.append(photo.image)
        photo.is_primary = not pictures
        photo.save()
        pictures.append(photo)
    profile.photo = pictures[0] if pictures else None
    profile.photo_identity = illustration_identity(pack) if pictures else ""
    profile.photo_file = profile.photo.image.name if pictures else ""
    profile.save()
    for image in existing.values():
        image.delete()
    proposal.photos = ["live:" + str(pic.pk) for pic in pictures]
    pack.source_inventory = {
        "original_sku": pack.sku,
        **pack.source_inventory,
        "approved_photos": [str(pic.pk) for pic in pictures],
    }
    pack.save(update_fields=("source_inventory",))


def change(proposal, actor, branches, action, data, files):
    notes = data.get("notes", "")
    if not isinstance(notes, str) or len(notes.strip()) > 300:
        raise ValidationError({"notes": "Use a short decision reference."})
    notes = notes.strip()
    if action == "restore":
        if not proposal.archived:
            raise ValidationError("This proposal is already open.")
        proposal.archived = False
        proposal.pending = True
        log(proposal, actor, "RESTORE")
        return
    if proposal.archived:
        raise ValidationError("Restore this proposal first.")
    if action == "refresh":
        pack = load_live(proposal, allow_changed=True)
        if not pack:
            raise ValidationError("No linked product.")
        old = {"fields": proposal.fields, "photos": proposal.photos}
        proposal.fields = {**proposal.fields, **product_fields(pack)}
        proposal.photos = ["live:" + str(pic.pk) for pic in pack.images.all()]
        proposal.base = fingerprint(pack)
        proposal.pending = False
        log(proposal, actor, "REFRESH", changes=old)
        return
    if action not in ("archive", "reject", "convert", "publish"):
        raise ValidationError("Unknown action.")
    pack = load_live(proposal)
    if action == "archive":
        if pack:
            scope(pack, branches)
            pack.status = Medicine.Status.INACTIVE
            pack.save(update_fields=("status", "updated_at"))
        proposal.archived = True
    else:
        scope(pack, branches)
        if not notes:
            raise ValidationError({"notes": "Give your decision reference or reason."})
        if action == "reject":
            proposal.pending = False
            log(proposal, actor, "REJECT", notes)
            return
        if proposal.last_action == "REJECT":
            raise ValidationError("Update and save the rejected proposal before approving.")
        if action == "convert" and pack:
            raise ValidationError("Already linked to a medicine.")
        pack, profile = attributes(proposal, pack, publishing=action == "publish")
        proposal.medicine = pack
        if action == "publish":
            if data.get("verified") is not True or data.get("classification") not in (
                "prescription",
                "non_prescription",
            ):
                raise ValidationError(
                    {
                        "classification": (
                            "Confirm the exact pack, photo rights, price and dispensing decision."
                        )
                    }
                )
            apply_gallery(proposal, pack, profile, files)
            pack = classify_workbook_pack(
                actor=actor,
                medicine_id=pack.pk,
                classification=data["classification"],
                evidence=notes,
                token=review_token(pack),
            )
            pack.status = Medicine.Status.ACTIVE
            pack.full_clean()
            pack.save(update_fields=("status", "updated_at"))
            proposal.pending = False
    if pack:
        proposal.base = fingerprint(pack)
        PharmacyActivity.objects.create(
            medicine=pack,
            actor=actor,
            action=action.upper(),
            notes=notes,
            changes={"sku": proposal.sku, "status": pack.status},
        )
    log(
        proposal,
        actor,
        action.upper(),
        notes,
        {"fields": proposal.fields, "photos": proposal.photos},
    )
