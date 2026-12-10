"""Isolated order-pricing tests; never dispatch external order notifications."""

from datetime import timedelta
from decimal import Decimal
from unittest.mock import patch

import pytest
from django.utils import timezone
from rest_framework.exceptions import ValidationError

from catalog.models import AutomaticPromotion, InventoryBatch, PharmacyBranch
from catalog.pricing import prime_catalogue_quotes, quote_price
from commerce.models import Cart, CartItem, Order, OrderItemAllocation
from commerce.pricing import PricingChanged, cart_pricing
from commerce.serializers import CartItemSerializer, CartSerializer
from commerce.services import create_order
from tests.test_api import make_address

pytestmark = pytest.mark.django_db


@pytest.fixture(autouse=True)
def no_external_notifications():
    with patch("commerce.services.notify_order") as notification:
        yield notification


@pytest.fixture
def promotion(medicine, branch):
    return AutomaticPromotion.objects.create(
        name="Development order test",
        medicine=medicine,
        branch=branch,
        channel="mobile",
        percent_off=Decimal("10"),
        enabled=True,
        starts_at=timezone.now() - timedelta(minutes=1),
        ends_at=timezone.now() + timedelta(days=7),
        is_development_test=True,
        development_tag="pytest-only",
    )


def add_discounted(client, medicine, quantity=1):
    result = client.post(
        "/api/v1/cart/items/",
        {"medicine_id": str(medicine.pk), "quantity": quantity},
        format="json",
        HTTP_X_DARMALTON_CHANNEL="mobile",
    )
    assert result.status_code == 201, result.data
    return result.data


def current_cart(client):
    result = client.get("/api/v1/cart/", HTTP_X_DARMALTON_CHANNEL="mobile")
    assert result.status_code == 200
    return result.data


def submit(client, address, version=None):
    data = {"address_id": str(address.pk)}
    if version is not None:
        data["pricing_version"] = version
    return client.post("/api/v1/orders/", data, format="json", HTTP_X_DARMALTON_CHANNEL="mobile")


def test_add_quantity_and_cart_use_same_exact_discount_path(
    authenticated_client, medicine, promotion
):
    line = add_discounted(authenticated_client, medicine, 2)
    assert line["unit_price"] == "9.00"
    assert line["line_total"] == "18.00"
    assert line["pricing"]["promotion_id"] == str(promotion.pk)
    assert line["pricing"]["sku_id"] == str(medicine.pk)
    assert line["pricing"]["regular_price"] == "10.00"
    before = current_cart(authenticated_client)
    update = authenticated_client.patch(
        f"/api/v1/cart/items/{line['id']}/",
        {"quantity": 3},
        format="json",
        HTTP_X_DARMALTON_CHANNEL="mobile",
    )
    assert update.status_code == 200
    after = current_cart(authenticated_client)
    assert after["subtotal"] == "27.00"
    assert after["discount_total"] == "3.00"
    assert not after["review_required"]
    assert after["pricing_version"] != before["pricing_version"]
    assert after["server_time"] and after["quote_expires_at"]


def test_discount_requires_explicit_current_quote_before_order(
    authenticated_client, user, medicine, promotion, no_external_notifications
):
    add_discounted(authenticated_client, medicine)
    response = submit(authenticated_client, make_address(user))
    assert response.status_code == 400
    assert response.data["error"]["code"] == "pricing_changed"
    refreshed = response.data["error"]["fields"]["cart"]
    assert refreshed["subtotal"] == "9.00"
    assert isinstance(refreshed["review_required"], bool)
    assert Order.objects.count() == 0
    assert OrderItemAllocation.objects.count() == 0
    no_external_notifications.assert_not_called()


@pytest.mark.parametrize("change", ["expire", "disable", "edit"])
def test_cart_promotion_change_requires_new_review_and_never_silently_orders(
    authenticated_client, user, medicine, promotion, change, no_external_notifications
):
    add_discounted(authenticated_client, medicine, 2)
    before = current_cart(authenticated_client)
    if change == "expire":
        promotion.ends_at = timezone.now() - timedelta(seconds=1)
    elif change == "disable":
        promotion.enabled = False
    else:
        promotion.percent_off = Decimal("20")
    promotion.save()
    after = current_cart(authenticated_client)
    assert after["review_required"]
    assert after["pricing_version"] != before["pricing_version"]
    expected = "16.00" if change == "edit" else "20.00"
    assert after["subtotal"] == expected
    address = make_address(user)
    for version in (None, before["pricing_version"]):
        response = submit(authenticated_client, address, version)
        assert response.status_code == 400
        assert response.data["error"]["code"] == "pricing_changed"
        assert response.data["error"]["fields"]["cart"]["subtotal"] == expected
    assert Order.objects.count() == 0
    assert InventoryBatch.objects.get(medicine=medicine).available_quantity == 5
    no_external_notifications.assert_not_called()
    accepted = submit(authenticated_client, address, after["pricing_version"])
    assert accepted.status_code == 201, accepted.data
    assert accepted.data["grand_total"] == expected


def test_cart_reads_and_quantity_edits_do_not_acknowledge_changed_price(
    authenticated_client, medicine, promotion
):
    line = add_discounted(authenticated_client, medicine)
    item = CartItem.objects.get(pk=line["id"])
    initial = item.pricing_baseline.copy()
    promotion.enabled = False
    promotion.save()
    for _ in range(2):
        assert current_cart(authenticated_client)["review_required"]
    response = authenticated_client.patch(
        f"/api/v1/cart/items/{item.pk}/",
        {"quantity": 2},
        format="json",
        HTTP_X_DARMALTON_CHANNEL="mobile",
    )
    assert response.status_code == 200
    item.refresh_from_db()
    assert item.pricing_baseline == initial
    assert response.data["review_required"]


def test_order_persists_actual_prices_without_double_subtracting_discount(
    authenticated_client, user, medicine, promotion
):
    add_discounted(authenticated_client, medicine, 3)
    cart = current_cart(authenticated_client)
    result = submit(authenticated_client, make_address(user), cart["pricing_version"])
    assert result.status_code == 201, result.data
    order = Order.objects.get(pk=result.data["id"])
    assert order.subtotal == Decimal("27.00")
    assert order.discount_total == Decimal("3.00")
    assert order.grand_total == order.subtotal + order.delivery_fee
    line = order.items.get()
    assert line.unit_price == Decimal("9.00")
    assert line.line_total == Decimal("27.00")
    snapshot = line.pricing_snapshot
    assert snapshot["regular_price"] == "10.00"
    assert snapshot["selling_price"] == "9.00"
    assert snapshot["promotion_id"] == str(promotion.pk)
    assert snapshot["discount_percent"] == 10
    assert snapshot["branch_id"] == str(promotion.branch_id)
    assert snapshot["channel"] == "mobile"
    assert snapshot["cart_pricing_version"] == cart["pricing_version"]
    assert snapshot["line_discount_total"] == "3.00"
    assert snapshot["currency_code"] == "AFN"


def test_existing_history_is_not_repriced_after_promotion_or_reference_price_edit(
    authenticated_client, user, medicine, promotion
):
    add_discounted(authenticated_client, medicine)
    accepted = current_cart(authenticated_client)
    result = submit(authenticated_client, make_address(user), accepted["pricing_version"])
    assert result.status_code == 201
    order = Order.objects.get(pk=result.data["id"])
    line = order.items.get()
    original = (
        order.subtotal,
        order.discount_total,
        order.grand_total,
        line.pricing_snapshot.copy(),
    )
    promotion.percent_off = Decimal("20")
    promotion.save()
    InventoryBatch.objects.filter(medicine=medicine).update(selling_price=Decimal("50"))
    order.refresh_from_db()
    line.refresh_from_db()
    assert (
        order.subtotal,
        order.discount_total,
        order.grand_total,
        line.pricing_snapshot,
    ) == original
    assert line.unit_price == Decimal("9.00")


def test_quantity_change_invalidates_previously_displayed_checkout_version(
    authenticated_client, user, medicine, promotion
):
    line = add_discounted(authenticated_client, medicine)
    before = current_cart(authenticated_client)
    authenticated_client.patch(
        f"/api/v1/cart/items/{line['id']}/",
        {"quantity": 2},
        format="json",
        HTTP_X_DARMALTON_CHANNEL="mobile",
    )
    result = submit(authenticated_client, make_address(user), before["pricing_version"])
    assert result.status_code == 400
    assert result.data["error"]["fields"]["cart"]["subtotal"] == "18.00"
    assert Order.objects.count() == 0


def test_promotion_does_not_bypass_stock_or_rx_authorization(
    authenticated_client, user, medicine, promotion
):
    too_many = authenticated_client.post(
        "/api/v1/cart/items/",
        {"medicine_id": str(medicine.pk), "quantity": 6},
        format="json",
        HTTP_X_DARMALTON_CHANNEL="mobile",
    )
    assert too_many.status_code == 400
    medicine.prescription_required = True
    medicine.save()
    no_rx = authenticated_client.post(
        "/api/v1/cart/items/",
        {"medicine_id": str(medicine.pk), "quantity": 1},
        format="json",
        HTTP_X_DARMALTON_CHANNEL="mobile",
    )
    assert no_rx.status_code == 400
    cart = Cart.objects.get(customer=user, status=Cart.Status.ACTIVE)
    CartItem.objects.create(cart=cart, medicine=medicine, quantity=1)
    with pytest.raises(ValidationError, match="approved prescription"):
        create_order(
            customer=user,
            address=make_address(user),
            channel="mobile",
            pricing_version=cart_pricing(cart, channel="mobile")["pricing_version"],
        )
    assert Order.objects.count() == 0


def test_discount_uses_same_fefo_price_and_allocation_rule(user, branch, medicine, promotion):
    early = InventoryBatch.objects.create(
        medicine=medicine,
        branch=branch,
        batch_number="EARLIER",
        expiry_date=timezone.localdate() + timedelta(days=20),
        available_quantity=1,
        purchase_price=Decimal("7"),
        selling_price=Decimal("12.50"),
    )
    cart = Cart.objects.create(customer=user, branch=branch)
    CartItem.objects.create(cart=cart, medicine=medicine, quantity=3)
    version = cart_pricing(cart, channel="mobile")["pricing_version"]
    order = create_order(
        customer=user, address=make_address(user), channel="mobile", pricing_version=version
    )
    assert order.subtotal == Decimal("33.75")
    assert order.discount_total == Decimal("3.75")
    line = order.items.get()
    assert line.unit_price == Decimal("11.25")
    assert list(
        line.allocations.order_by("batch__expiry_date").values_list("quantity", flat=True)
    ) == [1, 2]
    early.refresh_from_db()
    assert early.available_quantity == 0


def test_ordinary_legacy_cart_still_orders_and_has_new_snapshot(user, branch, medicine):
    cart = Cart.objects.create(customer=user, branch=branch)
    CartItem.objects.create(cart=cart, medicine=medicine, quantity=2)
    order = create_order(customer=user, address=make_address(user))
    assert order.grand_total == Decimal("20.00")
    assert order.discount_total == Decimal("0.00")
    assert order.items.get().pricing_snapshot["promotion_id"] is None


def test_regular_reference_price_change_also_requires_review(authenticated_client, user, medicine):
    add_discounted(authenticated_client, medicine)
    before = current_cart(authenticated_client)
    InventoryBatch.objects.filter(medicine=medicine).update(selling_price=Decimal("11"))
    after = current_cart(authenticated_client)
    assert after["review_required"]
    response = submit(authenticated_client, make_address(user), before["pricing_version"])
    assert response.status_code == 400
    assert response.data["error"]["fields"]["cart"]["subtotal"] == "11.00"


def test_channel_and_branch_scope_never_share_another_scope_offer(
    user, branch, medicine, promotion
):
    cart = Cart.objects.create(customer=user, branch=branch)
    CartItem.objects.create(cart=cart, medicine=medicine, quantity=1)
    mobile = CartSerializer(cart, context={"channel": "mobile"}).data
    web = CartSerializer(cart, context={"channel": "web"}).data
    assert mobile["subtotal"] == "9.00"
    assert web["subtotal"] == "10.00"
    other = PharmacyBranch.objects.create(
        pharmacy=branch.pharmacy, name="Other branch", address_text="Elsewhere"
    )
    InventoryBatch.objects.create(
        medicine=medicine,
        branch=other,
        batch_number="OTHER",
        expiry_date=timezone.localdate() + timedelta(days=20),
        available_quantity=5,
        purchase_price=Decimal("2"),
        selling_price=Decimal("13"),
    )
    quote = quote_price(medicine, branch=other, channel="mobile")
    assert quote["selling_price"] == "13.00"
    assert quote["promotion_id"] is None


def test_stock_loss_during_review_rejects_without_creating_any_order(
    authenticated_client, user, medicine, promotion
):
    add_discounted(authenticated_client, medicine, 2)
    reviewed = current_cart(authenticated_client)
    InventoryBatch.objects.filter(medicine=medicine).update(available_quantity=1)
    result = submit(authenticated_client, make_address(user), reviewed["pricing_version"])
    assert result.status_code == 400
    assert result.data["error"]["code"] == "invalid"
    with pytest.raises(ValidationError, match="Insufficient stock"):
        create_order(
            customer=user,
            address=user.addresses.first(),
            channel="mobile",
            pricing_version=reviewed["pricing_version"],
        )
    assert Order.objects.count() == 0


def test_changed_quote_service_exposes_current_cart_and_does_not_write_history(
    user, branch, medicine, promotion
):
    cart = Cart.objects.create(customer=user, branch=branch)
    CartItem.objects.create(cart=cart, medicine=medicine, quantity=1)
    with pytest.raises(PricingChanged) as caught:
        create_order(customer=user, address=make_address(user), channel="mobile")
    assert caught.value.detail["cart"]["subtotal"] == "9.00"
    assert not Order.objects.exists()


def test_authoritative_name_and_sku_remain_unchanged_in_new_discount_order(
    authenticated_client, user, medicine, promotion
):
    medicine.brand_name = "A very long authoritative medicine name, never card-truncated"
    medicine.save()
    add_discounted(authenticated_client, medicine)
    version = current_cart(authenticated_client)["pricing_version"]
    result = submit(authenticated_client, make_address(user), version)
    assert result.status_code == 201
    line = Order.objects.get(pk=result.data["id"]).items.get()
    assert line.medicine_name == medicine.brand_name
    assert line.pricing_snapshot["sku"] == medicine.sku


def test_legacy_cart_first_seen_offer_is_remembered_until_customer_reviews_expiry(
    authenticated_client, user, branch, medicine, promotion, no_external_notifications
):
    cart = Cart.objects.create(customer=user, branch=branch)
    item = CartItem.objects.create(cart=cart, medicine=medicine, quantity=2)
    first = current_cart(authenticated_client)
    item.refresh_from_db()
    assert item.pricing_baseline["promotion_id"] == str(promotion.pk)
    assert first["subtotal"] == "18.00"
    promotion.ends_at = timezone.now() - timedelta(seconds=1)
    promotion.save()
    expired = current_cart(authenticated_client)
    item.refresh_from_db()
    assert expired["review_required"]
    assert item.pricing_baseline["promotion_id"] == str(promotion.pk)
    address = make_address(user)
    blocked = submit(authenticated_client, address)
    assert blocked.status_code == 400
    assert blocked.data["error"]["code"] == "pricing_changed"
    assert blocked.data["error"]["fields"]["cart"]["subtotal"] == "20.00"
    assert not Order.objects.exists()
    no_external_notifications.assert_not_called()
    confirmed = submit(authenticated_client, address, expired["pricing_version"])
    assert confirmed.status_code == 201
    assert confirmed.data["grand_total"] == "20.00"
    assert confirmed.data["items"][0]["pricing_snapshot"]["promotion_id"] is None


@pytest.mark.parametrize("action", ["post", "patch", "get", "order"])
def test_stale_branch_header_rejects_before_any_line_or_order_mutation(
    authenticated_client, user, branch, medicine, promotion, action, no_external_notifications
):
    cart = Cart.objects.create(customer=user, branch=branch)
    item = CartItem.objects.create(cart=cart, medicine=medicine, quantity=1)
    other = PharmacyBranch.objects.create(
        pharmacy=branch.pharmacy, name="Different fulfillment branch", address_text="Elsewhere"
    )
    headers = {
        "HTTP_X_DARMALTON_BRANCH": str(other.pk),
        "HTTP_X_DARMALTON_CHANNEL": "mobile",
    }
    if action == "post":
        result = authenticated_client.post(
            "/api/v1/cart/items/",
            {"medicine_id": str(medicine.pk), "quantity": 1},
            format="json",
            **headers,
        )
    elif action == "patch":
        result = authenticated_client.patch(
            f"/api/v1/cart/items/{item.pk}/", {"quantity": 2}, format="json", **headers
        )
    elif action == "order":
        version = cart_pricing(cart, channel="mobile")["pricing_version"]
        result = authenticated_client.post(
            "/api/v1/orders/",
            {"address_id": str(make_address(user).pk), "pricing_version": version},
            format="json",
            **headers,
        )
    else:
        result = authenticated_client.get("/api/v1/cart/", **headers)
    assert result.status_code == 400
    assert "branch" in result.data["error"]["fields"]
    item.refresh_from_db()
    assert item.quantity == 1
    assert item.pricing_baseline == {}
    assert cart.items.count() == 1
    assert not Order.objects.exists()
    assert InventoryBatch.objects.get(medicine=medicine).available_quantity == 5
    no_external_notifications.assert_not_called()


def test_invalid_branch_header_rejects_before_creating_cart(authenticated_client, medicine):
    result = authenticated_client.post(
        "/api/v1/cart/items/",
        {"medicine_id": str(medicine.pk), "quantity": 1},
        format="json",
        HTTP_X_DARMALTON_BRANCH="invalid",
        HTTP_X_DARMALTON_CHANNEL="mobile",
    )
    assert result.status_code == 400
    assert not Cart.objects.exists()
    assert not CartItem.objects.exists()


def test_cart_line_fields_share_one_quote_when_promotion_expires_mid_serialization(
    user, branch, medicine, promotion
):
    cart = Cart.objects.create(customer=user, branch=branch)
    item = CartItem.objects.create(cart=cart, medicine=medicine, quantity=2)
    before = quote_price(medicine, branch=branch, channel="mobile", quantity=2)
    after = quote_price(
        medicine,
        branch=branch,
        channel="mobile",
        quantity=2,
        now=promotion.ends_at + timedelta(seconds=1),
    )
    with patch("commerce.serializers.quote_price", side_effect=[before, after]) as quotes:
        data = CartItemSerializer(item, context={"channel": "mobile"}).data
    assert quotes.call_count == 1
    assert data["unit_price"] == "9.00"
    assert data["line_total"] == "18.00"
    assert data["pricing"] == before
    assert data["medicine"]["price"] == "9.00"
    assert data["medicine"]["pricing"] == before


@pytest.mark.parametrize("action", ["post", "patch"])
def test_cart_mutation_response_quotes_once_and_remains_coherent_across_expiry(
    authenticated_client, user, branch, medicine, promotion, action
):
    cart = Cart.objects.create(customer=user, branch=branch)
    item = CartItem.objects.create(cart=cart, medicine=medicine, quantity=1)
    before = quote_price(medicine, branch=branch, channel="mobile", quantity=2)
    after = quote_price(
        medicine,
        branch=branch,
        channel="mobile",
        quantity=2,
        now=promotion.ends_at + timedelta(seconds=1),
    )
    with patch("commerce.serializers.quote_price", side_effect=[before, before, after]) as quotes:
        if action == "post":
            result = authenticated_client.post(
                "/api/v1/cart/items/",
                {"medicine_id": str(medicine.pk), "quantity": 1},
                format="json",
                HTTP_X_DARMALTON_CHANNEL="mobile",
            )
        else:
            result = authenticated_client.patch(
                f"/api/v1/cart/items/{item.pk}/",
                {"quantity": 2},
                format="json",
                HTTP_X_DARMALTON_CHANNEL="mobile",
            )
    assert result.status_code == 200, result.data
    assert quotes.call_count == 2  # one validation and one coherent response quote
    assert result.data["unit_price"] == "9.00"
    assert result.data["line_total"] == "18.00"
    assert result.data["pricing"] == before
    assert result.data["medicine"]["price"] == "9.00"
    assert result.data["medicine"]["pricing"] == before


def test_cart_aggregate_and_lines_share_quantity_snapshot_during_concurrent_update(
    user, branch, medicine, promotion
):
    cart = Cart.objects.create(customer=user, branch=branch)
    item = CartItem.objects.create(cart=cart, medicine=medicine, quantity=1)

    def quote_then_concurrent_update(*args, **kwargs):
        prime_catalogue_quotes(*args, **kwargs)
        CartItem.objects.filter(pk=item.pk).update(quantity=2)

    with patch("commerce.pricing.prime_catalogue_quotes", side_effect=quote_then_concurrent_update):
        data = CartSerializer(cart, context={"channel": "mobile"}).data
    assert CartItem.objects.get(pk=item.pk).quantity == 2
    assert data["item_count"] == 1
    assert data["items"][0]["quantity"] == 1
    assert data["items"][0]["line_total"] == "9.00"
    assert data["subtotal"] == "9.00"
    refreshed = CartSerializer(cart, context={"channel": "mobile"}).data
    assert refreshed["items"][0]["quantity"] == 2
    assert refreshed["subtotal"] == "18.00"
    assert refreshed["pricing_version"] != data["pricing_version"]
