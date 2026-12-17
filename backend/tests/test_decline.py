# ruff: noqa: F811  -- Django delivery fixtures are injected by pytest by name.
import pytest
from django.urls import reverse
from rest_framework.exceptions import NotFound, ValidationError

from operations.delivery import assign_delivery
from operations.models import InventoryTransaction
from tests.test_delivery import assigned, event, ready_order, team  # noqa: F401

pytestmark = pytest.mark.django_db


def test_decline_requires_reason_preserves_order_and_allows_dispatch_reassignment(
    assigned, ready_order, team, api_client
):
    count = InventoryTransaction.objects.count()
    rider = team["rider"]
    path = reverse("delivery-event", args=[assigned.pk])
    active = reverse("delivery-list")
    api_client.force_authenticate(rider)
    action = {"action": "DECLINE", "reference": "decline-once"}
    assert api_client.post(path, action).status_code == 400
    action["reason"] = "Unavailable before pickup"
    for _ in range(2):
        r = api_client.post(path, action)
        assert r.status_code == 200
        assert r.data["state"] == "DECLINED"
        assert r.data["destination"] == {}
    assert assigned.events.filter(action="DECLINE").count() == 1
    assert not api_client.get(active, {"active": "true"}).data["results"]
    with pytest.raises(ValidationError):
        event(assigned, rider, "PICKUP")
    api_client.force_authenticate(team["dispatcher"])
    (row,) = api_client.get(active, {"active": "true"}).data["results"]
    assert row["state"] == "DECLINED"
    assert row["destination"] == {}
    swapped = assign_delivery(
        order_id=ready_order.pk,
        courier_id=team["other"].pk,
        actor=team["dispatcher"],
        reference="dispatch-again",
    )
    assert swapped.pk == assigned.pk
    assert swapped.state == "ASSIGNED"
    with pytest.raises(NotFound):
        event(assigned, rider, "ACCEPT")
    event(assigned, team["other"], "ACCEPT")
    ready_order.refresh_from_db()
    assert ready_order.status == "READY_FOR_DELIVERY"
    assert InventoryTransaction.objects.count() == count


def test_decline_disallowed_after_acceptance_and_pickup(assigned, team):
    rider = team["rider"]
    with pytest.raises(NotFound):
        event(assigned, team["other"], "DECLINE", reason="Not mine")
    for action in ("ACCEPT", "PICKUP"):
        event(assigned, rider, action)
        with pytest.raises(ValidationError):
            event(assigned, rider, "DECLINE", reason="Too late")
    assert not assigned.events.filter(action="DECLINE").exists()


def test_private_courier_updates_hide_history_after_reassignment(assigned, team, api_client):
    url = reverse("delivery-updates")
    api_client.force_authenticate(team["rider"])
    (notice,) = api_client.get(url).data
    assert notice["action"] == "ASSIGN"
    assert set(notice) == {"order_number", "action", "created_at", "amount"}
    assign_delivery(
        order_id=assigned.order_id,
        courier_id=team["other"].pk,
        actor=team["dispatcher"],
        reference="find-another-rider",
    )
    assert not api_client.get(url).data
    api_client.force_authenticate(team["other"])
    assert len(api_client.get(url).data) == 1
    api_client.force_authenticate(team["dispatcher"])
    assert api_client.get(url).status_code == 403
