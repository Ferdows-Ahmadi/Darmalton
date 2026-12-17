from decimal import Decimal

import pytest

from accounts.models import User
from commerce.models import Order

pytestmark = pytest.mark.django_db


def make_order(*, customer, branch, number="OP-STAFF-001"):
    return Order.objects.create(
        order_number=number,
        customer=customer,
        branch=branch,
        subtotal=Decimal("120.00"),
        grand_total=Decimal("120.00"),
        delivery_address={"city": "Kabul"},
    )


def test_operations_staff_can_list_and_transition_orders(api_client, user, branch, medicine):
    from commerce.services import create_order
    from tests.test_api import add_cart, make_address

    add_cart(user, branch, medicine)
    order = create_order(customer=user, address=make_address(user))
    staff = User.objects.create_user(
        email="portal-staff@example.test",
        password="Strong-Test-Password-123!",
        role=User.Role.STAFF,
    )
    api_client.force_authenticate(staff)

    listing = api_client.get("/api/v1/staff/orders/?search=buyer")
    assert listing.status_code == 200
    assert listing.data["results"][0]["customer_email"] == user.email

    transitioned = api_client.post(
        f"/api/v1/staff/orders/{order.pk}/transition/",
        {"status": Order.Status.CONFIRMED, "note": "Confirmed in staff portal"},
        format="json",
    )
    assert transitioned.status_code == 200
    assert transitioned.data["status"] == Order.Status.CONFIRMED
    assert order.status_history.filter(to_status=Order.Status.CONFIRMED).exists()


def test_customer_cannot_access_staff_orders(authenticated_client):
    response = authenticated_client.get("/api/v1/staff/orders/")
    assert response.status_code == 403


def test_operations_staff_can_list_customer_summary(api_client, user, branch):
    make_order(customer=user, branch=branch)
    staff = User.objects.create_user(
        email="customer-service@example.test",
        password="Strong-Test-Password-123!",
        role=User.Role.STAFF,
    )
    api_client.force_authenticate(staff)

    response = api_client.get("/api/v1/auth/staff/customers/?search=buyer")
    assert response.status_code == 200
    assert response.data["results"][0]["email"] == user.email
    assert response.data["results"][0]["order_count"] == 1
    assert "total_spent" not in response.data["results"][0]
    assert response.data["results"][0]["last_order"]


def test_finance_spending_counts_only_verified_payments(api_client, user, branch):
    from django.utils import timezone

    from operations.models import DeliveryMembership

    staff = User.objects.create_user(email="desk@example.test", role=User.Role.ADMIN)
    api_client.force_authenticate(staff)
    order = make_order(customer=user, branch=branch)
    path = "/api/v1/auth/staff/customers/?search=buyer"
    assert "total_spent" not in api_client.get(path).data["results"][0]
    access = api_client.get("/api/v1/staff/access/").data
    assert not access["finance"] and not access["payments"] and not access["pharmacy"]
    assert "finance" not in api_client.get("/api/v1/staff/today/").data
    DeliveryMembership.objects.create(user=staff, branch=branch, duty="FINANCE")
    assert api_client.get(path).data["results"][0]["total_spent"] == "0.00"
    order.payment_verified_at = timezone.now()
    order.payment_status = "PAID"
    order.save()
    assert api_client.get(path).data["results"][0]["total_spent"] == "120.00"
    assert (
        api_client.get("/api/v1/staff/orders/?scope=today&customer=" + str(user.pk)).data["count"]
        == 1
    )
    assert api_client.get("/api/v1/staff/orders/?scope=progress").data["count"] == 0
    assert api_client.get("/api/v1/staff/orders/?customer=bad").status_code == 400


@pytest.mark.parametrize("role", ["CONTENT", "COURIER"])
def test_other_workspaces_exclude_customer_and_finance_records(api_client, role):
    actor = User.objects.create_user(email="other@example.test", role=role)
    api_client.force_authenticate(actor)
    rights = api_client.get("/api/v1/staff/access/").data
    assert rights["content"] == (role == "CONTENT")
    assert not any(rights[k] for k in ("finance", "payments", "manager", "products", "pharmacy"))
    for path in (
        "staff/orders/",
        "staff/today/",
        "auth/staff/customers/",
        "staff/products/",
        "staff/finance/",
    ):
        assert api_client.get("/api/v1/" + path).status_code == 403
