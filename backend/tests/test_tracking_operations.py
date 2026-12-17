# ruff: noqa: F811
from datetime import timedelta

import pytest
from django.utils import timezone
from rest_framework.exceptions import PermissionDenied, ValidationError

from commerce.services import create_order, transition_order_status
from operations.delivery import assign_delivery
from operations.models import CourierLocation, DeliveryMembership
from tests.test_api import add_cart, make_address
from tests.test_delivery import assigned, event, ready_order, team  # noqa: F401

pytestmark = pytest.mark.django_db


def test_ownership_freshness_reconnect_and_revocation(api_client, assigned, team, user):
    send = f"/api/v1/operations/deliveries/{assigned.pk}/location/"
    read = f"/api/v1/tracking/{assigned.order_id}/"
    rider = team["rider"]

    def fix():
        return dict(
            latitude="34.515100",
            longitude="69.160000",
            accuracy="8.2",
            recorded_at=timezone.now().isoformat(),
        )

    api_client.force_authenticate(rider)
    assert api_client.post(send, fix()).status_code == 403
    event(assigned, rider, "ACCEPT")
    event(assigned, rider, "PICKUP")
    assert api_client.post(send, fix()).status_code == 403
    event(assigned, rider, "START")
    sample = fix()
    for _ in range(2):
        assert api_client.post(send, sample).status_code == 200
    assert api_client.post(send, {**sample, "latitude": "20"}).status_code == 400
    assert api_client.post(send, {**sample, "latitude": "-91"}).status_code == 400
    assert api_client.post(send, fix()).status_code == 200
    assert api_client.post(send, sample).status_code == 400
    assert CourierLocation.objects.count() == 1
    api_client.force_authenticate(team["other"])
    assert api_client.post(send, fix()).status_code == 404
    for actor in [team["other"], team["cashier"], rider]:
        api_client.force_authenticate(actor)
        assert api_client.get(read).status_code == 404
    for actor in [team["dispatcher"], user]:
        api_client.force_authenticate(actor)
        r = api_client.get(read)
        assert r.data["latitude"] == "34.515100" and not r.data["stale"]
        assert "no-store" in r["Cache-Control"] and "destination" not in r.data
    CourierLocation.objects.update(recorded_at=timezone.now() - timedelta(seconds=52))
    assert api_client.get(read).data["stale"]
    CourierLocation.objects.update(recorded_at=timezone.now() - timedelta(minutes=6))
    assert api_client.get(read).data["latitude"] is None
    api_client.force_authenticate(rider)
    assert api_client.post(send, fix()).status_code == 200
    DeliveryMembership.objects.filter(user=rider).delete()
    assert api_client.post(send, fix()).status_code == 403
    api_client.force_authenticate(user)
    r = api_client.get(read)
    assert not r.data["active"] and r.data["longitude"] is None


def test_handover_requires_independent_matching_confirmation(api_client, assigned, team, user):
    rider = team["rider"]
    admin = team["cashier"]
    amount = assigned.expected
    event(assigned, rider, "PICKUP")
    event(assigned, rider, "START")
    CourierLocation.objects.create(
        delivery=assigned, latitude=0, longitude=0, accuracy=1, recorded_at=timezone.now()
    )
    event(assigned, rider, "DELIVER", amount=amount)
    assert not CourierLocation.objects.exists()
    with pytest.raises(PermissionDenied):
        event(assigned, admin, "SETTLE", amount=amount)
    api_client.force_authenticate(rider)
    root = "/api/v1/operations/deliveries/"
    sent = {"amount": str(amount), "reference": "remit-12", "action": "HANDOVER_CASH"}
    path = f"{root}{assigned.pk}/event/"
    for _ in range(2):
        assert api_client.post(path, sent).data["handover_status"] == "PENDING"
    assert api_client.get(root + "finances/").data["held"] == str(amount)
    assert "no-store" in api_client.get(root + "finances/")["Cache-Control"]
    assert "no-store" in api_client.get(root + str(assigned.pk) + "/")["Cache-Control"]
    assert (
        api_client.post(
            f"{root}{assigned.pk}/settle/", {"amount": str(amount), "reference": "fake"}
        ).status_code
        == 403
    )
    with pytest.raises(PermissionDenied):
        event(assigned, admin, "SETTLE", amount=amount)
    admin.role = "ADMIN"
    admin.save()
    with pytest.raises(ValidationError):
        event(assigned, admin, "SETTLE", amount=amount - 1, reason="dispute")
    event(assigned, admin, "REJECT_HANDOVER", reason="wrong count")
    with pytest.raises(ValidationError):
        event(assigned, admin, "SETTLE", amount=amount)
    event(assigned, rider, "HANDOVER_CASH", amount=amount)
    event(assigned, admin, "SETTLE", amount=amount)
    assert not api_client.get(root + "?active=true").data["count"]
    assert api_client.get(root + "finances/").data["held"] == "0.00"
    assert api_client.get(root + "finances/").data["remitted_today"] == str(amount)
    assert api_client.get(root + str(assigned.pk) + "/").data["handover_status"] == "CONFIRMED"
    assert [r["action"] for r in api_client.get(root + "transactions/").data] == [
        "SETTLE",
        "HANDOVER_CASH",
        "REJECT_HANDOVER",
        "HANDOVER_CASH",
        "DELIVER",
    ]
    api_client.force_authenticate(team["other"])
    assert api_client.get(root + "transactions/").data == []


def test_multiple_orders_hold_and_release_only_confirmed_cash(
    api_client, user, team, branch, medicine, assigned
):
    rider = team["rider"]
    admin = team["cashier"]
    admin.role = "ADMIN"
    admin.save()
    add_cart(user, branch, medicine, 1)
    order = create_order(customer=user, address=make_address(user))
    for state in ("CONFIRMED", "PREPARING", "READY_FOR_DELIVERY"):
        transition_order_status(order=order, new_status=state, actor=team["dispatcher"])
    second = assign_delivery(
        order_id=order.pk, courier_id=rider.pk, actor=team["dispatcher"], reference="two"
    )
    api_client.force_authenticate(rider)
    path = "/api/v1/operations/deliveries/finances/"
    for row in [assigned, second]:
        for action in ["ACCEPT", "PICKUP", "START"]:
            event(row, rider, action)
        event(row, rider, "DELIVER", amount=row.expected)
        event(row, rider, "HANDOVER_CASH", amount=row.expected)
    both = f"{assigned.expected + second.expected:.2f}"
    summary = api_client.get(path).data
    assert summary["held"] == summary["collected_today"] == summary["outstanding"] == both
    assert summary["completed_today"] == 2
    event(assigned, admin, "SETTLE", amount=assigned.expected)
    assert api_client.get(path).data["held"] == str(second.expected)
    event(second, admin, "SETTLE", amount=second.expected)
    closed = api_client.get(path).data
    assert closed["held"] == closed["outstanding"] == "0.00"
    assert closed["remitted_today"] == both
