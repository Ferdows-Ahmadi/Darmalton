from concurrent.futures import ThreadPoolExecutor
from datetime import timedelta
from decimal import Decimal
from threading import Barrier

import pytest
from django.core.exceptions import ValidationError as DjangoValidationError
from django.db import connection, connections
from django.urls import reverse
from django.utils import timezone
from rest_framework.exceptions import NotFound, PermissionDenied, ValidationError

from accounts.models import User
from commerce.services import create_order, transition_order_status
from operations.delivery import Duty, assign_delivery, delivery_event
from operations.models import Delivery, DeliveryMembership, InventoryTransaction, ReturnRequest
from operations.services import inspect_inventory_batch
from tests.test_api import add_cart, make_address

pytestmark = pytest.mark.django_db


@pytest.fixture
def team(branch):
    actors = {}
    for name, duty in [
        ("rider", Duty.COURIER),
        ("other", Duty.COURIER),
        ("dispatcher", Duty.DISPATCH),
        ("cashier", Duty.FINANCE),
    ]:
        role = User.Role.COURIER if duty == Duty.COURIER else User.Role.STAFF
        actor = User.objects.create_user(email=f"{name}@example.test", role=role, first_name=name)
        DeliveryMembership.objects.create(user=actor, branch=branch, duty=duty, available=True)
        actors[name] = actor
    return actors


@pytest.fixture
def ready_order(user, branch, medicine, team):
    add_cart(user, branch, medicine, 1)
    order = create_order(customer=user, address=make_address(user))
    for state in ("CONFIRMED", "PREPARING", "READY_FOR_DELIVERY"):
        order = transition_order_status(order=order, new_status=state, actor=team["dispatcher"])
    return order


@pytest.fixture
def assigned(ready_order, team):
    return assign_delivery(
        order_id=ready_order.pk,
        courier_id=team["rider"].pk,
        actor=team["dispatcher"],
        reference="QA-ASSIGN",
    )


def finance_admin(team):
    actor = team["cashier"]
    actor.role = User.Role.ADMIN
    actor.save(update_fields=["role"])
    return actor


def event(delivery, actor, action, **kwargs):
    return delivery_event(
        delivery_id=delivery.pk,
        actor=actor,
        action=action,
        reference=kwargs.pop("reference", "QA-" + action),
        **kwargs,
    )


def test_assignment_availability_scope_and_collection_via_api(
    api_client, branch, team, ready_order, user
):
    rider = team["rider"]
    api_client.force_authenticate(user)
    assert not api_client.get(reverse("delivery-context")).data
    assert not api_client.get(reverse("delivery-ready")).data
    api_client.force_authenticate(rider)
    (row,) = api_client.get(reverse("delivery-context")).data
    assert str(row["branch_id"]) == str(branch.pk)
    assert row["duty"] == "COURIER" and row["branch_name"] == branch.name
    availability = reverse("delivery-availability")
    assert (
        api_client.post(availability, {"branch_id": branch.pk, "available": False}).status_code
        == 204
    )
    api_client.force_authenticate(team["dispatcher"])
    (order,) = api_client.get(reverse("delivery-ready")).data
    assert str(order["order_id"]) == str(ready_order.pk)
    assert set(order) == {"order_id", "order_number", "branch_id"}
    request = {"order_id": str(ready_order.pk), "courier_id": str(rider.pk), "reference": "QA-A"}
    assert api_client.post(reverse("delivery-list"), request).status_code == 400
    api_client.force_authenticate(rider)
    assert (
        api_client.post(availability, {"branch_id": branch.pk, "available": True}).status_code
        == 204
    )
    api_client.force_authenticate(team["dispatcher"])
    response = api_client.post(reverse("delivery-list"), request)
    assert response.status_code == 201
    assert response.data["destination"] == {}
    assert not api_client.get(reverse("delivery-ready")).data
    assert api_client.post(reverse("delivery-list"), request).data["id"] == response.data["id"]
    assert Delivery.objects.get().events.count() == 1
    pk = response.data["id"]
    api_client.force_authenticate(team["other"])
    assert api_client.get(reverse("delivery-detail", args=[pk])).status_code == 404
    api_client.force_authenticate(rider)
    row = api_client.get(reverse("delivery-detail", args=[pk])).data
    assert row["destination"]["recipient_phone"]
    assert not set(row).intersection({"customer", "prescription", "items"})
    path = reverse("delivery-event", args=[pk])
    for action in ["PICKUP", "DELIVER", "HANDOVER_CASH"]:
        body = {"action": action, "reference": f"QA-{action}"}
        if action != "PICKUP":
            body["amount"] = "10.00"
        assert api_client.post(path, body).status_code == 200
        assert api_client.post(path, body).status_code == 200
    assert not api_client.get(reverse("delivery-detail", args=[pk])).data["destination"]
    ready_order.refresh_from_db()
    assert ready_order.status == "DELIVERED" and ready_order.payment_status == "PAID"
    api_client.force_authenticate(finance_admin(team))
    (balance,) = api_client.get(reverse("delivery-balances")).data
    assert balance["expected"] == balance["collected"] == "10.00"
    settle = reverse("delivery-settle", args=[pk])
    cash = {"amount": "10.00", "reference": "QA-SETTLE"}
    assert api_client.post(settle, cash).status_code == 200
    assert api_client.post(settle, cash).status_code == 200
    assert not api_client.get(reverse("delivery-balances")).data
    assert Delivery.objects.get().events.count() == 5


def test_legacy_delivery_requires_courier_submission_and_admin_confirmation(
    assigned, team, api_client
):
    rider = team["rider"]
    event(assigned, rider, "PICKUP")
    event(assigned, rider, "DELIVER", amount=assigned.expected)
    assert not assigned.events.filter(action__in=["ACCEPT", "START"]).exists()
    direct = reverse("delivery-settle", args=[assigned.pk])
    path = reverse("delivery-event", args=[assigned.pk])
    cash = {"amount": "10.00", "reference": "receipt", "reason": "Counted"}
    api_client.force_authenticate(team["cashier"])
    assert api_client.post(direct, cash).status_code == 403
    admin = finance_admin(team)
    api_client.force_authenticate(admin)
    assert api_client.post(direct, cash).status_code == 400
    assert api_client.post(path, {**cash, "action": "SETTLE"}).status_code == 400
    assert not assigned.events.filter(action="SETTLE").exists()
    api_client.force_authenticate(rider)
    (row,) = api_client.get(reverse("delivery-list"), {"active": "true"}).data["results"]
    assert row["handover_status"] == "NONE" and row["collected"] == "10.00"
    submission = {"action": "HANDOVER_CASH", "amount": "10.00", "reference": "courier"}
    assert api_client.post(path, submission).data["handover_status"] == "PENDING"
    api_client.force_authenticate(admin)
    assert api_client.post(direct, {**cash, "amount": "9.00"}).status_code == 400
    assert api_client.post(direct, cash).data["handover_status"] == "CONFIRMED"
    assert api_client.post(direct, cash).status_code == 200
    assert assigned.events.filter(action="SETTLE", actor=admin).count() == 1


def test_reassignment_and_pre_dispatch_quality_checks(assigned, team, medicine):
    with pytest.raises(ValidationError):
        transition_order_status(
            order=assigned.order, new_status="OUT_FOR_DELIVERY", actor=team["dispatcher"]
        )
    assign_delivery(
        order_id=assigned.order_id,
        courier_id=team["other"].pk,
        actor=team["dispatcher"],
        reference="QA-REASSIGN",
    )
    with pytest.raises(NotFound):
        event(assigned, team["rider"], "PICKUP")
    inspect_inventory_batch(
        batch=medicine.batches.get(),
        actor=team["dispatcher"],
        decision="QUARANTINED",
        notes="Synthetic hold",
    )
    with pytest.raises(ValidationError):
        event(assigned, team["other"], "PICKUP")
    assigned.refresh_from_db()
    assert assigned.state == "ASSIGNED"


@pytest.mark.parametrize("failure", ["FAIL", "REFUSE"])
def test_failed_physical_delivery_never_releases_stock(assigned, team, medicine, failure):
    event(assigned, team["rider"], "PICKUP")
    event(assigned, team["rider"], failure, reason="Synthetic exception")
    with pytest.raises(PermissionDenied):
        event(assigned, team["rider"], "RECEIVE_RETURN", reason="Synthetic")
    returned = event(
        assigned, team["dispatcher"], "RECEIVE_RETURN", reason="Received in quarantine"
    )
    assert returned.state == "QUARANTINED" and returned.order.status == "CANCELLED"
    assert medicine.batches.get().available_quantity == 4
    assert not InventoryTransaction.objects.filter(
        order=assigned.order, direction="ADDITION"
    ).exists()


def test_cash_discrepancy_authorization_and_audited_adjustment(assigned, team):
    event(assigned, team["rider"], "PICKUP")
    with pytest.raises(ValidationError):
        event(assigned, team["rider"], "DELIVER", amount=Decimal("8.00"))
    partial = event(assigned, team["rider"], "DELIVER", amount=Decimal("8.00"), reason="Short")
    assert partial.outstanding == Decimal("2.00") and partial.order.payment_status == "UNPAID"
    with pytest.raises(PermissionDenied):
        event(assigned, team["rider"], "SETTLE", amount=Decimal("8.00"))
    corrected = event(assigned, team["cashier"], "ADJUST", amount=Decimal("2.00"), reason="Counted")
    assert not corrected.outstanding and corrected.order.payment_status == "PAID"
    with pytest.raises(ValidationError):
        event(assigned, team["cashier"], "ADJUST", amount=Decimal("3.00"), reason="Changed")
    event(assigned, team["rider"], "HANDOVER_CASH", amount=Decimal("10.00"))
    admin = finance_admin(team)
    with pytest.raises(ValidationError):
        event(assigned, admin, "SETTLE", amount=Decimal("9.00"), reason="Short")
    closed = event(assigned, admin, "SETTLE", amount=Decimal("10.00"))
    assert closed.settlement_difference == Decimal("0.00")
    with pytest.raises(ValidationError):
        event(
            assigned,
            team["cashier"],
            "ADJUST",
            amount=Decimal("1.00"),
            reason="Late",
            reference="QA-LATE",
        )


@pytest.mark.django_db(transaction=True)
def test_concurrent_courier_replay_records_one_collection(assigned, team):
    if connection.vendor != "postgresql":
        pytest.skip("Requires PostgreSQL row locks")
    event(assigned, team["rider"], "PICKUP")
    barrier = Barrier(2)

    def collect():
        try:
            barrier.wait(timeout=10)
            return event(assigned, team["rider"], "DELIVER", amount=Decimal("10.00")).state
        finally:
            connections.close_all()

    with ThreadPoolExecutor(max_workers=2) as pool:
        assert list(pool.map(lambda _: collect(), range(2))) == ["DELIVERED", "DELIVERED"]
    assert assigned.events.filter(action="DELIVER").count() == 1
    assert assigned.order.status_history.filter(to_status="DELIVERED").count() == 1


def test_hold_before_assignment_blocks_dispatch(ready_order, team, medicine):
    inspect_inventory_batch(
        batch=medicine.batches.get(), decision="QUARANTINED", actor=team["dispatcher"]
    )
    with pytest.raises(ValidationError, match="unavailable"):
        assign_delivery(
            order_id=ready_order.pk,
            courier_id=team["rider"].pk,
            actor=team["dispatcher"],
            reference="QA-HELD",
        )
    assert not Delivery.objects.exists()


def test_dispatcher_cancel_before_pickup_releases_once(assigned, team, medicine):
    actor = team["dispatcher"]
    with pytest.raises(PermissionDenied):
        event(assigned, team["rider"], "CANCEL_DISPATCH", reason="Synthetic")
    with pytest.raises(ValidationError):
        event(assigned, actor, "CANCEL_DISPATCH")
    inspect_inventory_batch(batch=medicine.batches.get(), decision="QUARANTINED", actor=actor)
    for _ in range(2):
        result = event(assigned, actor, "CANCEL_DISPATCH", reason="Held before pickup")
        assert result.state == result.order.status == "CANCELLED"
    with pytest.raises(ValidationError):
        event(assigned, team["rider"], "PICKUP")
    batch = medicine.batches.get()
    assert not batch.is_active and batch.available_quantity == 5
    assert batch.transactions.filter(direction="ADDITION").count() == 1


def test_hold_in_transit_requires_return_and_pharmaceutical_disposition(assigned, team, medicine):
    actor = team["dispatcher"]
    rider = team["rider"]
    event(assigned, rider, "PICKUP")
    inspect_inventory_batch(batch=medicine.batches.get(), decision="QUARANTINED", actor=actor)
    with pytest.raises(ValidationError):
        event(assigned, actor, "CANCEL_DISPATCH", reason="Not possible")
    with pytest.raises(ValidationError, match="unavailable"):
        event(assigned, rider, "DELIVER", amount=Decimal("10.00"))
    event(assigned, rider, "FAIL", reason="Held")
    event(assigned, actor, "RECEIVE_RETURN", reason="Returned")
    with pytest.raises(PermissionDenied):
        event(assigned, actor, "DISPOSE", reason="Needs pharmacist")
    actor.role = User.Role.PHARMACIST
    actor.save(update_fields=["role"])
    disposed = event(assigned, actor, "DISPOSE", reason="Synthetic disposition evidence")
    assert disposed.state == "DISPOSED" and disposed.order.status == "CANCELLED"
    assert medicine.batches.get().available_quantity == 4
    assert not assigned.events.filter(action="DELIVER").exists()


def test_scoped_daily_finance_reports_and_immutable_history(assigned, team, api_client):
    rider, cashier = team["rider"], team["cashier"]
    event(assigned, rider, "PICKUP")
    event(assigned, rider, "DELIVER", amount=Decimal("10.00"))
    # Historical settlements may have a variance. Preserve read-only reporting
    # coverage without using the current service to create a mismatched receipt.
    Delivery.objects.filter(pk=assigned.pk).update(
        remitted=Decimal("9.25"), settled_at=timezone.now()
    )
    assigned.refresh_from_db()
    assigned.events.create(
        actor=cashier,
        action="SETTLE",
        amount=Decimal("9.25"),
        reference="legacy-receipt",
        reason="Historical variance",
    )
    today = timezone.localdate()
    order = assigned.order
    for index in range(2):
        ReturnRequest.objects.create(
            order=order,
            customer=order.customer,
            reason="Synthetic",
            return_number=f"QA-{index}",
            status="REFUNDED",
            refund_status="COMPLETED",
            approved_refund_amount=Decimal("1.25"),
            refunded_at=timezone.now(),
        )
    path = reverse("delivery-daily")
    history = reverse("delivery-history", args=[assigned.pk])
    api_client.force_authenticate(rider)
    assert not api_client.get(path).data
    assert api_client.get(history).status_code == 403
    api_client.force_authenticate(cashier)
    assert api_client.get(path, {"date": "invalid"}).status_code == 400
    assert not api_client.get(path, {"date": str(today - timedelta(days=1))}).data
    (report,) = api_client.get(path).data
    assert report["expected"] == report["collected"] == "10.00"
    assert report["remitted"] == "9.25"
    assert report["refunds"] == "2.50"
    assert report["settlement_difference"] == "-0.75"
    events = api_client.get(history).data
    assert [entry["action"] for entry in events] == ["ASSIGN", "PICKUP", "DELIVER", "SETTLE"]
    assert events[-1]["amount"] == "9.25" and str(events[-1]["actor_id"]) == str(cashier.pk)
    last = assigned.events.last()
    with pytest.raises(DjangoValidationError):
        last.save()
    with pytest.raises(DjangoValidationError):
        last.delete()
    Delivery.objects.filter(pk=assigned.pk).update(settled_at=timezone.now() - timedelta(days=1))
    (refund_only,) = api_client.get(path).data
    assert refund_only["refunds"] == "2.50" and refund_only["remitted"] == "0.00"
    api_client.force_authenticate(team["dispatcher"])
    assert not api_client.get(path).data
    assert api_client.get(history).status_code == 200


def test_stocktake_counts_reserved_packs_until_pickup_only(assigned, team, medicine, api_client):
    actor = team["dispatcher"]
    api_client.force_authenticate(actor)
    batch = medicine.batches.get()
    path = reverse("operations-inventory-batch-detail", args=[batch.pk])
    before = api_client.get(path).data
    assert (
        before["available_quantity"],
        before["reserved_quantity"],
        before["physical_quantity"],
    ) == (4, 1, 5)
    verify = path + "verify/"
    assert api_client.post(verify, {"physical_quantity": 5}).status_code == 400
    counted = {
        "physical_quantity": 5,
        "expected_reserved_quantity": 1,
        "expected_available_quantity": 4,
    }
    response = api_client.post(verify, counted)
    assert response.status_code == 200 and response.data["resulting_quantity"] == 4
    assert api_client.post(verify, {**counted, "physical_quantity": 0}).status_code == 400
    event(assigned, team["rider"], "PICKUP")
    assert api_client.post(verify, counted).status_code == 400
    after = api_client.get(path).data
    assert (
        after["available_quantity"],
        after["reserved_quantity"],
        after["physical_quantity"],
    ) == (4, 0, 4)


def test_stocktake_pending_cancellation_never_doubles_inventory(user, branch, medicine, team):
    from commerce.services import cancel_pending_order
    from operations.services import verify_inventory_count

    add_cart(user, branch, medicine, 2)
    order = create_order(customer=user, address=make_address(user))
    batch = medicine.batches.get()
    args = dict(
        batch=batch, physical_quantity=5, expected_reserved_quantity=2, actor=team["dispatcher"]
    )
    assert verify_inventory_count(**args).resulting_quantity == 3
    cancel_pending_order(order_id=order.pk, customer=user)
    with pytest.raises(ValidationError):
        verify_inventory_count(**args)
    batch.refresh_from_db()
    assert batch.available_quantity == 5
    with pytest.raises(PermissionDenied):
        verify_inventory_count(
            batch=batch, physical_quantity=6, actor=team["dispatcher"], notes="Incorrect"
        )
    with pytest.raises(ValidationError):
        verify_inventory_count(
            batch=batch,
            physical_quantity=5,
            actor=team["dispatcher"],
            expected_available_quantity=4,
        )


@pytest.mark.parametrize("collected", [Decimal("8"), Decimal("12")])
def test_unresolved_collection_cannot_disappear_from_settlement(assigned, team, collected):
    event(assigned, team["rider"], "PICKUP")
    event(assigned, team["rider"], "DELIVER", amount=collected, reason="Count needed")
    with pytest.raises(ValidationError):
        event(assigned, finance_admin(team), "SETTLE", amount=collected, reason="Count pending")
    assigned.refresh_from_db()
    assert assigned.settled_at is None and assigned.remitted is None
    assert not assigned.events.filter(action="SETTLE").exists()


def test_courier_cannot_assign_or_attest_own_order(ready_order, team):
    from commerce.models import Order

    rider = team["rider"]
    Order.objects.filter(pk=ready_order.pk).update(customer=rider)
    with pytest.raises(PermissionDenied):
        assign_delivery(
            order_id=ready_order.pk,
            courier_id=rider.pk,
            actor=team["dispatcher"],
            reference="QA-CONFLICT",
        )
    assert not Delivery.objects.exists()


def test_self_pickup_is_rejected_for_legacy_delivery(assigned, team):
    from commerce.models import Order

    Order.objects.filter(pk=assigned.order_id).update(customer=team["rider"])
    with pytest.raises(PermissionDenied):
        event(assigned, team["rider"], "PICKUP")
    assigned.refresh_from_db()
    assert assigned.state == "ASSIGNED"
