"""Run only in the isolated local PG counter acceptance DB."""

# ruff: noqa: E402
import base64
import json
import os
import sys
from datetime import timedelta
from decimal import Decimal
from urllib.parse import urlsplit

import django

db = urlsplit(os.environ.get("DATABASE_URL", ""))
if not __debug__ or db.hostname != "127.0.0.1" or db.path != "/counter18":
    raise RuntimeError("Requires the disposable local counter18 database.")
django.setup()
from django.conf import settings

cfg = settings.DATABASES["default"]
if (
    settings.PRODUCTION
    or not settings.COUNTER_SALES_OPEN
    or cfg["HOST"] != "127.0.0.1"
    or cfg["NAME"] != "counter18"
    or not cfg["ENGINE"].endswith("postgresql")
):
    raise RuntimeError("Refusing to seed outside the isolated PostgreSQL lab.")
from uuid import uuid4

from django.contrib.auth.models import Permission
from django.db import transaction
from django.utils import timezone

from accounts.models import User
from accounts.private_keys import private_cipher
from accounts.security_models import StaffFactor
from catalog.dispensing_review import classify_workbook_pack, review_token
from catalog.models import (
    Category,
    DosageForm,
    InventoryBatch,
    Manufacturer,
    Medicine,
    Pharmacy,
    PharmacyBranch,
)
from catalog.recall_models import ClinicalBranchAssignment
from commerce.models import CartItem, CustomerAddress, Order
from operations.counter import purchase
from operations.models import (
    CounterTransaction,
    Delivery,
    DeliveryMembership,
    InventoryTransaction,
    PharmacyProduct,
    ReturnRequest,
)
from payments.models import Entry
from tests.test_phase4_checkout import grant_pack

run = os.environ["COUNTER_TEST_ID"]
assert run.isdigit() and len(run) == 7


@transaction.atomic
def init(online=False):
    actor, _ = User.objects.get_or_create(
        email="counter@example.test",
        defaults=dict(
            first_name="دواخانه", last_name="آزمایشی", role="ADMIN", is_staff=True, is_active=True
        ),
    )
    actor.set_password(os.environ["COUNTER_TEST_PASSWORD"])
    actor.save()
    actor.user_permissions.add(
        Permission.objects.get(
            codename="exercise_pharmaceutical_authority", content_type__app_label="operations"
        )
    )
    raw = base64.b32decode(os.environ["COUNTER_TEST_SECRET"])
    StaffFactor.objects.update_or_create(
        user=actor,
        defaults=dict(
            confirmed=True,
            last_step=-1,
            secret=private_cipher("darmalton-staff-totp-v1").encrypt(raw),
        ),
    )
    pharmacy, _ = Pharmacy.objects.get_or_create(
        name="Counter QA", license_number="SYNTHETIC-COUNTER"
    )
    branch, _ = PharmacyBranch.objects.get_or_create(
        pharmacy=pharmacy, name="دواخانه آزمایشی", address_text="QA"
    )
    ClinicalBranchAssignment.objects.get_or_create(user=actor, branch=branch)
    DeliveryMembership.objects.get_or_create(user=actor, branch=branch, duty="FINANCE")
    buyer, _ = User.objects.get_or_create(
        email="synthetic@example.test",
        defaults=dict(first_name="Nadia", last_name="Demo", role="CUSTOMER"),
    )
    cat, _ = Category.objects.get_or_create(name="Synthetic goods", slug="test-goods")
    maker, _ = Manufacturer.objects.get_or_create(name="QA Pharma")
    form, _ = DosageForm.objects.get_or_create(name="Test", code="TABLET")
    if online:
        return
    for i, (name, fa, rx, stock) in enumerate(
        [
            ("Aster", "آستر", False, 0),
            ("Bravo", "براوو", True, 12),
            ("Cobalt", "کوبالت", False, 0),
            ("Dahlia", "دالیا", False, 8),
            ("Echo", "ایکو", False, 10),
            ("Forte", "فورت", False, 2),
        ]
    ):
        sku = f"QA-{run}-{i}"
        item = Medicine.objects.create(
            brand_name=name,
            brand_name_dari=fa,
            manufacturer=maker,
            dosage_form=form,
            category=cat,
            strength="50 mg",
            pack_size="10",
            barcode=f"{run}0{i}",
            sku=sku,
            list_price=Decimal("15.00"),
            status="ACTIVE",
        )
        PharmacyProduct.objects.create(medicine=item, kind="medicine", selling_unit="بسته")
        item = classify_workbook_pack(
            actor=actor,
            medicine_id=item.pk,
            classification="prescription" if rx else "non_prescription",
            token=review_token(item),
            evidence="Synthetic test pack",
        )
        if rx:
            grant_pack(buyer, item)
        if stock:
            purchase(
                actor=actor,
                branch_id=branch.pk,
                key=uuid4(),
                items=[
                    dict(
                        product=item.pk,
                        quantity=stock,
                        unit="بسته",
                        unit_cost=Decimal(10),
                        batch_number="VERIFIED-QA",
                        expiry_date=timezone.localdate() + timedelta(days=60),
                    )
                ],
            )


@transaction.atomic
def prepare():
    init(online=True)
    branch = PharmacyBranch.objects.get()
    admin = User.objects.get(email="counter@example.test")
    DeliveryMembership.objects.get_or_create(branch=branch, user=admin, duty="DISPATCH")
    reviewer, _ = User.objects.get_or_create(
        email="reviewer@example.test", defaults=dict(role="PHARMACIST", is_staff=True)
    )
    ClinicalBranchAssignment.objects.get_or_create(branch=branch, user=reviewer)
    courier, _ = User.objects.get_or_create(
        email="rider@example.test",
        defaults=dict(first_name="QA", last_name="Courier", role="COURIER", is_active=True),
    )
    courier.set_password(os.environ["RIDER_PASSWORD"])
    courier.save()
    key = base64.b32decode(os.environ["RIDER_SECRET"])
    StaffFactor.objects.update_or_create(
        user=courier,
        defaults=dict(
            confirmed=True,
            last_step=-1,
            secret=private_cipher("darmalton-staff-totp-v1").encrypt(key),
        ),
    )
    DeliveryMembership.objects.get_or_create(branch=branch, user=courier, duty="COURIER")
    buyer, _ = User.objects.get_or_create(
        email=f"buyer-{run}@example.test",
        defaults=dict(
            first_name="QA", last_name="Customer", role="CUSTOMER", preferred_language="en"
        ),
    )
    buyer.set_password(os.environ["BUYER_PASSWORD"])
    buyer.save()
    CustomerAddress.objects.get_or_create(
        user=buyer,
        defaults=dict(
            recipient_name="QA Customer",
            recipient_phone="0700000001",
            province="Kabul",
            city="Kabul",
            street_address="Test Street",
            latitude=Decimal("34.53"),
            longitude=Decimal("69.17"),
            is_default=True,
        ),
    )
    pack, created = Medicine.objects.get_or_create(
        sku="ON-" + run,
        defaults=dict(
            brand_name="QA Meadow",
            generic_name="Test",
            brand_name_dari="نمونه",
            manufacturer=Manufacturer.objects.get(name="QA Pharma"),
            dosage_form=DosageForm.objects.get(code="TABLET"),
            category=Category.objects.get(slug="test-goods"),
            strength="50 mg",
            pack_size="10",
            barcode="1" + run + "03",
            list_price=Decimal("15.00"),
            status="ACTIVE",
        ),
    )
    if created:
        PharmacyProduct.objects.create(medicine=pack, kind="medicine", selling_unit="بسته")
        pack = classify_workbook_pack(
            actor=admin,
            medicine_id=pack.pk,
            classification="non_prescription",
            token=review_token(pack),
            evidence="Synthetic test pack",
        )
        purchase(
            actor=admin,
            branch_id=branch.pk,
            key=uuid4(),
            items=[
                dict(
                    product=pack.pk,
                    quantity=10,
                    unit="بسته",
                    unit_cost=Decimal(10),
                    batch_number="TEST-" + run,
                    expiry_date=timezone.localdate() + timedelta(days=180),
                )
            ],
        )


def state():
    buyer = User.objects.get(email=f"buyer-{run}@example.test")
    rider = User.objects.get(email="rider@example.test")
    pack = Medicine.objects.get(sku="ON-" + run)
    result = dict(
        pack=pack.pk,
        stock=InventoryBatch.objects.get(medicine=pack).available_quantity,
        cart=CartItem.objects.filter(cart__customer=buyer, cart__status="ACTIVE").exists(),
        buyer=buyer.email,
        rider=rider.pk,
        events=[],
    )
    orders = Order.objects.filter(customer=buyer)
    assert orders.count() <= 1
    if order := orders.first():
        result.update(
            order=order.pk,
            number=order.order_number,
            status=order.status,
            paid=order.payment_status,
            total=order.grand_total,
            entries=list(order.financial_entries.values_list("action", "amount")),
        )
        if delivery := Delivery.objects.filter(order=order).first():
            assert delivery.courier_id == rider.pk
            result.update(
                events=list(delivery.events.values_list("action", flat=True)),
                collected=delivery.collected,
                remitted=delivery.remitted,
                difference=delivery.settlement_difference,
                settled=bool(delivery.settled_at),
            )
        if ret := ReturnRequest.objects.filter(order=order).first():
            result.update(
                request=ret.return_number,
                refund=ret.status,
                refund_amount=ret.approved_refund_amount,
                eligible=ret.items.get().restock_eligible,
            )
    return result


def verify():
    sales = CounterTransaction.objects.filter(kind="SALE", lines__medicine__sku=f"QA-{run}-0")
    assert sales.count() == 1
    s = sales.get()
    assert (
        s.total == 75
        and s.cost == 50
        and s.total - s.cost == 25
        and s.received == 100
        and s.change == 25
    )
    assert Entry.objects.get(action="COUNTER_SALE", reference=s.reference).amount == 75
    purchase = CounterTransaction.objects.get(kind="PURCHASE", lines__medicine__sku=f"QA-{run}-0")
    assert purchase.total == 1000 and purchase.lines.get().quantity == 100
    assert Entry.objects.get(action="COUNTER_PURCHASE", reference=purchase.reference).amount == 1000
    assert (
        InventoryTransaction.objects.filter(
            reference=s.reference, transaction_type="SALE", quantity=5
        ).count()
        == 1
    )
    assert InventoryBatch.objects.get(pk=s.lines.get().movement.batch_id).available_quantity == 95
    print("Verified purchase, change, unit costs and exactly one deduction.")
    if sys.argv[1] == "done":
        assert s.refund.total == 75 and s.refund.cost == 50
        lot = s.refund.lines.get().movement.batch
        assert (
            lot.available_quantity == 5
            and not lot.is_active
            and lot.quality_status == "QUARANTINED"
        )
        assert (
            CounterTransaction.objects.filter(
                kind="SALE", lines__medicine__sku=f"QA-{run}-1", prescription__isnull=False
            ).count()
            == 1
        )
        e = InventoryBatch.objects.get(medicine__sku=f"QA-{run}-2")
        assert not e.is_active and e.quality_status == "QUARANTINED"
        assert not CounterTransaction.objects.filter(
            kind="SALE", lines__medicine=e.medicine
        ).exists()
        print("Verified quarantine, prescription and expiry safeguards.")


if __name__ == "__main__":
    mode = sys.argv[1]
    if mode == "counter":
        init()
    elif mode in ("sale", "done"):
        verify()
    elif mode in ("prepare", "state"):
        if mode == "prepare":
            prepare()
        print(json.dumps(state(), default=str))
    else:
        raise ValueError(mode)
