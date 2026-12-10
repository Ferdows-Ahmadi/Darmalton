"""Review-only, idempotent imports into the ordinary Medicine catalogue.

Foreign label evidence identifies candidate packages. It does not establish
local authorization, stock, prices, image rights, translation, or review. This
module never creates inventory or publishes a candidate.
"""

import copy
import hashlib
import json
import re
from dataclasses import dataclass
from decimal import Decimal, InvalidOperation
from pathlib import Path
from urllib.parse import urlparse

from django.conf import settings
from django.core.exceptions import ValidationError
from django.core.serializers.json import DjangoJSONEncoder
from django.db import transaction
from django.utils import timezone
from django.utils.dateparse import parse_datetime

from .models import DosageForm, Medicine

IMPORTER = "darmalton-sourced-catalogue-v1"
PROVENANCE_KEY = "sourced_catalogue"
_SHA256 = re.compile(r"^[a-f0-9]{64}$")
_NDC = re.compile(r"^[0-9]{4,5}-[0-9]{3,4}-[0-9]{1,2}$")
_BATCH = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{2,79}$")
_REQUIRED_REVIEW = (
    "local_authorization_and_prescription_classification",
    "exact_identity_against_existing_catalogue",
    "verified_manufacturer_brand_and_category",
    "clinical_content_and_translation_review",
    "accurate_images_and_reuse_permission",
    "business_prices_and_reference_price_evidence",
    "actual_procurement_stock_and_expiry",
)


def _canonical_json(value):
    return json.dumps(
        value, sort_keys=True, ensure_ascii=False, separators=(",", ":"), cls=DjangoJSONEncoder
    )


def _digest(value):
    return hashlib.sha256(_canonical_json(value).encode("utf-8")).hexdigest()


@dataclass(frozen=True)
class SourceManifest:
    data: dict
    sha256: str
    file_sha256: str | None = None


def read_source_manifest(path):
    path = Path(path)
    if path.stat().st_size > 25 * 1024 * 1024:
        raise ValidationError("Source manifest must be 25 MB or smaller.")
    content = path.read_bytes()
    try:
        data = json.loads(content.decode("utf-8-sig"))
    except (UnicodeDecodeError, json.JSONDecodeError) as exc:
        raise ValidationError("Provide a valid UTF-8 JSON source manifest.") from exc
    return prepare_source_manifest(data, file_sha256=hashlib.sha256(content).hexdigest())


def prepare_source_manifest(data, *, file_sha256=None):
    if not isinstance(data, dict) or data.get("schema_version") != 1:
        raise ValidationError("Unsupported source manifest schema.")
    candidates = data.get("candidates")
    if not isinstance(candidates, list) or not 1 <= len(candidates) <= 1000:
        raise ValidationError("Provide between 1 and 1000 source candidates.")
    seen = set()
    for candidate in candidates:
        _candidate_fields(candidate)
        source_id = candidate["source_id"]
        if source_id in seen:
            raise ValidationError(f"Duplicate source identity in manifest: {source_id}.")
        seen.add(source_id)
    snapshot = copy.deepcopy(data)
    return SourceManifest(snapshot, _digest(snapshot), file_sha256)


def _manifest(value):
    if not isinstance(value, SourceManifest):
        return prepare_source_manifest(value)
    checked = prepare_source_manifest(value.data, file_sha256=value.file_sha256)
    if checked.sha256 != value.sha256:
        raise ValidationError("Prepared manifest content changed after validation.")
    return checked


def _official_url(value, hostname):
    if not isinstance(value, str):
        return False
    parsed = urlparse(value)
    return parsed.scheme == "https" and parsed.hostname == hostname and not parsed.username


def _candidate_fields(candidate):
    if not isinstance(candidate, dict):
        raise ValidationError("Every source candidate must be an object.")
    exact = candidate.get("exact_sku_identity") or {}
    verification = candidate.get("dailymed_verification") or {}
    evidence = verification.get("evidence") or {}
    source_id = candidate.get("source_id", "")
    ndc = exact.get("package_ndc", "")
    if not isinstance(ndc, str) or not _NDC.fullmatch(ndc) or source_id != f"ndc:{ndc}":
        raise ValidationError("Source identity must exactly match the official package NDC.")
    if not ndc.startswith(str(exact.get("product_ndc", "")) + "-"):
        raise ValidationError(f"Package/product NDC mismatch: {source_id}.")
    if (
        verification.get("status") != "product_and_package_verified"
        or verification.get("product_ndc_verified") is not True
        or verification.get("package_ndc_verified") is not True
        or not _SHA256.fullmatch(str(evidence.get("sha256", "")))
        or not _official_url(evidence.get("request_url"), "dailymed.nlm.nih.gov")
        or not _official_url((candidate.get("source") or {}).get("url"), "api.fda.gov")
    ):
        raise ValidationError(f"Official product/package evidence is incomplete: {source_id}.")
    if not verification.get("set_id") or not verification.get("version"):
        raise ValidationError(f"SPL set/version identity is required: {source_id}.")
    source_classes = {
        "HUMAN PRESCRIPTION DRUG": (True, "34391-3"),
        "HUMAN OTC DRUG": (False, "34390-5"),
    }
    classification = source_classes.get(exact.get("product_type"))
    if (
        classification is None
        or exact.get("us_prescription_required") is not classification[0]
        or (verification.get("label_type") or {}).get("code") != classification[1]
    ):
        raise ValidationError(
            f"Source prescription classification is unknown or inconsistent: {source_id}."
        )
    form = verification.get("dosage_form_code") or {}
    form_code, form_name = form.get("code", ""), form.get("displayName", "")
    if (
        not isinstance(form_code, str)
        or not re.fullmatch(r"C[0-9]{4,10}", form_code)
        or not isinstance(form_name, str)
        or not form_name.strip()
        or len(form_name) > 80
    ):
        raise ValidationError(f"A verified official dosage form is required: {source_id}.")
    name = exact.get("brand_name", "")
    generic = exact.get("generic_name", "")
    if not isinstance(name, str) or not name.strip() or len(name) > 180:
        raise ValidationError(f"Product name requires catalogue review: {source_id}.")
    if not isinstance(generic, str) or len(generic) > 180:
        raise ValidationError(f"Generic name requires catalogue review: {source_id}.")
    return {
        "sku": f"SRC-NDC-{ndc}",
        "brand_name": name.strip(),
        "generic_name": generic.strip(),
        "form_code": f"SPL-{form_code}",
        "form_name": form_name.strip(),
        "source_prescription_required": classification[0],
    }


def _provenance(medicine):
    source = medicine.source_inventory
    value = source.get(PROVENANCE_KEY, {}) if isinstance(source, dict) else {}
    return value if isinstance(value, dict) else {}


def _fingerprint(medicine):
    values = {
        field.attname: getattr(medicine, field.attname)
        for field in medicine._meta.concrete_fields
        if field.name not in {"source_inventory", "created_at", "updated_at"}
    }
    return _digest(values)


def _source_fingerprint(source_inventory):
    snapshot = copy.deepcopy(source_inventory)
    snapshot.get(PROVENANCE_KEY, {}).pop("imported_provenance_sha256", None)
    return _digest(snapshot)


def _existing_source(source_id):
    return Medicine.objects.filter(
        **{f"source_inventory__{PROVENANCE_KEY}__source_id": source_id}
    ).first()


def _collision(candidate, fields):
    source_id = candidate["source_id"]
    existing = _existing_source(source_id)
    if existing:
        if _provenance(existing).get("importer") != IMPORTER:
            return "existing_source_identity_requires_review", existing
        return "existing_source", existing
    sku = Medicine.objects.filter(sku=fields["sku"]).first()
    if sku:
        return "existing_sku_collision", sku
    # A package NDC is not an EAN/UPC and is never written as a barcode. A known
    # exact representation on an older record is nevertheless a collision.
    ndc = candidate["exact_sku_identity"]["package_ndc"]
    for item in Medicine.objects.all():
        if item.barcode and item.barcode.replace("-", "").strip() == ndc.replace("-", ""):
            return "existing_barcode_identity_requires_review", item
        source = item.source_inventory
        if isinstance(source, dict) and source.get("package_ndc") == ndc:
            return "existing_source_identity_requires_review", item
    return None, None


def _strength(candidate, review_gaps):
    if candidate.get("source_data_quality_flags"):
        review_gaps.append("source_data_quality_conflict_strength_not_selected")
        return ""
    ingredients = candidate["dailymed_verification"].get("active_ingredients", [])
    if len(ingredients) != 1:
        review_gaps.append("combination_strength_requires_review")
        return ""
    quantity = ingredients[0].get("quantity") or {}
    numerator, denominator = quantity.get("numerator", {}), quantity.get("denominator", {})
    try:
        amount = Decimal(str(numerator.get("value", "")))
        divisor = Decimal(str(denominator.get("value", "")))
    except InvalidOperation:
        review_gaps.append("unresolved_source_strength")
        return ""
    numerator_unit = numerator.get("unit", "")
    denominator_unit = denominator.get("unit", "")
    if (
        not amount.is_finite()
        or not divisor.is_finite()
        or amount <= 0
        or divisor <= 0
        or not numerator_unit
    ):
        review_gaps.append("unresolved_source_strength")
        return ""
    result = f"{numerator['value']} {numerator_unit}"
    if denominator_unit not in {"", "1"} or divisor != 1:
        result += f"/{denominator['value']} {denominator_unit}".rstrip()
    if len(result) > 100:
        review_gaps.append("source_strength_exceeds_catalogue_field")
        return ""
    return result


def _dosage_form(fields, *, apply):
    by_code = DosageForm.objects.filter(code=fields["form_code"]).first()
    if by_code:
        if by_code.name.casefold() != fields["form_name"].casefold():
            raise ValidationError("Official dosage-form code/name conflicts with existing data.")
        return by_code
    by_name = DosageForm.objects.filter(name__iexact=fields["form_name"]).first()
    if by_name:
        return by_name
    if not apply:
        return None
    return DosageForm.objects.create(code=fields["form_code"], name=fields["form_name"])


def _batch_id(value):
    if not isinstance(value, str) or not _BATCH.fullmatch(value):
        raise ValidationError("Use an explicit batch ID of 3–80 letters, digits, '.', '_' or '-'.")
    return value


def publication_review_fingerprint(medicine):
    """Bind an explicit review to actual identity/content/price/gallery fields."""
    snapshot = copy.copy(medicine)
    snapshot.status = Medicine.Status.DRAFT
    images = (
        list(
            medicine.images.order_by("pk").values(
                "id", "image", "alt_text", "is_primary", "updated_at"
            )
        )
        if medicine.pk and not medicine._state.adding
        else []
    )
    return _digest({"record": _fingerprint(snapshot), "images": images})


def validate_sourced_medicine_write(medicine, *, original=None):
    """Enforce provenance retention and explicit review only on sourced rows.

    A source RX/OTC flag stays nonpublic while DRAFT. ACTIVE needs a separate
    local authorization/classification and a review bound to current fields.
    Existing ordinary catalogue writes are deliberately unaffected.
    """
    if original is not None:
        previous = original.source_inventory or {}
        proposed = medicine.source_inventory or {}
        for marker in ("Medicine Code / SKU", "original_sku", "test_fixture", "phase3_synthetic"):
            if marker in previous and proposed.get(marker) != previous[marker]:
                raise ValidationError(
                    {"source_inventory": "Keep the original inventory source markers."}
                )
    old = _provenance(original) if original is not None else {}
    metadata = _provenance(medicine)
    if not old and not metadata:
        return
    error = "Keep this source-imported medicine in Draft until catalogue review is complete."
    if old.get("importer") == IMPORTER:
        immutable = (
            "importer",
            "batch_id",
            "source_id",
            "manifest_sha256",
            "candidate_sha256",
            "source_label_sha256",
        )
        if any(metadata.get(key) != old.get(key) for key in immutable):
            raise ValidationError(
                {
                    "source_inventory": (
                        "Source import identity and provenance cannot be removed or replaced."
                    )
                }
            )
    if metadata.get("importer") != IMPORTER:
        raise ValidationError(
            {"source_inventory": "Unknown source-import provenance requires administrator review."}
        )
    if _digest(metadata.get("source_candidate")) != metadata.get("candidate_sha256"):
        raise ValidationError(
            {
                "source_inventory": (
                    "Source evidence changed; restore the recorded evidence and review separately."
                )
            }
        )
    if medicine.status != Medicine.Status.ACTIVE:
        return
    review = metadata.get("publication_review") or {}
    review = review if isinstance(review, dict) else {}
    local = review.get("local_authorization") or {}
    local = local if isinstance(local, dict) else {}
    try:
        review_date = parse_datetime(str(review.get("reviewed_at", "")))
    except ValueError:
        review_date = None
    if (
        review.get("state") != "approved"
        or review_date is None
        or timezone.is_naive(review_date)
        or review_date > timezone.now()
        or any(
            review.get(key) != "approved"
            for key in (
                "exact_identity",
                "clinical_content",
                "translations",
                "image_rights",
                "business_pricing",
                "brand_mapping",
            )
        )
        or local.get("status") != "verified"
        or not str(local.get("reference", "")).strip()
        or type(local.get("prescription_required")) is not bool
        or local.get("prescription_required") != medicine.prescription_required
        or not str(review.get("image_permission_reference", "")).strip()
        or not str(review.get("business_price_reference", "")).strip()
        or not medicine.manufacturer_id
        or not medicine.category_id
        or not medicine.brand_name_dari.strip()
        or not medicine.description.strip()
        or not medicine.description_dari.strip()
        or not medicine.storage_instructions.strip()
        or not medicine.pack_size.strip()
        or medicine.list_price is None
        or medicine.list_price <= 0
        or not medicine.images.filter(is_primary=True).exists()
    ):
        raise ValidationError({"status": error})
    candidate = metadata.get("source_candidate") or {}
    if candidate.get("source_data_quality_flags") and (
        review.get("source_conflicts") != "resolved"
        or not str(review.get("source_correction_reference", "")).strip()
        or not medicine.strength.strip()
    ):
        raise ValidationError(
            {"status": "Resolve the recorded source-data conflicts before publication."}
        )
    from accounts.models import User

    try:
        reviewer = User.objects.filter(
            pk=review.get("reviewed_by"),
            is_active=True,
            role__in=(User.Role.PHARMACIST, User.Role.ADMIN),
        ).exists()
    except (ValueError, ValidationError):
        reviewer = False
    if not reviewer or review.get("reviewed_record_sha256") != publication_review_fingerprint(
        medicine
    ):
        raise ValidationError(
            {
                "status": (
                    "A pharmacist or administrator must review "
                    "the current catalogue fields before publication."
                )
            }
        )


@transaction.atomic
def import_sourced_catalogue(manifest, *, batch_id, apply=False):
    """Preview by default; --apply creates ordinary, unpublished Medicine rows.

    Provenance is admin metadata, not a clinical/publication approval. Repeated
    imports skip an existing exact source identity rather than modifying it.
    """
    manifest = _manifest(manifest)
    batch_id = _batch_id(batch_id)
    existing_batch = Medicine.objects.filter(
        **{f"source_inventory__{PROVENANCE_KEY}__batch_id": batch_id}
    )
    if any(
        _provenance(row).get("manifest_sha256") != manifest.sha256
        or _provenance(row).get("importer") != IMPORTER
        for row in existing_batch
    ):
        raise ValidationError("Batch ID already belongs to another manifest or importer.")
    report = {
        "mode": "apply" if apply else "dry-run",
        "batch_id": batch_id,
        "manifest_sha256": manifest.sha256,
        "source_candidates": len(manifest.data["candidates"]),
        "created": 0,
        "would_create": 0,
        "skipped": 0,
        "blocked": 0,
        "review_complete": 0,
        "published": 0,
        "purchasable": 0,
        "inventory_created": 0,
        "rows": [],
    }
    for candidate in manifest.data["candidates"]:
        fields = _candidate_fields(candidate)
        collision, existing = _collision(candidate, fields)
        row = {"source_id": candidate["source_id"], "sku": fields["sku"]}
        if collision:
            metadata = _provenance(existing)
            same_owner = metadata.get("batch_id") == batch_id
            if (
                collision == "existing_source"
                and same_owner
                and metadata.get("manifest_sha256") != manifest.sha256
            ):
                collision = "batch_manifest_changed_requires_review"
            skipped = collision == "existing_source"
            row.update(
                action="skip" if skipped else "blocked",
                reason=collision,
                existing_id=str(existing.pk),
            )
            report["skipped" if skipped else "blocked"] += 1
            report["rows"].append(row)
            continue
        review_gaps = list(_REQUIRED_REVIEW)
        form = _dosage_form(fields, apply=apply)
        strength = _strength(candidate, review_gaps)
        exact = candidate["exact_sku_identity"]
        pack = exact.get("pack_description", "")
        if len(pack) > 100 or candidate.get("source_data_quality_flags"):
            pack = ""
            review_gaps.append("source_pack_description_requires_review")
        medicine = Medicine(
            sku=fields["sku"],
            brand_name=fields["brand_name"],
            generic_name=fields["generic_name"],
            dosage_form=form,
            strength=strength,
            pack_size=pack,
            # Retain the actual official source classification only. This DRAFT
            # is not public; local classification must be reviewed independently.
            prescription_required=fields["source_prescription_required"],
            status=Medicine.Status.DRAFT,
            manufacturer=None,
            category=None,
            list_price=None,
        )
        metadata = {
            "importer": IMPORTER,
            "batch_id": batch_id,
            "source_id": candidate["source_id"],
            "manifest_sha256": manifest.sha256,
            "input_file_sha256": manifest.file_sha256,
            "candidate_sha256": _digest(candidate),
            "source_label_sha256": candidate["dailymed_verification"]["evidence"]["sha256"],
            "state": "draft_unreviewed",
            "review_gaps": review_gaps,
            "prescription_boolean_jurisdiction": "source_label_only",
            "source_prescription_required": fields["source_prescription_required"],
            "local_authorization_review": "PENDING",
            "local_prescription_classification": None,
            "source_candidate": copy.deepcopy(candidate),
        }
        medicine.source_inventory = {PROVENANCE_KEY: metadata}
        if apply:
            # These nullable legacy FKs are not blank-enabled for ordinary
            # publishing forms. Missing reviewed mappings are intentional on
            # this private DRAFT, and the source publication gate requires both.
            medicine.full_clean(exclude=("manufacturer", "category"))
            medicine.save()
            metadata["imported_updated_at"] = medicine.updated_at.isoformat()
            metadata["imported_record_sha256"] = _fingerprint(medicine)
            metadata["imported_provenance_sha256"] = _source_fingerprint(medicine.source_inventory)
            # Persist audit metadata without changing the captured edit timestamp.
            Medicine.objects.filter(pk=medicine.pk).update(
                source_inventory=medicine.source_inventory
            )
            row.update(action="created", id=str(medicine.pk))
            report["created"] += 1
        else:
            row["action"] = "would_create"
            report["would_create"] += 1
        row["review_gaps"] = review_gaps
        report["rows"].append(row)
    return report


def _has_references(medicine):
    for relation in medicine._meta.related_objects:
        manager = getattr(medicine, relation.get_accessor_name(), None)
        if manager is not None and hasattr(manager, "exists") and manager.exists():
            return True
    return False


@transaction.atomic
def rollback_sourced_catalogue(manifest, *, batch_id, apply=False):
    """Archive only this manifest/batch's unchanged, unreferenced DRAFT records.

    Never deletes medicines, forms, prices, inventory, or historical references.
    Any publication, later edit, or newly attached data protects that record.
    """
    manifest = _manifest(manifest)
    batch_id = _batch_id(batch_id)
    owned = Medicine.objects.select_for_update().filter(
        **{f"source_inventory__{PROVENANCE_KEY}__batch_id": batch_id}
    )
    if not owned.exists():
        raise ValidationError("No records owned by this exact source-import batch were found.")
    report = {
        "mode": "apply" if apply else "dry-run",
        "operation": "archive",
        "batch_id": batch_id,
        "manifest_sha256": manifest.sha256,
        "archived": 0,
        "would_archive": 0,
        "protected": 0,
        "already_archived": 0,
        "rows": [],
    }
    identities = {candidate["source_id"] for candidate in manifest.data["candidates"]}
    for medicine in owned:
        metadata = _provenance(medicine)
        if (
            metadata.get("importer") != IMPORTER
            or metadata.get("manifest_sha256") != manifest.sha256
            or metadata.get("source_id") not in identities
        ):
            raise ValidationError(
                "Batch ownership or manifest hash does not match; nothing archived."
            )
        row = {"id": str(medicine.pk), "sku": medicine.sku, "source_id": metadata["source_id"]}
        if metadata.get("state") == "archived" and medicine.status == Medicine.Status.INACTIVE:
            row["action"] = "already_archived"
            report["already_archived"] += 1
        elif medicine.status != Medicine.Status.DRAFT:
            row.update(action="protected", reason="status_changed")
            report["protected"] += 1
        elif (
            metadata.get("imported_updated_at") != medicine.updated_at.isoformat()
            or metadata.get("imported_record_sha256") != _fingerprint(medicine)
            or metadata.get("imported_provenance_sha256")
            != _source_fingerprint(medicine.source_inventory)
        ):
            row.update(action="protected", reason="record_edited_after_import")
            report["protected"] += 1
        elif _has_references(medicine):
            row.update(action="protected", reason="record_has_references")
            report["protected"] += 1
        elif apply:
            medicine.status = Medicine.Status.INACTIVE
            metadata["state"] = "archived"
            metadata["archived_at"] = timezone.now().isoformat()
            medicine.save(update_fields=("status", "source_inventory", "updated_at"))
            row["action"] = "archived"
            report["archived"] += 1
        else:
            row["action"] = "would_archive"
            report["would_archive"] += 1
        report["rows"].append(row)
    return report


def verify_normal_development_catalogue():
    """CLI mutation guard: ordinary local app database, never a review copy/live DB."""
    if getattr(settings, "PRODUCTION", False) or not settings.DEBUG:
        raise ValidationError(
            "Source imports require an explicitly local DEBUG development environment."
        )
    database = settings.DATABASES["default"]
    if database["ENGINE"] == "django.db.backends.sqlite3":
        if Path(database["NAME"]).resolve() != (settings.BASE_DIR / "db.sqlite3").resolve():
            raise ValidationError(
                "Use the normal application catalogue, not a fixture/review database."
            )
    elif database["ENGINE"] == "django.db.backends.postgresql":
        if database.get("HOST", "") not in {"", "localhost", "127.0.0.1", "::1"}:
            raise ValidationError("Only a local development PostgreSQL catalogue may be changed.")
        if database["NAME"] != settings.CONFIGURED_CATALOGUE_DATABASE:
            raise ValidationError(
                "Use the normal application catalogue, not a fixture/review database."
            )
    else:
        raise ValidationError("Unsupported development catalogue database.")
    from django.db import connection
    from django.db.migrations.executor import MigrationExecutor

    executor = MigrationExecutor(connection)
    executor.loader.check_consistent_history(connection)
    if executor.migration_plan(executor.loader.graph.leaf_nodes()):
        raise ValidationError(
            "Apply reviewed normal development migrations before changing the sourced catalogue."
        )
