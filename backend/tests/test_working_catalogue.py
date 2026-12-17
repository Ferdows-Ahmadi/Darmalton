from io import BytesIO

import pytest
from django.core.exceptions import ValidationError as InvalidModel
from django.core.files.uploadedfile import SimpleUploadedFile
from django.core.management.base import CommandError
from openpyxl import load_workbook
from PIL import Image

from accounts.models import User
from catalog.dispensing import dispensing_status
from catalog.management.commands.load_catalogue import install
from catalog.models import (
    CatalogueProposal,
    ClinicalBranchAssignment,
    InventoryBatch,
    Medicine,
)
from catalog.working_catalogue import new
from catalog.working_workbook import HEADERS
from operations.models import StoreControls

pytestmark = pytest.mark.django_db
URL = "/api/v1/staff/catalogue/"
FIELDS = {
    "kind": "medicine",
    "brand_name": "Synthetic review pack",
    "brand_name_dari": "نمونه",
    "brand_name_pashto": "ازموینه",
    "generic_name": "Sample",
    "manufacturer": "Pharmacy QA",
    "category": "Sample category",
    "dosage_form": "Sample tablet",
    "pack_size": "30 tablets",
    "strength": "2 mg",
    "barcode": "000315",
    "selling_unit": "box",
    "selling_price": "51.25",
    "purchase_cost": "27.33",
}


@pytest.fixture
def admin():
    return User.objects.create_user("owner@example.test", role=User.Role.ADMIN)


@pytest.fixture
def pharmacist(branch):
    actor = User.objects.create_user("pharmacist@example.test", role=User.Role.PHARMACIST)
    ClinicalBranchAssignment.objects.create(user=actor, branch=branch)
    return actor


@pytest.fixture
def client(api_client, pharmacist, tmp_path, settings):
    settings.MEDIA_ROOT = tmp_path
    api_client.force_authenticate(pharmacist)
    return api_client


def send(client, path, data):
    result = client.post(path, data, format="json")
    assert result.status_code == 200, result.content[:500]
    return result.json()


def act(client, item, action, **details):
    item.update(
        send(
            client,
            URL + item["id"] + "/",
            {"action": action, "revision": item["revision"], **details},
        )
    )


def publish(client, item):
    act(client, item, "publish", verified=True, classification="prescription", notes="Evidence 01")


def photo(color):
    out = BytesIO()
    Image.new("RGB", (180, 180), color).save(out, "PNG")
    return SimpleUploadedFile("box.png", out.getvalue(), content_type="image/png")


def upload(client, item, color):
    result = client.post(
        URL + item["id"] + "/",
        {"action": "upload", "revision": str(item["revision"]), "photo": photo(color)},
        format="multipart",
    )
    assert result.status_code == 200, result.content[:500]
    item.update(result.json())


def test_private_saved_even_if_completely_empty(client, admin, user):
    client.force_authenticate(admin)
    item = send(client, URL, {"action": "create"})
    assert not Medicine.objects.exists()
    act(client, item, "save", fields={"strength": "5 mg"})
    assert client.get(URL).json()["records"][0]["fields"] == {"strength": "5 mg"}
    path = URL + item["id"] + "/"
    assert (
        client.post(
            path, {"action": "save", "fields": {}, "revision": 1}, format="json"
        ).status_code
        == 400
    )
    assert (
        client.post(
            path, {"action": "publish", "revision": item["revision"]}, format="json"
        ).status_code
        == 403
    )
    assert client.get(path).json()["history"][0]["action"] == "SAVE"
    for actor in (
        user,
        User.objects.create_user("una@example.test", role="PHARMACIST"),
        User.objects.create_user("staff@example.test", role="STAFF"),
    ):
        client.force_authenticate(actor)
        for suffix in ("", "?export=xlsx", "?photo=IMG069"):
            assert client.get(URL + suffix).status_code == 403
        assert client.post(path, {"action": "save"}, format="json").status_code == 403


def test_verified_conversion_gallery_and_archive(client, user, settings):
    item = send(client, URL, {"action": "create", "fields": FIELDS})
    upload(client, item, "blue")
    upload(client, item, "red")
    row = client.get(URL).json()["records"][0]
    assert len(row["photos"]) == 2
    url = URL + "?photo=" + row["photos"][0]
    assert client.get(url)["Cache-Control"] == "private, no-store"
    act(client, item, "convert", notes="Exact identity")
    med = Medicine.objects.get()
    assert med.status == "DRAFT" and not InventoryBatch.objects.exists()
    assert client.get("/api/v1/medicines/").json()["count"] == 0
    settings.PRODUCTION = True
    publish(client, item)
    med.refresh_from_db()
    assert dispensing_status(med) == "prescription"
    assert med.images.count() == 2 and med.status == "ACTIVE"
    client.force_authenticate(user)
    assert client.get(url).status_code == 403
    public = client.get(f"/api/v1/medicines/{med.pk}/")
    assert public.status_code == 200, public.content[:300]
    assert len(public.json()["images"]) == 2
    assert "27.33" not in public.content.decode()
    assert "purchase_cost" not in public.content.decode()
    client.force_authenticate(med.current_dispensing_review.reviewer)
    ids = client.get(URL).json()["records"][0]["photos"]
    act(client, item, "save", photos=ids[1:])
    publish(client, item)
    med.refresh_from_db()
    assert med.images.count() == 1
    act(client, item, "archive")
    assert client.get("/api/v1/medicines/").json()["count"] == 0
    act(client, item, "restore")
    assert Medicine.objects.get().status == "INACTIVE"
    publish(client, item)
    assert Medicine.objects.get().status == "ACTIVE"


def test_block_duplicate_and_recheck_live_pack(client):
    item = send(client, URL, {"action": "create", "fields": FIELDS})
    publish(client, item)
    duplicate = send(client, URL, {"action": "create", "fields": {**FIELDS, "barcode": ""}})
    assert client.get(URL).json()["records"][0]["duplicates"]
    decision = {
        "action": "publish",
        "verified": True,
        "classification": "prescription",
        "notes": "Test",
    }
    assert (
        client.post(
            URL + duplicate["id"] + "/",
            {**decision, "revision": duplicate["revision"]},
            format="json",
        ).status_code
        == 400
    )
    assert Medicine.objects.count() == 1
    med = Medicine.objects.get()
    med.description = "changed elsewhere"
    med.save()
    assert (
        client.post(
            URL + item["id"] + "/", {**decision, "revision": item["revision"]}, format="json"
        ).status_code
        == 400
    )
    act(client, item, "refresh")
    assert CatalogueProposal.objects.get(pk=item["id"]).fields["description"] == "changed elsewhere"


def test_reject_requires_correction_and_preserves_current_listing(client):
    item = send(client, URL, {"action": "create", "fields": FIELDS})
    publish(client, item)
    act(client, item, "save", fields={"description": "Unreviewed"})
    act(client, item, "reject", notes="Record lacks source")
    row = client.get(URL).json()["records"][0]
    assert row["rejected"] and not row["pending"]
    assert Medicine.objects.get().description == ""
    denied = client.post(
        URL + item["id"] + "/",
        {
            "action": "publish",
            "notes": "attempt",
            "revision": item["revision"],
            "verified": True,
            "classification": "prescription",
        },
        format="json",
    )
    assert denied.status_code == 400
    act(client, item, "save", fields={"description": "Revised"})
    publish(client, item)
    assert Medicine.objects.get().description == "Revised"


def test_round_trip_excel_is_only_a_draft_and_preflight_is_atomic(client, pharmacist):
    row = new(pharmacist, "P-001", {**FIELDS, "brand_name": "=SUM(A1:B1)"})
    result = client.get(URL + "?export=xlsx")
    book = load_workbook(BytesIO(result.content))
    table = book.active
    assert table["C2"].data_type == "s"
    assert tuple(c.value for c in table[1]) == HEADERS
    table["C2"] = "New name"
    table["A3"] = "P-002"
    table["C3"] = "Another product"
    buf = BytesIO()
    book.save(buf)

    def request(confirm=""):
        file = SimpleUploadedFile("drafts.xlsx", buf.getvalue())
        return client.post(
            URL, {"action": "excel", "file": file, "confirm": confirm}, format="multipart"
        )

    preview = request()
    assert preview.status_code == 200, preview.content[:300]
    assert len(preview.json()["changes"]) == 2
    assert CatalogueProposal.objects.count() == 1
    assert request("wrong").status_code == 400
    assert request(preview.json()["digest"]).status_code == 200
    row.refresh_from_db()
    assert row.fields["brand_name"] == "New name"
    assert row.fields["barcode"] == "000315"
    assert CatalogueProposal.objects.count() == 2 and Medicine.objects.count() == 0
    assert request().status_code == 400


def test_private_import_rejects_other_files_and_open_checkout(settings):
    settings.COMMERCIAL_ORDERING_OPEN = True
    with pytest.raises(CommandError, match="Close ordering"):
        install(b"unauthorized", apply=True)
    settings.COMMERCIAL_ORDERING_OPEN = False
    with pytest.raises(CommandError, match="Unexpected intake"):
        install(b"unauthorized", apply=True)


def test_optional_photo_policy_only_gates_publication(client):
    StoreControls.objects.update_or_create(pk=1, defaults={"require_photo": True})
    item = send(client, URL, {"action": "create", "fields": FIELDS})
    act(client, item, "convert", notes="Identified")
    assert "photos" in client.get(URL).json()["records"][0]["missing"]
    with pytest.raises(InvalidModel):
        Medicine.objects.filter(sku=item["sku"]).update(status="ACTIVE")
    denied = client.post(
        URL + item["id"] + "/",
        {
            "action": "publish",
            "verified": True,
            "revision": item["revision"],
            "notes": "Test",
            "classification": "prescription",
        },
        format="json",
    )
    assert denied.status_code == 400 and Medicine.objects.get().status == "DRAFT"
    upload(client, item, "red")
    publish(client, item)
    assert Medicine.objects.get().status == "ACTIVE"


def test_lot_export_restricted_to_assigned_clinician(client, medicine, admin):
    assert client.get(URL + "?export=original").status_code == 403
    file = client.get(URL + "?export=xlsx")
    book = load_workbook(BytesIO(file.content))
    assert book["Assigned lots"]["A2"].value == medicine.sku
    client.force_authenticate(admin)
    file = client.get(URL + "?export=xlsx")
    assert "Assigned lots" not in load_workbook(BytesIO(file.content)).sheetnames
    assert client.get(URL + "?export=original").status_code == 404
