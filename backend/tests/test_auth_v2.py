from unittest.mock import patch

import pytest
from django.db import IntegrityError
from django.urls import reverse

from accounts.models import CustomerProfile, User

pytestmark = pytest.mark.django_db


def test_registration_normalizes_email_and_does_not_require_contact_or_names(api_client):
    result = api_client.post(
        reverse("register"),
        {"email": "NewCustomer@EXAMPLE.test", "password": "Safe-Test-Password-2026!"},
        format="json",
    )
    assert result.status_code == 201
    user = User.objects.get(pk=result.data["user"]["id"])
    assert user.email == "newcustomer@example.test"
    assert user.phone is None
    assert user.first_name == ""
    assert user.last_name == ""
    assert user.customer_profile
    assert user.role == User.Role.CUSTOMER
    assert user.preferred_language == User.Language.DARI


@pytest.mark.parametrize("language", ["en", "fa", "ps"])
def test_registration_preserves_guest_language_on_later_sign_in(
    api_client, language, confirm_account_email
):
    credentials = {"email": "reader@example.test", "password": "Safe-Test-Password-2026!"}
    result = api_client.post(
        reverse("register"), {**credentials, "preferred_language": language}, format="json"
    )
    assert result.status_code == 201
    assert result.data["user"]["preferred_language"] == language
    assert confirm_account_email().status_code == 204
    login = api_client.post(reverse("login"), credentials, format="json")
    assert login.status_code == 200
    assert login.data["user"]["preferred_language"] == language


def test_registration_rejects_uppercase_duplicate_as_validation_not_server_error(api_client, user):
    result = api_client.post(
        reverse("register"),
        {"email": user.email.upper(), "password": "Safe-Test-Password-2026!"},
        format="json",
    )
    assert result.status_code == 400
    assert "email" in result.data["error"]["fields"]
    assert User.objects.count() == 1


def test_registration_uniqueness_race_returns_validation_and_no_orphan_profile(api_client):
    with patch.object(User.objects, "create_user", side_effect=IntegrityError("email race")):
        result = api_client.post(
            reverse("register"),
            {"email": "new@example.test", "password": "Safe-Test-Password-2026!"},
            format="json",
        )
    assert result.status_code == 400
    assert "email" in result.data["error"]["fields"]
    assert not User.objects.exists()
    assert not CustomerProfile.objects.exists()


@pytest.mark.parametrize("password", ["short", "123456789", "password"])
def test_registration_keeps_backend_password_validation(api_client, password):
    result = api_client.post(
        reverse("register"), {"email": "new@example.test", "password": password}, format="json"
    )
    assert result.status_code == 400
    assert "password" in result.data["error"]["fields"]
    assert not User.objects.exists()


def test_customer_registration_cannot_assign_role_or_google_identity(api_client):
    result = api_client.post(
        reverse("register"),
        {
            "email": "new@example.test",
            "password": "Safe-Test-Password-2026!",
            "role": "ADMIN",
            "is_staff": True,
            "id": "fake-user-id",
            "google_subject": "attacker",
        },
        format="json",
    )
    assert result.status_code == 201
    user = User.objects.get(pk=result.data["user"]["id"])
    assert user.role == User.Role.CUSTOMER
    assert not user.is_staff
    assert not user.social_identities.exists()


def test_phone_remains_contact_not_a_login_identifier(api_client, user):
    user.phone = "+93700123456"
    user.save(update_fields=("phone",))
    result = api_client.post(
        reverse("login"),
        {"email": user.phone, "password": "Strong-Test-Password-123!"},
        format="json",
    )
    assert result.status_code == 400
    assert "email" in result.data["error"]["fields"]


def test_disabled_password_sign_in_remains_rejected(api_client, user):
    user.is_active = False
    user.save(update_fields=("is_active",))
    result = api_client.post(
        reverse("login"),
        {"email": user.email, "password": "Strong-Test-Password-123!"},
        format="json",
    )
    assert result.status_code == 400
    assert "access" not in result.data
