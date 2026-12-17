"""Commerce contracts for native checkout, exact reorders and manual reconciliation."""

import pytest
from django.urls import reverse
from rest_framework.exceptions import PermissionDenied, ValidationError

from accounts.models import User
from catalog.models import InventoryBatch
from commerce.models import CartItem, Order
from commerce.services import confirm_bank_transfer, create_order
from operations.models import DeliveryMembership
from tests.test_api import add_cart, make_address

pytestmark = pytest.mark.django_db


@pytest.fixture
def cashier(branch):
    actor = User.objects.create_user(email="cashier@example.test", role=User.Role.STAFF)
    DeliveryMembership.objects.create(user=actor, branch=branch, duty="FINANCE")
    return actor


def test_methods_and_replayed_receipt(
    authenticated_client, user, branch, medicine, settings, cashier
):
    add_cart(user, branch, medicine, 2)
    address = make_address(user)
    data = {"address_id": str(address.pk), "channel": "mobile"}
    root, quote = reverse("order-list"), reverse("order-quote")
    default = authenticated_client.post(quote, data).data
    assert default["delivery_options"] == ["STANDARD"]
    assert default["payment_options"] == ["CASH_ON_DELIVERY"]
    assert (
        authenticated_client.post(root, {**data, "payment_method": "BANK_TRANSFER"}).status_code
        == 400
    )
    assert (
        authenticated_client.post(root, {**data, "delivery_method": "EXPRESS"}).status_code == 400
    )
    settings.BANK_TRANSFER_INSTRUCTIONS = "Synthetic testing instructions"
    settings.EXPRESS_DELIVERY_CITIES = [address.city.casefold()]
    settings.EXPRESS_DELIVERY_FEE_AFN = "6.25"
    data.update(payment_method="BANK_TRANSFER", delivery_method="EXPRESS")
    review = authenticated_client.post(quote, data).data
    assert (review["delivery_fee"], review["total"]) == ("6.25", "26.25")
    data.update(
        checkout_version=review["checkout_version"],
        pricing_version=review["pricing_version"],
        replay=True,
    )
    first = authenticated_client.post(root, data)
    assert (
        first.status_code == 201
        and first.data["transfer_instructions"] == settings.BANK_TRANSFER_INSTRUCTIONS
    )
    assert first.data["payment_status"] == "PENDING"
    second = authenticated_client.post(root, data)
    assert first.data["id"] == second.data["id"] and Order.objects.count() == 1
    assert InventoryBatch.objects.get(medicine=medicine).available_quantity == 3
    assert (
        authenticated_client.post(root, {**data, "payment_method": "CASH_ON_DELIVERY"}).status_code
        == 400
    )
    lookup = reverse("order-accepted")
    assert (
        authenticated_client.get(lookup, {"checkout_version": review["checkout_version"]}).data[
            "id"
        ]
        == first.data["id"]
    )
    assert authenticated_client.get(lookup, {"checkout_version": "a" * 64}).status_code == 404
    order = Order.objects.get()
    with pytest.raises(PermissionDenied):
        confirm_bank_transfer(order=order, actor=user, reference="test-reference")
    ordinary_admin = User.objects.create_superuser(
        email="ordinary-admin@example.test", password=None
    )
    with pytest.raises(PermissionDenied):
        confirm_bank_transfer(order=order, actor=ordinary_admin, reference="test-reference")
    with pytest.raises(ValidationError):
        confirm_bank_transfer(order=order, actor=cashier, reference="")
    assert (
        confirm_bank_transfer(order=order, actor=cashier, reference="test-reference").payment_status
        == "PAID"
    )
    assert (
        confirm_bank_transfer(order=order, actor=cashier, reference="test-reference").payment_status
        == "PAID"
    )
    with pytest.raises(ValidationError):
        confirm_bank_transfer(order=order, actor=cashier, reference="another-test-reference")


def test_reorder_is_owner_scoped_checks_current_sku_and_is_retry_safe(
    authenticated_client, api_client, user, other_user, branch, medicine
):
    add_cart(user, branch, medicine, 2)
    order = create_order(customer=user, address=make_address(user))
    url = reverse("order-reorder", args=[order.pk])
    assert authenticated_client.post(url).status_code == 400
    assert authenticated_client.post(reverse("order-cancel", args=[order.pk])).status_code == 200
    api_client.force_authenticate(other_user)
    assert api_client.post(url).status_code == 404
    authenticated_client.force_authenticate(user)
    medicine.prescription_required = True
    medicine.save()
    assert authenticated_client.post(url).status_code == 400
    assert not CartItem.objects.exists()
    medicine.prescription_required = False
    medicine.save()
    for _ in range(2):
        assert authenticated_client.post(url).status_code == 200
        assert CartItem.objects.get().quantity == 2
    assert Order.objects.count() == 1


@pytest.mark.django_db(transaction=True)
def test_concurrent_replay_returns_one_receipt_and_one_allocation(user, branch, medicine):
    from concurrent.futures import ThreadPoolExecutor
    from threading import Barrier

    from django.db import connection, connections

    if connection.vendor != "postgresql":
        pytest.skip("PostgreSQL row-lock semantics")
    address = make_address(user)
    add_cart(user, branch, medicine, 2)
    q = create_order(customer=user, address=address, preview=True)
    start = Barrier(2)

    def place():
        try:
            start.wait(timeout=10)
            return create_order(
                customer=user,
                address=address,
                checkout_version=q["checkout_version"],
                pricing_version=q["pricing_version"],
                replay=True,
            ).pk
        finally:
            connections.close_all()

    with ThreadPoolExecutor(max_workers=2) as pool:
        ids = list(pool.map(lambda _: place(), range(2)))
    assert ids[0] == ids[1] and Order.objects.count() == 1
    assert InventoryBatch.objects.get(medicine=medicine).available_quantity == 3


def test_unpaid_cash_and_cancel_do_not_record_a_refund(user, branch, medicine, cashier):
    from commerce.services import cancel_pending_order, record_manual_payment
    from operations.models import ReturnRequest
    from operations.services import complete_return_refund

    add_cart(user, branch, medicine, 1)
    order = create_order(customer=user, address=make_address(user))
    with pytest.raises(PermissionDenied):
        record_manual_payment(order=order, actor=user, reference="uncollected")
    with pytest.raises(ValidationError):
        record_manual_payment(order=order, actor=cashier, reference="uncollected")
    canceled = cancel_pending_order(order_id=order.pk, customer=user)
    assert canceled.payment_status == "UNPAID" and not ReturnRequest.objects.exists()
    add_cart(user, branch, medicine, 1)
    order = create_order(customer=user, address=make_address(user))
    Order.objects.filter(pk=order.pk).update(status="DELIVERED")
    rr = ReturnRequest.objects.create(
        order=order,
        customer=user,
        reason="Test",
        return_number="TEST-UNPAID",
        status=ReturnRequest.Status.VERIFIED,
    )
    with pytest.raises(ValidationError):
        complete_return_refund(return_request=rr, actor=cashier, reference="unpaid-ref")
    rr.refresh_from_db()
    assert rr.refund_status == ReturnRequest.RefundStatus.NOT_STARTED and not rr.refunded_at
    receipt = record_manual_payment(order=order, actor=cashier, reference="actual-test-collection")
    assert receipt.payment_status == "PAID" and receipt.payment_verified_by == cashier


def test_return_filter_privacy_and_staff_notes(
    authenticated_client, user, other_user, branch, medicine
):
    from operations.models import ReturnRequest, ReturnStatusHistory

    add_cart(user, branch, medicine, 1)
    order = create_order(customer=user, address=make_address(user))
    rr = ReturnRequest.objects.create(
        order=order, customer=user, reason="Test", return_number="OWNER-ONLY"
    )
    ReturnStatusHistory.objects.create(
        return_request=rr, to_status=rr.status, changed_by=user, note="private internal test note"
    )
    path = reverse("return-request-list")
    page = authenticated_client.get(path, {"order": str(order.pk)}).data["results"]
    assert len(page) == 1 and "changed_by_email" not in page[0]["status_history"][0]
    assert "note" not in page[0]["status_history"][0]
    authenticated_client.force_authenticate(other_user)
    assert not authenticated_client.get(path, {"order": str(order.pk)}).data["results"]


@pytest.mark.django_db(transaction=True)
def test_simultaneous_returns_cannot_claim_same_delivered_unit(
    authenticated_client, user, branch, medicine
):
    from concurrent.futures import ThreadPoolExecutor
    from threading import Barrier

    from django.db import connection, connections

    from operations.services import create_return_request

    if connection.vendor != "postgresql":
        pytest.skip("PostgreSQL row-lock semantics")
    add_cart(user, branch, medicine, 1)
    order = create_order(customer=user, address=make_address(user))
    Order.objects.filter(pk=order.pk).update(status=Order.Status.DELIVERED)
    item = order.items.get()
    start = Barrier(2)

    def submit():
        try:
            start.wait(timeout=10)
            create_return_request(
                customer=user,
                order=order,
                reason="Test",
                items=[{"order_item": item, "quantity": 1}],
            )
            return "recorded"
        except ValidationError:
            return "rejected"
        finally:
            connections.close_all()

    with ThreadPoolExecutor(max_workers=2) as pool:
        outcomes = list(pool.map(lambda _: submit(), range(2)))
    assert sorted(outcomes) == ["recorded", "rejected"] and order.return_requests.count() == 1
