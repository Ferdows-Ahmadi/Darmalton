"""A pharmacy availability report is separate from allocatable online stock."""

import json
from datetime import timedelta
from io import BytesIO

import pytest
from django.core.files.uploadedfile import SimpleUploadedFile
from django.utils import timezone
from PIL import Image
from rest_framework.exceptions import ValidationError

from accounts.models import User
from catalog import pharmacy_availability as availability
from catalog.dispensing import require_dispensing_clearance
from catalog.models import InventoryBatch, Medicine, MedicineImage
from catalog.pricing import eligible_batches, quote_price
from catalog.retail_media import illustration_identity, retail_image

pytestmark = pytest.mark.django_db
PATH = "/api/v1/medicines/"
FILTER = {"in_stock": "true", "include_pharmacy": "true"}


@pytest.fixture
def pack(medicine):
    return Medicine.objects.create(
        sku="REPORT-001",
        brand_name="Test pack",
        strength="5 mg",
        pack_size="10 tablets",
        manufacturer=medicine.manufacturer,
        dosage_form=medicine.dosage_form,
        category=medicine.category,
        source_inventory={"Medicine Code / SKU": "REPORT-001"},
    )


@pytest.fixture
def manifest(pack, monkeypatch, tmp_path, settings):
    settings.MEDIA_ROOT = tmp_path / "media"
    monkeypatch.setattr(availability, "__file__", str(tmp_path / "pharmacy_availability.py"))
    availability.report.cache_clear()

    def write(**fields):
        record = {
            "sku": pack.sku,
            "updated_at": pack.updated_at.isoformat(),
            "identity": illustration_identity(pack),
            **fields,
        }
        (tmp_path / "pharmacy_report.json").write_text(
            json.dumps({str(pack.pk): record}), encoding="utf8"
        )
        availability.report.cache_clear()

    yield write
    availability.report.cache_clear()


def results(client, pack, **filters):
    response = client.get(PATH, {"search": pack.sku, **filters})
    assert response.status_code == 200
    return response.data["results"]


def test_missing_manifest_preserves_default_stock_semantics(api_client, pack, manifest):
    assert availability.report() == {}
    assert results(api_client, pack)[0]["pharmacy_in_stock"] is False
    assert results(api_client, pack, **FILTER) == []


def test_owner_report_is_opt_in_and_cannot_make_a_pack_orderable(
    api_client, pack, manifest, branch
):
    manifest()
    assert availability.reported(pack)
    assert results(api_client, pack, in_stock="true") == []
    assert results(api_client, pack, **FILTER, min_price="1") == []
    assert results(api_client, pack, **FILTER, prescription_required="false") == []
    rows = results(api_client, pack, **FILTER, family_listing="true", include_variants="false")
    assert len(rows) == 1
    detail = api_client.get(f"{PATH}{pack.pk}/?include_variants=true").data
    for row in [rows[0], detail, *detail["family_variants"]]:
        assert row["pharmacy_in_stock"] is True
        assert row["in_stock"] is False
        assert row["available_quantity"] == 0
        assert row["price"] is None
        assert row["dispensing_status"] == "unverified"
        assert "source_inventory" not in row
    assert not pack.batches.exists()
    assert not eligible_batches(pack, branch).exists()
    assert quote_price(pack, branch)["selling_price"] is None
    with pytest.raises(ValidationError, match="pharmacist"):
        require_dispensing_clearance(pack)


def test_staff_stock_fields_ignore_pharmacy_report(api_client, pack, manifest, user):
    manifest()
    user.is_staff = True
    user.role = User.Role.PHARMACIST
    user.save(update_fields=["role", "is_staff"])
    api_client.force_authenticate(user)
    response = api_client.get("/api/v1/staff/medicines/", {"search": pack.sku, **FILTER})
    assert response.status_code == 200
    (row,) = response.data["results"]
    assert row["sku"] == pack.sku
    assert "pharmacy_in_stock" not in row
    assert not row["in_stock"] and row["available_quantity"] == 0 and row["price"] is None


@pytest.mark.parametrize(
    "changes",
    [
        {"expiry_date": timezone.localdate() - timedelta(days=1)},
        {"quality_status": InventoryBatch.QualityStatus.QUARANTINED},
        {"quality_status": InventoryBatch.QualityStatus.REJECTED},
        {"available_quantity": 0},
        {"is_active": False},
    ],
)
def test_any_inventory_history_supersedes_report(api_client, pack, manifest, branch, changes):
    manifest()
    fields = {"expiry_date": timezone.localdate() + timedelta(days=30), "available_quantity": 7}
    InventoryBatch.objects.create(
        medicine=pack,
        branch=branch,
        batch_number="TEST",
        selling_price=4,
        purchase_price=2,
        **{**fields, **changes},
    )
    assert not availability.reported(pack)
    assert results(api_client, pack, **FILTER) == []
    row = results(api_client, pack)[0]
    assert not row["pharmacy_in_stock"] and not row["in_stock"]
    assert row["price"] is None and row["available_quantity"] == 0


def test_tracked_batches_keep_fefo_and_authoritative_prices(api_client, pack, manifest, branch):
    manifest()
    for days, price in [(90, 9), (30, 3)]:
        InventoryBatch.objects.create(
            medicine=pack,
            branch=branch,
            batch_number=f"TEST-{days}",
            expiry_date=timezone.localdate() + timedelta(days=days),
            selling_price=price,
            purchase_price=2,
            available_quantity=4,
        )
    assert not availability.reported(pack)
    assert list(eligible_batches(pack, branch).values_list("batch_number", flat=True)) == [
        "TEST-30",
        "TEST-90",
    ]
    for query in [FILTER, {"in_stock": "true"}]:
        row = results(api_client, pack, **query)[0]
        assert not row["pharmacy_in_stock"] and row["in_stock"]
        assert row["price"] == "3.00" and row["available_quantity"] == 8
        assert row["dispensing_status"] == "unverified"


def test_changed_pack_and_mismatched_sku_invalidate_report(api_client, pack, manifest):
    manifest(sku="OTHER-002")
    assert not availability.reported(pack)
    assert results(api_client, pack, **FILTER) == []
    manifest()
    assert availability.reported(pack)
    pack.strength = "10 mg"
    pack.save()
    assert not availability.reported(pack)
    assert results(api_client, pack, **FILTER) == []
    assert not results(api_client, pack)[0]["pharmacy_in_stock"]


def test_display_labels_are_read_only_and_require_an_exact_binding(api_client, pack, manifest):
    label = {"en": "10 tablets", "fa": "۱۰ تابلیت", "ps": "۱۰ ګولۍ"}
    display = {"brand": "Test Pack", "pack": label}
    manifest(display=display)
    row = results(api_client, pack)[0]
    assert row["brand_name"] == row["retail"]["name"]["en"] == display["brand"]
    assert row["pack_size"] == label["en"] and row["retail"]["pack"] == label
    pack.refresh_from_db()
    assert pack.brand_name == "Test pack"
    manifest(display=display, identity="incorrect")
    assert results(api_client, pack)[0]["brand_name"] == pack.brand_name
    manifest(display=display)
    pack.brand_name = "Edited"
    pack.save()
    assert results(api_client, pack)[0]["brand_name"] == "Edited"


def test_photo_is_bound_to_pack_and_file_and_withdrawals_win(api_client, pack, manifest):
    data = BytesIO()
    Image.new("RGB", (160, 160), "white").save(data, "WEBP")
    photo = MedicineImage.objects.create(
        medicine=pack,
        is_primary=True,
        image=SimpleUploadedFile("test.webp", data.getvalue(), "image/webp"),
    )
    fields = {
        "photo_id": str(photo.pk),
        "photo_file": photo.image.name,
        "kind": "Supplier pack photograph",
    }
    manifest(**fields)
    row = results(api_client, pack)[0]
    assert row["retail"]["image_kind"] == fields["kind"]
    for key in ("thumbnail_url", "detail_image_url", "image_url"):
        assert row["retail"][key].endswith(f"/medicine-images/{photo.pk}/content/")
    manifest(**{**fields, "photo_file": "other.webp"})
    assert retail_image(pack, str) == ("fallback", None)
    manifest(withdrawn_id=str(photo.pk))
    assert retail_image(pack, str) == ("fallback", None)
    manifest(**fields)
    pack.pack_size = "20 tablets"
    pack.save()
    assert retail_image(pack, str) == ("fallback", None)
    manifest(**fields)
    photo.image.storage.delete(photo.image.name)
    assert retail_image(pack, str) == ("fallback", None)


@pytest.mark.parametrize(
    "change", ["remove", "edit", "quarantine", "extra", "renew", "unconfirmed"]
)
def test_separate_replacement_report_never_revives_expired_stock(
    api_client, pack, manifest, branch, change
):
    old = InventoryBatch.objects.create(
        medicine=pack,
        branch=branch,
        batch_number="EXPIRED",
        expiry_date=timezone.localdate() - timedelta(days=90),
        selling_price=4,
        purchase_price=2,
        available_quantity=47,
    )
    prior = {
        "id": str(old.pk),
        "updated_at": old.updated_at.isoformat(),
        "expiry_date": old.expiry_date.isoformat(),
        "quantity": old.available_quantity,
    }
    manifest(prior_expired=prior, separate_stock_confirmed=True)
    assert availability.reported(pack)
    (row,) = results(api_client, pack, **FILTER)
    assert row["pharmacy_in_stock"] and not row["in_stock"]
    assert row["available_quantity"] == 0 and row["price"] is None
    assert "prior_expired" not in row
    assert not eligible_batches(pack, branch).exists()
    assert results(api_client, pack, in_stock="true") == []
    if change == "unconfirmed":
        manifest(prior_expired=prior)
    elif change == "remove":
        old.delete()
    elif change == "extra":
        InventoryBatch.objects.create(
            medicine=pack,
            branch=branch,
            batch_number="ANOTHER",
            expiry_date=old.expiry_date,
            selling_price=3,
            purchase_price=1,
            available_quantity=4,
        )
    elif change == "quarantine":
        pack.batches.update(quality_status=InventoryBatch.QualityStatus.QUARANTINED)
    elif change == "renew":
        pack.batches.update(expiry_date=timezone.localdate())
    else:
        pack.batches.update(available_quantity=46)
    assert not availability.reported(pack)
    assert results(api_client, pack, **FILTER) == []
    assert not results(api_client, pack)[0]["pharmacy_in_stock"]
