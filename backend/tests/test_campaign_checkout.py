from concurrent.futures import ThreadPoolExecutor
from threading import Barrier
from unittest.mock import patch

import pytest
from django.db import connection, connections
from rest_framework.exceptions import ValidationError

from accounts.models import User
from catalog.models import ClinicalBranchAssignment, InventoryBatch
from catalog.recalls import open_recall
from commerce.models import Order, OrderItemAllocation
from commerce.services import create_order
from operations.models import InventoryTransaction
from tests.test_api import add_cart, make_address

pytestmark = pytest.mark.django_db(transaction=True)


def test_order_number_collision_retries_without_second_allocation(
    user, other_user, branch, medicine
):
    add_cart(user, branch, medicine)
    add_cart(other_user, branch, medicine)
    with patch("commerce.services._order_number", side_effect=["ONE", "ONE", "TWO"]):
        first = create_order(customer=user, address=make_address(user))
        second = create_order(customer=other_user, address=make_address(other_user))
    assert (first.order_number, second.order_number) == ("ONE", "TWO")
    assert OrderItemAllocation.objects.count() == 2
    assert InventoryBatch.objects.get(medicine=medicine).available_quantity == 3


def test_zero_price_cannot_be_checked_out(user, branch, medicine):
    InventoryBatch.objects.filter(medicine=medicine).update(selling_price=0)
    add_cart(user, branch, medicine)
    with pytest.raises(ValidationError):
        create_order(customer=user, address=make_address(user))
    assert not Order.objects.exists()
    assert InventoryBatch.objects.get(medicine=medicine).available_quantity == 5


def test_two_customers_compete_for_last_unit(user, other_user, branch, medicine):
    if connection.vendor != "postgresql":
        pytest.skip("Requires independent PostgreSQL row locks")
    InventoryBatch.objects.filter(medicine=medicine).update(available_quantity=1)
    buyers = []
    for customer in (user, other_user):
        add_cart(customer, branch, medicine)
        buyers.append((customer, make_address(customer)))
    barrier = Barrier(2)

    def checkout(pair):
        customer, address = pair
        try:
            barrier.wait(timeout=15)
            create_order(customer=customer, address=address)
            return "created"
        except ValidationError:
            return "rejected"
        finally:
            connections.close_all()

    with ThreadPoolExecutor(max_workers=2) as pool:
        assert sorted(pool.map(checkout, buyers)) == ["created", "rejected"]
    assert Order.objects.count() == OrderItemAllocation.objects.count() == 1
    assert InventoryBatch.objects.get(medicine=medicine).available_quantity == 0
    assert InventoryTransaction.objects.filter(transaction_type="SALE").count() == 1


def test_quarantine_racing_checkout_prevents_sale_or_records_exact_followup(user, branch, medicine):
    if connection.vendor != "postgresql":
        pytest.skip("Requires independent PostgreSQL row locks")
    pharmacist = User.objects.create_user("review@example.test", role=User.Role.PHARMACIST)
    ClinicalBranchAssignment.objects.create(user=pharmacist, branch=branch)
    address = make_address(user)
    add_cart(user, branch, medicine)
    batch = medicine.batches.get()
    barrier = Barrier(2)

    def run(holding):
        try:
            barrier.wait(timeout=15)
            if holding:
                return open_recall(
                    actor=pharmacist,
                    batch_id=batch.pk,
                    reason="Synthetic QA hold",
                    reference="QA-1",
                )
            try:
                return create_order(customer=user, address=address)
            except ValidationError:
                return None
        finally:
            connections.close_all()

    with ThreadPoolExecutor(max_workers=2) as pool:
        recall, order = pool.map(run, [True, False])
    batch.refresh_from_db()
    assert batch.quality_status == "QUARANTINED" and not batch.is_active
    assert batch.available_quantity == (4 if order else 5)
    assert list(recall.followups.values_list("order_id", flat=True)) == (
        [order.pk] if order else []
    )
    assert Order.objects.count() == OrderItemAllocation.objects.count() == int(bool(order))
    assert InventoryTransaction.objects.filter(transaction_type="SALE").count() == int(bool(order))


def test_customer_cancel_and_confirmation_have_only_one_winner(user, branch, medicine):
    from commerce.services import cancel_pending_order, transition_order_status

    if connection.vendor != "postgresql":
        pytest.skip("Requires independent PostgreSQL row locks")
    operator = User.objects.create_user("ops-race@example.test", role=User.Role.STAFF)
    add_cart(user, branch, medicine, quantity=2)
    order = create_order(customer=user, address=make_address(user))
    barrier = Barrier(2)

    def run(cancel):
        try:
            barrier.wait(timeout=15)
            if cancel:
                return cancel_pending_order(order_id=order.pk, customer=user).status
            return transition_order_status(
                order=order, actor=operator, new_status="CONFIRMED"
            ).status
        except ValidationError:
            return "rejected"
        finally:
            connections.close_all()

    with ThreadPoolExecutor(max_workers=2) as pool:
        results = list(pool.map(run, (True, False)))
    order.refresh_from_db()
    assert sorted(results) == sorted([order.status, "rejected"])
    assert order.status in {"CANCELLED", "CONFIRMED"}
    cancelled = order.status == "CANCELLED"
    assert order.status_history.exclude(from_status="").count() == 1
    assert medicine.batches.get().available_quantity == (5 if cancelled else 3)
    assert InventoryTransaction.objects.filter(order=order, direction="ADDITION").count() == int(
        cancelled
    )
