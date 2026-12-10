import copy
import json
from datetime import timedelta
from decimal import Decimal
from io import StringIO

import pytest
from django.core.exceptions import ValidationError
from django.core.management import call_command
from django.db import transaction
from django.forms import modelform_factory
from django.utils import timezone
from rest_framework.exceptions import ValidationError as ApiValidationError

from accounts.models import User
from catalog.bulk_import import confirm_import
from catalog.models import (
    AutomaticPromotion,
    DosageForm,
    InventoryBatch,
    Medicine,
    MedicineImage,
    MedicineImportJob,
)
from catalog.sourced_import import (
    PROVENANCE_KEY,
    import_sourced_catalogue,
    prepare_source_manifest,
    publication_review_fingerprint,
    read_source_manifest,
    rollback_sourced_catalogue,
    verify_normal_development_catalogue,
)
from commerce.models import Cart, CartItem, Order, OrderItem
from prescriptions.models import Prescription, PrescriptionAuthorizedMedicine

pytestmark = pytest.mark.django_db


def source_candidate(ndc="12345-123-01", *, prescription=True):
    """Synthetic official-format evidence used only in disposable test databases."""
    return {
        "source_id": f"ndc:{ndc}",
        "source": {"url": "https://api.fda.gov/drug/ndc.json?test=fixture"},
        "exact_sku_identity": {
            "product_ndc": ndc.rsplit("-", 1)[0],
            "package_ndc": ndc,
            "brand_name": "Source test product",
            "generic_name": "Source test ingredient",
            "pack_description": "30 TABLET in 1 BOTTLE",
            "source_labeler": "Labeler is not a verified manufacturer",
            "verified_physical_manufacturer": None,
            "product_type": "HUMAN PRESCRIPTION DRUG" if prescription else "HUMAN OTC DRUG",
            "us_prescription_required": prescription,
            "afghanistan_prescription_classification": None,
        },
        "business_inputs": {"approved_regular_price_afn": "9999", "promotion_percent": "20"},
        "dailymed_verification": {
            "status": "product_and_package_verified",
            "product_ndc_verified": True,
            "package_ndc_verified": True,
            "set_id": "11111111-1111-4111-8111-111111111111",
            "version": "1",
            "label_type": {"code": "34391-3" if prescription else "34390-5"},
            "evidence": {
                "request_url": "https://dailymed.nlm.nih.gov/dailymed/services/v2/spls/test.xml",
                "sha256": "a" * 64,
            },
            "dosage_form_code": {"code": "C42998", "displayName": "TABLET"},
            "active_ingredients": [
                {
                    "name": "SOURCE TEST INGREDIENT",
                    "unii": "TESTONLY01",
                    "quantity": {
                        "numerator": {"value": "500", "unit": "mg"},
                        "denominator": {"value": "1", "unit": "1"},
                    },
                }
            ],
        },
        "source_data_quality_flags": [],
        "missing_fields": ["local review", "authorized images", "business prices"],
    }


def manifest(*candidates):
    return {"schema_version": 1, "candidates": list(candidates or [source_candidate()])}


def imported(data=None):
    payload = data or manifest()
    import_sourced_catalogue(payload, batch_id="source-test-v1", apply=True)
    return Medicine.objects.get(sku="SRC-NDC-12345-123-01")


def test_default_preview_has_no_catalogue_form_stock_or_price_mutations():
    report = import_sourced_catalogue(manifest(), batch_id="source-test-v1")
    assert report["mode"] == "dry-run"
    assert report["would_create"] == 1
    assert report["created"] == report["published"] == report["purchasable"] == 0
    assert (
        Medicine.objects.count()
        == DosageForm.objects.count()
        == InventoryBatch.objects.count()
        == 0
    )


@pytest.mark.parametrize("prescription", [True, False])
def test_apply_creates_only_private_normal_drafts_and_retains_source_truth(
    api_client, prescription
):
    data = manifest(source_candidate(prescription=prescription))
    item = imported(data)
    source = item.source_inventory[PROVENANCE_KEY]
    assert item.status == Medicine.Status.DRAFT
    assert item.prescription_required is prescription
    assert source["prescription_boolean_jurisdiction"] == "source_label_only"
    assert source["local_prescription_classification"] is None
    assert source["local_authorization_review"] == "PENDING"
    assert source["source_id"] == "ndc:12345-123-01"
    assert source["source_label_sha256"] == "a" * 64
    assert source["manifest_sha256"] == prepare_source_manifest(data).sha256
    assert source["source_candidate"] == data["candidates"][0]
    assert item.strength == "500 mg"
    assert item.list_price is None and item.barcode is None
    assert item.manufacturer is None and item.category is None
    assert (
        item.brand_name_dari
        == item.description
        == item.description_dari
        == item.storage_instructions
        == ""
    )
    assert item.dosage_form.name == "TABLET"
    assert not InventoryBatch.objects.exists()
    assert not AutomaticPromotion.objects.exists()
    assert api_client.get("/api/v1/medicines/").data["count"] == 0
    assert api_client.get(f"/api/v1/medicines/{item.pk}/").status_code == 404


def test_repeat_import_and_cross_batch_source_identity_are_idempotent():
    item = imported()
    original = copy.deepcopy(item.source_inventory)
    timestamp = item.updated_at
    for batch in ("source-test-v1", "source-test-v2"):
        report = import_sourced_catalogue(manifest(), batch_id=batch, apply=True)
        assert report["created"] == 0 and report["skipped"] == 1
    item.refresh_from_db()
    assert item.source_inventory == original and item.updated_at == timestamp
    assert Medicine.objects.count() == 1


def test_batch_id_cannot_be_reused_for_a_different_manifest():
    imported()
    changed = manifest(source_candidate("12345-456-02"))
    with pytest.raises(ValidationError, match="Batch ID already belongs"):
        import_sourced_catalogue(changed, batch_id="source-test-v1", apply=True)
    assert Medicine.objects.count() == 1


@pytest.mark.parametrize("collision", ["sku", "barcode", "legacy_source"])
def test_existing_sku_barcode_or_explicit_source_identity_is_never_overwritten(medicine, collision):
    if collision == "sku":
        medicine.sku = "SRC-NDC-12345-123-01"
    elif collision == "barcode":
        medicine.barcode = "1234512301"
    else:
        medicine.source_inventory = {"package_ndc": "12345-123-01"}
    medicine.save()
    original = {f.attname: getattr(medicine, f.attname) for f in medicine._meta.concrete_fields}
    report = import_sourced_catalogue(manifest(), batch_id="source-test-v1", apply=True)
    assert report["blocked"] == 1 and report["created"] == 0
    medicine.refresh_from_db()
    assert {
        f.attname: getattr(medicine, f.attname) for f in medicine._meta.concrete_fields
    } == original


def test_unknown_legacy_identity_requires_review_not_a_false_duplicate_claim(medicine):
    data = manifest()
    data["candidates"][0]["exact_sku_identity"]["generic_name"] = medicine.generic_name
    report = import_sourced_catalogue(data, batch_id="source-test-v1", apply=True)
    assert report["created"] == 1
    candidate = Medicine.objects.get(sku="SRC-NDC-12345-123-01")
    assert candidate.status == Medicine.Status.DRAFT
    assert (
        "exact_identity_against_existing_catalogue"
        in candidate.source_inventory[PROVENANCE_KEY]["review_gaps"]
    )


def test_source_anomalies_preserve_raw_evidence_without_guessing_strength_or_pack():
    data = manifest()
    data["candidates"][0]["source_data_quality_flags"] = [
        {"kind": "source_percentage_disagreement"}
    ]
    item = imported(data)
    assert item.strength == item.pack_size == ""
    source = item.source_inventory[PROVENANCE_KEY]
    assert source["source_candidate"]["source_data_quality_flags"]
    assert (
        source["source_candidate"]["dailymed_verification"]["active_ingredients"][0]["quantity"][
            "numerator"
        ]["value"]
        == "500"
    )
    assert "source_data_quality_conflict_strength_not_selected" in source["review_gaps"]


@pytest.mark.parametrize("defect", ["classification", "evidence", "source_id", "duplicate", "form"])
def test_invalid_source_manifest_is_rejected_before_any_writes(defect):
    data = manifest()
    row = data["candidates"][0]
    if defect == "classification":
        row["exact_sku_identity"]["product_type"] = "UNKNOWN"
    elif defect == "evidence":
        row["dailymed_verification"]["evidence"]["sha256"] = "missing"
    elif defect == "source_id":
        row["source_id"] = "ndc:54321-123-01"
    elif defect == "form":
        row["dailymed_verification"]["dosage_form_code"] = {}
    else:
        data["candidates"].append(copy.deepcopy(row))
    with pytest.raises(ValidationError):
        import_sourced_catalogue(data, batch_id="source-test-v1", apply=True)
    assert not Medicine.objects.exists() and not DosageForm.objects.exists()


def test_rollback_archives_only_owned_unchanged_drafts_and_is_repeatable():
    item = imported()
    preview = rollback_sourced_catalogue(manifest(), batch_id="source-test-v1")
    item.refresh_from_db()
    assert preview["would_archive"] == 1 and item.status == Medicine.Status.DRAFT
    report = rollback_sourced_catalogue(manifest(), batch_id="source-test-v1", apply=True)
    item.refresh_from_db()
    assert report["archived"] == 1 and item.status == Medicine.Status.INACTIVE
    assert Medicine.objects.count() == DosageForm.objects.count() == 1
    again = rollback_sourced_catalogue(manifest(), batch_id="source-test-v1", apply=True)
    assert again["already_archived"] == 1 and again["archived"] == 0
    assert import_sourced_catalogue(manifest(), batch_id="another-test", apply=True)["skipped"] == 1


@pytest.mark.parametrize("wrong", ["batch", "manifest"])
def test_rollback_requires_matching_batch_and_manifest_ownership(wrong):
    item = imported()
    data = manifest(source_candidate("12345-456-02")) if wrong == "manifest" else manifest()
    batch = "not-owned" if wrong == "batch" else "source-test-v1"
    with pytest.raises(ValidationError):
        rollback_sourced_catalogue(data, batch_id=batch, apply=True)
    item.refresh_from_db()
    assert item.status == Medicine.Status.DRAFT


@pytest.mark.parametrize("edit", ["save", "queryset", "provenance"])
def test_rollback_protects_later_edits_even_without_an_auto_timestamp(edit):
    item = imported()
    if edit == "save":
        item.brand_name = "Reviewed candidate name"
        item.save()
    elif edit == "queryset":
        Medicine.objects.filter(pk=item.pk).update(brand_name="Reviewed candidate name")
    else:
        metadata = copy.deepcopy(item.source_inventory)
        metadata[PROVENANCE_KEY]["review_gaps"].append("additional review")
        Medicine.objects.filter(pk=item.pk).update(source_inventory=metadata)
    result = rollback_sourced_catalogue(manifest(), batch_id="source-test-v1", apply=True)
    assert result["protected"] == 1 and result["archived"] == 0


@pytest.mark.parametrize("reference", ["cart", "order", "prescription", "inventory"])
def test_rollback_protects_transactional_references(reference, user, branch):
    item = imported()
    if reference == "cart":
        cart = Cart.objects.create(customer=user, branch=branch)
        CartItem.objects.create(cart=cart, medicine=item, quantity=1)
    elif reference == "order":
        order = Order.objects.create(
            order_number="SOURCE-TEST-ORDER",
            customer=user,
            branch=branch,
            subtotal=1,
            grand_total=1,
            delivery_address={},
        )
        OrderItem.objects.create(
            order=order,
            medicine=item,
            medicine_name=item.brand_name,
            quantity=1,
            unit_price=1,
            line_total=1,
        )
    elif reference == "prescription":
        prescription = Prescription.objects.create(
            customer=user,
            document="test-only.pdf",
            original_filename="test-only.pdf",
            content_type="application/pdf",
            size_bytes=1,
        )
        PrescriptionAuthorizedMedicine.objects.create(prescription=prescription, medicine=item)
    else:
        InventoryBatch.objects.create(
            medicine=item,
            branch=branch,
            batch_number="TEST-ONLY",
            expiry_date=timezone.localdate() + timedelta(days=10),
            purchase_price=1,
            selling_price=1,
        )
    result = rollback_sourced_catalogue(manifest(), batch_id="source-test-v1", apply=True)
    item.refresh_from_db()
    assert result["protected"] == 1 and item.status == Medicine.Status.DRAFT


def test_unreviewed_publication_and_provenance_stripping_fail_on_model_and_queryset():
    item = imported()
    for action in ("save", "clean", "update", "strip", "bulk_update", "bulk_create"):
        item.refresh_from_db()
        with pytest.raises(ValidationError), transaction.atomic():
            if action == "strip":
                Medicine.objects.filter(pk=item.pk).update(source_inventory={})
            elif action == "update":
                Medicine.objects.filter(pk=item.pk).update(status=Medicine.Status.ACTIVE)
            elif action == "bulk_update":
                item.status = Medicine.Status.ACTIVE
                Medicine.objects.bulk_update([item], ["status"])
            elif action == "bulk_create":
                cloned = copy.deepcopy(item)
                cloned.pk = None
                cloned.sku = "SRC-UNREVIEWED-COPY"
                cloned.status = Medicine.Status.ACTIVE
                Medicine.objects.bulk_create([cloned])
            else:
                item.status = Medicine.Status.ACTIVE
                getattr(item, action)()
    item.refresh_from_db()
    assert item.status == Medicine.Status.DRAFT
    item.source_inventory = {}
    with pytest.raises(ValidationError, match="provenance cannot"):
        item.save()


def test_admin_and_staff_api_return_actionable_validation_instead_of_activation(api_client):
    item = imported()
    form = modelform_factory(Medicine, fields=("status",))({"status": "ACTIVE"}, instance=item)
    assert not form.is_valid()
    assert "Draft" in str(form.errors)
    admin = User.objects.create_user(
        email="source-admin@example.test",
        password="Test-Password-123!",
        role=User.Role.ADMIN,
        is_staff=True,
    )
    api_client.force_authenticate(admin)
    response = api_client.patch(
        f"/api/v1/staff/medicines/{item.pk}/",
        {"status": "ACTIVE", "source_inventory": {}},
        format="json",
    )
    assert response.status_code == 400
    assert "Draft" in str(response.data)
    item.refresh_from_db()
    assert item.status == Medicine.Status.DRAFT and PROVENANCE_KEY in item.source_inventory


def test_workbook_update_cannot_publish_source_imported_draft(user, medicine):
    item = imported()
    fields = {
        "action": "UPDATE",
        "sku": item.sku,
        "manufacturer_id": str(medicine.manufacturer_id),
        "manufacturer_name": medicine.manufacturer.name,
        "brand_name": item.brand_name,
        "brand_name_dari": "",
        "generic_name": item.generic_name,
        "category_id": str(medicine.category_id),
        "dosage_form_id": str(item.dosage_form_id),
        "strength": item.strength,
        "pack_size": item.pack_size,
        "barcode": None,
        "description": "",
        "storage_instructions": "",
        "prescription_required": True,
        "status": "ACTIVE",
    }
    job = MedicineImportJob.objects.create(
        uploaded_by=user,
        original_filename="test-only.xlsx",
        mode="UPDATE_EXISTING",
        normalized_payload={"medicines": [fields], "batches": []},
        validation_report={"errors": []},
    )
    with pytest.raises(ApiValidationError):
        confirm_import(job=job, actor=user)
    item.refresh_from_db()
    assert item.status == Medicine.Status.DRAFT and item.manufacturer_id is None


def test_ordinary_existing_medicine_writes_remain_unchanged(medicine):
    medicine.status = Medicine.Status.INACTIVE
    medicine.save()
    Medicine.objects.filter(pk=medicine.pk).update(status=Medicine.Status.ACTIVE)
    medicine.refresh_from_db()
    assert medicine.status == Medicine.Status.ACTIVE


def test_explicit_review_is_bound_to_current_fields_and_local_classification(medicine):
    item = imported()
    reviewer = User.objects.create_user(
        email="source-reviewer@example.test", role=User.Role.PHARMACIST
    )
    item.manufacturer = medicine.manufacturer
    item.category = medicine.category
    item.brand_name_dari = "دوای آزمایشی"
    item.description = "Synthetic test-only reviewed content."
    item.description_dari = "محتوای آزمایشی"
    item.storage_instructions = "Synthetic test-only reviewed storage."
    item.list_price = Decimal("150")
    # A gallery record is sufficient to test the gate; no image is downloaded or
    # supplied to the normal runtime catalogue by this disposable fixture.
    MedicineImage.objects.create(medicine=item, image="test-only-reviewed.jpg", is_primary=True)
    review = {
        "state": "approved",
        "reviewed_by": str(reviewer.pk),
        "reviewed_at": (timezone.now() - timedelta(seconds=1)).isoformat(),
        **{
            key: "approved"
            for key in (
                "exact_identity",
                "clinical_content",
                "translations",
                "image_rights",
                "business_pricing",
                "brand_mapping",
            )
        },
        "local_authorization": {
            "status": "verified",
            "reference": "test-only local review evidence",
            "prescription_required": True,
        },
        "image_permission_reference": "test-only image permission",
        "business_price_reference": "test-only owner price approval",
        "reviewed_record_sha256": publication_review_fingerprint(item),
    }
    item.source_inventory[PROVENANCE_KEY]["publication_review"] = review
    item.status = Medicine.Status.ACTIVE
    item.save()
    assert (
        rollback_sourced_catalogue(manifest(), batch_id="source-test-v1", apply=True)["protected"]
        == 1
    )
    item.brand_name = "Unreviewed later identity edit"
    with pytest.raises(ValidationError, match="current catalogue fields"):
        item.save()
    item.refresh_from_db()
    item.prescription_required = False
    with pytest.raises(ValidationError, match="Draft"):
        item.save()


def test_read_and_command_default_to_preview_and_reject_changed_prepared_manifest(tmp_path):
    path = tmp_path / "test-only-manifest.json"
    path.write_text(json.dumps(manifest()), encoding="utf-8")
    loaded = read_source_manifest(path)
    assert loaded.file_sha256 and loaded.sha256
    output = StringIO()
    call_command("import_sourced_catalogue", str(path), batch_id="source-test-v1", stdout=output)
    assert json.loads(output.getvalue())["would_create"] == 1
    assert not Medicine.objects.exists()
    loaded.data["candidates"][0]["exact_sku_identity"]["brand_name"] = "Changed after validation"
    with pytest.raises(ValidationError, match="content changed"):
        import_sourced_catalogue(loaded, batch_id="source-test-v1", apply=True)


def test_cli_mutation_guard_rejects_production_and_fixture_databases(settings):
    settings.DEBUG = True
    settings.PRODUCTION = True
    with pytest.raises(ValidationError, match="local DEBUG"):
        verify_normal_development_catalogue()
    settings.PRODUCTION = False
    with pytest.raises(ValidationError, match="normal application catalogue"):
        # Django's disposable test DB is intentionally not runtime-normal.
        verify_normal_development_catalogue()
