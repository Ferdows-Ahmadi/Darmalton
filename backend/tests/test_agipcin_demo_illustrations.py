"""Two exact demo pack illustrations must never confer photo provenance or dispensing rights."""

from io import BytesIO

import pytest
from django.core.exceptions import ValidationError
from PIL import Image

from catalog import package_derivatives as media
from catalog.customer_identity import inventory_identities
from catalog.models import DosageForm, Manufacturer, MedicineImage


@pytest.mark.django_db
@pytest.mark.parametrize("sku", ["MED-0015", "MED-0016"])
def test_exact_pack_illustration_is_separate_from_verified_retail_media(
    api_client, medicine, monkeypatch, tmp_path, sku
):
    record = inventory_identities()["records"][sku]
    facts = media.workbook_facts()[sku]
    medicine.sku = sku
    medicine.brand_name, medicine.generic_name = record["name"], record["ingredient"]
    medicine.strength, medicine.pack_size = facts["source_strength"], facts["source_pack"]
    medicine.manufacturer = Manufacturer.objects.create(name=record["maker"])
    medicine.dosage_form = DosageForm.objects.get_or_create(
        name=record["form"], defaults={"code": "agipcin-test"}
    )[0]
    medicine.source_inventory = {"original_sku": sku}
    medicine.prescription_required = True
    medicine.save()
    primary = MedicineImage.objects.create(
        medicine=medicine, image="original.webp", is_primary=True
    )
    secondary = MedicineImage.objects.create(medicine=medicine, image="other.webp")
    base, image = (
        f"/api/v1/medicines/{medicine.pk}/",
        f"/api/v1/medicine-images/{primary.pk}/content/",
    )
    filename, revision = media.DEMO_ILLUSTRATIONS[sku]
    folder = media.ROOT / "design/phase4/demo-pack-illustrations"
    monkeypatch.setattr(media, "OUTPUT", tmp_path)
    media.write_derivatives((folder / filename).read_bytes(), revision)
    monkeypatch.setattr(media, "local_review_store", lambda: "demo")
    # Exercise the ordinary row first. Adding a synthetic marker is irreversible.
    assert api_client.get(base).data["retail"]["detail_image_url"] is None
    assert api_client.get(image, {"size": "detail", "v": revision}).status_code == 404
    medicine.source_inventory["phase3_synthetic"] = True
    medicine.save(update_fields=["source_inventory"])
    assert media.storefront_pack_source(medicine) is None
    product = api_client.get(base).data
    retail = product["retail"]
    assert product["prescription_required"] is True
    assert not retail["curated"]
    assert retail["image_kind"] == "local demo pack illustration"
    for size, field in (("thumbnail", "thumbnail_url"), ("detail", "detail_image_url")):
        query = f"?size={size}&v={revision}"
        assert retail[field].endswith(image + query)
        response = api_client.get(image + query)
        assert response.status_code == 200 and response["Content-Type"] == "image/webp"
        payload = b"".join(response.streaming_content)
        assert Image.open(BytesIO(payload)).size == media.SIZES[size]
        assert payload == media.derivative_path(revision, size).read_bytes()
        assert api_client.get(image + query, HTTP_IF_NONE_MATCH=response["ETag"]).status_code == 304
        assert (
            api_client.get(image.replace(str(primary.pk), str(secondary.pk)) + query).status_code
            == 404
        )
    # These are pictures for the local preview, not independently sourced retail photography.
    for has_photo, expected in (("true", []), ("false", [sku])):
        result = api_client.get("/api/v1/medicines/", {"retail_image": has_photo})
        assert [p["sku"] for p in result.data["results"]] == expected
    other_revision = next(h for _, h in media.DEMO_ILLUSTRATIONS.values() if h != revision)
    assert api_client.get(image, {"size": "detail", "v": other_revision}).status_code == 404
    for current_store in ("ordinary", None):
        monkeypatch.setattr(media, "local_review_store", lambda store=current_store: store)
        assert api_client.get(base).data["retail"]["image_kind"] == "fallback"
        assert api_client.get(image, {"size": "detail", "v": revision}).status_code == 404
    monkeypatch.setattr(media, "local_review_store", lambda: "demo")
    medicine.source_inventory.pop("phase3_synthetic")
    with pytest.raises(ValidationError):
        medicine.save(update_fields=["source_inventory"])
    medicine.refresh_from_db()
    medicine.pack_size = "12 capsules"
    medicine.save(update_fields=["source_inventory", "pack_size"])
    assert api_client.get(image, {"size": "thumbnail", "v": revision}).status_code == 404
    medicine.pack_size = facts["source_pack"]
    medicine.source_inventory["verified_retail_image_id"] = str(secondary.pk)
    medicine.source_inventory["retail_photo_kind"] = "Supplier pack photograph"
    medicine.save(update_fields=["source_inventory", "pack_size"])
    updated = api_client.get(base).data["retail"]
    assert updated["image_kind"] == "Supplier pack photograph"
    assert (
        str(secondary.pk) in updated["detail_image_url"]
        and revision not in updated["detail_image_url"]
    )
