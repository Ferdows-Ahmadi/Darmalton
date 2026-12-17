from uuid import uuid4

import pytest
from django.urls import reverse

from accounts.models import Favorite
from catalog.dispensing import confirmed_nonprescription, dispensing_status
from catalog.models import InventoryBatch, Medicine
from commerce.models import Order, OrderItemAllocation
from commerce.services import create_order
from prescriptions.models import Notification
from prescriptions.pashto import inbox_copy
from tests.test_api import add_cart, make_address

pytestmark = pytest.mark.django_db


def test_obsolete_guest_pack_does_not_block_other_offline_changes(authenticated_client, medicine):
    missing = str(uuid4())
    response = authenticated_client.patch(
        reverse("account-favorites"), {"add": [missing, str(medicine.pk)]}, format="json"
    )
    assert response.status_code == 200
    assert response.data == {"medicine_ids": [str(medicine.pk)], "unavailable_ids": [missing]}


def test_inbox_contains_distinct_pashto_order_and_prescription_updates(authenticated_client, user):
    for kind, event in (
        (Notification.Kind.ORDER_STATUS_CHANGED, "PREPARING"),
        (Notification.Kind.PRESCRIPTION_APPROVED, ""),
    ):
        notice = Notification.objects.create(
            user=user,
            kind=kind,
            event_status=event,
            title="دری",
            message="متن دری",
            title_en="English",
            message_en="English message",
        )
        response = authenticated_client.get(reverse("notification-list"))
        row = next(row for row in response.data["results"] if row["id"] == str(notice.pk))
        assert (row["title_ps"], row["message_ps"]) == inbox_copy(notice)
        assert row["title_ps"] not in (row["title"], row["title_en"])


def test_favorite_exact_packs_merge_and_owner_guard(api_client, user, other_user, medicine):
    path = reverse("account-favorites")
    assert api_client.get(path).status_code == 401
    api_client.force_authenticate(user)
    other_pack = Medicine.objects.create(
        sku="TEST-OTHER", brand_name=medicine.brand_name, dosage_form=medicine.dosage_form
    )
    for pack in (medicine, other_pack, medicine):
        assert api_client.patch(path, {"add": [str(pack.pk)]}, format="json").status_code == 200
    assert set(api_client.get(path).data["medicine_ids"]) == {str(medicine.pk), str(other_pack.pk)}
    api_client.force_authenticate(other_user)
    assert api_client.get(path).data["medicine_ids"] == []
    assert (
        api_client.patch(
            path, {"add": [str(medicine.pk)]}, format="json", HTTP_X_FAVORITES_OWNER=str(user.pk)
        ).status_code
        == 409
    )
    api_client.force_authenticate(user)
    for _ in range(2):
        result = api_client.patch(path, {"remove": [str(medicine.pk)]}, format="json")
        assert result.data == {"medicine_ids": [str(other_pack.pk)]}
    assert (
        api_client.patch(
            path, {"add": [str(other_pack.pk)], "remove": [str(other_pack.pk)]}, format="json"
        ).status_code
        == 400
    )
    assert Favorite.objects.count() == 1


def test_workbook_and_projected_records_held_at_both_commerce_boundaries(
    authenticated_client, user, branch, medicine, settings
):
    medicine.source_inventory = {"Medicine Code / SKU": medicine.sku}
    medicine.save()
    assert dispensing_status(medicine) == "unverified"
    assert not confirmed_nonprescription(Medicine.objects.all()).filter(pk=medicine.pk).exists()
    path = reverse("cart-item-create")
    assert (
        authenticated_client.post(path, {"medicine_id": medicine.pk, "quantity": 1}).status_code
        == 400
    )
    cart = user.carts.get(status="ACTIVE")
    cart.items.create(medicine=medicine, quantity=1)
    address = make_address(user)
    result = authenticated_client.post(reverse("order-list"), {"address_id": address.pk})
    assert result.status_code == 400 and not Order.objects.exists()
    settings.CUSTOMER_DEMO = True
    assert dispensing_status(medicine) == "unverified"


def test_projected_fixture_stays_unverified_even_with_legacy_demo_flags(medicine, settings):
    settings.CUSTOMER_DEMO = True
    medicine.source_inventory = {"test_fixture": "phase2", "phase3_synthetic": True}
    medicine.save()
    assert not confirmed_nonprescription(Medicine.objects.all()).filter(pk=medicine.pk).exists()
    assert dispensing_status(medicine) == "unverified"
    settings.CUSTOMER_DEMO = False
    assert dispensing_status(medicine) == "unverified"


def test_customer_cancel_releases_exact_stock_once_and_tracks_owner(
    api_client, user, other_user, branch, medicine
):
    batch = InventoryBatch.objects.get(medicine=medicine)
    original_stock = batch.available_quantity
    add_cart(user, branch, medicine, 2)
    order = create_order(customer=user, address=make_address(user))
    path = reverse("order-cancel", args=[order.pk])
    api_client.force_authenticate(other_user)
    assert api_client.post(path).status_code == 404
    batch.refresh_from_db()
    assert batch.available_quantity == original_stock - 2
    api_client.force_authenticate(user)
    for _ in range(2):
        assert api_client.post(path).data["status"] == Order.Status.CANCELLED
    batch.refresh_from_db()
    assert batch.available_quantity == original_stock
    assert OrderItemAllocation.objects.filter(order_item__order=order).count() == 1
    assert order.status_history.filter(to_status=Order.Status.CANCELLED).count() == 1


def test_confirmed_order_cannot_be_cancelled_by_customer(
    authenticated_client, user, branch, medicine
):
    add_cart(user, branch, medicine, 1)
    order = create_order(customer=user, address=make_address(user))
    order.status = Order.Status.CONFIRMED
    order.save(update_fields=["status"])
    assert authenticated_client.post(reverse("order-cancel", args=[order.pk])).status_code == 400
