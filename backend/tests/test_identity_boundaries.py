from unittest.mock import patch

import pytest
from django.contrib.auth.models import Group, Permission
from django.urls import reverse
from rest_framework_simplejwt.exceptions import AuthenticationFailed
from rest_framework_simplejwt.tokens import RefreshToken

from accounts.mfa import issue_invitation, validate_session
from accounts.models import CustomerProfile, User
from accounts.security_models import SecurityEvent, StaffFactor


def test_production_registration_does_not_disclose_email_phone_or_account(
    settings, api_client, user
):
    settings.PRODUCTION = True
    settings.REQUIRE_REGISTRATION_EMAIL_VERIFICATION = True
    user.phone = "0700123456"
    user.save()
    old_password = user.password

    def register(email, **kwargs):
        return api_client.post(
            reverse("register"),
            {"email": email, "password": "Synthetic-Enrollment-2026!", **kwargs},
            format="json",
        )

    with (
        patch("accounts.views.ensure_delivery") as preflight,
        patch("accounts.views.issue") as issue,
    ):
        fresh = register("new@example.test")
        existing = register(user.email.upper())
        phone = register("another@example.test", phone="+93700123456")
        assert fresh.status_code == existing.status_code == phone.status_code == 201
        assert fresh.data == existing.data == phone.data == {"verification_required": True}
        assert issue.call_count == 1 and preflight.call_count == 3
        assert register(user.email, password="short").status_code == 400
        assert register("invalid").status_code == 400
    user.refresh_from_db()
    assert user.password == old_password
    assert User.objects.count() == 2
    assert CustomerProfile.objects.count() == 1
    assert User.objects.get(email="new@example.test").verification_required


def test_staff_session_revoked_on_role_change_including_refresh(user, api_client):
    user.role = User.Role.STAFF
    user.is_staff = True
    user.save()
    factor = StaffFactor.objects.create(user=user, confirmed=True, secret=b"synthetic")
    token = RefreshToken.for_user(user)
    token["staff_factor"] = str(factor.version)
    api_client.credentials(HTTP_AUTHORIZATION="Bearer " + str(token.access_token))
    assert api_client.get(reverse("me")).status_code == 200
    user.role = User.Role.ADMIN
    user.save(update_fields=["role"])
    assert api_client.get(reverse("me")).status_code == 401
    api_client.credentials()
    response = api_client.post(reverse("token-refresh"), {"refresh": str(token)}, format="json")
    assert response.status_code == 401
    factor.refresh_from_db()
    assert factor.confirmed
    assert SecurityEvent.objects.filter(action="sessions_revoked", resource_id=user.pk).exists()
    user.is_active = False
    user.save(update_fields=["is_active"])
    factor.refresh_from_db()
    assert not factor.confirmed
    user.is_active = True
    user.save(update_fields=["is_active"])
    with pytest.raises(ValueError):
        issue_invitation(user)


def test_grant_changes_invalidate_active_workforce_sessions(user):
    user.is_staff = True
    user.role = User.Role.STAFF
    user.save()
    factor = StaffFactor.objects.create(user=user, confirmed=True, secret=b"synthetic")
    grant = Permission.objects.get(content_type__app_label="accounts", codename="review_retention")
    group = Group.objects.create(name="synthetic")
    for update in (
        lambda: user.user_permissions.add(grant),
        lambda: grant.user_set.remove(user),
        lambda: user.groups.add(group),
        lambda: group.permissions.add(grant),
        lambda: grant.group_set.clear(),
        lambda: group.user_set.clear(),
        lambda: group.user_set.add(user),
        lambda: group.delete(),
    ):
        version = str(factor.version)
        validate_session(user, version)
        update()
        with pytest.raises(AuthenticationFailed):
            validate_session(user, version)
        factor.refresh_from_db()


def test_portal_cannot_replace_customer_identity_or_bypass_account_recovery(
    authenticated_client, user, other_user
):
    user.role = User.Role.ADMIN
    user.is_staff = True
    user.save()
    url = f"/api/v1/auth/staff/users/{other_user.pk}/"
    for changes in (
        {"role": "STAFF"},
        {"email": "replaced@example.test"},
        {"phone": "0700123456"},
        {"password": "Synthetic-Different-2026!"},
    ):
        assert authenticated_client.patch(url, changes, format="json").status_code == 403
    assert User.objects.get(pk=other_user.pk).password == other_user.password


def test_staff_key_unavailable_fails_closed_without_server_error(user, settings, api_client):
    user.role = User.Role.STAFF
    user.save()
    StaffFactor.objects.create(user=user, confirmed=True, secret=b"unavailable")
    settings.PRIVATE_KEY_FILE = ""
    result = api_client.post(
        reverse("login"),
        {"email": user.email, "password": "Strong-Test-Password-123!", "mfa_code": "000001"},
        format="json",
    )
    assert result.status_code == 503
    assert result.data["error"]["code"] == "staff_factor_unavailable"


def test_duty_revoke_hook_preserves_session_for_availability_changes(user):
    from types import SimpleNamespace

    from accounts.session_signals import duty_changed

    user.role = User.Role.STAFF
    user.save()
    factor = StaffFactor.objects.create(user=user, confirmed=True, secret=b"synthetic")
    membership = SimpleNamespace(user_id=user.pk)
    duty_changed(membership, using="default", created=False, update_fields={"available"})
    validate_session(user, str(factor.version))
    duty_changed(membership, using="default", created=True)
    with pytest.raises(AuthenticationFailed):
        validate_session(user, str(factor.version))
