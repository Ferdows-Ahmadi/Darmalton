"""One synthetic supplier-to-support chain per dispensing decision, on an isolated DB."""

from datetime import timedelta
from uuid import uuid4

import pytest
from cryptography.fernet import Fernet
from django.urls import reverse
from django.utils import timezone
from rest_framework.test import APIClient

from accounts.models import User
from catalog.models import InventoryBatch, Medicine
from commerce.models import Order
from operations.models import DeliveryMembership, StorageLocation, Supplier, Warehouse
from tests.test_api import make_address
from tests.test_inventory_operations import create_approved_purchase_order
from tests.test_prescriptions import submit
from tests.test_suppliers import supplier_payload

pytestmark = pytest.mark.django_db


def staff(role, branch, duty=None):
    actor = User.objects.create_user(email=f"{duty or role}@example.test", role=role)
    if duty:
        DeliveryMembership.objects.create(user=actor, branch=branch, duty=duty, available=True)
    client = APIClient()
    client.force_authenticate(actor)
    return client, actor


def receive_and_publish(operator, reviewer, branch, medicine, classification):
    root = "/api/v1/operations/"
    response = operator.post(root + "suppliers/", supplier_payload(is_verified=True), format="json")
    assert response.status_code == 201
    supplier = Supplier.objects.get(pk=response.data["id"])
    warehouse = Warehouse.objects.create(branch=branch, code="QA", name="QA")
    location = StorageLocation.objects.create(warehouse=warehouse, code="QA", name="QA")
    # Exclude the pre-existing fixture lot. Only this receipt may supply the order.
    medicine.batches.update(is_active=False)
    medicine.sku = "ISOLATED-LIFECYCLE"
    medicine.source_inventory = {"original_sku": medicine.sku}
    medicine.pack_size = "QA fixture"
    medicine.status = Medicine.Status.DRAFT
    medicine.save()
    purchase = create_approved_purchase_order(operator, supplier, branch, medicine)
    received = operator.post(
        f"{root}purchase-orders/{purchase.pk}/receive/",
        {
            "invoice_number": "SYNTHETIC-QA",
            "items": [
                {
                    "purchase_order_item_id": str(purchase.items.get().pk),
                    "quantity": 10,
                    "batch_number": "QA-RECEIPT",
                    "expiry_date": str(timezone.localdate() + timedelta(days=100)),
                    "selling_price": "11.00",
                    "storage_location_id": str(location.pk),
                    "quality_status": "QUARANTINED",
                    "inspection_notes": "Pending QA",
                }
            ],
        },
        format="json",
    )
    assert received.status_code == 200
    lot = InventoryBatch.objects.get(batch_number="QA-RECEIPT")
    assert not lot.is_active
    inspect = f"{root}inventory-batches/{lot.pk}/inspect/"
    decision = {"decision": "APPROVED", "notes": "Synthetic fixture only"}
    assert operator.post(inspect, decision).status_code == 403
    assert reviewer.post(inspect, decision).status_code == 200
    review = reverse("staff-medicine-dispensing-review", args=[medicine.pk])
    snapshot = reviewer.get(review)
    assert snapshot.data["dispensing_status"] == "unverified"
    assert (
        reviewer.post(
            review,
            {
                "classification": classification,
                "review_token": snapshot.data["review_token"],
                "evidence": "Isolated lifecycle evidence",
            },
        ).status_code
        == 200
    )
    published = reviewer.patch(
        f"/api/v1/staff/medicines/{medicine.pk}/", {"status": "ACTIVE"}, format="json"
    )
    assert published.status_code == 200
    return lot


def authorize(client, reviewer, medicine):
    result = submit(client)
    assert result.status_code == 201
    pk = result.data["id"]
    path = f"/api/v1/staff/prescriptions/{pk}/"
    assert reviewer.post(path + "start-review/", {}, format="json").status_code == 200
    doc = reviewer.get(path + "file/")
    assert doc.status_code == 200
    assert b"".join(doc.streaming_content).startswith(b"\x89PNG")
    assert (
        reviewer.post(
            path + "approve/",
            {
                "expires_at": (timezone.now() + timedelta(days=1)).isoformat(),
                "customer_visible_note": "Isolated review",
                "authorized_items": [{"medicine_id": str(medicine.pk), "max_quantity": 1}],
            },
            format="json",
        ).status_code
        == 200
    )
    return pk


@pytest.mark.parametrize("classification", ["non_prescription", "prescription"])
def test_received_pack_through_cash_close_and_support(
    classification, settings, tmp_path, api_client, confirm_account_email, branch, medicine
):
    settings.PRIVATE_MEDIA_ROOT = tmp_path / "private"
    settings.PRIVATE_KEY_FILE = tmp_path / "isolated.key"
    settings.PRIVATE_KEY_FILE.write_bytes(Fernet.generate_key())
    operator, _ = staff(User.Role.STAFF, branch, "DISPATCH")
    reviewer, _ = staff(User.Role.PHARMACIST, branch)
    courier, rider = staff(User.Role.COURIER, branch, "COURIER")
    finance, _ = staff(User.Role.ADMIN, branch, "FINANCE")
    lot = receive_and_publish(operator, reviewer, branch, medicine, classification)
    credentials = {"email": "journey@example.test", "password": uuid4().hex + "Qa!"}
    assert api_client.post(reverse("register"), credentials, format="json").status_code == 201
    assert confirm_account_email().status_code == 204
    login = api_client.post(reverse("login"), credentials, format="json")
    assert login.status_code == 200
    api_client.credentials(HTTP_AUTHORIZATION="Bearer " + login.data["access"])
    customer = User.objects.get(email=credentials["email"])
    assert customer.email_verified_at
    product = api_client.get(reverse("medicine-detail", args=[medicine.pk]))
    assert product.data["dispensing_status"] == classification
    item = {"medicine_id": str(medicine.pk), "quantity": 1}
    if classification == "prescription":
        assert api_client.post(reverse("cart-item-create"), item).status_code == 400
        item["prescription_id"] = authorize(api_client, reviewer, medicine)
    assert api_client.post(reverse("cart-item-create"), item).status_code == 201
    data = {"address_id": str(make_address(customer).pk), "channel": "web"}
    quote = api_client.post(reverse("order-quote"), data)
    assert quote.status_code == 200 and quote.data["total"] == "11.00"
    data.update(checkout_version=quote.data["checkout_version"], replay=True)
    for _ in range(2):
        response = api_client.post(reverse("order-list"), data, format="json")
        assert response.status_code == 201
    order = Order.objects.get()
    lot.refresh_from_db()
    assert lot.available_quantity == 9
    assert order.items.get().allocations.get().batch_id == lot.pk
    path = f"/api/v1/staff/orders/{order.pk}/transition/"
    if classification == "prescription":
        assert operator.post(path, {"status": "CONFIRMED"}).status_code == 403
    for state in ("CONFIRMED", "PREPARING", "READY_FOR_DELIVERY"):
        actor = reviewer if state == "CONFIRMED" else operator
        assert actor.post(path, {"status": state}).status_code == 200
    assignment = operator.post(
        reverse("delivery-list"),
        {
            "order_id": str(order.pk),
            "courier_id": str(rider.pk),
            "reference": "QA-1",
        },
    )
    assert assignment.status_code == 201
    delivery = assignment.data["id"]
    event = reverse("delivery-event", args=[delivery])
    for action in ("ACCEPT", "PICKUP", "START"):
        assert (
            courier.post(event, {"action": action, "reference": "QA-" + action}).status_code == 200
        )
    assert (
        courier.post(
            event, {"action": "DELIVER", "reference": "QA-3", "amount": "11.00"}
        ).status_code
        == 200
    )
    assert (
        courier.post(
            event, {"action": "HANDOVER_CASH", "reference": "QA-HANDOVER", "amount": "11.00"}
        ).status_code
        == 200
    )
    assert (
        finance.post(
            reverse("delivery-settle", args=[delivery]), {"amount": "11.00", "reference": "QA-4"}
        ).status_code
        == 200
    )
    assert finance.get(reverse("delivery-daily")).data[0]["remitted"] == "11.00"
    order.refresh_from_db()
    assert order.status == "DELIVERED" and order.payment_status == "PAID"
    thread = api_client.post(
        "/api/v1/support/conversations/",
        {
            "client_id": str(uuid4()),
            "topic": "order",
            "body": order.order_number,
        },
        format="json",
    )
    assert thread.status_code == 201
    reply = reviewer.post(
        f"/api/v1/staff/support/conversations/{thread.data['id']}/messages/",
        {
            "client_id": str(uuid4()),
            "body": "QA receipt confirmed",
        },
        format="json",
    )
    assert reply.status_code == 201
