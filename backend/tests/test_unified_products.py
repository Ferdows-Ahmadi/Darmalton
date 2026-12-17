import json
from datetime import timedelta
from io import BytesIO
from uuid import uuid4

import pytest
from django.core.files.uploadedfile import SimpleUploadedFile
from django.utils import timezone
from openpyxl import load_workbook
from PIL import Image

from accounts.models import User
from catalog.models import (
    CatalogueProposal,
    ClinicalBranchAssignment,
    InventoryBatch,
    Medicine,
    SupplierReview,
)
from catalog.unified import overview
from operations.models import InventoryTransaction, StoreControls

pytestmark = pytest.mark.django_db
URL = "/api/v1/staff/products/"
PACK = {
    "brand_name": "Training medicine",
    "manufacturer": "Training maker",
    "category": "Example",
    "strength": "20 mg",
    "dosage_form": "Tablet",
    "selling_unit": "Box",
    "pack_size": "10 tablets",
    "selling_price": "15",
    "purchase_cost": "10",
    "barcode": "049921",
}
APPROVE = {
    "verify": True,
    "classification": "non_prescription",
    "evidence": "Verified training pack",
}


@pytest.fixture
def pharmacist(branch):
    actor = User.objects.create_user("pharmacist@example.test", role=User.Role.PHARMACIST)
    ClinicalBranchAssignment.objects.create(user=actor, branch=branch)
    return actor


@pytest.fixture
def client(pharmacist, api_client, tmp_path, settings):
    settings.MEDIA_ROOT = tmp_path
    api_client.force_authenticate(pharmacist)
    return api_client


def submit(client, data, path=URL):
    r = client.post(path, data, format="json")
    assert r.status_code == 200, r.content[:600]
    return r.json()["id"]


def test_name_only_then_edit_and_publish(client):
    key = str(uuid4())
    payload = {"fields": {"brand_name": PACK["brand_name"]}, "key": key}
    uid = submit(client, payload)
    assert submit(client, payload) == uid
    assert client.post(URL, {"fields": payload["fields"]}, format="json").status_code == 400
    assert not Medicine.objects.exists()
    path = f"{URL}{uid}/"
    detail = client.get(path).json()
    assert "incomplete" in detail["flags"] and not detail["linked"]
    edit = {"fields": PACK, "signature": detail["signature"]}
    uid = submit(client, edit, path)
    assert Medicine.objects.get(pk=uid).status == "DRAFT"
    assert client.post(path, edit, format="json").status_code == 400
    assert client.get(URL).json()["count"] == 1
    assert client.get(URL + "?search=049921").json()["count"] == 1
    assert client.get(URL + "?search=unknown").json()["count"] == 0
    path = f"{URL}{uid}/"
    detail = client.get(path).json()
    submit(client, {"signature": detail["signature"], **APPROVE}, path)
    current = client.get(path).json()
    assert current["active"] and "incomplete" not in current["flags"]
    assert current["manufacturer"] == "Training maker" and current["selling_price"] == "15.00"
    submit(
        client,
        {"signature": current["signature"], "fields": {"description": "New instructions"}},
        path,
    )
    assert Medicine.objects.get(pk=uid).description == "New instructions"


def test_supplier_unresolved_preserves_evidence_and_never_auto_approves(client):
    source = SupplierReview.objects.create(
        sku="UNRESOLVED", scope="new", name="Unknown pack", evidence={"source": {"B": "Original"}}
    )
    row = CatalogueProposal.objects.create(
        sku=source.sku, source=source, fields={"brand_name": source.name}
    )
    path = f"{URL}{row.pk}/"
    detail = client.get(path).json()
    assert detail["source"]["origin"]["B"] == "Original"
    assert client.get(URL + "?filter=review").json()["count"] == 1
    assert client.get(URL + "?filter=pending").json()["count"] == 0
    submit(client, {"fields": {"brand_name": "An unrelated manual draft"}})
    assert client.get(URL + "?filter=review").json()["count"] == 1
    submit(client, {"signature": detail["signature"], "fields": PACK}, path)
    assert not Medicine.objects.exists()
    detail = client.get(path).json()
    submit(
        client,
        {"signature": detail["signature"], "fields": {"resolution": "Confirmed physical identity"}},
        path,
    )
    source.refresh_from_db()
    assert source.evidence["source"]["B"] == "Original"
    assert Medicine.objects.get().status == "DRAFT"
    assert client.get(URL).json()["count"] == 2
    assert client.get(URL + "?filter=review").json()["count"] == 1


def test_mixed_inventory_filters_reservations_and_adjustment(client, pharmacist, branch):
    uid = submit(client, {"fields": PACK, **APPROVE})
    for n, days, quality in [(5, 10, "APPROVED"), (6, -1, "APPROVED"), (7, 45, "QUARANTINED")]:
        InventoryBatch.objects.create(
            medicine_id=uid,
            branch=branch,
            batch_number=str(n),
            expiry_date=timezone.localdate() + timedelta(days=days),
            available_quantity=n,
            quality_status=quality,
            purchase_price=10,
            selling_price=15,
        )
    counts = overview(pharmacist, branch.pk)
    assert (
        counts["total"]
        == counts["low"]
        == counts["quarantine"]
        == counts["expiring"]
        == counts["expired"]
        == 1
    )
    assert counts["out"] == 0
    StoreControls.objects.create(warn_days=5)
    assert client.get(URL + "?filter=expiring").json()["count"] == 0
    path = f"{URL}{uid}/"
    detail = client.get(path).json()
    assert detail["available"] == 5 and detail["physical"] == 18
    lot = next(b for b in detail["batches"] if b["batch"] == "5")
    count = {
        "signature": detail["signature"],
        "action": "stock",
        "operation": "COUNT",
        "batch_id": lot["id"],
        "quantity": 3,
        "reserved": 0,
        "notes": "Counted",
    }
    submit(client, count, path)
    assert client.post(path, count, format="json").status_code == 400
    assert InventoryTransaction.objects.get().resulting_quantity == 3
    detail = client.get(path).json()
    assert detail["available"] == 3 and detail["history"][0]["quantity"] == 2
    submit(client, {"signature": detail["signature"], "action": "archive"}, path)
    assert client.get(URL + "?filter=inactive").json()["count"] == 1
    assert InventoryBatch.objects.count() == 3
    archived = client.get(path).json()
    submit(client, {"signature": archived["signature"], "action": "restore"}, path)
    restored = client.get(path).json()
    assert "inactive" not in restored["flags"]
    assert not restored["active"] and restored["available"] == 0
    submit(client, {"signature": restored["signature"], **APPROVE}, path)
    assert client.get(path).json()["active"]


@pytest.mark.parametrize("verified", (True, False))
def test_embedded_receipt_and_replay(client, verified):
    data = {"fields": PACK, "quantity": 100, "key": str(uuid4())}
    if verified:
        data.update(
            **APPROVE,
            expiry_date=str(timezone.localdate() + timedelta(days=140)),
            batch_number="LOCAL1",
        )
    uid = submit(client, data)
    assert submit(client, data) == uid
    detail = client.get(f"{URL}{uid}/").json()
    assert detail["physical"] == 100
    assert detail["available"] == (100 if verified else 0)
    assert detail["held"] == (0 if verified else 100)


def test_legacy_inactive_pack_restores_for_review_only(client, medicine):
    medicine.sku = "OLD-PACK-001"
    medicine.status = Medicine.Status.INACTIVE
    medicine.save()
    path = f"{URL}{medicine.pk}/"
    archived = client.get(path).json()
    submit(client, {"signature": archived["signature"], "action": "restore"}, path)
    review = client.get(path).json()
    assert review["proposed"] and "inactive" not in review["flags"]
    assert not review["active"] and review["available"] == 0


def test_admin_without_clinical_rights_and_customer(client, user, branch):
    uid = submit(client, {"fields": PACK, **APPROVE})
    client.force_authenticate(User.objects.create_user("owner@example.test", role=User.Role.ADMIN))
    path = f"{URL}{uid}/"
    result = client.get(path).json()
    assert result["available"] is None and "purchase_cost" not in result["fields"]
    assert client.get(URL + f"?branch={branch.pk}").status_code == 403
    assert (
        client.post(path, {"signature": result["signature"], **APPROVE}, format="json").status_code
        == 403
    )
    submit(client, {"fields": {"brand_name": "New entry", "manufacturer": "Another manufacturer"}})
    client.force_authenticate(user)
    assert client.get(URL).status_code == 403
    assert client.get(URL + "?export=xlsx").status_code == 403
    assert client.post(URL, {"fields": {"brand_name": "Unsafe"}}, format="json").status_code == 403


def test_nonmedicines_photos_and_excel(client):
    raw = BytesIO()
    Image.new("RGB", (160, 190), "red").save(raw, "PNG")
    form = {
        "product_type": "equipment",
        "fields": {k: v for k, v in PACK.items() if k not in ("dosage_form", "strength")},
        **APPROVE,
    }
    r = client.post(
        URL,
        {
            "payload": json.dumps(form),
            "photo": SimpleUploadedFile("photo.png", raw.getvalue(), content_type="image/png"),
        },
        format="multipart",
    )
    assert r.status_code == 200, r.content[:500]
    row = client.get(URL).json()["results"][0]
    assert row["type"] == "equipment" and row["active"] and row["photos"]
    assert client.get(URL + "?photo=" + row["photos"][0]).status_code == 200
    book = load_workbook(BytesIO(client.get(URL + "?export=xlsx").content))
    assert book["Inventory"]["A2"].value == PACK["brand_name"]
    sheet = book["Products"]
    sheet.append([None, None, "Second product"])
    out = BytesIO()
    book.save(out)

    def apply(digest):
        return client.post(
            URL,
            {
                "file": SimpleUploadedFile("products.xlsx", out.getvalue()),
                "action": "excel",
                "digest": digest,
            },
            format="multipart",
        )

    preview = apply("")
    assert preview.status_code == 200, preview.content[:600]
    assert preview.json()["count"] == 1 and CatalogueProposal.objects.count() == 1
    assert apply(preview.json()["digest"]).status_code == 200
    assert apply(preview.json()["digest"]).status_code == 400
    assert CatalogueProposal.objects.count() == 2 and Medicine.objects.count() == 1


def test_stale_proposal_requires_reconciliation(client):
    uid = submit(client, {"fields": PACK, **APPROVE})
    path = f"{URL}{uid}/"
    current = client.get(path).json()
    submit(
        client,
        {"signature": current["signature"], "fields": {"brand_name": "Proposed change"}},
        path,
    )
    assert not client.get(path).json()["stale"]
    # A separate safety workflow has saved the listed product profile.
    Medicine.objects.get(pk=uid).pharmacy_product.save()
    stale = client.get(path).json()
    assert stale["stale"]
    response = client.post(path, {"signature": stale["signature"], **APPROVE}, format="json")
    assert response.status_code == 400
    submit(client, {"action": "refresh", "signature": stale["signature"]}, path)
    refreshed = client.get(path).json()
    assert not refreshed["stale"] and refreshed["name"] == PACK["brand_name"]
