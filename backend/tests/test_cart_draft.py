"""An offline draft is a conditional change to an authenticated active cart."""

from concurrent.futures import ThreadPoolExecutor
from threading import Barrier

import pytest
from django.db import connection, connections
from django.urls import reverse
from rest_framework.test import APIClient

from commerce.models import Cart

pytestmark = pytest.mark.django_db


def submit(user, data):
    client = APIClient()
    client.force_authenticate(user)
    return client.post(reverse("cart-draft"), data, format="json").status_code


def draft(cart, medicine, target):
    return {
        "cart_id": str(cart.pk),
        "item_id": None,
        "medicine_id": str(medicine.pk),
        "previous": 0,
        "quantity": target,
    }


def test_draft_replay_preconditions_and_cart_boundaries(user, other_user, branch, medicine):
    cart = Cart.objects.create(customer=user, branch=branch)
    add = draft(cart, medicine, 2)
    assert submit(other_user, add) == 404
    assert submit(user, add) == submit(user, add) == 204
    row = cart.items.get()
    assert row.quantity == 2
    update = {**add, "previous": 2, "item_id": str(row.pk), "quantity": 4}
    assert submit(user, update) == submit(user, update) == 204
    assert submit(user, add) == 400
    assert submit(user, {**update, "quantity": 0}) == 400
    assert cart.items.get().quantity == 4
    delete = {**update, "previous": 4, "quantity": 0}
    assert submit(user, delete) == submit(user, delete) == 204
    assert not cart.items.exists()
    assert submit(user, {**add, "quantity": 4}) == 204
    assert submit(user, delete) == 400
    cart.status = "CONVERTED"
    cart.save()
    assert submit(user, add) == 404


def test_draft_rechecks_stock_scope_and_dispensing(user, branch, medicine):
    cart = Cart.objects.create(customer=user, branch=branch)
    add = draft(cart, medicine, 1)
    assert submit(user, {**add, "quantity": 6}) == 400
    assert submit(user, {**add, "previous": 1}) == 400
    medicine.prescription_required = True
    medicine.save()
    assert submit(user, add) == 400
    medicine.prescription_required = False
    medicine.source_inventory = {"original_sku": "unreviewed"}
    medicine.save()
    assert submit(user, add) == 400
    assert not cart.items.exists()


@pytest.mark.django_db(transaction=True)
def test_concurrent_draft_additions_never_increment_twice(user, branch, medicine):
    if connection.vendor != "postgresql":
        pytest.skip("Requires row locks")
    cart = Cart.objects.create(customer=user, branch=branch)
    request = draft(cart, medicine, 2)
    barrier = Barrier(2)

    def attempt(_):
        try:
            barrier.wait(timeout=10)
            return submit(user, request)
        finally:
            connections.close_all()

    with ThreadPoolExecutor(max_workers=2) as pool:
        assert list(pool.map(attempt, range(2))) == [204, 204]
    assert cart.items.get().quantity == 2
