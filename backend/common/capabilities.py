"""Clinical authority requires a pharmacist role or a recorded clinical grant."""

from django.db.models import Q
from rest_framework.exceptions import PermissionDenied

from accounts.models import User


def pharmaceutical_users():
    permission = {
        "content_type__app_label": "operations",
        "codename": "exercise_pharmaceutical_authority",
    }
    direct = Q(**{f"user_permissions__{key}": value for key, value in permission.items()})
    group = Q(**{f"groups__permissions__{key}": value for key, value in permission.items()})
    return (
        User.objects.filter(is_active=True)
        .filter(role__in=(User.Role.PHARMACIST, User.Role.STAFF, User.Role.ADMIN))
        .filter(Q(role=User.Role.PHARMACIST) | direct | group)
        .distinct()
    )


def has_pharmaceutical_authority(user):
    if not (user and user.is_authenticated and user.is_active):
        return False
    if user.role == User.Role.PHARMACIST:
        return True
    # Django's has_perm grants every permission implicitly to a superuser.
    return user.role != User.Role.CUSTOMER and pharmaceutical_users().filter(pk=user.pk).exists()


def require_pharmaceutical_authority(user):
    if not has_pharmaceutical_authority(user):
        raise PermissionDenied()
