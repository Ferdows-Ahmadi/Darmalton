from datetime import timedelta
from decimal import Decimal
from io import StringIO
from types import SimpleNamespace
from unittest.mock import patch

import pytest
from django.contrib.admin.sites import AdminSite
from django.core.exceptions import ValidationError
from django.core.management import call_command
from django.core.management.base import CommandError
from django.db import transaction
from django.test import Client, RequestFactory
from django.utils import timezone

from accounts.models import User
from catalog.admin import AutomaticPromotionAdmin
from catalog.development_offers import (
    DEVELOPMENT_MARKER,
    DEVELOPMENT_TAG,
    verify_development_database,
)
from catalog.models import AutomaticPromotion, InventoryBatch, Medicine, PharmacyBranch
from catalog.pricing import quote_price
from commerce.models import Cart

pytestmark = pytest.mark.django_db


def promotion(medicine, branch, **changes):
    now = timezone.now()
    fields = dict(
        name="A real SKU offer",
        medicine=medicine,
        branch=branch,
        channel="mobile",
        percent_off=Decimal("10.00"),
        enabled=True,
        starts_at=now - timedelta(minutes=1),
        ends_at=now + timedelta(days=1),
    )
    fields.update(changes)
    return AutomaticPromotion.objects.create(**fields)


def test_exact_scope_and_legitimate_regular_price(medicine, branch):
    medicine.list_price = Decimal("999.00")
    medicine.save(update_fields=("list_price",))
    item = promotion(medicine, branch)
    quote = quote_price(medicine, branch=branch)
    assert quote["sku_id"] == str(medicine.pk)
    assert quote["regular_price"] == "10.00"
    assert quote["selling_price"] == "9.00"
    assert quote["promotion_id"] == str(item.pk)
    assert quote["discount_percent"] == 10
    assert quote["currency_code"] == "AFN" and quote["decimal_places"] == 2
    assert quote["eligible"] is True
    assert quote_price(medicine, branch=branch, channel="web")["eligible"] is False
    other_branch = PharmacyBranch.objects.create(
        pharmacy=branch.pharmacy, name="Other", address_text="Other"
    )
    assert quote_price(medicine, branch=other_branch)["eligible"] is False


def test_half_up_money_and_floor_display_percentage(medicine, branch):
    promotion(medicine, branch, percent_off=Decimal("12.25"))
    quote = quote_price(medicine, branch=branch)
    assert quote["selling_price"] == "8.78"  # 8.775 -> 8.78, not bankers' rounding.
    assert quote["discount_percent"] == 12


@pytest.mark.parametrize(
    "changes",
    [
        {"enabled": False},
        {
            "starts_at": timezone.now() + timedelta(hours=1),
            "ends_at": timezone.now() + timedelta(hours=2),
        },
        {
            "starts_at": timezone.now() - timedelta(hours=2),
            "ends_at": timezone.now() - timedelta(hours=1),
        },
    ],
)
def test_disabled_scheduled_expired_offers_are_not_advertised(medicine, branch, changes):
    promotion(medicine, branch, **changes)
    quote = quote_price(medicine, branch=branch)
    assert quote["eligible"] is False
    assert quote["selling_price"] == "10.00"
    assert quote["discount_percent"] is None


def test_schedule_clamps_quote_expiry_and_clock_does_not_change_version(medicine, branch):
    now = timezone.now()
    starts = now + timedelta(seconds=10)
    promotion(medicine, branch, starts_at=starts, ends_at=starts + timedelta(minutes=1))
    before = quote_price(medicine, branch=branch, now=now)
    later = quote_price(medicine, branch=branch, now=now + timedelta(seconds=2))
    assert before["pricing_version"] == later["pricing_version"]
    assert before["quote_expires_at"] == starts.isoformat()
    active = quote_price(medicine, branch=branch, now=starts)
    assert active["eligible"] is True
    assert active["pricing_version"] != before["pricing_version"]
    assert active["quote_expires_at"] <= active["ends_at"]


def test_version_changes_with_regular_price_promotion_and_branch(medicine, branch):
    item = promotion(medicine, branch)
    original = quote_price(medicine, branch=branch)
    item.percent_off = Decimal("20.00")
    item.save()
    revised = quote_price(medicine, branch=branch)
    assert revised["pricing_version"] != original["pricing_version"]
    batch = medicine.batches.first()
    batch.selling_price = Decimal("12.00")
    batch.save(update_fields=("selling_price",))
    assert quote_price(medicine, branch=branch)["pricing_version"] != revised["pricing_version"]


def test_unavailable_quantity_and_cross_branch_inventory_do_not_create_offer(medicine, branch):
    promotion(medicine, branch)
    other = PharmacyBranch.objects.create(
        pharmacy=branch.pharmacy, name="Second", address_text="Second"
    )
    InventoryBatch.objects.create(
        medicine=medicine,
        branch=other,
        batch_number="OTHER",
        expiry_date=timezone.localdate() + timedelta(days=1),
        available_quantity=100,
        purchase_price=1,
        selling_price=1,
    )
    quote = quote_price(medicine, branch=branch, quantity=6)
    assert quote["eligible"] is False  # The selected branch has only five.
    assert quote["regular_price"] == "10.00"


def test_fefo_reference_is_the_same_authority_as_fulfillment(medicine, branch):
    promotion(medicine, branch)
    InventoryBatch.objects.create(
        medicine=medicine,
        branch=branch,
        batch_number="EARLY",
        expiry_date=timezone.localdate() + timedelta(days=1),
        available_quantity=1,
        purchase_price=1,
        selling_price=Decimal("8.00"),
    )
    assert quote_price(medicine, branch=branch)["regular_price"] == "8.00"
    assert quote_price(medicine, branch=branch)["selling_price"] == "7.20"


def test_overlapping_enabled_scope_rejected_adjacent_and_other_scope_allowed(medicine, branch):
    first = promotion(medicine, branch)
    with pytest.raises(ValidationError, match="overlaps"):
        promotion(medicine, branch)
    promotion(medicine, branch, starts_at=first.ends_at, ends_at=first.ends_at + timedelta(days=1))
    promotion(medicine, branch, channel="web")
    disabled = promotion(medicine, branch, enabled=False)
    disabled.enabled = True
    with pytest.raises(ValidationError, match="overlaps"):
        disabled.save()


def test_inconsistent_direct_import_conflict_fails_closed(medicine, branch):
    item = promotion(medicine, branch)
    duplicate = AutomaticPromotion(
        name="Bypassed legacy import",
        medicine=medicine,
        branch=branch,
        channel="mobile",
        percent_off=20,
        enabled=True,
        starts_at=item.starts_at,
        ends_at=item.ends_at,
    )
    AutomaticPromotion.objects.bulk_create([duplicate])
    assert quote_price(medicine, branch=branch)["eligible"] is False


@pytest.mark.parametrize(
    "changes",
    [{"percent_off": 0}, {"percent_off": 100}, {"ends_at": timezone.now() - timedelta(days=2)}],
)
def test_invalid_promotion_cannot_be_saved(medicine, branch, changes):
    with pytest.raises(ValidationError):
        promotion(medicine, branch, **changes)


def test_sub_cent_discount_not_advertised(medicine, branch):
    batch = medicine.batches.first()
    batch.selling_price = Decimal("0.01")
    batch.save(update_fields=("selling_price",))
    promotion(medicine, branch, percent_off=Decimal("1.00"))
    assert quote_price(medicine, branch=branch)["eligible"] is False


def test_locked_quote_refetches_stale_product_and_requires_transaction(medicine, branch):
    promotion(medicine, branch)
    Medicine.objects.filter(pk=medicine.pk).update(status=Medicine.Status.RECALLED)
    with transaction.atomic():
        assert quote_price(medicine, branch=branch, lock=True)["eligible"] is False


def test_offers_listing_is_exact_sku_and_default_legacy_channel_unchanged(
    api_client, medicine, branch
):
    medicine.family_code = "two-variants"
    medicine.save(update_fields=("family_code",))
    second = Medicine.objects.create(
        sku="SECOND",
        brand_name="Second strength",
        dosage_form=medicine.dosage_form,
        family_code=medicine.family_code,
    )
    item = promotion(medicine, branch)
    response = api_client.get(
        "/api/v1/medicines/?offers=true&family_listing=true", HTTP_X_DARMALTON_CHANNEL="mobile"
    )
    assert response.status_code == 200
    assert response.data["count"] == 1
    row = response.data["results"][0]
    assert row["sku"] == medicine.sku and row["price"] == "9.00"
    assert row["pricing"]["promotion_id"] == str(item.pk)
    assert "family_variants" not in row
    assert api_client.get("/api/v1/medicines/?offers=true").data["count"] == 0
    detail = api_client.get(f"/api/v1/medicines/{second.pk}/", HTTP_X_DARMALTON_CHANNEL="mobile")
    assert detail.data["pricing"]["eligible"] is False

    InventoryBatch.objects.create(
        medicine=second,
        branch=branch,
        batch_number="SECOND",
        expiry_date=timezone.localdate() + timedelta(days=80),
        purchase_price=Decimal("25.00"),
        selling_price=Decimal("40.00"),
        available_quantity=2,
    )
    promotion(second, branch, percent_off=Decimal("20"))
    headers = {"HTTP_X_DARMALTON_CHANNEL": "mobile"}
    offers_url = "/api/v1/medicines/?offers=true"
    assert api_client.get(offers_url, **headers).data["count"] == 2
    for ordering in ("price", "-price"):
        grouped = api_client.get(
            offers_url + "&family_listing=true&include_variants=false&ordering=" + ordering,
            **headers,
        ).data
        assert grouped["count"] == 1
        representative = grouped["results"][0]
        assert representative["id"] == str(second.id)
        assert representative["price"] == "32.00"
        assert representative["available_quantity"] == 2
        assert "family_variants" not in representative


def test_discounted_price_filter_and_sort_use_selling_price(api_client, medicine, branch):
    promotion(medicine, branch)
    listing = api_client.get(
        "/api/v1/medicines/?max_price=9.50&ordering=price", HTTP_X_DARMALTON_CHANNEL="mobile"
    )
    assert listing.status_code == 200 and listing.data["count"] == 1
    assert listing.data["results"][0]["price"] == "9.00"


def test_cart_branch_is_authority_and_channel_and_branch_are_validated(
    api_client, user, medicine, branch
):
    Cart.objects.create(customer=user, branch=branch)
    other = PharmacyBranch.objects.create(
        pharmacy=branch.pharmacy, name="Other", address_text="Other"
    )
    api_client.force_authenticate(user=user)
    assert (
        api_client.get("/api/v1/medicines/", HTTP_X_DARMALTON_BRANCH=str(other.pk)).status_code
        == 400
    )
    assert (
        api_client.get("/api/v1/medicines/", HTTP_X_DARMALTON_CHANNEL="invalid").status_code == 400
    )
    assert api_client.get("/api/v1/medicines/?branch=invalid").status_code == 400
    response = api_client.get("/api/v1/medicines/", HTTP_X_DARMALTON_BRANCH=str(branch.pk))
    assert response.status_code == 200
    assert response.data["results"][0]["pricing"]["branch_id"] == str(branch.pk)


@pytest.mark.parametrize(
    "role,staff,allowed",
    [
        ("CUSTOMER", False, False),
        ("PHARMACIST", True, False),
        ("STAFF", True, False),
        ("ADMIN", True, True),
        ("ADMIN", False, False),
    ],
)
def test_administrative_promotion_permissions(role, staff, allowed):
    actor = User.objects.create_user(
        email=f"{role}-{staff}@example.test", role=role, is_staff=staff
    )
    request = RequestFactory().get("/admin/catalog/automaticpromotion/")
    request.user = actor
    admin = AutomaticPromotionAdmin(AutomaticPromotion, AdminSite())
    assert admin.has_view_permission(request) == allowed
    assert admin.has_add_permission(request) == allowed
    assert admin.has_change_permission(request) == allowed
    assert admin.has_delete_permission(request) == allowed


def test_real_admin_interface_creates_edits_schedules_disables_and_deletes(medicine, branch):
    actor = User.objects.create_superuser(
        email="promotion-admin@example.test", password="Test-Admin-123!"
    )
    client = Client()
    client.force_login(actor)
    start = timezone.localtime(timezone.now()) + timedelta(hours=1)
    end = start + timedelta(days=1)
    data = {
        "name": "Scheduled exact SKU offer",
        "medicine": str(medicine.pk),
        "branch": str(branch.pk),
        "channel": "mobile",
        "percent_off": "15.00",
        "enabled": "on",
        "starts_at_0": start.date().isoformat(),
        "starts_at_1": start.strftime("%H:%M:%S"),
        "ends_at_0": end.date().isoformat(),
        "ends_at_1": end.strftime("%H:%M:%S"),
        "_save": "Save",
    }
    created = client.post("/admin/catalog/automaticpromotion/add/", data)
    assert created.status_code == 302
    offer = AutomaticPromotion.objects.get()
    assert offer.enabled is True and offer.percent_off == Decimal("15.00")
    assert quote_price(medicine, branch=branch)["eligible"] is False
    data["percent_off"] = "20.00"
    updated = client.post(f"/admin/catalog/automaticpromotion/{offer.pk}/change/", data)
    assert updated.status_code == 302
    offer.refresh_from_db()
    assert offer.percent_off == Decimal("20.00")
    data.pop("enabled")
    assert (
        client.post(f"/admin/catalog/automaticpromotion/{offer.pk}/change/", data).status_code
        == 302
    )
    offer.refresh_from_db()
    assert offer.enabled is False
    assert (
        client.post(
            f"/admin/catalog/automaticpromotion/{offer.pk}/delete/", {"post": "yes"}
        ).status_code
        == 302
    )
    assert not AutomaticPromotion.objects.exists()


def test_development_database_guard_requires_exact_explicit_isolated_path(settings, tmp_path):
    settings.DEBUG = True
    settings.PRODUCTION = False
    target = tmp_path / "catalogue.sqlite3"
    target.touch()
    fake = SimpleNamespace(vendor="sqlite", settings_dict={"NAME": str(target)})
    with patch("catalog.development_offers.connection", fake):
        with pytest.raises(CommandError, match="marker"):
            verify_development_database()
        settings.DEV_PROMOTION_DATABASE_MARKER = DEVELOPMENT_MARKER
        settings.DEV_PROMOTION_DATABASE_PATH = str(target)
        assert verify_development_database() == target.resolve()
        settings.DEV_PROMOTION_DATABASE_PATH = str(tmp_path / "other.sqlite3")
        with pytest.raises(CommandError, match="designated"):
            verify_development_database()
        settings.DEV_PROMOTION_DATABASE_PATH = str(settings.BASE_DIR / "db.sqlite3")
        fake.settings_dict["NAME"] = settings.DEV_PROMOTION_DATABASE_PATH
        with pytest.raises(CommandError, match="designated"):
            verify_development_database()
        settings.PRODUCTION = True
        with pytest.raises(CommandError, match="non-production"):
            verify_development_database()


def test_development_seed_idempotence_prices_and_tag_only_cleanup(medicine, branch, tmp_path):
    medicine.sku = "MED-0058"
    medicine.batches.update(selling_price=Decimal("60.00"))
    medicine.save(update_fields=("sku",))
    for sku, price in (("MED-0008", "80.00"), ("MED-0016", "140.00")):
        exact = Medicine.objects.create(
            sku=sku,
            brand_name="Genuine test catalogue fixture",
            dosage_form=medicine.dosage_form,
            prescription_required=sku == "MED-0016",
        )
        InventoryBatch.objects.create(
            medicine=exact,
            branch=branch,
            batch_number=sku,
            expiry_date=timezone.localdate() + timedelta(days=100),
            available_quantity=5,
            purchase_price=1,
            selling_price=Decimal(price),
        )
    with patch(
        "catalog.management.commands.seed_dev_offers.verify_development_database",
        return_value=tmp_path / "catalogue.sqlite3",
    ):
        call_command("seed_dev_offers", stdout=StringIO())
        before = list(
            AutomaticPromotion.objects.values_list("id", "starts_at", "ends_at", "updated_at")
        )
        call_command("seed_dev_offers", stdout=StringIO())
        assert before == list(
            AutomaticPromotion.objects.values_list("id", "starts_at", "ends_at", "updated_at")
        )
    assert AutomaticPromotion.objects.count() == 2
    assert not AutomaticPromotion.objects.filter(medicine__prescription_required=True).exists()
    assert all(end - start == timedelta(days=7) for _, start, end, _ in before)
    assert {
        sku: quote_price(Medicine.objects.get(sku=sku), branch=branch)["selling_price"]
        for sku in ("MED-0058", "MED-0008", "MED-0016")
    } == {"MED-0058": "54.00", "MED-0008": "68.00", "MED-0016": "140.00"}
    normal = promotion(medicine, branch, channel="web")
    differently_tagged = promotion(
        medicine,
        branch,
        channel="web",
        enabled=False,
        is_development_test=True,
        development_tag="other-checkpoint",
    )
    with patch(
        "catalog.management.commands.cleanup_dev_offers.verify_development_database",
        return_value=tmp_path / "catalogue.sqlite3",
    ):
        call_command("cleanup_dev_offers", stdout=StringIO())
        call_command("cleanup_dev_offers", stdout=StringIO())
    assert set(AutomaticPromotion.objects.values_list("id", flat=True)) == {
        normal.pk,
        differently_tagged.pk,
    }
    assert not AutomaticPromotion.objects.filter(development_tag=DEVELOPMENT_TAG).exists()


def test_seed_rolls_back_if_one_genuine_sku_is_missing(medicine, branch, tmp_path):
    medicine.sku = "MED-0058"
    medicine.save(update_fields=("sku",))
    with (
        patch(
            "catalog.management.commands.seed_dev_offers.verify_development_database",
            return_value=tmp_path / "catalogue.sqlite3",
        ),
        pytest.raises(CommandError, match="MED-0008"),
    ):
        call_command("seed_dev_offers", stdout=StringIO())
    assert not AutomaticPromotion.objects.exists()


def test_fixed_discount_exact_sku_and_revocation(medicine, branch):
    promotion(medicine, branch, percent_off=None, fixed_off=Decimal("2.45"))
    quote = quote_price(medicine, branch=branch)
    assert quote["selling_price"] == "7.55"
    assert quote["discount_percent"] == 24
    medicine.prescription_required = True
    medicine.save()
    assert not quote_price(medicine, branch=branch)["eligible"]


def test_invalid_fixed_amounts_and_unapproved_pack(medicine, branch):
    for changes in [{"fixed_off": Decimal("2")}, {"fixed_off": Decimal("-1"), "percent_off": None}]:
        with pytest.raises(ValidationError):
            promotion(medicine, branch, **changes)
    medicine.prescription_required = True
    medicine.save()
    with pytest.raises(ValidationError):
        promotion(medicine, branch)


def test_staff_offer_requires_finance_and_current_version(api_client, medicine, branch):
    from operations.models import DeliveryMembership
    from payments.models import Entry

    url = "/api/v1/staff/promotions/"
    admin = User.objects.create_user(email="officer@example.test", role="ADMIN", is_staff=True)
    api_client.force_authenticate(user=admin)
    assert api_client.get(url).status_code == 403
    DeliveryMembership.objects.create(user=admin, branch=branch, duty="FINANCE")
    data = api_client.get(url)
    assert data.status_code == 200 and len(data.data["packs"]) == 1
    now = timezone.now()
    payload = dict(
        name="Fixed offer",
        medicine=str(medicine.pk),
        branch=str(branch.pk),
        channel="web",
        percent_off=None,
        fixed_off="1.00",
        enabled=True,
        starts_at=now.isoformat(),
        ends_at=(now + timedelta(days=2)).isoformat(),
    )
    first = api_client.post(url, payload, format="json")
    assert first.status_code == 200, first.data
    changed = {**first.data, "enabled": False}
    assert api_client.post(url, changed, format="json").status_code == 200
    assert api_client.post(url, changed, format="json").status_code == 400
    assert Entry.objects.filter(action="PROMOTION_CHANGED").count() == 2
