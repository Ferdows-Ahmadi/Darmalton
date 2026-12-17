from concurrent.futures import ThreadPoolExecutor
from datetime import timedelta
from io import StringIO
from threading import Barrier

import pytest
from django.contrib.auth.models import Permission
from django.core.management import call_command
from django.core.management.base import CommandError
from django.db import connection, connections
from django.utils import timezone
from rest_framework.exceptions import PermissionDenied, ValidationError

from accounts.models import User
from catalog.models import InventoryBatch
from commerce.models import Order
from commerce.services import cancel_pending_order, create_order, transition_order_status
from common.capabilities import has_pharmaceutical_authority
from operations.jobs import expire_orders, run_jobs
from operations.models import InventoryTransaction, ScheduledJobRun
from operations.services import inspect_inventory_batch, record_inventory_change
from prescriptions.models import Notification, Prescription
from prescriptions.services import transition_prescription
from tests.test_api import add_cart, make_address


@pytest.mark.django_db
def test_admin_and_clinical_authority_are_independent(user, medicine):
    actor = User.objects.create_superuser(email="admin@example.test", password=None)
    batch = medicine.batches.get()
    inspect_inventory_batch(
        batch=batch,
        decision=InventoryBatch.QualityStatus.QUARANTINED,
        actor=actor,
        notes="Synthetic hold",
    )
    with pytest.raises(PermissionDenied):
        inspect_inventory_batch(
            batch=batch, decision=InventoryBatch.QualityStatus.APPROVED, actor=actor
        )
    actor.user_permissions.add(Permission.objects.get(codename="exercise_pharmaceutical_authority"))
    assert has_pharmaceutical_authority(actor)
    inspect_inventory_batch(
        batch=batch, decision=InventoryBatch.QualityStatus.APPROVED, actor=actor
    )
    assert not has_pharmaceutical_authority(user)
    rx = Prescription.objects.create(customer=user, size_bytes=0)
    transition_prescription(
        prescription=rx,
        actor=actor,
        new_status=Prescription.Status.UNDER_REVIEW,
        action="review_started",
    )
    other = User.objects.create_user(email="otherreviewer@example.test", role=User.Role.PHARMACIST)
    with pytest.raises(PermissionDenied):
        transition_prescription(
            prescription=rx,
            actor=other,
            new_status=Prescription.Status.REJECTED,
            action="rejected",
            customer_visible_note="Synthetic",
        )


@pytest.mark.django_db
def test_expiration_excludes_paid_and_confirmed_orders_and_is_idempotent(user, branch, medicine):
    orders = []
    for _ in range(3):
        add_cart(user, branch, medicine, 1)
        orders.append(create_order(customer=user, address=make_address(user)))
    due = timezone.now() - timedelta(hours=5)
    Order.objects.update(placed_at=due)
    Order.objects.filter(pk=orders[1].pk).update(payment_status=Order.PaymentStatus.PAID)
    Order.objects.filter(pk=orders[2].pk).update(status=Order.Status.CONFIRMED)
    rx = Prescription.objects.create(
        customer=user, size_bytes=0, status=Prescription.Status.APPROVED, expires_at=due
    )
    assert run_jobs(4, 10) == {"orders_expired": 1, "prescriptions_expired": 1}
    assert run_jobs(4, 10) == {"orders_expired": 0, "prescriptions_expired": 0}
    assert orders[0].status_history.filter(note="pending_order_expired").count() == 1
    assert rx.history.filter(action="expired_at_authorized_deadline").count() == 1
    assert Notification.objects.filter(prescription=rx, event_status="EXPIRED").count() == 1
    assert medicine.batches.get().available_quantity == 3
    assert InventoryTransaction.objects.filter(order=orders[0], direction="ADDITION").count() == 1


@pytest.mark.django_db(transaction=True)
def test_expiration_and_confirmation_lock_the_order(user, branch, medicine):
    if connection.vendor != "postgresql":
        pytest.skip("Requires PostgreSQL row locks")
    add_cart(user, branch, medicine, 1)
    order = create_order(customer=user, address=make_address(user))
    barrier = Barrier(2)

    def overlap(action):
        try:
            barrier.wait(timeout=10)
            if action == "expire":
                return expire_orders(timezone.now() + timedelta(hours=1), 10)
            try:
                transition_order_status(order=order, new_status=Order.Status.CONFIRMED, actor=user)
            except ValidationError:
                pass
        finally:
            connections.close_all()

    with ThreadPoolExecutor(max_workers=2) as pool:
        list(pool.map(overlap, ("confirm", "expire")))
    order.refresh_from_db()
    assert order.status in (Order.Status.CONFIRMED, Order.Status.CANCELLED)
    released = order.status == Order.Status.CANCELLED
    assert order.status_history.exclude(from_status="").count() == 1
    assert medicine.batches.get().available_quantity == (5 if released else 4)


@pytest.mark.django_db
def test_command_preserves_clinical_expiry_without_order_policy(
    user, medicine, branch, monkeypatch, settings
):
    from catalog.dispensing_review import classify_workbook_pack, review_token

    settings.PRODUCTION = True
    reviewer = User.objects.create_user("expiry-review@example.test", role=User.Role.PHARMACIST)
    medicine.sku = "ISOLATED-EXPIRY"
    medicine.pack_size = "QA fixture"
    medicine.save()
    medicine = classify_workbook_pack(
        actor=reviewer,
        medicine_id=medicine.pk,
        classification="non_prescription",
        evidence="Isolated scheduler test only",
        token=review_token(medicine),
    )
    monkeypatch.delenv("DARMALTON_PENDING_ORDER_HOURS", raising=False)
    due = timezone.now() - timedelta(hours=5)
    add_cart(user, branch, medicine, 1)
    # Seed an accepted order, then verify the scheduler still processes it
    # during a commercial pause. New production orders are closed by default.
    settings.COMMERCIAL_ORDERING_OPEN = True
    order = create_order(customer=user, address=make_address(user))
    settings.COMMERCIAL_ORDERING_OPEN = False
    Order.objects.update(placed_at=due)
    rx = Prescription.objects.create(
        customer=user, size_bytes=0, status=Prescription.Status.APPROVED, expires_at=due
    )
    with pytest.raises(CommandError, match="five minutes"):
        call_command("run_pharmacy_jobs", check_health=True, stdout=StringIO())
    for policy in (None, ""):
        if policy is not None:
            monkeypatch.setenv("DARMALTON_PENDING_ORDER_HOURS", policy)
        call_command("run_pharmacy_jobs", stdout=StringIO())
        call_command("run_pharmacy_jobs", check_health=True, stdout=StringIO())
        order.refresh_from_db()
        assert order.status == Order.Status.PENDING
    rx.refresh_from_db()
    assert rx.status == Prescription.Status.EXPIRED
    assert rx.history.filter(action="expired_at_authorized_deadline").count() == 1
    monkeypatch.setenv("DARMALTON_PENDING_ORDER_HOURS", "0")
    with pytest.raises(CommandError, match="between"):
        call_command("run_pharmacy_jobs", stdout=StringIO())
    monkeypatch.setenv("DARMALTON_PENDING_ORDER_HOURS", "4")
    call_command("run_pharmacy_jobs", stdout=StringIO())
    assert ScheduledJobRun.objects.get().counts["orders_expired"] == 1
    order.refresh_from_db()
    assert order.status == Order.Status.CANCELLED
    ScheduledJobRun.objects.update(last_success_at=due)
    with pytest.raises(CommandError, match="five minutes"):
        call_command("run_pharmacy_jobs", check_health=True, stdout=StringIO())


@pytest.mark.django_db(transaction=True)
def test_customer_cancellation_overlapping_expiry_releases_once(user, branch, medicine):
    if connection.vendor != "postgresql":
        pytest.skip("Requires PostgreSQL row locks")
    add_cart(user, branch, medicine, 2)
    order = create_order(customer=user, address=make_address(user))
    barrier = Barrier(3)

    def overlap(action):
        try:
            barrier.wait(timeout=10)
            if action == "expire":
                expire_orders(timezone.now() + timedelta(hours=1), 10)
            else:
                cancel_pending_order(order_id=order.pk, customer=user)
        finally:
            connections.close_all()

    with ThreadPoolExecutor(max_workers=3) as pool:
        list(pool.map(overlap, ("cancel", "expire", "expire")))
    order.refresh_from_db()
    assert order.status == Order.Status.CANCELLED
    assert order.status_history.filter(to_status="CANCELLED").count() == 1
    assert medicine.batches.get().available_quantity == 5
    entry = InventoryTransaction.objects.get(order=order, direction="ADDITION")
    assert (entry.previous_quantity, entry.resulting_quantity, entry.quantity) == (3, 5, 2)


@pytest.mark.django_db(transaction=True)
def test_concurrent_inventory_adjustments_preserve_ledger(medicine):
    if connection.vendor != "postgresql":
        pytest.skip("Requires PostgreSQL row locks")
    actor = User.objects.create_user(email="counter@example.test", role=User.Role.STAFF)
    batch = medicine.batches.get()
    barrier = Barrier(3)

    def deduct(index):
        try:
            barrier.wait(timeout=10)
            record_inventory_change(
                batch=batch,
                transaction_type="DAMAGE",
                direction="DEDUCTION",
                quantity=2,
                reference=f"DAMAGE-{index}",
                actor=actor,
            )
            return True
        except ValidationError as error:
            assert "quantity" in error.detail
            return False
        finally:
            connections.close_all()

    with ThreadPoolExecutor(max_workers=3) as pool:
        assert sum(pool.map(deduct, range(3))) == 2
    batch.refresh_from_db()
    assert batch.available_quantity == 1
    assert list(
        InventoryTransaction.objects.filter(batch=batch)
        .order_by("-previous_quantity")
        .values_list("previous_quantity", "resulting_quantity")
    ) == [(5, 3), (3, 1)]
