"""Synthetic-only coverage for the staff product and stock workflow."""

import json
from concurrent.futures import ThreadPoolExecutor
from datetime import timedelta
from decimal import Decimal
from io import BytesIO
from threading import Barrier

import pytest
from django.core.files.uploadedfile import SimpleUploadedFile
from django.db import connection, connections
from django.test import override_settings
from django.urls import reverse
from django.utils import timezone
from PIL import Image
from rest_framework.exceptions import ValidationError

from accounts.models import User
from catalog.dispensing import confirmed_nonprescription, dispensing_status
from catalog.models import (
    BatchRecall,
    Category,
    ClinicalBranchAssignment,
    InventoryBatch,
    Manufacturer,
    Medicine,
    MedicineImage,
    PharmacyBranch,
)
from catalog.pricing import quote_price
from operations.models import (
    InventoryQualityInspection,
    InventoryTransaction,
    PharmacyActivity,
    PharmacyProduct,
    PurchaseOrder,
    StorageLocation,
    Supplier,
    Warehouse,
)
from operations.pharmacy_workflow import save_product

pytestmark = pytest.mark.django_db
ROOT = "/api/v1/staff/pharmacy/"
PRODUCTS = ROOT + "products/"


def day(days):
    return (timezone.localdate() + timedelta(days=days)).isoformat()


@pytest.fixture
def pharmacist(branch):
    actor = User.objects.create_user("assigned@example.test", role=User.Role.PHARMACIST)
    ClinicalBranchAssignment.objects.create(user=actor, branch=branch)
    return actor


@pytest.fixture
def staff(pharmacist, api_client, settings, tmp_path):
    settings.MEDIA_ROOT = tmp_path
    api_client.force_authenticate(pharmacist)
    return api_client


@pytest.fixture
def details(branch):
    return {
        "brand_name": "Synthetic Alpha",
        "manufacturer_name": "QA Manufacturer",
        "category_name": "QA Category",
        "dosage_form_name": "QA tablet",
        "strength": "10 mg",
        "pack_size": "30 tablets",
        "selling_unit": "box of 30 tablets",
        "kind": "medicine",
        "description": "QA description",
        "selling_price": "120.00",
        "classification": "non_prescription",
        "evidence": "Synthetic review for automated tests",
        "stock": {
            "purchase_price": "85.23",
            "selling_price": "120.00",
            "quantity": 12,
            "inspection_notes": "Synthetic inspection",
            "quality_status": "APPROVED",
            "batch_number": "LOT-QA-1",
            "expiry_date": day(70),
            "invoice_number": "QA-01",
            "supplier": {
                "company_name": "QA Supplier",
                "primary_phone": "0000000000",
                "address": "Test address",
                "contact_name": "Synthetic supplier",
                "verified": True,
                "pharmacy_license_number": "QA-LIC",
                "pharmacy_license_expires_on": day(50),
            },
            "location": {
                "branch_id": str(branch.pk),
                "warehouse_name": "QA store",
                "rack": "R1",
                "shelf": "S1",
            },
        },
    }


def create(staff, details):
    response = staff.post(PRODUCTS, details, format="json")
    assert response.status_code == 201, response.content
    return response.json()


def url(pack):
    return PRODUCTS + pack["id"] + "/"


def action(staff, pack, route, expected=200, **data):
    payload = {"version": pack["version"], **data}
    endpoint = url(pack) + (route + "/" if route else "")
    result = (staff.post if route else staff.patch)(endpoint, payload, format="json")
    assert result.status_code == expected, result.content
    return result.json()


def stock(details, **changes):
    data = dict(details["stock"])
    del data["supplier"], data["location"]
    data.update(
        supplier_id=str(Supplier.objects.get().pk),
        storage_location_id=str(StorageLocation.objects.get().pk),
        batch_number="LOT-QA-2",
        invoice_number="QA-02",
    )
    return {**data, **changes}


def photo(color="red"):
    stream = BytesIO()
    Image.new("RGB", (150, 150), color).save(stream, format="PNG")
    return SimpleUploadedFile("private-name.png", stream.getvalue(), content_type="image/png")


def test_one_save_records_purchase_inspection_review_and_public_retail_only(
    staff, details, branch, pharmacist
):
    pack = create(staff, details)
    assert pack["completion"] == ["photo"]
    assert pack["available_quantity"] == 12 and not pack["pharmacy_in_stock"]
    assert pack["batches"][0]["purchase_price"] == "85.23"
    order = PurchaseOrder.objects.get()
    assert order.status == "RECEIVED" and order.received_by == order.approved_by == pharmacist
    assert order.net_total == Decimal("1022.76") and order.payment_status == "UNPAID"
    assert order.status_history.count() == 4
    movement = InventoryTransaction.objects.get(purchase_order=order)
    assert (movement.previous_quantity, movement.resulting_quantity) == (0, 12)
    assert movement.batch.received_date == timezone.localdate()
    assert InventoryQualityInspection.objects.get().to_status == "APPROVED"
    assert PharmacyActivity.objects.get().changes["purchase_order"] == str(order.pk)
    refs = staff.get(ROOT + "references/").json()
    assert all(len(rows) == 1 for rows in refs.values())
    assert refs["locations"][0]["branch_id"] == str(branch.pk)
    assert staff.get(PRODUCTS + "?search=alpha&completion=true&kind=medicine").json()["count"] == 1
    assert staff.get(PRODUCTS + "?kind=other").json()["count"] == 0
    staff.force_authenticate(None)
    for channel in ("web", "mobile"):
        public = staff.get(
            reverse("medicine-detail", args=[pack["id"]]), HTTP_X_DARMALTON_CHANNEL=channel
        )
        assert public.status_code == 200, public.content
        body = public.json()
        assert body["price"] == "120.00" and body["available_quantity"] == 12
        assert body["dispensing_status"] == "non_prescription"
        assert all(
            key not in public.content
            for key in (b"85.23", b"purchase_price", b"supplier", b"QA-LIC", b"inspection_notes")
        )


def test_restock_fefo_prices_audit_and_archive_without_history_loss(staff, details, branch):
    original = create(staff, details)
    batch_id = original["batches"][0]["id"]
    next_pack = action(
        staff,
        original,
        "stock",
        **stock(details, quantity=4, expiry_date=day(20), selling_price="111.50"),
    )
    assert next_pack["available_quantity"] == 16 and len(next_pack["batches"]) == 2
    assert next_pack["batches"][0]["batch_number"] == "LOT-QA-2"
    assert (
        quote_price(Medicine.objects.get(), branch=branch, channel="web")["selling_price"]
        == "111.50"
    )
    action(staff, original, "stock", 400, **stock(details, batch_number="LOT-QA-3"))
    action(staff, next_pack, "stock", 400, **stock(details, batch_number="lot-qa-1"))
    action(staff, next_pack, "", 400, selling_unit="single tablet")
    action(
        staff,
        next_pack,
        "",
        400,
        strength="50 mg",
        classification="non_prescription",
        evidence="other",
    )
    revised = action(
        staff,
        next_pack,
        "prices",
        batch_id=batch_id,
        notes="QA price change",
        purchase_price="90.50",
        selling_price="130.50",
    )
    assert InventoryBatch.objects.get(pk=batch_id).purchase_price == Decimal("90.50")
    assert PurchaseOrder.objects.get(invoice_number="QA-01").items.get().unit_cost == Decimal(
        "85.23"
    )
    assert (
        PharmacyActivity.objects.get(action="PRICES").changes["before_lot"]["purchase_price"]
        == "85.23"
    )
    updated = action(staff, revised, "", description="Updated description", selling_price="140")
    assert {lot["selling_price"] for lot in updated["batches"]} == {"140.00"}
    archived = action(staff, updated, "", status="INACTIVE")
    assert staff.get(reverse("medicine-detail", args=[archived["id"]])).status_code == 404
    assert staff.delete(url(archived)).status_code == 405
    assert InventoryBatch.objects.count() == PurchaseOrder.objects.count() == 2


def test_unverified_and_quarantined_stock_cannot_be_released_without_review(staff, details):
    details["classification"] = "unverified"
    failed = staff.post(PRODUCTS, details, format="json")
    assert failed.status_code == 400
    assert not Medicine.objects.exists()
    details["stock"]["quality_status"] = "QUARANTINED"
    pack = create(staff, details)
    assert not pack["available_quantity"] and "classification" in pack["completion"]
    batch = {"batch_id": pack["batches"][0]["id"], "notes": "QA inspection"}
    action(staff, pack, "safety", 400, action="APPROVE", **batch)
    action(staff, pack, "", 400, classification="prescription")
    reviewed = action(
        staff, pack, "", classification="prescription", evidence="Synthetic authority"
    )
    approved = action(staff, reviewed, "safety", action="APPROVE", **batch)
    assert approved["available_quantity"] == 12 and approved["prescription_required"]
    assert dispensing_status(Medicine.objects.get()) == "prescription"
    action(staff, approved, "safety", 400, action="EXPIRY", quantity=1, **batch)
    action(staff, approved, "safety", 400, action="DAMAGE", quantity=13, **batch)
    damaged = action(staff, approved, "safety", action="DAMAGE", quantity=2, **batch)
    assert damaged["available_quantity"] == 10
    held = action(staff, damaged, "safety", action="RECALL", reference="QA-RECALL", **batch)
    assert held["available_quantity"] == 0 and held["batches"][0]["recalled"]
    assert BatchRecall.objects.get().reason == "QA inspection"
    action(staff, held, "safety", 400, action="APPROVE", **batch)
    action(staff, held, "prices", 400, purchase_price="7", selling_price="12", **batch)


def test_preexisting_historical_lot_stays_unchanged_and_genuine_expiry_is_recorded(staff, details):
    pack = create(staff, details)
    old = InventoryBatch.objects.get()
    old.expiry_date = timezone.localdate() - timedelta(days=1)
    old.source_import_key = "old-import"
    old.save()
    previous = InventoryBatch.objects.values().get()
    pack = staff.get(url(pack)).json()
    assert pack["batches"][0]["historical"]
    action(
        staff, pack, "safety", 400, action="EXPIRY", quantity=1, batch_id=str(old.pk), notes="old"
    )
    fresh = action(staff, pack, "stock", **stock(details, quantity=7))
    assert InventoryBatch.objects.values().get(pk=old.pk) == previous
    assert fresh["available_quantity"] == 7
    lot_id = fresh["batches"][1]["id"]
    InventoryBatch.objects.filter(pk=lot_id).update(expiry_date=timezone.localdate())
    refreshed = staff.get(url(fresh)).json()
    assert refreshed["available_quantity"] == 0
    done = action(
        staff, refreshed, "safety", action="EXPIRY", quantity=7, batch_id=lot_id, notes="QA expiry"
    )
    assert done["batches"][1]["available_quantity"] == 0
    assert InventoryTransaction.objects.get(transaction_type="EXPIRY").quantity == 7


def test_upload_replacement_uses_immutable_identity_and_hides_old_photo(staff, details):
    details["photo_confirmed"] = True
    result = staff.post(
        PRODUCTS, {"payload": json.dumps(details), "photo": photo()}, format="multipart"
    )
    assert result.status_code == 201, result.content
    first = result.json()
    assert first["completion"] == []
    assert first["photo_kind"] == "Pharmacist pack photograph"
    primary = MedicineImage.objects.get()
    assert "private-name" not in primary.image.name and primary.image.name.endswith(".webp")
    change = {"version": first["version"], "photo_confirmed": True}
    update = staff.patch(
        url(first), {"payload": json.dumps(change), "photo": photo("blue")}, format="multipart"
    )
    assert update.status_code == 200, update.content
    second = update.json()
    assert first["photo_url"] != second["photo_url"]
    assert MedicineImage.objects.count() == 2
    assert staff.get(PRODUCTS + "?completion=true").json()["count"] == 0
    public = staff.get(reverse("medicine-detail", args=[first["id"]])).json()
    assert public["retail"]["image_url"] == second["photo_url"] == public["image_url"]
    assert len(public["images"]) == 1 and public["images"][0]["image_url"] == second["photo_url"]
    Medicine.objects.filter(pk=second["id"]).update(strength="changed externally")
    assert "photo" in staff.get(url(second)).json()["completion"]
    public = staff.get(reverse("medicine-detail", args=[second["id"]])).json()
    assert not public["retail"]["image_url"] and not public["images"]


def test_any_late_failure_rolls_back_all_inline_records_and_stored_file(
    staff, details, settings, monkeypatch
):
    details["photo_confirmed"] = True
    broken = SimpleUploadedFile("bad.png", b"bad", content_type="image/png")
    result = staff.post(
        PRODUCTS, {"payload": json.dumps(details), "photo": broken}, format="multipart"
    )
    assert result.status_code == 400

    def fail(**kwargs):
        raise ValidationError("Audit failed.")

    monkeypatch.setattr(PharmacyActivity.objects, "create", fail)
    late = staff.post(
        PRODUCTS, {"payload": json.dumps(details), "photo": photo()}, format="multipart"
    )
    assert late.status_code == 400
    assert not list(settings.MEDIA_ROOT.rglob("*.webp"))
    for model in (
        Medicine,
        MedicineImage,
        PharmacyProduct,
        Manufacturer,
        Category,
        InventoryBatch,
        Warehouse,
        StorageLocation,
        Supplier,
        InventoryTransaction,
        PurchaseOrder,
    ):
        assert not model.objects.exists()


@pytest.mark.parametrize("role", ["ADMIN", "CUSTOMER", "COURIER", "STAFF", "PHARMACIST"])
def test_customer_courier_unassigned_or_technical_admin_has_no_clinical_access(
    api_client, details, branch, role
):
    user = User.objects.create_user(
        "otherrole@example.test", role=role, is_superuser=role == "ADMIN"
    )
    if role != "PHARMACIST":
        ClinicalBranchAssignment.objects.create(user=user, branch=branch)
    assert api_client.get(PRODUCTS).status_code == 401
    api_client.force_authenticate(user)
    assert api_client.get(PRODUCTS).status_code == 403
    assert api_client.get(ROOT + "references/").status_code == 403
    assert api_client.post(PRODUCTS, details, format="json").status_code == 403
    assert not Medicine.objects.exists()


def test_branches_cost_scope_no_unrelated_writes_and_no_legacy_bypass(staff, branch, details):
    pack = create(staff, details)
    other_branch = PharmacyBranch.objects.create(
        name="Other", pharmacy=branch.pharmacy, address_text="Other"
    )
    foreign = InventoryBatch.objects.create(
        medicine_id=pack["id"],
        branch=other_branch,
        batch_number="FORBIDDEN",
        expiry_date=day(90),
        purchase_price=Decimal("99.78"),
        selling_price=Decimal("120.00"),
        available_quantity=44,
    )
    response = staff.get(url(pack))
    assert b"FORBIDDEN" not in response.content and b"99.78" not in response.content
    action(
        staff,
        pack,
        "safety",
        404,
        batch_id=str(foreign.pk),
        action="DAMAGE",
        quantity=1,
        notes="wrong",
    )
    action(staff, pack, "", 403, selling_price="999.00")
    admin = User.objects.create_user("tech@example.test", role=User.Role.ADMIN, is_superuser=True)
    staff.force_authenticate(admin)
    assert (
        staff.patch(
            "/api/v1/staff/medicines/" + pack["id"] + "/", {"brand_name": "Other"}, format="json"
        ).status_code
        == 403
    )
    assert (
        staff.post(
            "/api/v1/medicine-images/",
            {"medicine_id": pack["id"], "image": photo()},
            format="multipart",
        ).status_code
        == 403
    )
    lot = pack["batches"][0]["id"]
    inspect = f"/api/v1/operations/inventory-batches/{lot}/inspect/"
    assert staff.post(inspect, {"decision": "REJECTED"}, format="json").status_code == 403
    assert InventoryBatch.objects.get(pk=lot).quality_status == "APPROVED"


@pytest.mark.parametrize(
    "field,value",
    [
        ("quantity", 0),
        ("purchase_price", "0"),
        ("selling_price", "0.001"),
        ("quality_status", "UNSAFE"),
        ("inspection_notes", ""),
        ("expiry_date", day(0)),
        ("batch_number", ""),
        ("is_active", True),
        ("purchase_price", "-1"),
        ("supplier", {}),
    ],
)
def test_malformed_or_unsafe_receipt_is_rejected_before_writes(staff, details, field, value):
    details["stock"][field] = value
    assert staff.post(PRODUCTS, details, format="json").status_code == 400
    assert not Medicine.objects.exists()


def test_non_drug_product_does_not_require_fabricated_strength_or_bypass_review(staff, details):
    details.update(
        kind="other", strength="", brand_name="QA device", pack_size="1 device", selling_unit="unit"
    )
    with override_settings(PRODUCTION=True):
        device = create(staff, details)
        assert "strength" not in device["completion"]
        assert staff.get(PRODUCTS + "?kind=other").json()["count"] == 1
        assert (
            confirmed_nonprescription(Medicine.objects.all()).get().pk == Medicine.objects.get().pk
        )
        assert dispensing_status(Medicine.objects.get()) == "non_prescription"
        action(staff, device, "", 400, kind="medicine")
        withdrawn = action(staff, device, "", classification="unverified", evidence="QA withdrawal")
        assert withdrawn["classification"] == "unverified"
        assert not confirmed_nonprescription(Medicine.objects.all()).exists()


@pytest.mark.django_db(transaction=True)
def test_concurrent_restock_with_same_version_records_exactly_one_purchase(
    staff, pharmacist, details
):
    if connection.vendor != "postgresql":
        pytest.skip("Requires row locking on PostgreSQL.")
    pack = create(staff, details)
    payload = stock(details, version=pack["version"])
    barrier = Barrier(2)

    def submit():
        try:
            barrier.wait(timeout=10)
            save_product(actor=pharmacist, operation="stock", payload=payload, pack_id=pack["id"])
            return "saved"
        except ValidationError as exc:
            assert "version" in exc.detail
            return "stale"
        finally:
            connections.close_all()

    with ThreadPoolExecutor(max_workers=2) as workers:
        futures = [workers.submit(submit) for _ in range(2)]
        assert sorted(future.result(timeout=20) for future in futures) == ["saved", "stale"]
    assert PurchaseOrder.objects.count() == InventoryTransaction.objects.count() == 2
    assert InventoryBatch.objects.get(batch_number="LOT-QA-2").available_quantity == 12


def test_legacy_workbook_completion_retains_source_and_exact_reference_alias(
    staff, details, medicine, monkeypatch
):
    from catalog import pharmacy_availability
    from catalog.retail_media import illustration_identity

    medicine.sku = "QA-WORKBOOK"
    medicine.source_inventory = {"Medicine Code / SKU": medicine.sku}
    medicine.pack_size = "30 tablets"
    medicine.list_price = Decimal("120.00")
    medicine.save()
    original = medicine.batches.get()
    original.expiry_date = timezone.localdate() - timedelta(days=30)
    original.save()
    entry = {
        "sku": medicine.sku,
        "updated_at": medicine.updated_at.isoformat(),
        "identity": illustration_identity(medicine),
        "display": {"brand": "Validated spelling"},
        "prior_expired": {
            "id": str(original.pk),
            "updated_at": original.updated_at.isoformat(),
            "expiry_date": original.expiry_date.isoformat(),
            "quantity": original.available_quantity,
        },
        "separate_stock_confirmed": True,
    }
    monkeypatch.setattr(pharmacy_availability, "report", lambda: {str(medicine.pk): entry})
    first = staff.get(PRODUCTS + str(medicine.pk) + "/").json()
    assert first["pharmacy_in_stock"] and first["available_quantity"] == 0
    assert {"unit", "classification", "stock"} <= set(first["completion"])
    action(staff, first, "stock", 400, **details["stock"])
    action(staff, first, "", 400, kind="other")
    updated = action(
        staff,
        first,
        "",
        classification="non_prescription",
        evidence="Exact pack decision",
        selling_unit="box of 30 tablets",
    )
    final = action(staff, updated, "stock", **details["stock"])
    assert final["available_quantity"] == 12 and not final["pharmacy_in_stock"]
    assert (
        staff.get(reverse("medicine-detail", args=[medicine.pk])).json()["brand_name"]
        == "Validated spelling"
    )
    assert Medicine.objects.get().source_inventory == medicine.source_inventory
    assert InventoryBatch.objects.get(pk=original.pk).updated_at == original.updated_at


def test_duplicate_pack_inactive_storage_and_unverified_supplier_cannot_receive(staff, details):
    pack = create(staff, details)
    details["brand_name"] = details["brand_name"].upper()
    result = staff.post(PRODUCTS, details, format="json")
    assert result.status_code == 400 and "brand_name" in result.json()["error"]["fields"]
    Supplier.objects.update(is_verified=False)
    action(staff, pack, "stock", 400, **stock(details))
    Supplier.objects.update(is_verified=True)
    StorageLocation.objects.update(is_active=False)
    action(staff, pack, "stock", 400, **stock(details))
    assert PurchaseOrder.objects.count() == InventoryBatch.objects.count() == 1
