"""Walk-in pathways operate with authenticated, assigned users and synthetic product data."""

from concurrent.futures import ThreadPoolExecutor
from datetime import date, timedelta
from decimal import Decimal
from threading import Barrier
from uuid import uuid4

import pytest
from django.db import close_old_connections, connection, connections
from django.urls import reverse
from django.utils import timezone
from rest_framework.exceptions import PermissionDenied, ValidationError

from accounts.models import User
from catalog.dispensing_review import classify_workbook_pack, review_token
from catalog.models import AutomaticPromotion, BatchRecall, InventoryBatch
from catalog.recall_models import ClinicalBranchAssignment
from operations import counter
from operations.models import (
    CounterTransaction,
    DeliveryMembership,
    InventoryTransaction,
    PharmacyProduct,
)
from payments.models import Entry
from prescriptions.services import validate_prescription_authorization
from tests.test_phase4_checkout import grant_pack


@pytest.fixture
def dispenser(branch):
    u = User.objects.create_user("dispenser@example.test", role="PHARMACIST", is_staff=True)
    ClinicalBranchAssignment.objects.create(user=u, branch=branch)
    return u


@pytest.fixture
def finance(branch):
    u = User.objects.create_user("cash@example.test", role="ADMIN", is_staff=True)
    DeliveryMembership.objects.create(user=u, branch=branch, duty="FINANCE")
    return u


@pytest.fixture
def pack(dispenser, medicine, settings):
    settings.COUNTER_SALES_OPEN = True
    settings.COMMERCIAL_ORDERING_OPEN = False
    medicine.batches.update(available_quantity=0)
    medicine.sku = "COUNTER-TEST"
    medicine.barcode = "987654321"
    medicine.pack_size = "30"
    medicine.list_price = Decimal("15.00")
    medicine.save()
    PharmacyProduct.objects.create(medicine=medicine, kind="medicine", selling_unit="box")
    return classify(medicine, dispenser)


def classify(pack, dispenser, classification="non_prescription"):
    return classify_workbook_pack(
        actor=dispenser,
        medicine_id=pack.pk,
        classification=classification,
        token=review_token(pack),
        evidence="Synthetic test decision",
    )


def receipt(pack, **changes):
    return dict(
        dict(
            product=pack.pk,
            unit="box",
            unit_cost=Decimal("10"),
            quantity=100,
            expiry_date=timezone.localdate() + timedelta(days=40),
            batch_number="STOCK-A",
        ),
        **changes,
    )


def item(pack, qty=5, **changes):
    return dict(
        dict(product=pack.pk, quantity=qty, unit="box", expected_price=Decimal(15)), **changes
    )


def base(actor, branch, entry):
    return dict(actor=actor, branch_id=branch.pk, key=uuid4(), items=[entry])


def test_counter_acceptance_api(pack, branch, dispenser, api_client, finance):
    api_client.force_authenticate(user=dispenser)
    context = api_client.get(reverse("counter-context")).json()
    assert context["branches"][0]["clinical"] and context["open"]
    post = dict(key=uuid4(), branch_id=branch.pk, items=[receipt(pack)])
    first = api_client.post(reverse("counter-purchase"), post, format="json")
    assert first.status_code == 200, first.content
    assert first.json()["total"] == "1000.00"
    replay = api_client.post(reverse("counter-purchase"), post, format="json")
    assert replay.json()["id"] == first.json()["id"]
    lot = InventoryBatch.objects.get(batch_number="STOCK-A")
    assert lot.available_quantity == 100 and lot.is_active and lot.quality_status == "APPROVED"
    assert lot.storage_location.warehouse.branch == branch
    found = api_client.get(reverse("counter-products"), dict(branch=branch.pk, search=pack.barcode))
    assert found.json()["results"][0]["available"] == 100
    payload = dict(key=uuid4(), branch_id=branch.pk, items=[item(pack)], received="100.00")
    result = api_client.post(reverse("counter-sale"), payload, format="json")
    assert result.status_code == 200, result.content
    assert result.json()["total"] == "75.00" and result.json()["change"] == "25.00"
    repeat = api_client.post(reverse("counter-sale"), payload, format="json")
    assert repeat.json() == result.json()
    payload["items"][0]["quantity"] = 4
    assert api_client.post(reverse("counter-sale"), payload, format="json").status_code == 400
    lot.refresh_from_db()
    assert (
        lot.available_quantity == 95
        and lot.transactions.filter(transaction_type="SALE").count() == 1
    )
    sale = CounterTransaction.objects.get(kind="SALE")
    assert sale.customer_id is None and sale.cost == 50 and sale.total - sale.cost == 25
    assert Entry.objects.get(action="COUNTER_SALE").amount == 75
    assert Entry.objects.get(action="COUNTER_PURCHASE").amount == 1000
    api_client.force_authenticate(user=finance)
    rows = api_client.get(reverse("counter-history"), dict(branch=branch.pk, kind="SALE")).json()
    assert len(rows["results"]) == 1 and rows["results"][0]["id"] == str(sale.pk)
    doc = api_client.get(reverse("counter-receipt", args=[sale.pk]))
    assert doc.json()["can_refund"]


def test_purchase_batch_protection_and_held_completion(pack, branch, dispenser):
    buy = base(dispenser, branch, receipt(pack, expiry_date=None, batch_number=""))
    held = counter.purchase(**buy, method="CREDIT")
    assert held.received == 0 and not held.lines.get().movement_id
    assert not InventoryTransaction.objects.exists()
    complete = dict(
        actor=dispenser,
        line_id=held.lines.get().pk,
        batch_number="L",
        expiry_date=timezone.localdate() + timedelta(days=4),
    )
    counter.finish_receipt(**complete)
    counter.finish_receipt(**complete)
    lot = InventoryBatch.objects.get(batch_number="L")
    assert lot.available_quantity == 100 and lot.transactions.count() == 1
    with pytest.raises(ValidationError, match="differs"):
        counter.purchase(**base(dispenser, branch, receipt(pack, batch_number="L")))
    assert CounterTransaction.objects.count() == 1
    duplicate = receipt(pack, batch_number="L", expiry_date=lot.expiry_date)
    counter.purchase(**base(dispenser, branch, duplicate))
    lot.refresh_from_db()
    assert lot.available_quantity == 200


def test_atomic_multiple_lines_no_partial_stock(pack, branch, dispenser):
    buy = base(dispenser, branch, receipt(pack))
    buy["items"].append(receipt(pack, unit_cost=Decimal(16)))
    with pytest.raises(ValidationError):
        counter.purchase(**buy)
    assert not InventoryTransaction.objects.exists()
    assert not CounterTransaction.objects.exists()
    assert not Entry.objects.exists()
    assert not InventoryBatch.objects.filter(batch_number="STOCK-A").exists()


def test_fefo_across_price_and_cost_changes(pack, branch, dispenser):
    buy = base(dispenser, branch, receipt(pack))
    buy["items"].append(
        receipt(
            pack,
            quantity=2,
            batch_number="B",
            unit_cost=Decimal(7),
            expiry_date=timezone.localdate() + timedelta(days=3),
        )
    )
    counter.purchase(**buy)
    sold = counter.sale(**base(dispenser, branch, item(pack)))
    assert sold.cost == 44 and sold.total == 75 and sold.received == 75
    assert InventoryBatch.objects.get(batch_number="B").available_quantity == 0
    assert InventoryBatch.objects.get(batch_number="STOCK-A").available_quantity == 97
    assert sold.lines.count() == 2


@pytest.mark.parametrize(
    "failure",
    [
        "expired",
        "recall",
        "quarantine",
        "unreviewed",
        "blocked",
        "out",
        "mismatch",
        "no_unit",
        "cash",
    ],
)
def test_ineligible_sales_rejected(pack, branch, dispenser, failure):
    expiry = timezone.localdate() + timedelta(days=0 if failure == "expired" else 4)
    counter.purchase(**base(dispenser, branch, receipt(pack, expiry_date=expiry)))
    lot = InventoryBatch.objects.get(batch_number="STOCK-A")
    order = base(dispenser, branch, item(pack))
    if failure == "expired":
        assert not lot.is_active and lot.quality_status == "QUARANTINED"
    if failure == "recall":
        BatchRecall.objects.create(
            batch=lot, opened_by=dispenser, reference="QA", reason="Test recall"
        )
    if failure == "quarantine":
        lot.quality_status = "QUARANTINED"
        lot.save()
    if failure == "unreviewed":
        classify(pack, dispenser, "unverified")
    if failure == "blocked":
        pack.status = "INACTIVE"
        pack.save()
    if failure == "out":
        order["items"][0]["quantity"] = 101
    if failure == "mismatch":
        order["items"][0]["expected_price"] = 10
    if failure == "no_unit":
        order["items"][0]["unit"] = "piece"
    if failure == "cash":
        order["received"] = Decimal(20)
    with pytest.raises(ValidationError):
        counter.sale(**order)
    lot.refresh_from_db()
    assert lot.available_quantity == 100 and lot.transactions.count() == 1


def test_counter_restricts_bank_and_separates_sales_switch(pack, branch, dispenser, settings):
    counter.purchase(**base(dispenser, branch, receipt(pack)))
    request = base(dispenser, branch, item(pack))
    settings.COUNTER_SALES_OPEN = False
    settings.COMMERCIAL_ORDERING_OPEN = True
    with pytest.raises(PermissionDenied):
        counter.sale(**request)
    settings.COUNTER_SALES_OPEN = True
    with pytest.raises(PermissionDenied):
        counter.sale(**request, method="BANK", payment_reference="A-1")
    DeliveryMembership.objects.create(user=dispenser, branch=branch, duty="FINANCE")
    counter.sale(**request, method="BANK", payment_reference="A-1")
    with pytest.raises(ValidationError):
        counter.sale(**base(dispenser, branch, item(pack)), method="BANK", payment_reference="a-1")
    assert CounterTransaction.objects.filter(kind="SALE").count() == 1


def test_rx_prescription_quantity_owner_scope_and_cross_channel_use(
    pack, branch, dispenser, user, other_user, api_client
):
    pack = classify(pack, dispenser, "prescription")
    rx = grant_pack(user, pack)
    counter.purchase(**base(dispenser, branch, receipt(pack)))
    for customer, auth, qty in (
        (None, None, 1),
        (user.pk, None, 1),
        (other_user.pk, rx.pk, 1),
        (user.pk, rx.pk, 3),
    ):
        with pytest.raises(ValidationError):
            counter.sale(
                **base(dispenser, branch, item(pack, qty)),
                customer_id=customer,
                prescription_id=auth,
            )
    api_client.force_authenticate(user=dispenser)
    query = dict(customer=user.pk, branch=branch.pk)
    assert api_client.post(reverse("counter-customers"), query, format="json").json()[
        "prescriptions"
    ]
    order = base(dispenser, branch, item(pack, 2))
    sale = counter.sale(**order, customer_id=user.pk, prescription_id=rx.pk)
    assert sale.prescription_id == rx.pk
    assert not api_client.post(reverse("counter-customers"), query, format="json").json()[
        "prescriptions"
    ]
    with pytest.raises(ValidationError, match="already been used"):
        validate_prescription_authorization(
            prescription=rx, customer=user, medicine=pack, quantity=1
        )


def test_explicit_offer_scope_and_quarantined_refund(pack, branch, dispenser, finance):
    counter.purchase(**base(dispenser, branch, receipt(pack)))
    promo = AutomaticPromotion.objects.create(
        branch=branch,
        medicine=pack,
        channel="web",
        enabled=True,
        name="New week",
        fixed_off=Decimal(2),
        starts_at=timezone.now() - timedelta(days=1),
        ends_at=timezone.now() + timedelta(days=1),
    )
    order = base(dispenser, branch, item(pack, offer=promo.pk, expected_price=Decimal("13")))
    with pytest.raises(ValidationError):
        counter.sale(**order)
    counter.extend_offer(
        actor=finance,
        branch_id=branch.pk,
        offer_id=promo.pk,
        version=promo.updated_at,
        enabled=True,
    )
    sale = counter.sale(**order)
    assert sale.discount == 10 and sale.total == 65 and sale.subtotal == 75
    refund = dict(
        branch_id=branch.pk, original_id=sale.id, key=uuid4(), notes="Full receipt returned"
    )
    with pytest.raises(PermissionDenied):
        counter.refund(actor=dispenser, **refund)
    refunded = counter.refund(actor=finance, **refund)
    assert counter.refund(actor=finance, **refund) == refunded
    assert refunded.total == 65 and refunded.cost == 50
    assert InventoryBatch.objects.get(batch_number="STOCK-A").available_quantity == 95
    returned = refunded.lines.get().movement.batch
    assert (
        returned.available_quantity == 5
        and returned.quality_status == "QUARANTINED"
        and not returned.is_active
    )
    with pytest.raises(ValidationError):
        counter.refund(actor=finance, **dict(refund, key=uuid4()))


def test_unsupported_units_and_explicit_no_expiry(pack, dispenser, branch):
    with pytest.raises(ValidationError):
        counter.purchase(**base(dispenser, branch, receipt(pack, no_expiry=True, expiry_date=None)))
    with pytest.raises(ValidationError):
        counter.purchase(**base(dispenser, branch, receipt(pack, expiry_date=date.max)))
    PharmacyProduct.objects.filter(medicine=pack).update(kind="other")
    doc = counter.purchase(
        **base(dispenser, branch, receipt(pack, no_expiry=True, expiry_date=None, batch_number=""))
    )
    assert doc.lines.get().movement.batch.expiry_date == date.max


def test_counter_permissions_and_price_injection(
    pack, user, finance, api_client, branch, dispenser
):
    for actor in [
        user,
        finance,
        User.objects.create_user("courier@example.test", role="COURIER"),
        User.objects.create_user("content@example.test", role="STAFF", is_staff=True),
    ]:
        api_client.force_authenticate(user=actor)
        assert api_client.get(reverse("counter-products"), {"branch": branch.pk}).status_code == 403
        with pytest.raises(PermissionDenied):
            counter.purchase(**base(actor, branch, receipt(pack)))
    api_client.force_authenticate(user=dispenser)
    assert (
        api_client.post(
            reverse("counter-sale"),
            dict(key=uuid4(), branch_id=branch.pk, items=[item(pack)], total="0.01"),
            format="json",
        ).status_code
        == 400
    )


@pytest.mark.django_db(transaction=True)
@pytest.mark.parametrize("replay", [True, False])
def test_concurrent_counter_stock(replay, pack, dispenser, branch):
    if connection.vendor != "postgresql":
        pytest.skip("Needs PostgreSQL row locks")
    second = User.objects.create_user("second@example.test", role="PHARMACIST", is_staff=True)
    ClinicalBranchAssignment.objects.create(user=second, branch=branch)
    counter.purchase(**base(dispenser, branch, receipt(pack, quantity=5)))
    first = base(dispenser, branch, item(pack))
    sync = Barrier(2)

    def place(order):
        close_old_connections()
        try:
            sync.wait(timeout=5)
            return counter.sale(**order).pk
        except ValidationError:
            return None
        finally:
            connections.close_all()

    with ThreadPoolExecutor(max_workers=2) as pool:
        ids = list(pool.map(place, [first, first if replay else base(second, branch, item(pack))]))
    assert ids[0] == ids[1] if replay else ids.count(None) == 1
    assert CounterTransaction.objects.filter(kind="SALE").count() == 1
    assert InventoryBatch.objects.get(batch_number="STOCK-A").available_quantity == 0
