import pytest
from django.contrib.admin.sites import AdminSite
from django.test import RequestFactory

from accounts.models import User
from catalog.admin import InventoryBatchAdmin, quarantine_inventory_batches
from catalog.models import InventoryBatch
from operations.admin import (
    InventoryTransactionAdmin,
    PurchaseOrderAdmin,
    ReturnRequestAdmin,
    SupplierAdmin,
)
from operations.models import (
    InventoryQualityInspection,
    InventoryTransaction,
    PurchaseOrder,
    ReturnRequest,
    Supplier,
)


@pytest.fixture
def admin_request(db):
    user = User.objects.create_superuser(
        email="admin-operations@example.test",
        password="Strong-Test-Password-123!",
    )
    request = RequestFactory().get("/admin/")
    request.user = user
    return request


@pytest.mark.django_db
def test_audit_models_and_workflow_records_cannot_be_added_or_deleted_in_admin(
    admin_request,
):
    site = AdminSite()
    assert (
        InventoryTransactionAdmin(InventoryTransaction, site).has_add_permission(admin_request)
        is False
    )
    assert (
        InventoryTransactionAdmin(InventoryTransaction, site).has_delete_permission(admin_request)
        is False
    )
    assert PurchaseOrderAdmin(PurchaseOrder, site).has_add_permission(admin_request) is False
    assert PurchaseOrderAdmin(PurchaseOrder, site).has_delete_permission(admin_request) is False
    assert ReturnRequestAdmin(ReturnRequest, site).has_add_permission(admin_request) is False
    assert ReturnRequestAdmin(ReturnRequest, site).has_delete_permission(admin_request) is False
    assert SupplierAdmin(Supplier, site).has_delete_permission(admin_request) is False


@pytest.mark.django_db
def test_inventory_admin_quarantine_uses_audited_inspection_service(
    admin_request,
    medicine,
    monkeypatch,
):
    batch = medicine.batches.get()
    model_admin = InventoryBatchAdmin(InventoryBatch, AdminSite())
    monkeypatch.setattr(model_admin, "message_user", lambda *args, **kwargs: None)
    quarantine_inventory_batches(
        model_admin,
        admin_request,
        InventoryBatch.objects.filter(pk=batch.pk),
    )
    batch.refresh_from_db()
    assert batch.quality_status == InventoryBatch.QualityStatus.QUARANTINED
    assert batch.is_active is False
    assert InventoryQualityInspection.objects.filter(
        batch=batch,
        inspected_by=admin_request.user,
        to_status=InventoryBatch.QualityStatus.QUARANTINED,
    ).exists()


@pytest.mark.django_db
def test_admin_cannot_rewrite_orders_or_allocations(admin_request):
    from commerce.admin import OrderAdmin, OrderItemAllocationAdmin
    from commerce.models import Order, OrderItemAllocation

    site = AdminSite()
    for model_admin in [
        OrderAdmin(Order, site),
        OrderItemAllocationAdmin(OrderItemAllocation, site),
    ]:
        assert model_admin.has_view_permission(admin_request)
        assert not model_admin.has_change_permission(admin_request)
        assert not model_admin.has_add_permission(admin_request)
        assert not model_admin.has_delete_permission(admin_request)


@pytest.mark.django_db
@pytest.mark.parametrize("role", (User.Role.COURIER, User.Role.CUSTOMER))
def test_staff_flag_cannot_override_non_operations_role(role, api_client):
    actor = User.objects.create_user(
        email="misconfigured@example.test", role=role, is_staff=True, is_superuser=True
    )
    api_client.force_authenticate(actor)
    for path in ("operations/suppliers/", "staff/orders/", "staff/medicines/"):
        assert api_client.get("/api/v1/" + path).status_code == 403


@pytest.mark.django_db
def test_only_appointed_administrator_can_grant_branch_duties(admin_request, branch, user):
    from django.contrib.auth.models import Permission

    from operations.admin import BranchDutyAdmin
    from operations.models import DeliveryMembership

    admin = BranchDutyAdmin(DeliveryMembership, AdminSite())
    actor = admin_request.user
    assert not admin.has_add_permission(admin_request)
    assert not admin.has_delete_permission(admin_request)
    actor.user_permissions.add(Permission.objects.get(codename="add_deliverymembership"))
    assert admin.has_add_permission(admin_request)
    assert not admin.has_delete_permission(admin_request)
    staff = User.objects.create_user(email="assigned@example.test", role=User.Role.STAFF)
    courier = User.objects.create_user(email="courier@example.test", role=User.Role.COURIER)
    form_class = admin.get_form(admin_request)
    for person, duty in (
        (actor, "FINANCE"),
        (staff, "COURIER"),
        (courier, "DISPATCH"),
        (user, "FINANCE"),
    ):
        assert not form_class({"user": person.pk, "branch": branch.pk, "duty": duty}).is_valid()
    form = form_class({"user": staff.pk, "branch": branch.pk, "duty": "FINANCE"})
    assert form.is_valid()
    record = form.save()
    assert not record.available and not admin.has_change_permission(admin_request, record)
    assert not admin.has_delete_permission(admin_request, record)
    actor.user_permissions.add(Permission.objects.get(codename="delete_deliverymembership"))
    assert admin.has_delete_permission(admin_request, record)
    assert not admin.has_delete_permission(
        admin_request, DeliveryMembership(user=actor, branch=branch, duty="DISPATCH")
    )
