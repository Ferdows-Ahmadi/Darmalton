# ruff: noqa: F811
from datetime import timedelta
from decimal import Decimal
from unittest.mock import Mock
from uuid import uuid4

import pytest
from django.utils import timezone
from rest_framework.exceptions import ValidationError

from commerce.services import create_order, transition_order_status
from operations.delivery import assign_delivery
from payments.gateway import CERTIFIED, Evidence, GatewayError, HesabPay, begin, reconcile
from payments.models import Attempt, Entry, Method
from tests.test_api import add_cart, make_address
from tests.test_delivery import assigned, event, ready_order, team  # noqa: F401

pytestmark = pytest.mark.django_db


def admin(api_client, team):
    actor = team["cashier"]
    actor.role = "ADMIN"
    actor.save()
    api_client.force_authenticate(actor)
    return actor


def test_expense_close_audit_and_scope(api_client, team, user, branch, assigned):
    path = "/api/v1/staff/finance/"
    y = timezone.localdate() - timedelta(days=1)
    payload = {
        "branch_id": branch.pk,
        "amount": "8.50",
        "day": str(y),
        "reference": "paper",
        "description": "Bags",
    }
    api_client.force_authenticate(user)
    assert api_client.get(path).status_code == 403
    assert api_client.post(path, payload).status_code == 403
    admin(api_client, team)
    for _ in range(2):
        assert api_client.post(path, payload).status_code == 204
    assert api_client.post(path, {**payload, "amount": "1.00"}).status_code == 400
    assert api_client.get(path).data["net_profit"] is None
    assert (
        api_client.post(path + "close/", {"day": str(y), "branch_id": branch.pk}).status_code == 204
    )
    query = path + f"?from={y}&to={y}"
    assert api_client.get(query).data["net_profit"] == "-8.50"
    assert api_client.post(path, {**payload, "reference": "paper2"}).status_code == 204
    assert api_client.get(query).data["net_profit"] is None
    assert api_client.get("/api/v1/staff/activity/").status_code == 200
    event(assigned, team["rider"], "PICKUP")
    event(assigned, team["rider"], "DELIVER", amount=assigned.expected)
    today = timezone.localdate()
    period = api_client.get(path + f"?from={today}&to={today}").data
    report = api_client.get(path).data
    assert report["costs"] == period["costs"] and period["gross_profit"] == report["gross_profit"]
    assert report["expenses"] == "17.00" and report["courier_cash"] == report["received"] == str(
        assigned.expected
    )
    assert report["unpaid"] == "0.00"
    assert not any("customer" in row for row in report["transactions"])


def test_methods_are_fail_closed(api_client, user, team):
    path = "/api/v1/staff/payment-methods/"
    api_client.force_authenticate(user)
    assert api_client.get(path).status_code == 403
    admin(api_client, team)
    data = api_client.get(path).data
    assert len(data) == 11 and [v["code"] for v in data if v["available"]] == ["CASH_ON_DELIVERY"]
    method = path + "HESABPAY/"
    assert (
        api_client.patch(method, {"merchant_reference": "merchant-1"}, format="json").status_code
        == 200
    )
    assert api_client.patch(method, {"enabled": True}, format="json").status_code == 400
    assert not Method.objects.get().enabled
    assert (
        api_client.post("/api/v1/payments/notify/HESABPAY/", {"success": True}).status_code == 404
    )


class Isolated:
    def create(self, attempt):
        self.pk = str(attempt.pk)
        return "local-session", "https://checkout.example.test/pay"

    def verify(self, notification):
        return self.evidence


@pytest.mark.parametrize("outcome", ["ok", "late", "wrong_currency", "short", "cancel", "failed"])
def test_isolated_gateway(api_client, user, team, branch, medicine, monkeypatch, outcome):
    gateway = Isolated()
    monkeypatch.setitem(CERTIFIED, "HESABPAY", gateway)
    Method.objects.create(code="HESABPAY", enabled=True, merchant_reference="test")
    add_cart(user, branch, medicine, 1)
    params = dict(customer=user, address=make_address(user), payment_method="HESABPAY")
    quote = create_order(preview=True, **params)
    order = create_order(checkout_version=quote["checkout_version"], **params)
    with pytest.raises(ValidationError):
        transition_order_status(order=order, new_status="CONFIRMED", actor=team["dispatcher"])
    assert begin(order.pk, user).endswith("/pay")
    with pytest.raises(ValidationError):
        begin(order.pk, user)
    gateway.evidence = Evidence(
        "proof",
        gateway.pk,
        order.grand_total if outcome != "short" else Decimal("0.25"),
        "USD" if outcome == "wrong_currency" else "AFN",
        outcome != "failed",
    )
    if outcome == "late":
        Attempt.objects.update(expires_at=timezone.now() - timedelta(seconds=1))
    if outcome == "cancel":
        transition_order_status(order=order, new_status="CANCELLED", actor=user)
    attempt = reconcile("HESABPAY", {"success": True})
    order.refresh_from_db()
    if outcome != "ok":
        assert order.payment_status != "PAID" and attempt.state in {"REVIEW", "FAILED"}
        return
    assert reconcile("HESABPAY", {}).state == "PAID"
    assert api_client.post("/api/v1/payments/notify/HESABPAY/", {"retry": True}).status_code == 200
    assert order.notifications.filter(event_status="PAYMENT_RECEIVED").count() == 1
    assert Entry.objects.filter(action="PAID").count() == 1 and order.payment_status == "PAID"
    for state in ("CONFIRMED", "PREPARING", "READY_FOR_DELIVERY"):
        transition_order_status(order=order, new_status=state, actor=team["dispatcher"])
    d = assign_delivery(
        order_id=order.pk, courier_id=team["rider"].pk, actor=team["dispatcher"], reference="qa"
    )
    assert d.expected == 0
    event(d, team["rider"], "PICKUP")
    with pytest.raises(ValidationError):
        event(d, team["rider"], "DELIVER", amount=Decimal("1"))
    event(d, team["rider"], "DELIVER", amount=Decimal("0"))
    admin(api_client, team)
    data = api_client.get("/api/v1/staff/finance/").data
    assert data["received"] == str(order.grand_total) and data["courier_cash"] == "0.00"
    gateway.evidence = Evidence("conflict", gateway.pk, Decimal("1.00"), "AFN", True)
    assert reconcile("HESABPAY", {}).state == "PAID"
    assert Entry.objects.filter(action="REVIEW", order=order).count() == 1


def test_hesab_wire_format_and_refusal(monkeypatch, ready_order):
    responses = []

    def wire(method, url, **kw):
        assert not kw["allow_redirects"] and kw["headers"]["Authorization"] == "API-KEY isolated"
        responses.append((method, url, kw["json"]))
        return Mock(status_code=200, json=lambda **kwargs: payload)

    monkeypatch.setattr("payments.gateway.requests.request", wire)
    adapter = HesabPay(key="isolated", receiver="merchant", checkout_host="checkout.example.test")
    payload = {
        "success": True,
        "session_id": str(uuid4()),
        "url": "https://checkout.example.test/pay",
    }
    attempt = Attempt(order=ready_order)
    assert adapter.create(attempt)[0] == payload["session_id"]
    assert set(responses[0][2]) == {"items", "user_id"}
    assert "api-sandbox.hesab.com/api/v1/payment/create-session" in responses[0][1]
    payload["url"] = "https://evil.example.test"
    with pytest.raises(GatewayError):
        adapter.create(attempt)
    payload = {
        "success": True,
        "data": {"hesab_transaction_id": "id", "to_account_number": "wrong"},
    }
    with pytest.raises(GatewayError):
        adapter.check("id", "sig", "timestamp")
    assert responses[-2][1].endswith("/webhooks/verify-signature")
    assert responses[-1][1].endswith("/transaction-detail/id")
