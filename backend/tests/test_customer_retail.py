from types import SimpleNamespace

import pytest

from catalog.customer_identity import apply_demo_projection, inventory_identities, matched_identity
from catalog.models import Category, Manufacturer, Medicine, MedicineImage
from catalog.retail import compact_pack, compact_strength, compact_title


def mapped(sku):
    row = inventory_identities()["records"][sku]
    return matched_identity(
        sku, row["imported_brand"], row["imported_generic"], row["maker"], row["form"]
    )


def test_reviewed_brands_group_exact_skus_across_forms_and_preserve_different_formulas():
    assert len({mapped(sku)["family_code"] for sku in ("MED-0015", "MED-0016", "MED-0017")}) == 1
    assert mapped("MED-0016")["brand_name"] == "Agipcin"
    assert mapped("MED-0016")["generic_name"] == "Azithromycin"
    assert mapped("MED-0046")["family_code"] == mapped("MED-0047")["family_code"]
    assert mapped("MED-0048")["family_code"] != mapped("MED-0047")["family_code"]
    assert matched_identity("MED-0016", "Azithromycin", "Agipcin", "Other maker", "Capsule") is None


@pytest.mark.parametrize(
    ("strength", "pack", "form", "expected_strength", "expected_pack"),
    [
        ("100 mg/1", "100 TABLET in 1 BOTTLE", "TABLET", "100 mg", "100 tablets"),
        ("125mg/5ml", "1 bottle", "suspension", "125 mg / 5 mL", "1 bottle"),
        (
            "30 mg/1",
            "30 CAPSULE, DELAYED RELEASE in 1 BOTTLE",
            "CAPSULE, DELAYED RELEASE",
            "30 mg",
            "30 delayed-release capsules",
        ),
        (
            "10 mg/1 + 20 mg/1",
            "2 BOTTLE in 1 CARTON / 84 CAPSULE in 1 BOTTLE",
            "Capsule",
            "10 mg + 20 mg",
            "2 bottles × 84 capsules",
        ),
        ("", "14 tablets", "Capsule", "", ""),
    ],
)
def test_regulatory_pack_is_compact_and_preserves_concentration(
    strength, pack, form, expected_strength, expected_pack
):
    item = SimpleNamespace(
        sku="TEST-NDC-SAMPLE",
        strength=strength,
        pack_size=pack,
        dosage_form=SimpleNamespace(name=form),
    )
    assert compact_pack(item, "en") == expected_pack
    assert compact_strength(item, "en") == expected_strength


def test_localized_names_drop_company_prefix_and_translate_ingredient_before_formatting():
    item = SimpleNamespace(
        sku="TEST-DSLD-249409",
        strength="Proprietary Blend (Herb/Botanical) 3750 mg / 4 Capsule(s)",
        generic_name="Proprietary Blend (Herb/Botanical)",
        generic_name_dari="ترکیب اختصاصی گیاهی",
        generic_name_pashto="ځانګړی بوټنیز ترکیب",
    )
    assert compact_title(item, "AM Angstrom Minerals — Ionic آیودین", "fa") == "آیودین یونی"
    assert compact_strength(item, "fa") == "ترکیب اختصاصی گیاهی 3750 م‌گ / 4 کپسول"


@pytest.mark.django_db
def test_alias_deep_link_exact_representative_and_cross_manufacturer_collision(
    api_client, medicine
):
    alias = Category.objects.create(name="Iron Supplement", slug="iron-supplement")
    canonical = Category.objects.create(name="Iron supplements", slug="iron-supplements")
    medicine.family_code = "same"
    medicine.category = canonical
    medicine.save()
    other = Medicine.objects.create(
        sku="ALT-Z",
        brand_name=medicine.brand_name,
        strength="250mg",
        dosage_form=medicine.dosage_form,
        manufacturer=medicine.manufacturer,
        category=canonical,
        family_code="same",
    )
    different = Medicine.objects.create(
        sku="Z-DIFF",
        brand_name=medicine.brand_name,
        strength="5 mg",
        dosage_form=medicine.dosage_form,
        manufacturer=Manufacturer.objects.create(name="Different manufacturer"),
        category=canonical,
        family_code="same",
    )
    base = "/api/v1/medicines/"
    assert api_client.get(f"/api/v1/categories/{alias.pk}/").data["id"] == str(canonical.pk)
    for category in (str(alias.pk), alias.slug, canonical.slug):
        assert (
            api_client.get(base, {"family_listing": "true", "category": category}).data["count"]
            == 2
        )
    selected = api_client.get(base, {"family_listing": "true", "search": "TestMed 250 mg"}).data[
        "results"
    ]
    assert [r["id"] for r in selected] == [str(other.pk)]
    variants = api_client.get(f"{base}{other.pk}/", {"include_variants": "true"}).data[
        "family_variants"
    ]
    assert {r["id"] for r in variants} == {str(medicine.pk), str(other.pk)}
    exact = api_client.get(base, {"family_listing": "true", "search": other.sku}).data["results"]
    assert [r["id"] for r in exact] == [str(other.pk)]
    assert different.pk not in {r["id"] for r in selected}
    assert api_client.get(base, {"exclude_families": "same"}).data["count"] == 0


@pytest.mark.django_db
def test_photo_filter_returns_registered_package_not_regulatory_evidence(api_client, medicine):
    medicine.source_inventory = {"test_fixture": "phase2", "image_type": "NIH DSLD label scan"}
    medicine.save()
    evidence = MedicineImage.objects.create(
        medicine=medicine, image="evidence.webp", is_primary=True
    )
    base = "/api/v1/medicines/"
    assert api_client.get(base, {"retail_image": "true"}).data["count"] == 0
    row = api_client.get(f"{base}{medicine.pk}/").data
    assert row["retail"]["image_url"] is None
    assert row["images"][0]["id"] == str(evidence.pk)
    pack = MedicineImage.objects.create(medicine=medicine, image="retail.webp")
    medicine.source_inventory["verified_retail_image_id"] = str(pack.pk)
    medicine.save()
    row = api_client.get(base, {"retail_image": "true", "family_listing": "true"}).data["results"][
        0
    ]
    assert str(pack.pk) in row["retail"]["image_url"]
    assert not row["retail"]["related_skus"]


@pytest.mark.django_db
def test_demo_projection_refuses_other_databases():
    with pytest.raises(ValueError, match="isolated customer demo"):
        apply_demo_projection()


@pytest.mark.django_db
def test_unmigrated_workbook_read_through_keeps_original_records_and_exact_packs(api_client):
    from catalog.customer_identity import workbook_family_hashes
    from catalog.models import DosageForm

    maker = Manufacturer.objects.create(name="AGP pharma")
    items = []
    for sku, form, strength in (("MED-0015", "Tablet", "500mg"), ("MED-0016", "Capsule", "250mg")):
        item = Medicine.objects.create(
            sku=sku,
            brand_name="Azithromycin",
            generic_name="Agipcin",
            manufacturer=maker,
            dosage_form=DosageForm.objects.create(code=form.lower(), name=form),
            strength=strength,
            family_code=workbook_family_hashes()[sku],
            source_inventory={"Medicine Code / SKU": sku},
            prescription_required=False,
        )
        items.append(item)
    base = "/api/v1/medicines/"
    args = {"family_listing": "true", "include_variants": "false"}
    result = api_client.get(base, {**args, "search": "Agipcin"}).data
    assert result["count"] == 1
    row = result["results"][0]
    assert (row["sku"], row["brand_name"], row["generic_name"]) == (
        "MED-0015",
        "Agipcin",
        "Azithromycin",
    )
    assert row["dispensing_status"] == "unverified" and row["demo_purchase_mode"] is None
    code = row["family_code"]
    assert api_client.get(base, {**args, "exclude_families": code}).data["count"] == 0
    assert api_client.get(base, {**args, "family_code": code}).data["count"] == 1
    assert api_client.get(base, {**args, "search": "Agipcin 250 mg"}).data["results"][0][
        "id"
    ] == str(items[1].pk)
    assert api_client.get(base, {**args, "prescription_required": "false"}).data["count"] == 0
    detail = api_client.get(f"{base}{items[1].pk}/", {"include_variants": "true"}).data
    assert detail["sku"] == "MED-0016" and {v["sku"] for v in detail["family_variants"]} == {
        "MED-0015",
        "MED-0016",
    }
    for item in items:
        item.refresh_from_db()
        assert (
            item.brand_name == "Azithromycin"
            and item.family_code == workbook_family_hashes()[item.sku]
        )


def test_uppercase_generic_display_preserves_acronyms_and_commercial_spelling():
    generic = SimpleNamespace(sku="TEST-NDC-X", generic_name="AMLODIPINE AND VALSARTAN")
    assert compact_title(generic, generic.generic_name, "en") == "Amlodipine and valsartan"
    branded = SimpleNamespace(sku="TEST-NDC-X", generic_name="potassium citrate")
    assert compact_title(branded, "UROCIT-K", "en") == "UROCIT-K"


@pytest.mark.django_db
def test_filter_cannot_assign_an_unknown_maker_to_a_colliding_family(api_client, medicine):
    medicine.family_code = "shared-code"
    medicine.strength = "10 mg"
    medicine.save()
    unresolved = Medicine.objects.create(
        sku="MAKER-UNKNOWN",
        brand_name="Sample",
        family_code="shared-code",
        dosage_form=medicine.dosage_form,
        strength="10 mg",
    )
    Medicine.objects.create(
        sku="MAKER-TWO",
        brand_name="Sample",
        family_code="shared-code",
        strength="20 mg",
        dosage_form=medicine.dosage_form,
        manufacturer=Manufacturer.objects.create(name="Maker two"),
    )
    result = api_client.get(
        "/api/v1/medicines/", {"family_listing": "true", "search": "10 mg"}
    ).data
    assert {r["id"] for r in result["results"]} == {str(medicine.pk), str(unresolved.pk)}
