from datetime import timedelta
from urllib.parse import parse_qs, urlsplit

import pytest
from django.urls import reverse
from django.utils import timezone

from accounts.models import AccountDeletionRequest, EmailAction, User

pytestmark = pytest.mark.django_db


def post(client, endpoint, data):
    return client.post(reverse(endpoint), data, format="json")


def test_verification_withholds_tokens_and_is_single_use(api_client, confirm_account_email):
    creds = {"email": "signup@example.test", "password": "Different-Safe-Password-91!"}
    result = post(api_client, "register", creds)
    assert result.status_code == 201
    assert "access" not in result.data and "refresh" not in result.data
    assert post(api_client, "login", creds).data["error"]["code"] == "email_verification_required"
    assert confirm_account_email().status_code == 204
    assert confirm_account_email().data["error"]["code"] == "invalid_email_link"
    assert post(api_client, "login", creds).status_code == 200


def test_email_service_missing_rolls_back_signup(api_client, settings):
    settings.ACCOUNT_LINK_URL = ""
    result = post(
        api_client, "register", {"email": "local@example.test", "password": "Safe-Strong-123!"}
    )
    assert result.status_code == 503
    assert not User.objects.filter(email="local@example.test").exists()


def test_legacy_registration_preserves_session_response_until_smtp_cutover(
    api_client, settings, mailoutbox
):
    settings.REQUIRE_REGISTRATION_EMAIL_VERIFICATION = False
    settings.ACCOUNT_LINK_URL = ""
    credentials = {"email": "legacy-signup@example.test", "password": "Safe-Strong-456!"}
    result = post(api_client, "register", credentials)
    assert result.status_code == 201
    assert result.data["access"] and result.data["refresh"]
    assert result.data["user"]["email_verified_at"] is None
    assert not mailoutbox
    assert post(api_client, "login", credentials).status_code == 200


def test_reset_uses_non_disclosing_response_and_invalidates_old_session(
    api_client, user, mailoutbox, confirm_account_email
):
    login = post(
        api_client, "login", {"email": user.email, "password": "Strong-Test-Password-123!"}
    )
    unknown = post(api_client, "email-request", {"email": "unknown@example.test", "mode": "reset"})
    assert len(mailoutbox) == 0
    known = post(api_client, "email-request", {"email": user.email, "mode": "reset"})
    assert known.status_code == unknown.status_code == 202 and known.data == unknown.data
    assert len(mailoutbox) == 1
    assert confirm_account_email("Scope-Changed-Password-42!").status_code == 204
    api_client.credentials(HTTP_AUTHORIZATION="Bearer " + login.data["access"])
    assert api_client.get(reverse("me")).status_code == 401
    assert post(api_client, "token-refresh", {"refresh": login.data["refresh"]}).status_code == 401


def test_email_change_needs_password_and_new_mailbox(
    api_client, user, authenticated_client, mailoutbox, confirm_account_email
):
    target = "changed@example.test"
    assert (
        post(
            authenticated_client, "change-email", {"email": target, "current_password": "wrong"}
        ).status_code
        == 400
    )
    assert not mailoutbox
    assert (
        post(
            authenticated_client,
            "change-email",
            {"email": target, "current_password": "Strong-Test-Password-123!"},
        ).status_code
        == 202
    )
    user.refresh_from_db()
    assert user.email != target
    assert mailoutbox[-1].to == [target]
    assert confirm_account_email().status_code == 204
    user.refresh_from_db()
    assert user.email == target and user.email_verified_at


def test_action_confined_to_purpose_and_expiry(api_client, user, mailoutbox, confirm_account_email):
    post(api_client, "email-request", {"email": user.email, "mode": "reset"})
    url = next(line for line in mailoutbox[0].body.splitlines() if line.startswith("https://"))
    raw = parse_qs(urlsplit(url).fragment)["token"][0]
    assert not EmailAction.objects.filter(digest=raw).exists()
    assert post(api_client, "email-confirm", {"token": raw, "mode": "verify"}).status_code == 400
    EmailAction.objects.update(expires_at=timezone.now() - timedelta(minutes=1))
    assert confirm_account_email("New-Long-Password-99!").status_code == 400


def test_deletion_request_is_auditable_and_preserves_account(authenticated_client, user):
    res = post(
        authenticated_client,
        "request-deletion",
        {"confirmation": user.email, "current_password": "Strong-Test-Password-123!"},
    )
    assert res.status_code == 202
    user.refresh_from_db()
    assert not user.is_active and AccountDeletionRequest.objects.filter(user=user).exists()


def test_action_page_requires_customer_gesture_and_disables_cache(api_client):
    r = api_client.get(reverse("account-action-page"))
    assert r.status_code == 200 and "no-store" in r["Cache-Control"]
    assert r["Referrer-Policy"] == "no-referrer" and b"form.onsubmit" in r.content


def test_old_sessions_need_fresh_sign_in_but_legacy_account_stays_usable(api_client, user):
    from rest_framework_simplejwt.settings import api_settings
    from rest_framework_simplejwt.tokens import RefreshToken

    token = RefreshToken.for_user(user)
    del token.payload[api_settings.REVOKE_TOKEN_CLAIM]
    api_client.credentials(HTTP_AUTHORIZATION="Bearer " + str(token.access_token))
    assert api_client.get(reverse("me")).status_code == 401
    assert post(api_client, "token-refresh", {"refresh": str(token)}).status_code == 401
    api_client.credentials()
    assert (
        post(
            api_client, "login", {"email": user.email, "password": "Strong-Test-Password-123!"}
        ).status_code
        == 200
    )


def test_link_associations_require_configured_app_identity(api_client, settings):
    settings.APPLE_LINK_APP_ID = ""
    settings.ANDROID_LINK_FINGERPRINTS = []
    assert api_client.get("/.well-known/assetlinks.json").json() == []
    assert (
        api_client.get("/.well-known/apple-app-site-association").json()["applinks"]["details"]
        == []
    )
    settings.APPLE_LINK_APP_ID = "QA1234.com.darmalton.pharmacy"
    settings.ANDROID_LINK_FINGERPRINTS = [":".join(["1A"] * 32)]
    android = api_client.get("/.well-known/assetlinks.json").json()[0]["target"]
    assert android["sha256_cert_fingerprints"] == settings.ANDROID_LINK_FINGERPRINTS
    apple = api_client.get("/.well-known/apple-app-site-association").json()["applinks"]["details"][
        0
    ]
    assert apple["appIDs"] == [settings.APPLE_LINK_APP_ID]
    assert apple["components"] == [{"/": "/account/action"}]


def test_logout_revokes_only_callers_refresh(api_client, user, other_user):
    from rest_framework_simplejwt.tokens import RefreshToken

    mine = str(RefreshToken.for_user(user))
    theirs = str(RefreshToken.for_user(other_user))
    api_client.force_authenticate(user)
    assert post(api_client, "customer-logout", {"refresh": theirs}).status_code == 204
    assert post(api_client, "customer-logout", {"refresh": mine}).status_code == 204
    api_client.force_authenticate(None)
    assert post(api_client, "token-refresh", {"refresh": mine}).status_code == 401
    assert post(api_client, "token-refresh", {"refresh": theirs}).status_code == 200
