from pathlib import Path

from django.conf import settings
from django.contrib import admin
from django.db import transaction
from django.http import FileResponse, Http404
from django.urls import path, reverse
from django.utils.html import format_html

from accounts.authority import appointed_grant_manager
from common.capabilities import has_pharmaceutical_authority, pharmaceutical_users
from operations.services import inspect_inventory_batch

from .models import (
    AutomaticPromotion,
    Category,
    ClinicalBranchAssignment,
    DosageForm,
    InventoryBatch,
    Manufacturer,
    Medicine,
    MedicineImage,
    MedicineImportJob,
    Pharmacy,
    PharmacyBranch,
    SupplierReview,
)


@admin.register(SupplierReview)
class SupplierReviewAdmin(admin.ModelAdmin):
    """A reviewer can inspect every proposal without promoting a draft."""

    list_display = ("sku", "name", "source_row", "disposition", "pack", "photo", "question")
    search_fields = ("sku", "name", "question", "medicine__sku")
    list_filter = (
        "scope",
        "created_draft",
        "disposition",
        ("archived_at", admin.EmptyFieldListFilter),
    )
    list_select_related = ("medicine",)
    list_per_page = 25
    actions = None
    fields = (
        "sku",
        "name",
        "source_row",
        "scope",
        "disposition",
        "question",
        "flags",
        "pack",
        "proposed_price",
        "photo",
        "medicine",
        "created_draft",
        "worksheet",
        "workbook_sha256",
        "manifest_sha256",
        "evidence",
        "archived_at",
    )
    readonly_fields = fields

    def has_add_permission(self, request):
        return False

    def has_change_permission(self, request, obj=None):
        return False

    def has_delete_permission(self, request, obj=None):
        return False

    def get_urls(self):
        return [
            path(
                "<uuid:pk>/photo/",
                self.admin_site.admin_view(self.review_photo),
                name="catalog_supplierreview_photo",
            ),
            *super().get_urls(),
        ]

    @admin.display(description="Proposed pack")
    def pack(self, obj):
        return " · ".join(
            str(obj.evidence.get(k) or "—") for k in ("strength", "form", "pack", "maker")
        )

    @admin.display(description="Proposed selling price (AFN)")
    def proposed_price(self, obj):
        return obj.evidence.get("source_price_afn") or "Unspecified"

    @admin.display(description="Supplier photo")
    def photo(self, obj):
        if not obj.evidence.get("photo_path"):
            return "No confirmed match"
        url = reverse("admin:catalog_supplierreview_photo", args=[obj.pk])
        return format_html('<a href="{}"><img src="{}" width="86" alt="{}"></a>', url, url, obj.sku)

    def review_photo(self, request, pk):
        from .supplier import sha

        obj = self.get_object(request, str(pk))
        if not obj or not self.has_view_permission(request, obj) or obj.archived_at:
            raise Http404
        root = Path(settings.MEDIA_ROOT).resolve()
        target = (root / (obj.evidence.get("photo_path") or "")).resolve()
        if (
            not target.is_relative_to(root / "photos")
            or not target.is_file()
            or sha(target) != obj.evidence.get("photo_sha256")
        ):
            raise Http404
        return FileResponse(target.open("rb"))


@admin.register(AutomaticPromotion)
class AutomaticPromotionAdmin(admin.ModelAdmin):
    list_display = (
        "name",
        "medicine",
        "branch",
        "channel",
        "percent_off",
        "fixed_off",
        "enabled",
        "starts_at",
        "ends_at",
        "is_development_test",
    )
    list_filter = ("enabled", "channel", "branch", "is_development_test")
    search_fields = ("name", "medicine__sku", "medicine__brand_name")
    autocomplete_fields = ("medicine", "branch")
    readonly_fields = ("is_development_test", "development_tag", "created_at", "updated_at")

    def _administrator(self, request):
        return bool(
            request.user.is_active
            and request.user.is_staff
            and (request.user.is_superuser or request.user.role == "ADMIN")
        )

    def has_module_permission(self, request):
        return self._administrator(request)

    def has_view_permission(self, request, obj=None):
        return self._administrator(request)

    def has_add_permission(self, request):
        return self._administrator(request)

    def has_change_permission(self, request, obj=None):
        return self._administrator(request)

    def has_delete_permission(self, request, obj=None):
        return self._administrator(request)

    def delete_queryset(self, request, queryset):
        # Preserve the SKU mutex even for Django Admin's bulk delete action.
        for promotion in queryset.order_by("medicine_id", "pk"):
            promotion.delete()


@admin.register(MedicineImportJob)
class MedicineImportJobAdmin(admin.ModelAdmin):
    list_display = ("original_filename", "mode", "status", "uploaded_by", "created_at")
    list_filter = ("mode", "status")
    search_fields = ("original_filename", "uploaded_by__email")
    readonly_fields = (
        "uploaded_by",
        "original_filename",
        "mode",
        "status",
        "normalized_payload",
        "validation_report",
        "result_report",
        "confirmed_at",
        "created_at",
        "updated_at",
    )

    def has_add_permission(self, request):
        return False

    def has_delete_permission(self, request, obj=None):
        return False


class MedicineImageInline(admin.TabularInline):
    model = MedicineImage
    extra = 0
    fields = ("image", "image_preview", "alt_text", "is_primary")
    readonly_fields = ("image_preview",)

    @admin.display(description="Preview")
    def image_preview(self, obj):
        if not obj or not obj.image:
            return "No image"
        return format_html(
            '<img src="{}" alt="" style="max-height:80px;max-width:120px;object-fit:contain">',
            obj.image.url,
        )


@admin.register(Medicine)
class MedicineAdmin(admin.ModelAdmin):
    list_display = (
        "sku",
        "brand_name",
        "strength",
        "family_code",
        "shopper_category",
        "category",
        "manufacturer",
        "status",
    )
    list_filter = (
        "status",
        "shopper_category",
        "category",
        "manufacturer",
        "prescription_required",
    )
    search_fields = (
        "sku",
        "brand_name",
        "brand_name_dari",
        "brand_name_pashto",
        "generic_name",
        "generic_name_dari",
        "generic_name_pashto",
        "family_code",
        "barcode",
    )
    autocomplete_fields = ("category", "manufacturer", "dosage_form")
    inlines = (MedicineImageInline,)
    readonly_fields = ("current_dispensing_review", "source_inventory")

    def save_model(self, request, obj, form, change):
        if not change:
            return super().save_model(request, obj, form, change)
        blocked = {"current_dispensing_review", "source_inventory"}
        if not has_pharmaceutical_authority(request.user):
            blocked.add("prescription_required")
        _save_changed_fields(obj, form, blocked)

    def has_add_permission(self, request):
        return has_pharmaceutical_authority(request.user) and super().has_add_permission(request)

    def get_readonly_fields(self, request, obj=None):
        fields = super().get_readonly_fields(request, obj)
        if not has_pharmaceutical_authority(request.user):
            return (*fields, "prescription_required")
        return fields


@admin.register(MedicineImage)
class MedicineImageAdmin(admin.ModelAdmin):
    list_display = ("image_preview", "medicine", "is_primary", "alt_text", "updated_at")
    list_filter = ("is_primary",)
    search_fields = ("medicine__sku", "medicine__brand_name", "alt_text")
    autocomplete_fields = ("medicine",)
    readonly_fields = ("image_preview", "created_at", "updated_at")

    @admin.display(description="Preview")
    def image_preview(self, obj):
        if not obj or not obj.image:
            return "No image"
        return format_html(
            '<img src="{}" alt="" style="max-height:70px;max-width:100px;object-fit:contain">',
            obj.image.url,
        )


@admin.action(description="Approve selected batches after inspection")
def approve_inventory_batches(modeladmin, request, queryset):
    updated = 0
    for batch in queryset:
        inspect_inventory_batch(
            batch=batch,
            decision=InventoryBatch.QualityStatus.APPROVED,
            actor=request.user,
            notes="Approved through Django Admin bulk inspection",
        )
        updated += 1
    modeladmin.message_user(request, f"Approved {updated} inventory batch(es).")


@admin.action(description="Quarantine selected batches")
def quarantine_inventory_batches(modeladmin, request, queryset):
    updated = 0
    for batch in queryset:
        inspect_inventory_batch(
            batch=batch,
            decision=InventoryBatch.QualityStatus.QUARANTINED,
            actor=request.user,
            notes="Quarantined through Django Admin bulk inspection",
        )
        updated += 1
    modeladmin.message_user(request, f"Quarantined {updated} inventory batch(es).")


@admin.register(InventoryBatch)
class InventoryBatchAdmin(admin.ModelAdmin):
    list_display = (
        "batch_number",
        "medicine",
        "branch",
        "storage_location",
        "expiry_date",
        "available_quantity",
        "selling_price",
        "quality_status",
        "is_active",
    )
    list_filter = ("is_active", "quality_status", "expiry_date", "branch")
    search_fields = ("batch_number", "medicine__brand_name", "medicine__sku")
    autocomplete_fields = ("medicine", "branch", "storage_location")
    readonly_fields = (
        "available_quantity",
        "inspected_by",
        "inspected_at",
        "verified_by",
        "verified_at",
        "created_at",
        "updated_at",
    )
    readonly_fields += (
        "inspection_notes",
        "quality_status",
        "is_active",
        "medicine",
        "branch",
        "batch_number",
        "expiry_date",
    )
    actions = (approve_inventory_batches, quarantine_inventory_batches)

    def save_model(self, request, obj, form, change):
        _save_changed_fields(obj, form, set(self.readonly_fields) | {"inspection_notes"})

    def get_actions(self, request):
        actions = super().get_actions(request)
        if not has_pharmaceutical_authority(request.user):
            actions.pop("approve_inventory_batches", None)
        return actions

    def has_add_permission(self, request):
        return False

    def has_delete_permission(self, request, obj=None):
        return False


@admin.register(Pharmacy)
class PharmacyAdmin(admin.ModelAdmin):
    search_fields = ("name", "legal_name", "license_number")


@admin.register(PharmacyBranch)
class PharmacyBranchAdmin(admin.ModelAdmin):
    search_fields = ("name", "pharmacy__name", "address_text")


@admin.register(Category)
class CategoryAdmin(admin.ModelAdmin):
    search_fields = ("name", "name_dari", "name_pashto", "slug")


@admin.register(Manufacturer)
class ManufacturerAdmin(admin.ModelAdmin):
    list_display = ("name", "name_dari", "country_code", "display_order", "status")
    list_filter = ("status", "country_code")
    search_fields = ("name", "name_dari", "name_pashto", "country_code")
    ordering = ("display_order", "name")


@admin.register(DosageForm)
class DosageFormAdmin(admin.ModelAdmin):
    search_fields = ("code", "name", "name_dari", "name_pashto")


@transaction.atomic
def _save_changed_fields(obj, form, blocked):
    # A ModelForm carries a potentially stale copy of every model field.
    fresh = type(obj).objects.select_for_update().get(pk=obj.pk)
    fields = {f.name for f in fresh._meta.concrete_fields if f.editable and not f.primary_key}
    changed = fields.intersection(form.changed_data) - blocked
    for name in changed:
        setattr(fresh, name, getattr(obj, name))
    if changed:
        fresh.full_clean()
        fresh.save(update_fields=(*changed, "updated_at"))
    obj.refresh_from_db()


@admin.register(ClinicalBranchAssignment)
class ClinicalBranchAssignmentAdmin(admin.ModelAdmin):
    fields = ("user", "branch")
    list_display = ("user", "branch")
    actions = None

    def has_module_permission(self, request):
        return self.has_view_permission(request)

    def has_view_permission(self, request, obj=None):
        return bool(request.user.is_staff and appointed_grant_manager(request.user))

    def has_add_permission(self, request):
        return self.has_view_permission(request)

    def has_change_permission(self, request, obj=None):
        return False

    def has_delete_permission(self, request, obj=None):
        return self.has_view_permission(request) and (obj is None or obj.user_id != request.user.pk)

    def formfield_for_foreignkey(self, db_field, request, **kwargs):
        if db_field.name == "user":
            kwargs["queryset"] = pharmaceutical_users().exclude(pk=request.user.pk)
        if db_field.name == "branch":
            kwargs["queryset"] = PharmacyBranch.objects.filter(status=PharmacyBranch.Status.ACTIVE)
        return super().formfield_for_foreignkey(db_field, request, **kwargs)
