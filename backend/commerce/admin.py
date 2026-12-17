from django.contrib import admin

from .models import (
    Cart,
    CartItem,
    CustomerAddress,
    Order,
    OrderItem,
    OrderItemAllocation,
    OrderStatusHistory,
)


class OrderItemInline(admin.TabularInline):
    model = OrderItem
    extra = 0
    can_delete = False
    readonly_fields = (
        "medicine",
        "medicine_name",
        "strength",
        "dosage_form",
        "quantity",
        "unit_price",
        "line_total",
    )


class StatusHistoryInline(admin.TabularInline):
    model = OrderStatusHistory
    extra = 0
    can_delete = False
    readonly_fields = ("from_status", "to_status", "changed_by", "note", "created_at")


@admin.register(Order)
class OrderAdmin(admin.ModelAdmin):
    list_display = ("order_number", "customer", "status", "grand_total", "placed_at")
    list_filter = ("status", "payment_status", "placed_at")
    search_fields = ("order_number", "customer__email", "delivery_address")
    readonly_fields = (
        "order_number",
        "customer",
        "branch",
        "payment_method",
        "payment_status",
        "currency_code",
        "subtotal",
        "delivery_fee",
        "discount_total",
        "grand_total",
        "delivery_address",
        "placed_at",
        "created_at",
        "updated_at",
    )
    inlines = (OrderItemInline, StatusHistoryInline)

    # Customer snapshots, allocations, payment and custody transitions are
    # exposed through audited services only. Generic admin saves could race
    # payments and overwrite the row with stale state.
    def has_add_permission(self, request):
        return False

    def has_change_permission(self, request, obj=None):
        return False

    def has_delete_permission(self, request, obj=None):
        return False


@admin.register(CustomerAddress)
class CustomerAddressAdmin(admin.ModelAdmin):
    list_display = ("user", "label", "city", "province", "is_default")
    search_fields = ("user__email", "recipient_name", "recipient_phone", "city")


admin.site.register(Cart)
admin.site.register(CartItem)


@admin.register(OrderItemAllocation)
class OrderItemAllocationAdmin(admin.ModelAdmin):
    def has_add_permission(self, request):
        return False

    def has_change_permission(self, request, obj=None):
        return False

    def has_delete_permission(self, request, obj=None):
        return False
