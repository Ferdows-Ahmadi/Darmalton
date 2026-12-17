"""Exercise validated requests whose authority changes before persistence."""

from types import SimpleNamespace

import pytest
from django.contrib import admin
from django.contrib.auth.models import Group, Permission
from rest_framework.exceptions import PermissionDenied

from accounts.models import User
from accounts.serializers import ChangePasswordSerializer, StaffUserSerializer, UserSerializer


@pytest.mark.parametrize(
    "change", [{"is_active": False}, {"role": User.Role.STAFF}, {"password": "!rotated"}]
)
def test_stale_profile_cannot_undo_identity_change(user, change):
    original = user.first_name
    form = UserSerializer(user, data={"first_name": "Delayed"}, partial=True)
    form.is_valid(raise_exception=True)
    User.objects.filter(pk=user.pk).update(**change)
    with pytest.raises(PermissionDenied):
        form.save()
    user.refresh_from_db()
    assert user.first_name == original
    assert all(getattr(user, key) == value for key, value in change.items())


def test_profile_update_merges_only_submitted_fields(user):
    form = UserSerializer(user, data={"first_name": "Current"}, partial=True)
    form.is_valid(raise_exception=True)
    User.objects.filter(pk=user.pk).update(last_name="Later")
    result = form.save()
    assert result.first_name == "Current" and result.last_name == "Later"


def test_password_reset_between_validation_and_save_wins(user):
    user.set_password("Sample-current-24")
    user.save(update_fields=["password"])
    form = ChangePasswordSerializer(
        context={"request": SimpleNamespace(user=user)},
        data={"current_password": "Sample-current-24", "new_password": "Sample-replacement-25"},
    )
    form.is_valid(raise_exception=True)
    User.objects.filter(pk=user.pk).update(password="!reset")
    with pytest.raises(PermissionDenied):
        form.save()
    user.refresh_from_db()
    assert user.password == "!reset"


@pytest.mark.parametrize("change", ["demotion", "new_grant", "deactivation"])
def test_staff_edit_rechecks_both_accounts_and_grants(user, change):
    manager = User.objects.create_user(email="approver@example.test", role=User.Role.ADMIN)
    user.role = User.Role.STAFF
    user.save(update_fields=["role"])
    original = user.last_name
    form = StaffUserSerializer(
        user,
        data={"last_name": "Delayed"},
        partial=True,
        context={"request": SimpleNamespace(user=manager)},
    )
    form.is_valid(raise_exception=True)
    if change == "demotion":
        User.objects.filter(pk=manager.pk).update(role=User.Role.STAFF)
    elif change == "new_grant":
        group = Group.objects.create(name="Reviewers")
        group.permissions.add(Permission.objects.get(codename="review_retention"))
        user.groups.add(group)
    else:
        User.objects.filter(pk=user.pk).update(is_active=False)
    with pytest.raises(PermissionDenied):
        form.save()
    user.refresh_from_db()
    assert user.last_name == original


def test_user_admin_cannot_replay_password_or_deactivation(user):
    manager = User.objects.create_superuser(email="manager@example.test", password=None)
    manager.user_permissions.add(Permission.objects.get(codename="manage_clinical_grants"))
    user.first_name = "Current"
    User.objects.filter(pk=user.pk).update(password="!rotated", is_active=False)
    admin.site._registry[User].save_model(
        SimpleNamespace(user=manager),
        user,
        SimpleNamespace(changed_data=["password", "first_name"]),
        True,
    )
    user.refresh_from_db()
    assert user.first_name == "Current"
    assert not user.is_active and user.password == "!rotated"
