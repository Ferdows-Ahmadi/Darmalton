from io import BytesIO
from types import SimpleNamespace

import pytest
from PIL import Image

from catalog.customer_identity import inventory_identities
from catalog.models import DosageForm, Manufacturer, MedicineImage
from catalog.package_derivatives import ART, SIZES, local_pack_source, write_derivatives
from commerce.serializers import OrderItemSerializer


def test_historical_receipt_keeps_pack_facts_and_withdraws_only_retired_artwork():
    serializer = OrderItemSerializer()
    for sku, (_, revision) in ART.items():
        url = f"/api/v1/medicine-images/photo/content/?size=thumbnail&v={revision}"
        saved = {"sku": sku, "name_en": "Agipcin", "strength": "archived", "thumbnail_url": url}
        order_item = SimpleNamespace(pricing_snapshot={"pack": saved})
        assert serializer.get_pack(order_item) == {**saved, "thumbnail_url": None}
        assert saved["thumbnail_url"] == url
        saved["thumbnail_url"] = url.replace(revision, "a" * 64)
        assert serializer.get_pack(order_item) == saved


@pytest.mark.django_db
def test_suspension_form_only_pack_is_listed_once_in_each_language(api_client, medicine):
    medicine.dosage_form = DosageForm.objects.create(
        code="phase4-suspension", name="Suspension", name_dari="سوسپنسیون", name_pashto="سوسپېنشن"
    )
    medicine.pack_size = "1 suspension"
    medicine.strength = "200mg"
    medicine.save()
    detail = api_client.get(f"/api/v1/medicines/{medicine.pk}/").data
    assert detail["pack_size"] == "1 suspension"
    retail = detail["retail"]
    for locale, form in (("en", "suspension"), ("fa", "سوسپانسیون"), ("ps", "سسپنشن")):
        assert retail["variant_label"][locale].split(" · ") == [retail["strength"][locale], form]


@pytest.mark.django_db
@pytest.mark.parametrize(
    ("sku", "original_strength", "pack", "form", "expected", "dari", "search"),
    [
        (
            "TEST-DSLD-23720",
            "Vitamin C 100 mg / 1 Capsule(s)",
            "60 Capsule(s)",
            "Capsule",
            "Zinc 15 mg / 1 capsule",
            "زینک ۱۵ ملی‌گرام / ۱ کپسول",
            "پیکولینات",
        ),
        (
            "TEST-DSLD-305605",
            "Cardamom 0.5 Teaspoon(s) / 0.5 Teaspoon(s)",
            "227 Gram(s)",
            "Powder",
            "",
            "",
            "هیل",
        ),
    ],
)
def test_exact_source_labels_across_search_list_and_detail(
    api_client, medicine, sku, original_strength, pack, form, expected, dari, search
):
    medicine.sku = sku
    medicine.strength = original_strength
    medicine.pack_size = pack
    medicine.dosage_form = DosageForm.objects.get_or_create(
        name=form, defaults={"code": "phase4-" + form.lower()}
    )[0]
    medicine.source_inventory = {"test_fixture": "phase2", "source_id": sku.removeprefix("TEST-")}
    medicine.save()
    base = "/api/v1/medicines/"
    result = api_client.get(base, {"search": search, "family_listing": "true"}).data
    assert [r["sku"] for r in result["results"]] == [sku]
    card = result["results"][0]["retail"]
    detail = api_client.get(base + str(medicine.pk) + "/").data
    assert card["strength"]["en"] == expected and card["strength"]["fa"] == dari
    assert detail["strength"] == original_strength
    for key in ("name", "generic_name", "strength", "pack", "form", "description", "variant_label"):
        assert card[key] == detail["retail"][key]
    assert detail["retail"]["source_detail"]["source_sha256"]
    if sku.endswith("305605"):
        assert card["pack"]["en"] == "227 g"
        assert card["description"]["fa"] == "هیل میده‌شده در بستهٔ ۲۲۷ گرامی."
    else:
        assert "100 mg of vitamin C" in card["description"]["en"]
    assert not card["curated"]


@pytest.mark.django_db
def test_workbook_nexum_unknown_strength_and_edited_identity(api_client, medicine):
    sku = "MED-0038"
    record = inventory_identities()["records"][sku]
    medicine.sku = sku
    medicine.brand_name = record["name"]
    medicine.generic_name = record["ingredient"]
    medicine.strength = ""
    medicine.pack_size = "1 vial"
    medicine.manufacturer = Manufacturer.objects.create(name=record["maker"])
    medicine.dosage_form = DosageForm.objects.create(code="phase4-iv", name=record["form"])
    medicine.source_inventory = {"original_sku": sku}
    medicine.save()
    url = f"/api/v1/medicines/{medicine.pk}/"
    before = api_client.get(url).data["retail"]
    assert "Strength unverified" in before["variant_label"]["en"]
    assert "۱ ویال" in before["variant_label"]["fa"]
    assert not before["description"]["en"] and not before["storage"]["en"]
    medicine.generic_name = "Staff corrected identity"
    medicine.save(update_fields=["generic_name"])
    assert api_client.get(url).data["retail"]["generic_name"]["en"] == "Staff corrected identity"


@pytest.mark.django_db
def test_exact_art_scope_dimensions_etag_and_stale_receipt(
    api_client, medicine, monkeypatch, tmp_path
):
    import hashlib

    from catalog import package_derivatives as assets

    sku = "MED-0016"
    row = inventory_identities()["records"][sku]
    medicine.sku, medicine.brand_name, medicine.generic_name = sku, row["name"], row["ingredient"]
    medicine.strength, medicine.pack_size = "250mg", "6 capsules"
    medicine.manufacturer = Manufacturer.objects.create(name=row["maker"])
    medicine.dosage_form = DosageForm.objects.create(code="phase4-cap", name=row["form"])
    medicine.source_inventory = {"original_sku": sku}
    medicine.save()
    photo = MedicineImage.objects.create(
        medicine=medicine, image="review-art.webp", is_primary=True
    )
    monkeypatch.setattr(assets, "local_review_store", lambda: "ordinary")
    assert local_pack_source(medicine) is None
    monkeypatch.setattr(assets, "local_review_store", lambda: "demo")
    assert local_pack_source(medicine) == (assets.ART_KIND, ART[sku][1])
    # Archived review art can still be reproduced in isolation. Neither its
    # existence nor a matching file checksum makes it a retail pack photo.
    from catalog.retail_media import retail_image

    assert assets.storefront_pack_source(medicine) is None
    assert retail_image(medicine, lambda _: "unused") == ("fallback", None)
    medicine.pack_size = "12 capsules"
    assert local_pack_source(medicine) is None
    medicine.pack_size = "6 capsules"

    data = BytesIO()
    Image.new("RGB", (100, 60), "teal").save(data, "PNG")
    raw = data.getvalue()
    checksum = hashlib.sha256(raw).hexdigest()
    monkeypatch.setattr(assets, "OUTPUT", tmp_path)
    monkeypatch.setattr(assets, "indexed_sources", lambda: {sku: (assets.ART_KIND, checksum)})
    write_derivatives(raw, checksum)
    url = f"/api/v1/medicine-images/{photo.pk}/content/"
    for size, dims in SIZES.items():
        r = api_client.get(url, {"size": size, "v": checksum})
        assert r.status_code == 200 and r["Content-Type"] == "image/webp"
        assert Image.open(BytesIO(b"".join(r.streaming_content))).size == dims
        cached = api_client.get(url, {"size": size, "v": checksum}, HTTP_IF_NONE_MATCH=r["ETag"])
        assert cached.status_code == 304
        assert api_client.get(url, {"size": size, "v": "0" * 64}).status_code == 404
    assert api_client.get(url, {"size": "poster", "v": checksum}).status_code == 400
