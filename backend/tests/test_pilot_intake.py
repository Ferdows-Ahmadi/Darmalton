from datetime import time
from decimal import Decimal
from unittest.mock import patch
from uuid import uuid4

import pytest
from django.utils import timezone
from rest_framework.exceptions import ValidationError

from accounts.models import User
from care.models import Conversation
from care.services import record_message, resolve, start_conversation
from catalog.models import Medicine
from commerce.models import Order
from commerce.services import create_order
from operations.models import PilotPolicy
from operations.pilot import KABUL, check_assignment, open_now
from tests.test_api import add_cart, make_address

pytestmark = pytest.mark.django_db


@pytest.fixture
def reviewer():
    return User.objects.create_user(email="operator@example.test", role=User.Role.PHARMACIST)


@pytest.fixture
def site(settings, branch, medicine, reviewer):
    settings.PILOT_BRANCH_ID = str(branch.pk)
    settings.DELIVERY_PIN_ZONES = "34.49,69.12,34.58,69.22"
    settings.DELIVERY_FEE_AFN = "0"
    obj = PilotPolicy.objects.create(
        branch=branch,
        suspended=False,
        latitude=Decimal("34.53"),
        longitude=Decimal("69.17"),
        radius_m=3000,
        opens=time(9),
        closes=time(17),
        fee=0,
        minimum=0,
        maximum=1000,
        courier_limit=1,
        support_owner=reviewer,
        support_phone="+93000000000",
        escalation_phone="+93000000001",
        messages=True,
    )
    obj.packs.add(medicine)
    for i in range(9):
        obj.packs.add(
            Medicine.objects.create(
                sku=f"PILOT-{i}",
                brand_name=f"Test pack {i}",
                generic_name="Test",
                dosage_form=medicine.dosage_form,
                manufacturer=medicine.manufacturer,
                category=medicine.category,
            )
        )
    return obj


def test_kabul_window_and_closures(site):
    today = timezone.now().astimezone(KABUL)
    for h, m, expected in [(8, 59, False), (9, 0, True), (16, 59, True), (17, 0, False)]:
        with patch("operations.pilot.timezone.now", return_value=today.replace(hour=h, minute=m)):
            assert open_now(site) is expected
    site.holidays = [today.date().isoformat()]
    with patch("operations.pilot.timezone.now", return_value=today.replace(hour=12)):
        assert not open_now(site)


def test_pilot_intake_checks_again_at_confirmation(site, branch, medicine, user):
    add_cart(user, branch, medicine)
    address = make_address(user)
    address.latitude, address.longitude = site.latitude, site.longitude
    address.save()
    with patch("operations.pilot.open_now", return_value=True):
        quote = create_order(customer=user, address=address, preview=True)
        assert Decimal(quote["total"]) > 0
    site.suspended = True
    site.save()
    with pytest.raises(ValidationError, match="not accepting"):
        create_order(customer=user, address=address, checkout_version=quote["checkout_version"])
    assert not Order.objects.exists()


def test_pilot_offers_only_cod_and_requotes_admin_fee(site, user, branch, medicine, settings):
    from commerce.checkout import CheckoutChanged

    settings.PILOT_ADMIN_FEE = True
    settings.BANK_TRANSFER_INSTRUCTIONS = "Unavailable during pilot"
    add_cart(user, branch, medicine)
    address = make_address(user)
    address.latitude, address.longitude = site.latitude, site.longitude
    address.save()
    with patch("operations.pilot.open_now", return_value=True):
        quote = create_order(customer=user, address=address, preview=True)
        assert quote["payment_options"] == ["CASH_ON_DELIVERY"]
        assert quote["delivery_options"] == ["STANDARD"]
        site.fee = Decimal("13.25")
        site.save()
        with pytest.raises(CheckoutChanged) as changed:
            create_order(customer=user, address=address, checkout_version=quote["checkout_version"])
        assert not Order.objects.exists()
        updated = changed.value.detail["quote"]
        assert updated["delivery_fee"] == "13.25"
        order = create_order(
            customer=user, address=address, checkout_version=updated["checkout_version"]
        )
        assert order.grand_total == Decimal(quote["total"]) + site.fee


@pytest.mark.parametrize(
    "reason",
    ["missing", "contact", "fee", "amount", "radius", "pin", "packs", "membership", "inactive"],
)
def test_pilot_rejects_unavailable_configuration(site, branch, medicine, user, settings, reason):
    add_cart(user, branch, medicine)
    address = make_address(user)
    address.latitude, address.longitude = site.latitude, site.longitude
    if reason == "missing":
        settings.PILOT_BRANCH_ID = "invalid"
    if reason == "contact":
        site.support_phone = ""
    if reason == "fee":
        site.fee = 99
    if reason == "amount":
        site.maximum = 1
    if reason == "radius":
        address.latitude = Decimal("34.570000")
    if reason == "pin":
        address.latitude = address.longitude = None
    if reason == "packs":
        site.packs.remove(site.packs.exclude(pk=medicine.pk).first())
    if reason == "membership":
        site.packs.remove(medicine)
        site.packs.add(
            Medicine.objects.create(
                sku="PILOT-SPARE",
                brand_name="Spare",
                generic_name="Test",
                dosage_form=medicine.dosage_form,
                manufacturer=medicine.manufacturer,
                category=medicine.category,
            )
        )
    if reason == "inactive":
        site.support_owner.is_active = False
        site.support_owner.save()
    address.save()
    site.save()
    with patch("operations.pilot.open_now", return_value=True), pytest.raises(ValidationError):
        create_order(customer=user, address=address, preview=True)
    assert not Order.objects.exists()


def test_configured_pilot_support_is_private(site, user, other_user, reviewer, api_client):
    with patch("care.services.support_state", return_value=(True, site.support_phone, reviewer.pk)):
        thread = start_conversation(
            customer=user, client_id=uuid4(), topic="complaint", body="Training only"
        )
        assert thread.assigned_to == reviewer
    site.suspended = True
    site.save()
    resp = api_client.get("/api/v1/support/channels/").json()
    assert not resp["accepting_messages"] and "complaint" in resp["support_topics"]
    assert site.escalation_phone not in str(resp)
    with pytest.raises(ValidationError):
        record_message(conversation=thread, actor=user, client_id=uuid4(), body="offline")
    record_message(
        conversation=thread, actor=reviewer, client_id=uuid4(), body="handled", staff=True
    )
    closed = resolve(conversation=thread, actor=reviewer)
    assert closed.resolved_by == reviewer and closed.resolved_at
    assert resolve(conversation=thread, actor=reviewer).resolved_at == closed.resolved_at


def test_order_references_are_owner_scoped(
    branch, medicine, user, other_user, reviewer, authenticated_client
):
    add_cart(other_user, branch, medicine)
    order = create_order(customer=other_user, address=make_address(other_user))
    payload = {
        "topic": "delivery",
        "body": "Test question",
        "client_id": str(uuid4()),
        "order_id": str(order.pk),
    }
    endpoint = "/api/v1/support/conversations/"
    assert authenticated_client.post(endpoint, payload, format="json").status_code == 400
    assert not Conversation.objects.exists()
    authenticated_client.force_authenticate(other_user)
    for _ in range(2):
        response = authenticated_client.post(endpoint, payload, format="json")
        assert response.status_code == 201 and response.json()["order"] == str(order.pk)
    assert Conversation.objects.get().messages.count() == 1


def test_pilot_capacity_uses_active_jobs(site, user, other_user, medicine, branch):
    from operations.models import Delivery

    rider = User.objects.create_user(email="qa-courier@example.test", role=User.Role.COURIER)
    with patch("operations.pilot.configured", return_value=False):
        jobs = []
        for actor in (user, other_user):
            add_cart(actor, branch, medicine)
            jobs.append(create_order(customer=actor, address=make_address(actor)))
    delivery = Delivery.objects.create(order=jobs[0], courier=rider, expected=jobs[0].grand_total)
    with pytest.raises(ValidationError, match="capacity"):
        check_assignment(jobs[1], rider.pk)
    delivery.state = Delivery.State.DELIVERED
    delivery.save()
    check_assignment(jobs[1], rider.pk)
