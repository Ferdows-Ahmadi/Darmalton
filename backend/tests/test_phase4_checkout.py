from concurrent.futures import ThreadPoolExecutor
from datetime import timedelta
from threading import Barrier

import pytest
from django.db import connection, connections
from django.urls import reverse
from django.utils import timezone
from rest_framework.exceptions import ValidationError

from catalog.dispensing_review import review_token
from catalog.models import InventoryBatch
from commerce.models import Order
from commerce.services import create_order
from prescriptions.models import Notification, Prescription
from tests.test_api import add_cart, make_address

pytestmark = pytest.mark.django_db


def grant_pack(user, medicine):
    medicine.prescription_required = True
    medicine.save(update_fields=("prescription_required",))
    rx = Prescription.objects.create(
        customer=user,
        status="APPROVED",
        size_bytes=0,
        expires_at=timezone.now() + timedelta(days=1),
    )
    rx.authorized_medicines.create(
        medicine=medicine, max_quantity=2, pack_fingerprint=review_token(medicine)
    )
    return rx


def test_production_pause_blocks_quotes_and_legacy_placement_but_preserves_receipts(
    authenticated_client, user, branch, medicine, settings
):
    add_cart(user, branch, medicine, 1)
    data = {"address_id": str(make_address(user).pk)}
    quote = authenticated_client.post(reverse("order-quote"), data).data
    reviewed = {
        **data,
        "checkout_version": quote["checkout_version"],
        "pricing_version": quote["pricing_version"],
        "replay": True,
    }
    settings.PRODUCTION = True
    settings.COMMERCIAL_ORDERING_OPEN = False
    for route, payload in (("order-quote", data), ("order-list", data), ("order-list", reviewed)):
        result = authenticated_client.post(reverse(route), payload)
        assert result.status_code == 403 and result.data["error"]["code"] == "ordering_closed"
    assert not Order.objects.exists()
    settings.COMMERCIAL_ORDERING_OPEN = True
    # Opening orders never grants professional clearance to an unreviewed pack.
    assert authenticated_client.post(reverse("order-list"), reviewed).status_code == 400
    assert not Order.objects.exists()
    settings.PRODUCTION = False
    receipt = authenticated_client.post(reverse("order-list"), reviewed)
    assert receipt.status_code == 201
    settings.PRODUCTION = True
    settings.COMMERCIAL_ORDERING_OPEN = False
    replay = authenticated_client.post(reverse("order-list"), reviewed)
    assert replay.data["id"] == receipt.data["id"] and Order.objects.count() == 1
    assert (
        authenticated_client.get(
            reverse("order-accepted"), {"checkout_version": quote["checkout_version"]}
        ).status_code
        == 200
    )


def test_delivery_quote_requires_reconfirmation_and_freezes_pack(
    authenticated_client,
    user,
    branch,
    medicine,
    settings,
):
    medicine.pack_size = "20 tablets"
    medicine.save()
    add_cart(user, branch, medicine, 2)
    address = make_address(user)
    data = {"address_id": str(address.pk)}
    settings.DELIVERY_FEE_AFN = "5.25"
    quote = authenticated_client.post(reverse("order-quote"), data).data
    assert (quote["product_count"], quote["pack_count"]) == (1, 2)
    assert (quote["subtotal"], quote["discount_total"], quote["delivery_fee"], quote["total"]) == (
        "20.00",
        "0.00",
        "5.25",
        "25.25",
    )
    assert not Order.objects.exists() and not Notification.objects.exists()
    assert authenticated_client.post(reverse("order-list"), data).status_code == 400
    data.update(
        pricing_version=quote["pricing_version"], checkout_version=quote["checkout_version"]
    )
    settings.DELIVERY_FEE_AFN = "3.75"
    changed = authenticated_client.post(reverse("order-list"), data)
    assert changed.status_code == 400 and changed.data["error"]["code"] == "checkout_changed"
    fresh = changed.data["error"]["fields"]["quote"]
    assert fresh["total"] == "23.75"
    data["checkout_version"] = fresh["checkout_version"]
    address.street_address = "Second synthetic street"
    address.save()
    changed = authenticated_client.post(reverse("order-list"), data)
    assert changed.status_code == 400 and not Order.objects.exists()
    data["checkout_version"] = changed.data["error"]["fields"]["quote"]["checkout_version"]
    receipt = authenticated_client.post(reverse("order-list"), data)
    assert receipt.status_code == 201 and receipt.data["status"] == "PENDING"
    assert receipt.data["grand_total"] == fresh["total"]
    assert receipt.data["items"][0]["pack"]["pack_size"] == "20 tablets"
    original = receipt.data["items"][0]
    medicine.pack_size, medicine.brand_name = "80 tablets", "Renamed fixture"
    medicine.save()
    history = authenticated_client.get(reverse("order-detail", args=[receipt.data["id"]]))
    assert history.data["items"][0] == original


def test_exact_authorization_headroom_expiry_and_cart_visibility(
    authenticated_client,
    api_client,
    user,
    other_user,
    medicine,
):
    rx = grant_pack(user, medicine)
    path = reverse("prescription-list")
    filters = {"medicine_id": str(medicine.pk)}
    assert authenticated_client.get(path, filters).data["results"][0]["id"] == str(rx.pk)
    assert not authenticated_client.get(path, {"medicine_id": str(user.pk)}).data["results"]
    data = {"medicine_id": str(medicine.pk), "prescription_id": str(rx.pk), "quantity": 2}
    line = authenticated_client.post(reverse("cart-item-create"), data)
    assert line.status_code == 201 and line.data["authorization"]["remaining_quantity"] == 0
    grant = authenticated_client.get(path, filters).data["results"][0]["authorized_medicines"][0]
    assert grant["remaining_quantity"] == 0 and grant["pack"]["sku"] == medicine.sku
    payload = {"address_id": str(make_address(user).pk)}
    quoted = authenticated_client.post(reverse("order-quote"), payload)
    assert quoted.status_code == 200
    rx.expires_at = timezone.now() - timedelta(seconds=1)
    rx.save()
    assert not authenticated_client.get(path, filters).data["results"]
    cart = authenticated_client.get(reverse("cart")).data
    assert cart["items"][0]["authorization"]["status"] == "EXPIRED"
    payload.update(checkout_version=quoted.data["checkout_version"])
    assert authenticated_client.post(reverse("order-list"), payload).status_code == 400
    assert authenticated_client.post(reverse("order-quote"), payload).status_code == 400
    assert not Order.objects.exists()
    rx.expires_at = timezone.now() + timedelta(days=1)
    rx.save()
    api_client.force_authenticate(other_user)
    assert not api_client.get(path, filters).data["results"]


@pytest.mark.django_db(transaction=True)
def test_concurrent_rx_confirmations_allocate_one_order(user, branch, medicine):
    if connection.vendor != "postgresql":
        pytest.skip("Requires independent PostgreSQL row locks")
    rx = grant_pack(user, medicine)
    cart = add_cart(user, branch, medicine, 2)
    cart.items.update(prescription=rx)
    address = make_address(user)
    review = create_order(customer=user, address=address, preview=True)
    start = Barrier(2)

    def confirm():
        try:
            start.wait(timeout=10)
            create_order(
                customer=user, address=address, checkout_version=review["checkout_version"]
            )
            return "ordered"
        except ValidationError:
            return "rejected"
        finally:
            connections.close_all()

    with ThreadPoolExecutor(max_workers=2) as pool:
        outcomes = list(pool.map(lambda _: confirm(), range(2)))
    assert sorted(outcomes) == ["ordered", "rejected"]
    assert Order.objects.filter(prescription=rx).count() == 1
    assert InventoryBatch.objects.get(medicine=medicine).available_quantity == 3
