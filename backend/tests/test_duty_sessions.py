import pytest
from rest_framework_simplejwt.exceptions import AuthenticationFailed

from accounts.authority import protected_account
from accounts.mfa import validate_session
from accounts.models import User
from accounts.security_models import StaffFactor
from operations.models import DeliveryMembership


def test_workforce_duty_changes_invalidate_sessions_and_protect_account(user, branch):
    user.role = User.Role.STAFF
    user.save()
    factor = StaffFactor.objects.create(user=user, confirmed=True)
    version = str(factor.version)
    validate_session(user, version)
    assert not protected_account(user)
    membership = DeliveryMembership.objects.create(
        user=user, duty=DeliveryMembership.Duty.FINANCE, branch=branch
    )
    assert protected_account(user)
    with pytest.raises(AuthenticationFailed):
        validate_session(user, version)
    factor.refresh_from_db()
    version = str(factor.version)
    validate_session(user, version)
    membership.delete()
    assert not protected_account(user)
    with pytest.raises(AuthenticationFailed):
        validate_session(user, version)


def test_only_appointed_manager_assigns_clinical_branches_and_invalidates_sessions(user, branch):
    from types import SimpleNamespace

    from django.contrib import admin
    from django.contrib.auth.models import Permission

    from catalog.models import ClinicalBranchAssignment

    manager = User.objects.create_superuser(email="manager@example.test", password=None)
    user.role = User.Role.PHARMACIST
    user.save()
    factor = StaffFactor.objects.create(user=user, confirmed=True)
    screen = admin.site._registry[ClinicalBranchAssignment]
    request = SimpleNamespace(user=manager)
    assert not screen.has_add_permission(request)
    manager.user_permissions.add(Permission.objects.get(codename="manage_clinical_grants"))
    assert screen.has_add_permission(request)
    field = screen.formfield_for_foreignkey(
        ClinicalBranchAssignment._meta.get_field("user"), request
    )
    assert list(field.queryset) == [user]
    assignment = ClinicalBranchAssignment.objects.create(user=user, branch=branch)
    with pytest.raises(AuthenticationFailed):
        validate_session(user, factor.version)
    assert screen.has_delete_permission(request, assignment)
    assert not screen.has_change_permission(request, assignment)


def test_stale_batch_admin_edit_preserves_hold_and_allocation(medicine, user):
    from types import SimpleNamespace

    from django.contrib import admin

    from catalog.models import InventoryBatch

    lot = medicine.batches.get()
    InventoryBatch.objects.filter(pk=lot.pk).update(
        available_quantity=3, quality_status="QUARANTINED", is_active=False
    )
    lot.selling_price = 12
    form = SimpleNamespace(changed_data=["selling_price"])
    admin.site._registry[InventoryBatch].save_model(SimpleNamespace(user=user), lot, form, True)
    lot.refresh_from_db()
    assert lot.selling_price == 12 and lot.available_quantity == 3
    assert not lot.is_active and lot.quality_status == "QUARANTINED"


def test_stale_pack_update_preserves_pharmacist_decision(medicine, user):
    from types import SimpleNamespace

    from catalog.dispensing_review import classify_workbook_pack, review_token
    from catalog.serializers import StaffMedicineSerializer

    medicine.sku = "QA-LOCKED"
    medicine.save()
    user.role = User.Role.STAFF
    user.save()
    reviewer = User.objects.create_user(email="grant@example.test", role=User.Role.PHARMACIST)
    form = StaffMedicineSerializer(
        medicine,
        data={"status": "INACTIVE"},
        partial=True,
        context={"request": SimpleNamespace(user=user)},
    )
    form.is_valid(raise_exception=True)
    recorded = classify_workbook_pack(
        actor=reviewer,
        medicine_id=medicine.pk,
        classification="prescription",
        evidence="Fixture",
        token=review_token(medicine),
    )
    form.save()
    medicine.refresh_from_db()
    assert medicine.prescription_required and medicine.status == "INACTIVE"
    assert medicine.current_dispensing_review_id == recorded.current_dispensing_review_id
