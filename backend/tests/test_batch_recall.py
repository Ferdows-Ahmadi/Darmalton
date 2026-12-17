import pytest
from django.urls import reverse
from rest_framework.exceptions import ValidationError

from accounts.models import User
from catalog.models import ClinicalBranchAssignment, InventoryBatch
from commerce.models import Order
from commerce.services import create_order
from operations.services import inspect_inventory_batch
from tests.test_api import add_cart, make_address

pytestmark = pytest.mark.django_db


def test_recall_traces_delivered_order_and_requires_followup_before_resolution(
    api_client, user, branch, medicine
):
    add_cart(user, branch, medicine, 1)
    order = create_order(customer=user, address=make_address(user))
    Order.objects.filter(pk=order.pk).update(status="DELIVERED")
    pharmacist = User.objects.create_user("recall@example.test", role=User.Role.PHARMACIST)
    batch = InventoryBatch.objects.get(medicine=medicine)
    data = {"batch": str(batch.pk), "reference": "QA-RECALL-1", "reason": "Synthetic batch hold"}
    api_client.force_authenticate(pharmacist)
    url = reverse("staff-recall-list")
    assert api_client.post(url, data).status_code == 404
    ClinicalBranchAssignment.objects.create(branch=branch, user=pharmacist)
    scopes = api_client.get(reverse("staff-recall-branches"))
    assert [str(row["id"]) for row in scopes.data] == [str(branch.pk)]
    batches = api_client.get(reverse("staff-recall-batches"), {"search": medicine.sku})
    assert [str(row["id"]) for row in batches.data["results"]] == [str(batch.pk)]
    response = api_client.post(url, data)
    assert response.status_code == 201
    pk = response.data["id"]
    assert api_client.post(url, data).data["id"] == pk
    batch.refresh_from_db()
    assert not batch.is_active and batch.quality_status == "QUARANTINED"
    with pytest.raises(ValidationError):
        inspect_inventory_batch(
            batch=batch, decision="APPROVED", actor=pharmacist, notes="Synthetic"
        )
    tasks = api_client.get(reverse("staff-recall-followups", args=[pk])).data["results"]
    assert [(str(t["order"]), t["initial_status"]) for t in tasks] == [(str(order.pk), "DELIVERED")]
    assert tasks[0]["order_number"] == order.order_number
    assert api_client.get(url + ("-" * 36) + "/").status_code == 404
    disposition = {"disposition": "Synthetic lot held for disposal"}
    close = reverse("staff-recall-resolve", args=[pk])
    assert api_client.post(close, disposition).status_code == 400
    complete = reverse("staff-recall-follow-up", args=[pk])
    followup = {"order": str(order.pk), "outcome": "Synthetic customer contacted"}
    assert api_client.post(complete, followup).status_code == 200
    assert api_client.post(complete, followup).status_code == 200
    assert api_client.post(close, disposition).status_code == 200
    assert api_client.post(close, disposition).status_code == 200
    batch.refresh_from_db()
    assert not batch.is_active and batch.available_quantity == 4
    order.refresh_from_db()
    assert order.status == "DELIVERED"


def test_pack_readiness_matches_available_stock_and_clinical_scope(api_client, branch, medicine):
    url = reverse("pack-readiness", args=[branch.pk])
    staff = User.objects.create_user("ops@example.test", role=User.Role.ADMIN)
    api_client.force_authenticate(staff)
    assert api_client.get(url).status_code == 403
    pharmacist = User.objects.create_user("clinical@example.test", role=User.Role.PHARMACIST)
    api_client.force_authenticate(pharmacist)
    assert api_client.get(url).status_code == 404
    ClinicalBranchAssignment.objects.create(branch=branch, user=pharmacist)
    row = api_client.get(url).data["results"][0]
    assert row["sku"] == medicine.sku and row["blockers"] == []
    assert "verify_image_rights" in row["checks"]
    InventoryBatch.objects.filter(medicine=medicine).update(quality_status="QUARANTINED")
    row = api_client.get(url).data["results"][0]
    assert "no_eligible_batch" in row["blockers"]


def test_profile_exposes_only_server_derived_pharmaceutical_capability(user):
    from django.contrib.auth.models import Permission

    from accounts.serializers import UserSerializer

    serializer = UserSerializer(user, data={"can_review_prescriptions": True}, partial=True)
    serializer.is_valid(raise_exception=True)
    assert not serializer.validated_data
    assert serializer.data["can_review_prescriptions"] is False
    actor = User.objects.create_superuser(email="office@example.test", password=None)
    assert UserSerializer(actor).data["can_review_prescriptions"] is False
    actor.user_permissions.add(Permission.objects.get(codename="exercise_pharmaceutical_authority"))
    assert UserSerializer(actor).data["can_review_prescriptions"] is True


def test_previously_allocated_orders_cannot_progress_after_recall(user, branch, medicine):
    from catalog.recalls import open_recall
    from commerce.services import transition_order_status

    actor = User.objects.create_user("assigned@example.test", role=User.Role.PHARMACIST)
    ClinicalBranchAssignment.objects.create(branch=branch, user=actor)
    add_cart(user, branch, medicine)
    order = create_order(customer=user, address=make_address(user))
    batch = medicine.batches.get()
    open_recall(actor=actor, batch_id=batch.pk, reference="hold", reason="Synthetic")
    with pytest.raises(ValidationError):
        transition_order_status(order=order, new_status="CONFIRMED", actor=actor)
    transition_order_status(order=order, new_status="CANCELLED", actor=actor)
    batch.refresh_from_db()
    assert not batch.is_active and batch.available_quantity == 5


def test_production_manual_pack_needs_exact_pharmacist_review(settings, medicine):
    from catalog.dispensing import confirmed_nonprescription, dispensing_status
    from catalog.dispensing_review import classify_workbook_pack, review_token

    settings.PRODUCTION = True
    actor = User.objects.create_user("manual@example.test", role=User.Role.PHARMACIST)
    medicine.sku = "SYNTHETIC-MANUAL-1"
    medicine.save()
    assert dispensing_status(medicine) == "unverified"
    assert not confirmed_nonprescription(type(medicine).objects.all()).exists()

    def review():
        return classify_workbook_pack(
            actor=actor,
            medicine_id=medicine.pk,
            classification="non_prescription",
            token=review_token(medicine),
            evidence="Synthetic test only",
        )

    with pytest.raises(ValidationError):
        review()
    medicine.pack_size = "QA fixture"
    medicine.save()
    medicine = review()
    assert dispensing_status(medicine) == "non_prescription"
    assert confirmed_nonprescription(type(medicine).objects.all()).get().pk == medicine.pk
    medicine.strength = "revised fixture"
    medicine.save()
    assert dispensing_status(medicine) == "unverified"
    assert not confirmed_nonprescription(type(medicine).objects.all()).exists()


def test_expiry_after_checkout_blocks_confirmation(user, branch, medicine):
    from datetime import timedelta

    from django.utils import timezone

    from commerce.services import transition_order_status
    from tests.test_phase4_checkout import grant_pack

    rx = grant_pack(user, medicine)
    add_cart(user, branch, medicine)
    user.carts.get().items.update(prescription=rx)
    order = create_order(customer=user, address=make_address(user))
    rx.expires_at = timezone.now() - timedelta(minutes=1)
    rx.save(update_fields=["expires_at"])
    actor = User.objects.create_user("reviewer@example.test", role=User.Role.PHARMACIST)
    with pytest.raises(ValidationError, match="renewed review"):
        transition_order_status(order=order, new_status="CONFIRMED", actor=actor)
    order.refresh_from_db()
    assert order.status == "PENDING"


def test_changed_pack_or_historical_approval_requires_fresh_review(user, medicine):
    from catalog.dispensing_review import classify_workbook_pack, review_token
    from prescriptions.services import validate_prescription_authorization
    from tests.test_phase4_checkout import grant_pack

    actor = User.objects.create_user("review-pack@example.test", role=User.Role.PHARMACIST)
    medicine.sku = "QA-EXACT"
    medicine.save()
    rx = grant_pack(user, medicine)
    params = {"prescription": rx, "customer": user, "medicine": medicine, "quantity": 1}
    validate_prescription_authorization(**params)
    medicine.strength = "changed synthetic fixture"
    medicine.save()
    params["medicine"] = classify_workbook_pack(
        actor=actor,
        medicine_id=medicine.pk,
        classification="prescription",
        token=review_token(medicine),
        evidence="QA",
    )
    with pytest.raises(ValidationError, match="exact pack"):
        validate_prescription_authorization(**params)
    rx.authorized_medicines.update(pack_fingerprint=None)
    with pytest.raises(ValidationError, match="exact pack"):
        validate_prescription_authorization(**params)


def test_pharmacist_may_not_review_own_prescription_or_confirm_own_order(user, branch, medicine):
    from rest_framework.exceptions import PermissionDenied

    from commerce.services import transition_order_status
    from prescriptions.services import transition_prescription
    from tests.test_phase4_checkout import grant_pack

    user.role = User.Role.PHARMACIST
    user.save()
    rx = grant_pack(user, medicine)
    with pytest.raises(PermissionDenied):
        transition_prescription(prescription=rx, actor=user, new_status="EXPIRED", action="expired")
    add_cart(user, branch, medicine).items.update(prescription=rx)
    order = create_order(customer=user, address=make_address(user))
    with pytest.raises(PermissionDenied):
        transition_order_status(order=order, actor=user, new_status="CONFIRMED")


def test_production_prescription_approval_requires_reviewers_current_snapshot(
    user, medicine, api_client, settings
):
    from datetime import timedelta

    from django.utils import timezone

    from catalog.dispensing_review import classify_workbook_pack, review_token
    from prescriptions.models import Prescription
    from prescriptions.services import transition_prescription

    settings.PRODUCTION = True
    medicine.sku = "QA-RX-BOUND"
    medicine.pack_size = "QA"
    medicine.save()
    actor = User.objects.create_user("clinical-qa@example.test", role=User.Role.PHARMACIST)
    medicine = classify_workbook_pack(
        actor=actor,
        medicine_id=medicine.pk,
        classification="prescription",
        token=review_token(medicine),
        evidence="QA",
    )
    rx = Prescription.objects.create(customer=user, size_bytes=0)
    transition_prescription(
        prescription=rx, actor=actor, new_status="UNDER_REVIEW", action="review_started"
    )
    api_client.force_authenticate(actor)
    url = f"/api/v1/staff/prescriptions/{rx.pk}/approve/"
    item = {"medicine_id": str(medicine.pk), "max_quantity": 1}
    payload = {
        "expires_at": (timezone.now() + timedelta(days=1)).isoformat(),
        "authorized_items": [item],
    }
    assert api_client.post(url, payload, format="json").status_code == 400
    item["review_token"] = "a" * 64
    assert api_client.post(url, payload, format="json").status_code == 400
    review = api_client.get(reverse("staff-medicine-dispensing-review", args=[medicine.pk]))
    item["review_token"] = review.data["review_token"]
    assert api_client.post(url, payload, format="json").status_code == 200
    assert rx.authorized_medicines.get().pack_fingerprint == item["review_token"]
