"""Private supplier intake does not represent a dispensing decision."""

from copy import deepcopy
from hashlib import sha256
from unittest.mock import patch
from zipfile import ZipFile

import pytest
from django.core.exceptions import ValidationError
from django.urls import reverse
from openpyxl import Workbook

from catalog import supplier
from catalog.models import DosageForm, InventoryBatch, Medicine, SupplierReview

pytestmark = pytest.mark.django_db


@pytest.fixture
def data():
    return {
        "workbook": "review.xlsx",
        "workbook_sha256": "a" * 64,
        "archive": "photos.zip",
        "archive_sha256": "b" * 64,
        "worksheet": "Medicines",
        "rows": [
            dict(
                sku="MED-0001",
                row=4,
                scope="new",
                brand="Sample",
                form="Capsule",
                generic="Sample ingredient",
                strength="20 mg",
                maker="Example",
                pack="14 units",
                primary=supplier.NEW,
                draft_eligible=True,
                question="Confirm pack and source.",
                flags=["NO PRICE", "NO PHOTO"],
            )
        ],
    }


def run(data, **kwargs):
    # Exercise transactional behavior on pytest's isolated database, never on a real stage.
    with patch.object(supplier, "require_stage"):
        return supplier.reconcile(data, **kwargs)


def test_stage_rejects_an_ordinary_database_and_live_flags(data, settings):
    settings.SUPPLIER_STAGE_DB = ""
    with pytest.raises(ValidationError):
        supplier.reconcile(data, apply=True)
    settings.PRODUCTION = True
    with pytest.raises(ValidationError):
        supplier.reconcile(data)
    assert not Medicine.objects.exists()


def test_dry_run_replay_rollback_and_visibility(data, api_client):
    original = run(data)
    assert original["before"] == original["after"] and original["projected"]["drafts"] == 1
    assert not Medicine.objects.exists() and not DosageForm.objects.exists()
    first = run(data, apply=True)
    assert first["rows"] == original["rows"]
    assert run(data, apply=True)["rows"][0]["action"] == "unchanged"
    item = Medicine.objects.get()
    assert item.list_price is None and item.status == "DRAFT"
    assert item.current_dispensing_review is None and not InventoryBatch.objects.exists()
    assert api_client.get(f"/api/v1/medicines/{item.pk}/").status_code == 404
    assert api_client.get("/api/v1/medicines/").data["count"] == 0
    with pytest.raises(ValidationError):
        Medicine.objects.filter(pk=item.pk).update(status="ACTIVE")
    run(data, apply=True, rollback=True)
    assert Medicine.objects.get().status == "INACTIVE"
    run(data, apply=True)
    assert Medicine.objects.get().pk == item.pk and Medicine.objects.get().status == "DRAFT"


def test_hold_line_never_creates_a_medicine(data):
    data["rows"][0].update(primary="IMAGE CONFLICT", draft_eligible=False, form="")
    run(data, apply=True)
    assert not Medicine.objects.exists()
    proposal = SupplierReview.objects.get()
    assert proposal.question and not proposal.medicine_id


def test_duplicate_identity_rolls_back_every_line_and_distinct_pack_is_retained(data):
    first = data["rows"][0]
    second = dict(first, sku="MED-0002", row=5, brand="  SAMPLE", strength="۲۰mg")
    data["rows"].append(second)
    with pytest.raises(ValidationError, match="duplicate pack"):
        run(data, apply=True)
    assert not Medicine.objects.exists() and not SupplierReview.objects.exists()
    second.update(pack="28 units")
    run(data, apply=True)
    assert Medicine.objects.count() == 2


def test_recorded_changes_prevent_rollback_or_silent_reimport(data):
    run(data, apply=True)
    revised = deepcopy(data)
    revised["rows"][0]["question"] = "New evidence"
    with pytest.raises(ValidationError, match="changed evidence"):
        run(revised, apply=True)
    med = Medicine.objects.get()
    med.strength = "Changed during review"
    med.save()
    for undo in [True, False]:
        with pytest.raises(ValidationError, match="edited"):
            run(data, apply=True, rollback=undo)
    assert SupplierReview.objects.get().archived_at is None


def test_existing_pack_preserves_authoritative_price(data, medicine):
    medicine.list_price = "120.00"
    medicine.save()
    row = data["rows"][0]
    row.update(
        scope="existing",
        sku=medicine.sku,
        primary="PRICE CONFLICT",
        draft_eligible=False,
        source_price_afn="20",
        approved_price_afn="120",
        matched_sku=medicine.sku,
    )
    run(data, apply=True)
    medicine.refresh_from_db()
    assert medicine.list_price == 120 and SupplierReview.objects.get().medicine == medicine
    assert Medicine.objects.count() == 1


def test_source_references_and_asset_integrity_are_required(data, tmp_path):
    source = tmp_path / data["workbook"]
    book = Workbook()
    sheet = book.active
    sheet.title = "Medicines"
    sheet.append(["Field"])
    sheet.append([])
    sheet.append([])
    sheet.append(
        [
            "MED-0001",
            "Sample ingredient",
            "Sample",
            None,
            "20mg",
            "Capsule",
            None,
            "Example",
            None,
            "14 units",
            None,
            None,
            None,
            None,
            "Internal",
        ]
    )
    book.save(source)
    book.close()
    archive = tmp_path / data["archive"]
    with ZipFile(archive, "w") as z:
        z.writestr("original.jpg", b"invalid")
    data.update(workbook_sha256=supplier.sha(source), archive_sha256=supplier.sha(archive))
    supplier.validate_files(data, source, archive, tmp_path)
    row = data["rows"][0]
    row["strength"] = "10 mg"
    with pytest.raises(ValidationError, match="strength"):
        supplier.validate_files(data, source, archive, tmp_path)
    row.update(
        strength="20mg",
        photo_id="A",
        photo_path="photos/test.jpg",
        photo_sha256="0" * 64,
        original_photo_path="original.jpg",
        original_photo_sha256=sha256(b"invalid").hexdigest(),
    )
    (tmp_path / "photos").mkdir()
    p = tmp_path / "photos/test.jpg"
    p.write_bytes(b"invalid")
    with pytest.raises(ValidationError, match="changed"):
        supplier.validate_files(data, source, archive, tmp_path)
    row["photo_sha256"] = supplier.sha(p)
    with pytest.raises(ValidationError, match="valid JPEG"):
        supplier.validate_files(data, source, archive, tmp_path)
    data["rows"] = []
    with pytest.raises(ValidationError, match="exactly once"):
        supplier.validate_files(data, source, archive, tmp_path)


def test_admin_review_is_private_read_only(data, user, client):
    from django.contrib.auth.models import Permission

    run(data, apply=True)
    r = SupplierReview.objects.get()
    detail = reverse("admin:catalog_supplierreview_change", args=[r.pk])
    photo = reverse("admin:catalog_supplierreview_photo", args=[r.pk])
    assert client.get(detail).status_code == 302
    user.is_staff = True
    user.save()
    client.force_login(user)
    assert client.get(detail).status_code == 403 and client.get(photo).status_code == 404
    user.user_permissions.add(Permission.objects.get(codename="view_supplierreview"))
    assert client.get(detail).status_code == 200
    assert client.post(detail, {"name": "Override"}).status_code == 403
    assert client.get(photo).status_code == 404
