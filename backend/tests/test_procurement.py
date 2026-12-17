from datetime import timedelta

import pytest
from django.utils import timezone
from rest_framework.test import APIClient

from accounts.models import User
from operations.models import PurchaseOrder, PurchaseOrderStatusHistory, Supplier


@pytest.fixture
def procurement_user(db):
    return User.objects.create_user(
        email="procurement@example.test",
        password="Strong-Test-Password-123!",
        role=User.Role.STAFF,
    )


@pytest.fixture
def procurement_client(procurement_user):
    client = APIClient()
    client.force_authenticate(procurement_user)
    return client


@pytest.fixture
def supplier(db):
    return Supplier.objects.create(
        code="SUP-PROC",
        company_name="Procurement Supplier",
        contact_name="Supplier Contact",
        primary_phone="0700123456",
        address="Kabul",
        pharmacy_license_number="LICENSE-PROC",
        is_verified=True,
    )


def purchase_order_payload(supplier, branch, medicine, **overrides):
    return {
        "supplier_id": str(supplier.pk),
        "branch_id": str(branch.pk),
        "expected_delivery_on": str(timezone.localdate() + timedelta(days=5)),
        "discount_total": "10.00",
        "invoice_number": "INV-001",
        "items": [
            {
                "medicine_id": str(medicine.pk),
                "quantity_ordered": 20,
                "unit_cost": "6.00",
            }
        ],
        **overrides,
    }


@pytest.mark.django_db
def test_customer_cannot_access_purchase_orders(authenticated_client):
    assert authenticated_client.get("/api/v1/operations/purchase-orders/").status_code == 403


@pytest.mark.django_db
def test_staff_creates_purchase_order_with_server_totals(
    procurement_client,
    procurement_user,
    supplier,
    branch,
    medicine,
):
    response = procurement_client.post(
        "/api/v1/operations/purchase-orders/",
        purchase_order_payload(supplier, branch, medicine),
        format="json",
    )
    assert response.status_code == 201
    purchase_order = PurchaseOrder.objects.get()
    assert purchase_order.purchase_order_number.startswith("PO-")
    assert purchase_order.ordered_by == procurement_user
    assert purchase_order.subtotal == 120
    assert purchase_order.net_total == 110
    assert purchase_order.items.get().line_total == 120
    assert purchase_order.status_history.get().to_status == PurchaseOrder.Status.DRAFT
    assert (
        procurement_client.delete(
            f"/api/v1/operations/purchase-orders/{purchase_order.pk}/"
        ).status_code
        == 405
    )


@pytest.mark.django_db
def test_purchase_order_submit_and_approve_are_audited(
    procurement_client,
    procurement_user,
    supplier,
    branch,
    medicine,
):
    created = procurement_client.post(
        "/api/v1/operations/purchase-orders/",
        purchase_order_payload(supplier, branch, medicine),
        format="json",
    )
    purchase_order_id = created.data["id"]

    submitted = procurement_client.post(
        f"/api/v1/operations/purchase-orders/{purchase_order_id}/submit/",
        {"note": "Ready for approval"},
        format="json",
    )
    assert submitted.status_code == 200
    assert submitted.data["status"] == PurchaseOrder.Status.SUBMITTED

    approved = procurement_client.post(
        f"/api/v1/operations/purchase-orders/{purchase_order_id}/approve/",
        {"note": "Budget approved"},
        format="json",
    )
    assert approved.status_code == 200
    purchase_order = PurchaseOrder.objects.get(pk=purchase_order_id)
    assert purchase_order.status == PurchaseOrder.Status.APPROVED
    assert purchase_order.approved_by == procurement_user
    assert PurchaseOrderStatusHistory.objects.filter(
        purchase_order=purchase_order,
        to_status=PurchaseOrder.Status.APPROVED,
        note="Budget approved",
    ).exists()

    invalid = procurement_client.post(
        f"/api/v1/operations/purchase-orders/{purchase_order_id}/approve/",
        format="json",
    )
    assert invalid.status_code == 200
    assert invalid.data["status"] == PurchaseOrder.Status.APPROVED


@pytest.mark.django_db
def test_inactive_supplier_cannot_receive_new_purchase_order(
    procurement_client,
    supplier,
    branch,
    medicine,
):
    supplier.is_active = False
    supplier.save(update_fields=("is_active", "updated_at"))
    response = procurement_client.post(
        "/api/v1/operations/purchase-orders/",
        purchase_order_payload(supplier, branch, medicine),
        format="json",
    )
    assert response.status_code == 400
    assert "supplier_id" in response.data["error"]["fields"]


@pytest.mark.django_db
def test_payment_history_requires_branch_finance_and_cannot_be_rewritten(
    procurement_client,
    procurement_user,
    branch,
    supplier,
    medicine,
):
    from operations.models import DeliveryMembership

    root = "/api/v1/operations/purchase-orders/"
    request = purchase_order_payload(supplier, branch, medicine)
    paid = {"payment_status": "PAID", "payment_paid_on": str(timezone.localdate())}
    assert procurement_client.post(root, {**request, **paid}, format="json").status_code == 400
    order = procurement_client.post(root, request, format="json").data
    detail = root + str(order["id"]) + "/"
    assert procurement_client.patch(detail, {"discount_total": "130.00"}).status_code == 400
    assert (
        procurement_client.patch(detail, {"discount_total": "15.00"}).data["net_total"] == "105.00"
    )
    assert procurement_client.post(detail + "submit/").status_code == 200
    assert procurement_client.post(detail + "approve/").status_code == 200
    assert procurement_client.patch(detail, paid).status_code == 403
    DeliveryMembership.objects.create(user=procurement_user, branch=branch, duty="FINANCE")
    for _ in range(2):
        assert procurement_client.patch(detail, paid).status_code == 200
    assert PurchaseOrderStatusHistory.objects.filter(note__startswith="payment:").count() == 1
    assert procurement_client.patch(detail, {"payment_status": "UNPAID"}).status_code == 400
    assert PurchaseOrder.objects.get().payment_status == "PAID"


@pytest.mark.django_db
def test_unverified_supplier_blocks_approval_and_stale_draft_edits(
    procurement_client,
    procurement_user,
    branch,
    supplier,
    medicine,
):
    from rest_framework.exceptions import ValidationError

    from operations.services import update_purchase_order

    root = "/api/v1/operations/purchase-orders/"
    procurement_client.post(root, purchase_order_payload(supplier, branch, medicine), format="json")
    stale = PurchaseOrder.objects.get()
    detail = root + str(stale.pk) + "/"
    assert procurement_client.post(detail + "submit/").status_code == 200
    supplier.is_verified = False
    supplier.save()
    assert procurement_client.post(detail + "approve/").status_code == 400
    supplier.is_verified = True
    supplier.pharmacy_license_expires_on = timezone.localdate() - timedelta(days=1)
    supplier.save()
    assert procurement_client.post(detail + "approve/").status_code == 400
    with pytest.raises(ValidationError):
        update_purchase_order(
            purchase_order=stale, actor=procurement_user, changes={"discount_total": 0}
        )
    assert PurchaseOrder.objects.get().status == "SUBMITTED"
