from datetime import timedelta
from decimal import Decimal

import pytest
from django.db import connection
from django.utils import timezone

from catalog.models import AutomaticPromotion, Medicine
from catalog.pricing import prime_catalogue_quotes, quote_price

pytestmark = pytest.mark.django_db


def test_public_dari_label_fills_blanks_and_preserves_staff_values(api_client, user, medicine):
    maker = medicine.manufacturer
    category = medicine.category
    maker.name = "AGP pharma"
    maker.name_dari = ""
    maker.save()
    category.name = "Iron  Supplement"
    category.name_dari = ""
    category.save()
    detail = api_client.get(f"/api/v1/medicines/{medicine.pk}/").data
    assert detail["manufacturer"]["name_dari"] == "ای‌جی‌پی فارما"
    assert detail["category"]["name_dari"] == "مکمل آهن"
    user.role = user.Role.STAFF
    user.is_staff = True
    user.save()
    api_client.force_authenticate(user)
    staff = api_client.get(f"/api/v1/staff/categories/{category.pk}/").data
    assert staff["name_dari"] == ""
    category.name_dari = "نام واردشده"
    category.save()
    assert (
        api_client.get(f"/api/v1/categories/{category.pk}/").data["name_dari"] == category.name_dari
    )


def test_saved_skus_and_exact_detail_exclude_unavailable_catalog_records(api_client, medicine):
    medicine.family_code = "siblings"
    medicine.save(update_fields=["family_code"])
    variants = [
        Medicine.objects.create(
            sku=f"TEST-SIB-{n}",
            brand_name="Sibling",
            family_code="siblings",
            dosage_form=medicine.dosage_form,
            status=status,
            prescription_required=True,
        )
        for n, status in enumerate((Medicine.Status.ACTIVE, Medicine.Status.INACTIVE))
    ]
    base = "/api/v1/medicines/"
    listed = api_client.get(
        base, {"family_listing": "true", "ids": ",".join(str(v.id) for v in variants)}
    )
    assert [row["id"] for row in listed.data["results"]] == [str(variants[0].id)]
    detail = api_client.get(f"{base}{variants[0].id}/", {"include_variants": "true"})
    assert detail.data["id"] == detail.data["pricing"]["sku_id"] == str(variants[0].id)
    assert detail.data["prescription_required"]
    assert {row["id"] for row in detail.data["family_variants"]} == {
        str(medicine.id),
        str(variants[0].id),
    }
    assert "family_variants" not in api_client.get(f"{base}{medicine.id}/").data
    for invalid in ("", "malformed", ",".join([str(medicine.id)] * 61)):
        assert api_client.get(base, {"ids": invalid}).status_code == 400


def test_family_pages_bound_hydration_and_retain_all_variants(api_client, medicine):
    medicine.family_code = "alpha"
    medicine.brand_name = "AAA"
    medicine.save(update_fields=["brand_name", "family_code"])
    variant = Medicine.objects.create(
        brand_name="ZZZ", family_code="alpha", sku="TEST-Z-ALT", dosage_form=medicine.dosage_form
    )
    Medicine.objects.bulk_create(
        [
            Medicine(
                brand_name=f"Family {i:02d}",
                sku=f"TEST-{i:03d}-F",
                dosage_form=medicine.dosage_form,
            )
            for i in range(61)
        ]
    )
    listing = "/api/v1/medicines/?family_listing=true"
    default_page = api_client.get(listing)
    assert len(default_page.data["results"]) == 12
    assert default_page.data["count"] == 62
    statements = []

    def record_query(execute, sql, params, many, context):
        statements.append(sql)
        return execute(sql, params, many, context)

    with connection.execute_wrapper(record_query):
        first_page = api_client.get(listing + "&page_size=1000")
    rows = first_page.data["results"]
    assert first_page.status_code == 200 and len(rows) == 60
    assert 4 <= len(statements) <= 8
    assert rows[0]["id"] == str(medicine.pk)
    assert [row["id"] for row in rows[0]["family_variants"]] == [str(medicine.pk), str(variant.pk)]
    second_page = api_client.get(listing + "&page_size=60&page=2")
    assert len(second_page.data["results"]) == 2 and second_page.data["next"] is None


@pytest.mark.parametrize("channel", ["web", "mobile"])
def test_catalogue_quote_matches_transactional_calculation_at_boundaries(medicine, branch, channel):
    now = timezone.now()
    promotion = AutomaticPromotion.objects.create(
        name="Offer",
        medicine=medicine,
        branch=branch,
        channel="mobile",
        percent_off=Decimal("12.25"),
        enabled=True,
        starts_at=now,
        ends_at=now + timedelta(seconds=25),
    )
    for instant in (now - timedelta(seconds=1), now, promotion.ends_at):
        prime_catalogue_quotes([medicine], branch, channel, instant)
        assert medicine._price_quote_cache[(str(branch.pk), channel)] == quote_price(
            medicine, branch=branch, channel=channel, now=instant
        )
        assert (
            sum(
                batch.available_quantity for batch in medicine._eligible_batch_cache[str(branch.pk)]
            )
            == 5
        )


def test_representative_is_stable_under_sort_and_has_its_own_sale_fields(api_client, medicine):
    medicine.family_code = "shared"
    medicine.save(update_fields=["family_code"])
    first = Medicine.objects.create(
        sku="FIRST",
        family_code="shared",
        brand_name="Z",
        dosage_form=medicine.dosage_form,
        strength="20 mg",
        pack_size="12 tablets",
        prescription_required=True,
    )
    standalone = Medicine.objects.create(
        sku="OTHER", brand_name="M", dosage_form=medicine.dosage_form
    )
    listing = {"family_listing": "true", "include_variants": "false"}
    for ordering in ("name", "-name", "price", "-price"):
        response = api_client.get("/api/v1/medicines/", {**listing, "ordering": ordering})
        assert response.status_code == 200 and response.data["count"] == 2
        rows = response.data["results"]
        by_family = next(row for row in rows if row["family_code"])
        assert by_family["id"] == by_family["pricing"]["sku_id"] == str(first.id)
        assert (by_family["strength"], by_family["pack_size"]) == ("20 mg", "12 tablets")
        assert by_family["prescription_required"] is True
        assert by_family["in_stock"] is False and by_family["price"] is None
        assert "family_variants" not in by_family
        if ordering == "name":
            assert rows[0]["id"] == str(standalone.id)
    filtered = api_client.get("/api/v1/medicines/", {**listing, "in_stock": "true"})
    assert [row["id"] for row in filtered.data["results"]] == [str(medicine.id)]
