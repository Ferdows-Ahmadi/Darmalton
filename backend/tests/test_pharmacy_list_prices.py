"""Selling prices are public. Costs, dispensing review and physical lots stay independent."""

from datetime import timedelta
from decimal import Decimal
from unittest.mock import patch

import pytest
from django.utils import timezone
from rest_framework.exceptions import ValidationError

from catalog import pharmacy_availability
from catalog.models import InventoryBatch, Medicine
from catalog.pricing import eligible_batches, quote_price
from catalog.retail_media import illustration_identity
from commerce.models import Cart, CartItem, Order, OrderItemAllocation
from commerce.services import create_order
from tests.test_api import make_address

pytestmark = pytest.mark.django_db
PATH = "/api/v1/medicines/"
PHARMACY = {"include_pharmacy": "true", "in_stock": "true"}
PRIVATE_COST = "7913.27"  # Synthetic sentinel, distinct from every public fixture price.


@pytest.fixture(params=["web", "mobile"])
def channel(request):
    return request.param


@pytest.fixture
def make_pack(monkeypatch, medicine, branch):
    records = {}
    monkeypatch.setattr(pharmacy_availability, "report", lambda: records)

    def create(*, imported=True, rx=False, historical=False):
        sku = f"LIST-{len(records) + 1:03d}"
        source = {"Purchase/Cost Price (AFN)": PRIVATE_COST}
        if imported:
            source["Medicine Code / SKU"] = sku
        pack = Medicine.objects.create(
            sku=sku,
            brand_name="Same brand",
            manufacturer=medicine.manufacturer,
            category=medicine.category,
            dosage_form=medicine.dosage_form,
            strength=f"{len(records) + 1} mg",
            pack_size="10 tablets",
            prescription_required=rx,
            source_inventory=source,
        )
        record = {
            "sku": sku,
            "updated_at": pack.updated_at.isoformat(),
            "identity": illustration_identity(pack),
        }
        if historical:
            expired = InventoryBatch.objects.create(
                medicine=pack,
                branch=branch,
                batch_number="HISTORICAL",
                expiry_date=timezone.localdate() - timedelta(days=30),
                available_quantity=9,
                purchase_price=Decimal(PRIVATE_COST),
                selling_price=Decimal("9000.00"),
            )
            record.update(
                separate_stock_confirmed=True,
                prior_expired={
                    "id": str(expired.pk),
                    "updated_at": expired.updated_at.isoformat(),
                    "expiry_date": expired.expiry_date.isoformat(),
                    "quantity": expired.available_quantity,
                },
            )
        records[str(pack.pk)] = record
        return pack

    return create


def publish_price(pack):
    pack.list_price = Decimal("125.50")
    pack.save(update_fields=["list_price"])
    pack.refresh_from_db()
    assert pharmacy_availability.reported(pack)


def read(client, channel, path=PATH, **filters):
    response = client.get(path, filters, HTTP_X_DARMALTON_CHANNEL=channel)
    assert response.status_code == 200
    for private in ("source_inventory", "purchase_price", "Purchase/Cost", PRIVATE_COST):
        assert private.encode() not in response.content
    return response.json()


@pytest.mark.parametrize("historical", [False, True])
def test_selling_price_is_exact_and_public_without_online_stock(
    api_client, branch, make_pack, channel, historical
):
    pack = make_pack(rx=True, historical=historical)
    other = make_pack()
    publish_price(pack)
    assert not eligible_batches(pack, branch).exists()
    assert quote_price(pack, branch, channel)["selling_price"] == "125.50"
    assert quote_price(other, branch, channel)["selling_price"] is None
    assert read(api_client, channel, search=pack.sku, in_stock="true")["count"] == 0
    assert read(api_client, channel, search=pack.sku, **PHARMACY, max_price="125.49")["count"] == 0
    assert read(api_client, channel, search=pack.sku, **PHARMACY, min_price="125.51")["count"] == 0
    page = read(api_client, channel, **PHARMACY, min_price="125.50", max_price="125.50")
    (card,) = page["results"]
    detail = read(api_client, channel, f"{PATH}{pack.pk}/", include_variants="true")
    for row in (card, detail):
        assert row["sku"] == pack.sku
        assert row["pharmacy_in_stock"] and not row["in_stock"]
        assert row["available_quantity"] == 0
        assert row["dispensing_status"] == "unverified" and row["prescription_required"]
        quote = row["pricing"]
        assert quote["channel"] == channel and quote["sku_id"] == str(pack.pk)
        assert quote["currency_code"] == "AFN" and quote["decimal_places"] == 2
        assert row["price"] == quote["regular_price"] == quote["selling_price"] == "125.50"
        assert not quote["eligible"] and quote["promotion_id"] is None


def test_live_batch_price_takes_precedence_over_list_price(api_client, branch, make_pack, channel):
    pack = make_pack(historical=True)
    publish_price(pack)
    for days, amount in [(90, "178.00"), (30, "152.00")]:
        InventoryBatch.objects.create(
            medicine=pack,
            branch=branch,
            batch_number=f"LOT-{days}",
            expiry_date=timezone.localdate() + timedelta(days=days),
            available_quantity=2,
            purchase_price=Decimal("30"),
            selling_price=Decimal(amount),
        )
    assert quote_price(pack, branch, channel)["selling_price"] == "152.00"
    assert read(api_client, channel, search=pack.sku, max_price="125.50")["count"] == 0
    (card,) = read(api_client, channel, search=pack.sku, in_stock="true")["results"]
    assert not card["pharmacy_in_stock"] and card["in_stock"]
    assert card["available_quantity"] == 4
    assert card["price"] == card["pricing"]["selling_price"] == "152.00"
    assert card["dispensing_status"] == "unverified"


@pytest.mark.parametrize(
    ("imported", "rx", "field", "reason"),
    [
        (True, False, "medicine_id", "pharmacist verification"),
        (False, True, "prescription_id", "approved prescription"),
        (False, False, "quantity", "Insufficient stock"),
    ],
)
def test_display_price_never_bypasses_cart_or_checkout(
    authenticated_client, user, make_pack, channel, imported, rx, field, reason
):
    pack = make_pack(imported=imported, rx=rx, historical=True)
    publish_price(pack)
    response = authenticated_client.post(
        "/api/v1/cart/items/",
        {"medicine_id": str(pack.pk), "quantity": 1},
        format="json",
        HTTP_X_DARMALTON_CHANNEL=channel,
    )
    assert response.status_code == 400
    assert field in response.data["error"]["fields"]
    assert not CartItem.objects.exists()
    # Even a cart line retained from an earlier visit must pass fresh checkout checks.
    cart = Cart.objects.get(customer=user, status=Cart.Status.ACTIVE)
    CartItem.objects.create(cart=cart, medicine=pack, quantity=1)
    address = make_address(user)
    with patch("commerce.services.notify_order") as notify:
        with pytest.raises(ValidationError, match=reason):
            create_order(customer=user, address=address, channel=channel)
        notify.assert_not_called()
    assert not Order.objects.exists() and not OrderItemAllocation.objects.exists()
    assert pack.batches.get().available_quantity == 9
