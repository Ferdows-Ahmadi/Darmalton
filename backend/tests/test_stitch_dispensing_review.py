"""Only a pharmacist may clear one identified workbook pack for dispensing."""

import pytest
from django.core.exceptions import ValidationError as DjangoValidationError
from django.urls import reverse
from rest_framework.exceptions import ValidationError

from accounts.models import User
from catalog.dispensing import (
    confirmed_nonprescription,
    demo_purchase_mode,
    dispensing_status,
    needs_prescription,
    purchase_requires_prescription,
    require_dispensing_clearance,
)
from catalog.dispensing_review import classify_workbook_pack, review_token
from catalog.models import DispensingReview, Medicine

pytestmark = pytest.mark.django_db


def test_simulated_checkout_is_explicit_and_isolated(medicine, settings):
    medicine.sku = "REVIEW-SHOWCASE-PARA-500"
    medicine.source_inventory = {"stitch_showcase": True, "test_fixture": True}
    medicine.prescription_required = True
    settings.CUSTOMER_DEMO = False
    settings.REVIEW_SIMULATE_PURCHASES = True
    assert demo_purchase_mode(medicine) is None
    assert purchase_requires_prescription(medicine)
    with pytest.raises(ValidationError):
        require_dispensing_clearance(medicine)

    settings.SETTINGS_MODULE = "pharmacy.emulator_settings"
    assert demo_purchase_mode(medicine) == "review_standard"
    assert not purchase_requires_prescription(medicine)
    require_dispensing_clearance(medicine)
    assert dispensing_status(medicine) == "unverified"
    medicine.sku = "MED-0008"
    medicine.source_inventory = {"Medicine Code / SKU": medicine.sku}
    assert demo_purchase_mode(medicine) == "review_standard"
    require_dispensing_clearance(medicine)
    settings.REVIEW_SIMULATE_PURCHASES = False
    assert demo_purchase_mode(medicine) is None
    settings.REVIEW_SIMULATE_PURCHASES = True
    settings.PRODUCTION = True
    assert demo_purchase_mode(medicine) is None
    assert purchase_requires_prescription(medicine)


@pytest.fixture
def pack(medicine):
    medicine.sku = "WORKBOOK-FIXTURE-01"
    medicine.source_inventory = {
        "Medicine Code / SKU": medicine.sku,
        "Prescription Required?": "No",
    }
    medicine.save()
    return medicine


@pytest.fixture
def pharmacist(db):
    return User.objects.create_user(
        email="workbook-reviewer@example.test", role=User.Role.PHARMACIST, password=None
    )


def decide(actor, pack, classification):
    return classify_workbook_pack(
        actor=actor,
        medicine_id=pack.pk,
        classification=classification,
        evidence="Isolated test reference",
        token=review_token(pack),
    )


def test_exact_workbook_review_rx_gate_reversal_and_immutable_evidence(pack, pharmacist, settings):
    settings.CUSTOMER_DEMO = False
    docs = dict(pack.source_inventory)
    assert dispensing_status(pack) == "unverified"
    with pytest.raises(ValidationError):
        require_dispensing_clearance(pack)
    original = review_token(pack)
    m = decide(pharmacist, pack, "non_prescription")
    assert m.source_inventory == docs and dispensing_status(m) == "non_prescription"
    assert confirmed_nonprescription(Medicine.objects.all()).filter(pk=m.pk).exists()
    with pytest.raises(ValidationError):
        classify_workbook_pack(
            actor=pharmacist,
            medicine_id=m.pk,
            classification="prescription",
            evidence="Test",
            token=original,
        )
    review = m.current_dispensing_review
    assert review.reviewer == pharmacist and review.source == docs
    with pytest.raises(DjangoValidationError):
        review.save()
    with pytest.raises(DjangoValidationError):
        review.delete()
    with pytest.raises(DjangoValidationError):
        DispensingReview.objects.filter(pk=review.pk).update(classification="non_prescription")
    with pytest.raises(DjangoValidationError):
        DispensingReview.objects.filter(pk=review.pk).delete()
    m = decide(pharmacist, m, "prescription")
    assert (
        m.prescription_required
        and dispensing_status(m) == "prescription"
        and m.source_inventory == docs
    )
    assert needs_prescription(Medicine.objects.all()).filter(pk=m.pk).exists()
    assert not confirmed_nonprescription(Medicine.objects.all()).filter(pk=m.pk).exists()
    m.pack_size = "A changed pack"
    m.save()
    with pytest.raises(ValidationError):
        require_dispensing_clearance(m)
    assert not needs_prescription(Medicine.objects.all()).filter(pk=m.pk).exists()
    m = decide(pharmacist, m, "unverified")
    assert dispensing_status(m) == "unverified" and m.dispensing_reviews.count() == 3
    with pytest.raises(DjangoValidationError):
        Medicine.objects.filter(pk=m.pk).update(source_inventory={})
    m.source_inventory = {}
    with pytest.raises(DjangoValidationError):
        m.save()


def test_http_review_requires_actual_pharmacist_and_remains_private(
    pack, pharmacist, user, authenticated_client
):
    path = reverse("staff-medicine-dispensing-review", args=[pack.pk])
    for role in [User.Role.CUSTOMER, User.Role.STAFF, User.Role.ADMIN]:
        user.role = role
        user.save()
        assert authenticated_client.get(path).status_code == 403
        assert (
            authenticated_client.post(
                path,
                {
                    "classification": "non_prescription",
                    "evidence": "test",
                    "review_token": review_token(pack),
                },
            ).status_code
            == 403
        )
    assert not DispensingReview.objects.exists()
    authenticated_client.force_authenticate(pharmacist)
    before = authenticated_client.get(path)
    assert before.status_code == 200
    request = {
        "classification": "non_prescription",
        "evidence": "Exact local test reference",
        "review_token": before.data["review_token"],
    }
    assert authenticated_client.post(path, request).status_code == 200
    public = authenticated_client.get(reverse("medicine-detail", args=[pack.pk])).data
    assert public["dispensing_status"] == "non_prescription"
    assert not any(
        key in public
        for key in ("reviewer", "evidence", "source_inventory", "current_dispensing_review")
    )
    assert authenticated_client.post(path, request).status_code == 400


@pytest.mark.parametrize("marker", ["test_fixture", "phase3_synthetic", "sourced_catalogue"])
def test_synthetic_or_separately_sourced_rows_cannot_be_cleared(pack, pharmacist, marker):
    if marker == "sourced_catalogue":
        # The separate source publication validator also rejects forged provenance.
        pack.source_inventory = {**pack.source_inventory, marker: {"importer": "invalid"}}
        with pytest.raises(DjangoValidationError):
            pack.save()
        return
    pack.source_inventory = {**pack.source_inventory, marker: True}
    pack.save()
    with pytest.raises(ValidationError):
        decide(pharmacist, pack, "non_prescription")
    assert not DispensingReview.objects.exists()


@pytest.mark.django_db(transaction=True)
def test_concurrent_reviews_require_new_evidence_check_after_other_decision(pack, pharmacist):
    from concurrent.futures import ThreadPoolExecutor
    from threading import Barrier

    from django.db import connection, connections

    if connection.vendor != "postgresql":
        pytest.skip("PostgreSQL row-lock semantics")
    token = review_token(pack)
    start = Barrier(2)

    def record(value):
        try:
            start.wait(timeout=10)
            classify_workbook_pack(
                actor=pharmacist,
                medicine_id=pack.id,
                classification=value,
                evidence="Local test reference",
                token=token,
            )
            return "recorded"
        except ValidationError:
            return "superseded"
        finally:
            connections.close_all()

    with ThreadPoolExecutor(max_workers=2) as pool:
        outcomes = list(pool.map(record, ["prescription", "non_prescription"]))
    assert sorted(outcomes) == ["recorded", "superseded"]
    assert DispensingReview.objects.filter(medicine=pack).count() == 1


def test_sole_synthetic_marker_never_confers_real_dispensing_permission(medicine, settings):
    settings.CUSTOMER_DEMO = True
    settings.PRODUCTION = True
    medicine.source_inventory = {"phase3_synthetic": True}
    medicine.save()
    with pytest.raises(ValidationError):
        require_dispensing_clearance(medicine)
    assert not confirmed_nonprescription(Medicine.objects.all()).filter(pk=medicine.pk).exists()
    with pytest.raises(DjangoValidationError):
        Medicine.objects.filter(pk=medicine.pk).update(source_inventory={})


def test_checkout_rechecks_actual_pharmacist_decision_before_allocating(
    pack, pharmacist, authenticated_client, user
):
    from catalog.models import InventoryBatch
    from commerce.models import Order
    from tests.test_api import make_address

    path = reverse("cart-item-create")
    qty = InventoryBatch.objects.get(medicine=pack).available_quantity
    first = authenticated_client.post(path, {"medicine_id": pack.pk, "quantity": 1})
    assert first.status_code == 400
    approved = decide(pharmacist, pack, "non_prescription")
    assert (
        authenticated_client.post(path, {"medicine_id": pack.pk, "quantity": 1}).status_code == 201
    )
    address = make_address(user)
    data = {"address_id": str(address.pk), "channel": "mobile"}
    quote = authenticated_client.post(reverse("order-quote"), data)
    assert quote.status_code == 200
    data.update(checkout_version=quote.data["checkout_version"], replay=True)
    revised = decide(pharmacist, approved, "prescription")
    assert authenticated_client.post(reverse("order-list"), data).status_code == 400
    decide(pharmacist, revised, "unverified")
    assert authenticated_client.post(reverse("order-list"), data).status_code == 400
    assert not Order.objects.exists()
    assert InventoryBatch.objects.get(medicine=pack).available_quantity == qty


@pytest.mark.parametrize("relation", ["manufacturer", "dosage_form"])
def test_relabelling_related_record_in_place_invalidates_past_decision(pack, pharmacist, relation):
    from catalog.models import Manufacturer

    if not pack.manufacturer_id:
        pack.manufacturer = Manufacturer.objects.create(name="Synthetic maker")
        pack.save()
    approved = decide(pharmacist, pack, "non_prescription")
    original = getattr(approved, relation)
    type(original).objects.filter(pk=original.pk).update(name="Different test description")
    approved.refresh_from_db()
    assert dispensing_status(approved) == "unverified"
    assert not confirmed_nonprescription(Medicine.objects.all()).filter(pk=approved.pk).exists()
