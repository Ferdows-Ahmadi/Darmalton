from django.conf import settings
from django.contrib import admin
from django.contrib.auth.admin import GroupAdmin, UserAdmin
from django.contrib.auth.models import Group
from django.core.exceptions import PermissionDenied
from django.db import transaction

from .authority import appointed_grant_manager
from .models import AccountDeletionRequest, CustomerProfile, SocialIdentity, User
from .security_models import SecurityEvent

if settings.PRODUCTION:
    from .admin_security import StaffAdminForm

    admin.site.login_form = StaffAdminForm
    admin.site.login_template = "accounts/staff_admin_login.html"


class ControlledGroupAdmin(GroupAdmin):
    def has_add_permission(self, request):
        return appointed_grant_manager(request.user) and super().has_add_permission(request)

    def has_change_permission(self, request, obj=None):
        return appointed_grant_manager(request.user) and super().has_change_permission(request, obj)

    def has_delete_permission(self, request, obj=None):
        return appointed_grant_manager(request.user) and super().has_delete_permission(request, obj)


admin.site.unregister(Group)
admin.site.register(Group, ControlledGroupAdmin)


class SocialIdentityInline(admin.TabularInline):
    model = SocialIdentity
    extra = 0
    can_delete = False
    readonly_fields = (
        "provider",
        "subject",
        "email_at_link",
        "created_at",
        "last_login_at",
    )


@admin.register(User)
class CustomUserAdmin(UserAdmin):
    # UserAdmin exposes passwords, groups and direct permissions. Restrict this
    # entire surface, including its password-change route, to appointed operators.
    def has_add_permission(self, request):
        return appointed_grant_manager(request.user) and super().has_add_permission(request)

    def has_change_permission(self, request, obj=None):
        return appointed_grant_manager(request.user) and super().has_change_permission(request, obj)

    def has_delete_permission(self, request, obj=None):
        return False

    @transaction.atomic
    def user_change_password(self, request, id, form_url=""):
        return super().user_change_password(request, id, form_url)

    def get_queryset(self, request):
        rows = super().get_queryset(request)
        if request.method == "POST" and transaction.get_connection().in_atomic_block:
            return rows.select_for_update()
        return rows

    def save_model(self, request, obj, form, change):
        if not appointed_grant_manager(User.objects.get(pk=request.user.pk)):
            raise PermissionDenied()
        if not change:
            return super().save_model(request, obj, form, change)
        # Passwords have their own dedicated form. Never replay a stale hash.
        fields = {f.name for f in User._meta.concrete_fields if not f.primary_key}
        changed = (fields & set(form.changed_data)) - {"password"}
        if changed:
            obj.save(update_fields=(*changed, "updated_at"))

    ordering = ("email",)
    list_display = ("email", "first_name", "last_name", "role", "is_active", "is_staff")
    list_filter = ("role", "is_active", "is_staff", "date_joined")
    search_fields = ("email", "phone", "first_name", "last_name")
    fieldsets = (
        (None, {"fields": ("email", "password")}),
        ("Personal", {"fields": ("first_name", "last_name", "phone")}),
        (
            "Access",
            {
                "fields": (
                    "role",
                    "is_active",
                    "is_staff",
                    "is_superuser",
                    "groups",
                    "user_permissions",
                )
            },
        ),
        ("Dates", {"fields": ("last_login", "date_joined")}),
    )
    add_fieldsets = (
        (
            None,
            {
                "classes": ("wide",),
                "fields": ("email", "password1", "password2", "role", "is_staff"),
            },
        ),
    )
    inlines = (SocialIdentityInline,)


@admin.register(CustomerProfile)
class CustomerProfileAdmin(admin.ModelAdmin):
    list_display = ("user", "allergy_count", "has_medical_notes", "updated_at")
    search_fields = ("user__email", "user__phone")
    readonly_fields = ("created_at", "updated_at")
    autocomplete_fields = ("user",)

    @admin.display(description="Allergies")
    def allergy_count(self, obj):
        return len(obj.allergies)

    @admin.display(boolean=True, description="Medical notes")
    def has_medical_notes(self, obj):
        return bool(obj.medical_notes)


@admin.register(SocialIdentity)
class SocialIdentityAdmin(admin.ModelAdmin):
    list_display = ("provider", "email_at_link", "user", "created_at", "last_login_at")
    list_filter = ("provider", "created_at")
    search_fields = ("email_at_link", "subject", "user__email")
    readonly_fields = (
        "user",
        "provider",
        "subject",
        "email_at_link",
        "created_at",
        "last_login_at",
    )


@admin.register(AccountDeletionRequest)
class AccountDeletionRequestAdmin(admin.ModelAdmin):
    list_display = ("user", "requested_at", "reviewed_at")
    readonly_fields = ("user", "requested_at")

    def has_add_permission(self, request):
        return False

    def has_delete_permission(self, request, obj=None):
        return False


@admin.register(SecurityEvent)
class SecurityEventAdmin(admin.ModelAdmin):
    list_display = ("at", "actor_id", "resource_type", "resource_id", "action", "purpose")
    list_filter = ("resource_type", "action", "purpose")
    search_fields = ("=resource_id", "=actor__id")
    readonly_fields = ("at", "actor_id", "resource_type", "resource_id", "action", "purpose")
    fields = readonly_fields
    actions = None

    def has_view_permission(self, request, obj=None):
        return (
            request.user.is_active
            and request.user.user_permissions.filter(
                content_type__app_label="accounts", codename="view_securityevent"
            ).exists()
        )

    def has_add_permission(self, request):
        return False

    def has_change_permission(self, request, obj=None):
        return False

    def has_delete_permission(self, request, obj=None):
        return False
