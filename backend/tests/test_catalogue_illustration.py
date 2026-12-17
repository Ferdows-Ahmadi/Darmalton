from io import BytesIO

import pytest
from django.core.files.uploadedfile import SimpleUploadedFile
from PIL import Image
from rest_framework.exceptions import ValidationError

from catalog.dispensing import dispensing_status, require_dispensing_clearance
from catalog.models import Medicine
from catalog.retail_media import illustration_identity, retail_image
from catalog.serializers import MedicineImageSerializer


def add_artwork(item, *, primary=True):
    data = BytesIO()
    Image.new("RGB", (160, 160), "white").save(data, "WEBP")
    serializer = MedicineImageSerializer(
        data={
            "medicine_id": str(item.pk),
            "image": SimpleUploadedFile("example.webp", data.getvalue(), "image/webp"),
            "is_primary": primary,
            "alt_text": "Illustration only",
        }
    )
    serializer.is_valid(raise_exception=True)
    return serializer.save()


@pytest.fixture
def item(medicine, tmp_path, settings):
    settings.MEDIA_ROOT = tmp_path
    return Medicine.objects.create(
        sku="MED-0032",
        brand_name="Fixture",
        dosage_form=medicine.dosage_form,
        manufacturer=medicine.manufacturer,
        source_inventory={"Medicine Code / SKU": "MED-0032"},
        prescription_required=True,
    )


def bind(item, picture):
    item.source_inventory["catalogue_illustration"] = {
        "image_id": str(picture.pk),
        "file": picture.image.name,
        "identity": illustration_identity(item),
    }
    item.save()


@pytest.mark.django_db
def test_illustrated_item_preserves_provenance_and_review_on_both_client_routes(api_client, item):
    picture = add_artwork(item)
    assert retail_image(item, str) == ("fallback", None)
    bind(item, picture)
    assert dispensing_status(item) == "unverified"
    with pytest.raises(ValidationError, match="pharmacist"):
        require_dispensing_clearance(item)
    path = "/api/v1/medicines/"
    rows = api_client.get(
        path, {"search": item.sku, "family_listing": "true", "include_variants": "false"}
    ).data["results"]
    assert len(rows) == 1
    detail = api_client.get(f"{path}{item.pk}/?include_variants=true").data
    for row in [rows[0], detail, *detail["family_variants"]]:
        assert row["sku"] == item.sku
        assert row["dispensing_status"] == "unverified"
        assert not row["in_stock"] and row["price"] is None
        assert row["retail"]["image_kind"] == "catalogue illustration"
        assert not row["retail"]["curated"]
        assert "source_inventory" not in row
        for key in ("thumbnail_url", "detail_image_url", "image_url"):
            assert row["retail"][key].endswith(f"/medicine-images/{picture.pk}/content/")
    assert "verified_retail_image_id" not in item.source_inventory


@pytest.mark.django_db
def test_binding_fails_closed_after_edit_and_real_photo_precedes_art(item):
    picture = add_artwork(item)
    bind(item, picture)
    item.strength = "changed"
    assert retail_image(item, str) == ("fallback", None)
    item.strength = ""
    item.source_inventory["catalogue_illustration"]["file"] = "different.webp"
    assert retail_image(item, str) == ("fallback", None)
    bind(item, picture)
    original = add_artwork(item, primary=False)
    item.source_inventory["verified_retail_image_id"] = str(original.pk)
    kind, url = retail_image(item, lambda img: str(img.pk))
    assert "illustration" not in kind
    assert url == str(original.pk)


@pytest.mark.django_db
def test_unlinked_or_missing_illustration_stays_hidden(item):
    picture = add_artwork(item)
    bind(item, picture)
    item.source_inventory["catalogue_illustration"]["image_id"] = "unknown"
    assert retail_image(item, str) == ("fallback", None)
    bind(item, picture)
    picture.image.storage.delete(picture.image.name)
    assert retail_image(item, str) == ("fallback", None)
