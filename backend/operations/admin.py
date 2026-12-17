from django import forms
from django.contrib import admin, messages
from rest_framework.exceptions import ValidationError

from accounts.models import User

from .models import (
    DeliveryMembership,
    InventoryQualityInspection,
    InventoryTransaction,
    PilotPolicy,
    PurchaseOrder,
    PurchaseOrderItem,
    PurchaseOrderStatusHistory,
    ReturnItem,
    ReturnRequest,
    ReturnStatusHistory,
    StorageLocation,
    Supplier,
    Warehouse,
)
from .permissions import is_operations_staff
from .services import approve_return_request, reject_return_request, transition_purchase_order


class PilotForm(forms.ModelForm):
    def __init__(self, *args, **kwargs):
        from django.conf import settings

        super().__init__(*args, **kwargs)
        if "fee" in self.fields and settings.PILOT_ADMIN_FEE:
            self.fields[
                "fee"
            ].help_text = "Standard fee in AFN. A change requires customers to confirm a new quote."

    class Meta:
        model = PilotPolicy
        fields = (
            "branch",
            "suspended",
            "latitude",
            "longitude",
            "radius_m",
            "opens",
            "closes",
            "holidays",
            "fee",
            "minimum",
            "maximum",
            "courier_limit",
            "packs",
            "support_owner",
            "support_phone",
            "escalation_phone",
            "messages",
        )

    def clean_packs(self):
        selected = self.cleaned_data["packs"]
        if not 10 <= selected.count() <= 15:
            raise forms.ValidationError("Select 10 to 15 exact packs.")
        return selected


@admin.register(PilotPolicy)
class PilotPolicyAdmin(admin.ModelAdmin):
    form = PilotForm
    list_display = ("branch", "suspended", "radius_m", "opens", "closes", "courier_limit")
    filter_horizontal = ("packs",)

    def has_delete_permission(self, request, obj=None):
        return False

    def get_queryset(self, request):
        qs = super().get_queryset(request)
        if request.user.is_superuser:
            return qs
        return qs.filter(
            branch_id__in=DeliveryMembership.objects.filter(
                user=request.user, duty="DISPATCH"
            ).values("branch_id")
        )

    def formfield_for_foreignkey(self, db_field, request, **kwargs):
        if db_field.name == "branch" and not request.user.is_superuser:
            kwargs["queryset"] = db_field.remote_field.model.objects.filter(
                pk__in=DeliveryMembership.objects.filter(user=request.user, duty="DISPATCH").values(
                    "branch_id"
                )
            )
        if db_field.name == "support_owner":
            from common.capabilities import pharmaceutical_users

            kwargs["queryset"] = pharmaceutical_users()
        return super().formfield_for_foreignkey(db_field, request, **kwargs)


class OperationsAdminPermissionMixin:
    def has_module_permission(self, request):
        return is_operations_staff(request.user) and super().has_module_permission(request)

    def has_view_permission(self, request, obj=None):
        return is_operations_staff(request.user) and super().has_view_permission(
            request,
            obj,
        )

    def has_add_permission(self, request):
        return is_operations_staff(request.user) and super().has_add_permission(request)

    def has_change_permission(self, request, obj=None):
        return is_operations_staff(request.user) and super().has_change_permission(
            request,
            obj,
        )

    def has_delete_permission(self, request, obj=None):
        return is_operations_staff(request.user) and super().has_delete_permission(
            request,
            obj,
        )


@admin.action(description="Activate selected suppliers")
def activate_suppliers(modeladmin, request, queryset):
    updated = queryset.update(is_active=True)
    modeladmin.message_user(
        request,
        f"Activated {updated} supplier(s).",
        messages.SUCCESS,
    )


@admin.action(description="Deactivate selected suppliers")
def deactivate_suppliers(modeladmin, request, queryset):
    updated = queryset.update(is_active=False)
    modeladmin.message_user(
        request,
        f"Deactivated {updated} supplier(s).",
        messages.SUCCESS,
    )


@admin.action(description="Verify selected licensed suppliers")
def verify_suppliers(modeladmin, request, queryset):
    eligible = queryset.exclude(pharmacy_license_number="")
    updated = eligible.update(is_verified=True)
    skipped = queryset.count() - updated
    level = messages.WARNING if skipped else messages.SUCCESS
    modeladmin.message_user(
        request,
        f"Verified {updated} supplier(s); skipped {skipped} without a license number.",
        level,
    )


@admin.register(Supplier)
class SupplierAdmin(OperationsAdminPermissionMixin, admin.ModelAdmin):
    list_display = (
        "code",
        "company_name",
        "contact_name",
        "primary_phone",
        "rating",
        "is_verified",
        "is_active",
    )
    list_filter = ("is_active", "is_verified", "rating", "payment_terms_days")
    search_fields = (
        "code",
        "company_name",
        "contact_name",
        "email",
        "primary_phone",
        "pharmacy_license_number",
    )
    readonly_fields = ("created_at", "updated_at")
    actions = (activate_suppliers, deactivate_suppliers, verify_suppliers)
    fieldsets = (
        (
            "Identity",
            {
                "fields": (
                    "code",
                    "company_name",
                    "contact_name",
                    "is_active",
                    "is_verified",
                    "rating",
                )
            },
        ),
        (
            "Contact",
            {
                "fields": (
                    "email",
                    "primary_phone",
                    "secondary_phone",
                    "address",
                )
            },
        ),
        (
            "Licensing and payment terms",
            {
                "fields": (
                    "pharmacy_license_number",
                    "pharmacy_license_expires_on",
                    "payment_terms_days",
                    "payment_terms_notes",
                )
            },
        ),
        ("Audit", {"fields": ("created_at", "updated_at")}),
    )

    def has_delete_permission(self, request, obj=None):
        return False


class PurchaseOrderItemInline(admin.TabularInline):
    model = PurchaseOrderItem
    extra = 0
    autocomplete_fields = ("medicine",)
    readonly_fields = (
        "medicine",
        "quantity_ordered",
        "quantity_received",
        "unit_cost",
        "line_total",
        "created_at",
        "updated_at",
    )

    def has_add_permission(self, request, obj=None):
        return False

    def has_delete_permission(self, request, obj=None):
        return False


class PurchaseOrderStatusHistoryInline(admin.TabularInline):
    model = PurchaseOrderStatusHistory
    extra = 0
    can_delete = False
    readonly_fields = (
        "from_status",
        "to_status",
        "changed_by",
        "note",
        "created_at",
    )

    def has_add_permission(self, request, obj=None):
        return False


@admin.action(description="Submit selected draft purchase orders")
def submit_purchase_orders(modeladmin, request, queryset):
    updated = 0
    for purchase_order in queryset:
        if purchase_order.status == PurchaseOrder.Status.DRAFT:
            transition_purchase_order(
                purchase_order=purchase_order,
                new_status=PurchaseOrder.Status.SUBMITTED,
                actor=request.user,
                note="Submitted in Django Admin",
            )
            updated += 1
    modeladmin.message_user(request, f"Submitted {updated} purchase order(s).")


@admin.action(description="Approve selected submitted purchase orders")
def approve_purchase_orders(modeladmin, request, queryset):
    updated = 0
    for purchase_order in queryset:
        if purchase_order.status == PurchaseOrder.Status.SUBMITTED:
            try:
                transition_purchase_order(
                    purchase_order=purchase_order,
                    new_status=PurchaseOrder.Status.APPROVED,
                    actor=request.user,
                    note="Approved in Django Admin",
                )
            except ValidationError:
                modeladmin.message_user(
                    request, "Review the order and supplier before approval.", messages.ERROR
                )
                continue
            updated += 1
    modeladmin.message_user(request, f"Approved {updated} purchase order(s).")


@admin.register(PurchaseOrder)
class PurchaseOrderAdmin(OperationsAdminPermissionMixin, admin.ModelAdmin):
    list_display = (
        "purchase_order_number",
        "supplier",
        "branch",
        "status",
        "payment_status",
        "expected_delivery_on",
        "net_total",
    )
    list_filter = (
        "status",
        "payment_status",
        "branch",
        "supplier",
        "expected_delivery_on",
    )
    search_fields = (
        "purchase_order_number",
        "invoice_number",
        "supplier__code",
        "supplier__company_name",
        "ordered_by__email",
    )
    autocomplete_fields = ("supplier", "branch", "ordered_by")
    readonly_fields = (
        "purchase_order_number",
        "approved_by",
        "received_by",
        "status",
        "subtotal",
        "net_total",
        "received_delivery_on",
        "submitted_at",
        "approved_at",
        "created_at",
        "updated_at",
    )

    # The portal updates purchase details under a row lock and records payment history.
    # Generic form saves would bypass both checks.
    def has_change_permission(self, request, obj=None):
        return False

    def get_actions(self, request):
        if not request.user.has_perm("operations.change_purchaseorder"):
            return {}
        return super().get_actions(request)

    actions = (submit_purchase_orders, approve_purchase_orders)
    inlines = (PurchaseOrderItemInline, PurchaseOrderStatusHistoryInline)

    def has_add_permission(self, request):
        return False

    def has_delete_permission(self, request, obj=None):
        return False


@admin.register(Warehouse)
class WarehouseAdmin(OperationsAdminPermissionMixin, admin.ModelAdmin):
    list_display = ("code", "name", "branch", "is_active", "updated_at")
    list_filter = ("is_active", "branch")
    search_fields = ("code", "name", "branch__name", "address")
    autocomplete_fields = ("branch",)

    def has_delete_permission(self, request, obj=None):
        return False


@admin.register(StorageLocation)
class StorageLocationAdmin(OperationsAdminPermissionMixin, admin.ModelAdmin):
    list_display = (
        "code",
        "warehouse",
        "rack",
        "shelf",
        "temperature_zone",
        "is_active",
    )
    list_filter = ("is_active", "warehouse", "temperature_zone")
    search_fields = ("code", "name", "rack", "shelf", "warehouse__code")
    autocomplete_fields = ("warehouse",)

    def has_delete_permission(self, request, obj=None):
        return False


@admin.register(InventoryTransaction)
class InventoryTransactionAdmin(OperationsAdminPermissionMixin, admin.ModelAdmin):
    list_display = (
        "created_at",
        "transaction_type",
        "direction",
        "batch",
        "quantity",
        "previous_quantity",
        "resulting_quantity",
        "performed_by",
    )
    list_filter = ("transaction_type", "direction", "created_at")
    search_fields = (
        "batch__batch_number",
        "batch__medicine__sku",
        "batch__medicine__brand_name",
        "reference",
        "performed_by__email",
    )
    readonly_fields = (
        "id",
        "batch",
        "transaction_type",
        "direction",
        "quantity",
        "previous_quantity",
        "resulting_quantity",
        "unit_cost",
        "purchase_order",
        "order",
        "reference",
        "performed_by",
        "verified_by",
        "notes",
        "created_at",
    )

    def has_add_permission(self, request):
        return False

    def has_delete_permission(self, request, obj=None):
        return False


@admin.register(InventoryQualityInspection)
class InventoryQualityInspectionAdmin(OperationsAdminPermissionMixin, admin.ModelAdmin):
    list_display = ("created_at", "batch", "from_status", "to_status", "inspected_by")
    list_filter = ("from_status", "to_status", "created_at")
    search_fields = (
        "batch__batch_number",
        "batch__medicine__sku",
        "batch__medicine__brand_name",
        "inspected_by__email",
    )
    readonly_fields = (
        "id",
        "batch",
        "from_status",
        "to_status",
        "inspected_by",
        "notes",
        "created_at",
    )

    def has_add_permission(self, request):
        return False

    def has_delete_permission(self, request, obj=None):
        return False


class ReturnItemInline(admin.TabularInline):
    model = ReturnItem
    extra = 0
    can_delete = False
    readonly_fields = (
        "order_item",
        "quantity_requested",
        "quantity_approved",
        "quantity_received",
        "condition",
        "restock_eligible",
        "verification_notes",
        "created_at",
        "updated_at",
    )

    def has_add_permission(self, request, obj=None):
        return False


class ReturnStatusHistoryInline(admin.TabularInline):
    model = ReturnStatusHistory
    extra = 0
    can_delete = False
    readonly_fields = (
        "from_status",
        "to_status",
        "changed_by",
        "note",
        "created_at",
    )

    def has_add_permission(self, request, obj=None):
        return False


@admin.action(description="Approve all requested quantities")
def approve_returns(modeladmin, request, queryset):
    updated = 0
    for return_request in queryset.filter(status=ReturnRequest.Status.REQUESTED):
        approve_return_request(
            return_request=return_request,
            approved_items=[
                {
                    "return_item": item,
                    "quantity_approved": item.quantity_requested,
                }
                for item in return_request.items.all()
            ],
            actor=request.user,
            note="All requested quantities approved in Django Admin",
        )
        updated += 1
    modeladmin.message_user(request, f"Approved {updated} return request(s).")


@admin.action(description="Reject selected requested returns")
def reject_returns(modeladmin, request, queryset):
    updated = 0
    for return_request in queryset.filter(status=ReturnRequest.Status.REQUESTED):
        reject_return_request(
            return_request=return_request,
            actor=request.user,
            note="Rejected in Django Admin",
        )
        updated += 1
    modeladmin.message_user(request, f"Rejected {updated} return request(s).")


@admin.register(ReturnRequest)
class ReturnRequestAdmin(OperationsAdminPermissionMixin, admin.ModelAdmin):
    list_display = (
        "return_number",
        "order",
        "customer",
        "status",
        "pickup_status",
        "refund_status",
        "approved_refund_amount",
        "created_at",
    )
    list_filter = (
        "status",
        "pickup_status",
        "refund_status",
        "created_at",
    )
    search_fields = (
        "return_number",
        "order__order_number",
        "customer__email",
        "customer__phone",
        "reason",
        "refund_reference",
    )
    readonly_fields = (
        "return_number",
        "order",
        "customer",
        "reason",
        "customer_notes",
        "status",
        "pickup_status",
        "pickup_scheduled_at",
        "refund_status",
        "currency_code",
        "requested_refund_amount",
        "approved_refund_amount",
        "refund_reference",
        "approved_by",
        "received_by",
        "verified_by",
        "refund_processed_by",
        "approved_at",
        "received_at",
        "verified_at",
        "refunded_at",
        "created_at",
        "updated_at",
    )

    def save_model(self, request, obj, form, change):
        # Workflow state and payment evidence belong to the locked service actions.
        if change and "admin_notes" in form.changed_data:
            obj.save(update_fields=("admin_notes", "updated_at"))
        obj.refresh_from_db()

    actions = (approve_returns, reject_returns)
    inlines = (ReturnItemInline, ReturnStatusHistoryInline)

    def has_add_permission(self, request):
        return False

    def has_delete_permission(self, request, obj=None):
        return False


class BranchDutyForm(forms.ModelForm):
    class Meta:
        model = DeliveryMembership
        fields = ("branch", "user", "duty")

    def __init__(self, *args, operator, **kwargs):
        super().__init__(*args, **kwargs)
        if "user" not in self.fields:
            return
        self.fields["user"].queryset = User.objects.filter(
            is_active=True,
            role__in=(User.Role.COURIER, User.Role.ADMIN, User.Role.STAFF, User.Role.PHARMACIST),
        ).exclude(pk=operator.pk)

    def clean(self):
        values = super().clean()
        actor, duty = values.get("user"), values.get("duty")
        if actor and duty:
            if duty == DeliveryMembership.Duty.COURIER:
                if actor.role != User.Role.COURIER or actor.is_staff or actor.is_superuser:
                    self.add_error("user", "Courier duty requires a dedicated courier account.")
            elif not is_operations_staff(actor):
                self.add_error("user", "Select an active pharmacy operator.")
        return values


@admin.register(DeliveryMembership)
class BranchDutyAdmin(admin.ModelAdmin):
    """Require an appointed administrator. Django records each add and revoke."""

    form = BranchDutyForm
    list_display = ("branch", "user", "duty", "available")
    fields = ("branch", "user", "duty")
    list_filter = ("duty", "branch")
    search_fields = ("user__email",)
    actions = None

    def _appointed(self, request, action):
        actor = request.user
        return (
            actor.is_active
            and actor.is_staff
            and actor.role == User.Role.ADMIN
            and actor.user_permissions.filter(
                content_type__app_label="operations",
                content_type__model="deliverymembership",
                codename=f"{action}_deliverymembership",
            ).exists()
        )

    def has_module_permission(self, request):
        return self.has_view_permission(request)

    def has_view_permission(self, request, obj=None):
        return self._appointed(request, "add") or self._appointed(request, "delete")

    def has_add_permission(self, request):
        return self._appointed(request, "add")

    def has_change_permission(self, request, obj=None):
        return False

    def has_delete_permission(self, request, obj=None):
        return (obj is None or request.user.pk != obj.user_id) and self._appointed(
            request, "delete"
        )

    def get_form(self, request, obj=None, **kwargs):
        base = super().get_form(request, obj, **kwargs)

        class ScopedForm(base):
            def __init__(self, *args, **options):
                super().__init__(*args, operator=request.user, **options)

        return ScopedForm
