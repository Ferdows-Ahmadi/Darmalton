"""Granting clinical access is a separately assigned organizational responsibility."""

from django.db.models import Q

from .models import User


def appointed_grant_manager(user):
    # Only an explicit grant qualifies, including for a Django superuser.
    return (
        user.is_active
        and user.role == User.Role.ADMIN
        and user.user_permissions.filter(
            content_type__app_label="accounts", codename="manage_clinical_grants"
        ).exists()
    )


def protected_account(user):
    if not user:
        return False
    if user.is_superuser or user.role in (User.Role.PHARMACIST, User.Role.ADMIN):
        return True
    if user.clinicalbranchassignment_set.exists():
        return True
    duties = getattr(user, "delivery_memberships", None)
    if duties is not None and duties.exists():
        return True
    permissions = Q(
        content_type__app_label="operations",
        codename__in=(
            "exercise_pharmaceutical_authority",
            "add_deliverymembership",
            "delete_deliverymembership",
        ),
    ) | Q(content_type__app_label="accounts", codename="manage_clinical_grants")
    permissions |= Q(
        content_type__app_label="accounts", codename__in=["review_retention", "view_securityevent"]
    )
    return (
        user.user_permissions.filter(permissions).exists()
        or user.groups.filter(
            Q(
                permissions__content_type__app_label="operations",
                permissions__codename__in=(
                    "exercise_pharmaceutical_authority",
                    "add_deliverymembership",
                    "delete_deliverymembership",
                ),
            )
            | Q(
                permissions__content_type__app_label="accounts",
                permissions__codename__in=(
                    "manage_clinical_grants",
                    "review_retention",
                    "view_securityevent",
                ),
            )
        ).exists()
    )
