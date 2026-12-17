"""Courier exception reports preserve physical custody without creating COD debt."""

import pytest
from django.urls import reverse

from operations.models import InventoryTransaction
from tests.test_delivery import assigned, event, ready_order, team  # noqa: F401

pytestmark = pytest.mark.django_db


def assert_no_cash_liability(client, actors, delivery):
    # The agreed COD price is historical. Only completed trips enter the cash ledger.
    delivery.refresh_from_db()
    assert delivery.expected == delivery.order.grand_total > 0
    assert delivery.collected == 0 and delivery.remitted is None
    assert delivery.settled_at is None and delivery.order.payment_status == "UNPAID"
    client.force_authenticate(actors["rider"])
    assert client.get(reverse("delivery-finances")).data == {
        "completed_today": 0,
        "collected_today": "0.00",
        "remitted_today": "0.00",
        "held": "0.00",
        "outstanding": "0.00",
    }
    assert client.get(reverse("delivery-transactions")).data == []
    client.force_authenticate(actors["cashier"])
    assert client.get(reverse("delivery-balances")).data == []


@pytest.mark.parametrize(
    ("action", "reason", "result"),
    [
        pytest.param("FAIL", "Customer unreachable", "FAILED", id="unreachable"),
        pytest.param("FAIL", "Incorrect address", "FAILED", id="incorrect-address"),
        pytest.param("REFUSE", "Customer refused", "REFUSED", id="customer-refusal"),
    ],
)
def test_courier_exception_to_quarantine(
    api_client,
    assigned,  # noqa: F811
    team,  # noqa: F811
    medicine,
    action,
    reason,
    result,
):
    path = reverse("delivery-event", args=[assigned.pk])
    rider = team["rider"]
    dispatcher = team["dispatcher"]
    movements = InventoryTransaction.objects.filter(order=assigned.order)
    sale = movements.get()
    assert sale.direction == "DEDUCTION" and sale.quantity == 1
    assert sale.resulting_quantity == medicine.batches.get().available_quantity == 4

    def submit(actor, body, expected=200):
        api_client.force_authenticate(actor)
        response = api_client.post(path, body, format="json")
        assert response.status_code == expected
        return response.data

    report = {"action": action, "reference": "trip-exception", "reason": reason}
    receipt = {
        "action": "RECEIVE_RETURN",
        "reference": "physical-receipt",
        "reason": "Received in quarantine",
    }
    for step in ("ACCEPT", "PICKUP", "START"):
        event(assigned, rider, step)
    submit(team["other"], report, 404)
    submit(dispatcher, report, 403)
    submit(rider, {**report, "reason": " "}, 400)
    submit(rider, {**report, "amount": "10.00"}, 400)
    for _ in range(2):
        failed = submit(rider, report)
        assert failed["state"] == result
        assert failed["destination"] == {}
    submit(rider, {**report, "reason": "Conflicting reason"}, 400)
    submit(rider, {**report, "reference": "duplicate-exception"}, 400)
    submit(rider, {"action": "DELIVER", "reference": "late-sale", "amount": "10.00"}, 400)
    submit(rider, {"action": "HANDOVER_CASH", "reference": "late-cash", "amount": "10.00"}, 400)
    assert_no_cash_liability(api_client, team, assigned)
    assert assigned.order.status == "OUT_FOR_DELIVERY"
    assert assigned.events.get(action=action).reason == reason
    assert medicine.batches.get().available_quantity == sale.resulting_quantity

    submit(rider, receipt, 403)
    submit(team["cashier"], receipt, 403)
    for _ in range(2):
        assert submit(dispatcher, receipt)["state"] == "QUARANTINED"
    submit(dispatcher, {**receipt, "reference": "duplicate-receipt"}, 400)
    # A delayed retry of the earlier courier report must not reopen the trip.
    assert submit(rider, report)["state"] == "QUARANTINED"
    assert_no_cash_liability(api_client, team, assigned)
    assert assigned.order.status == "CANCELLED"
    assert assigned.order.status_history.filter(to_status="CANCELLED").count() == 1
    assert list(assigned.events.values_list("action", flat=True)) == [
        "ASSIGN",
        "ACCEPT",
        "PICKUP",
        "START",
        action,
        "RECEIVE_RETURN",
    ]
    assert assigned.events.get(action="RECEIVE_RETURN").actor == dispatcher
    assert movements.get().pk == sale.pk
    assert medicine.batches.get().available_quantity == sale.resulting_quantity
