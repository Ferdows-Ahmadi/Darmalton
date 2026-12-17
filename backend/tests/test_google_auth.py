import json
import time
from datetime import timedelta
from types import SimpleNamespace
from unittest.mock import patch

import pytest
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import rsa
from django.urls import reverse
from django.utils import timezone
from google.auth import crypt, jwt
from google.auth import exceptions as google_exceptions

from accounts.models import GoogleSignInChallenge, SocialIdentity, User
from accounts.services import authenticate_google_identity_result

pytestmark = pytest.mark.django_db


def google_claims(
    *,
    subject="google-subject-1",
    email="newbuyer@gmail.com",
    verified=True,
    issuer="https://accounts.google.com",
    hosted_domain=None,
):
    claims = {
        "sub": subject,
        "email": email,
        "email_verified": verified,
        "iss": issuer,
        "given_name": "Google",
        "family_name": "Buyer",
    }
    if hosted_domain:
        claims["hd"] = hosted_domain
    return claims


@patch("accounts.services.verify_google_id_token")
def test_google_sign_in_creates_customer_and_reuses_identity(verify_token, api_client):
    verify_token.return_value = google_claims()

    first = api_client.post(
        reverse("google-login"),
        {"id_token": "valid-google-id-token"},
        format="json",
    )
    assert first.status_code == 200
    assert first.data["access"]
    assert first.data["refresh"]
    assert first.data["account_created"] is True
    user = User.objects.get(email="newbuyer@gmail.com")
    assert not user.has_usable_password()
    assert user.first_name == "Google"
    assert user.customer_profile
    assert (
        SocialIdentity.objects.get(
            provider=SocialIdentity.Provider.GOOGLE,
            subject="google-subject-1",
        ).user
        == user
    )

    second = api_client.post(
        reverse("google-login"),
        {"id_token": "another-valid-token-for-the-same-subject"},
        format="json",
    )
    assert second.status_code == 200
    assert second.data["user"]["id"] == first.data["user"]["id"]
    assert second.data["account_created"] is False
    assert User.objects.filter(email="newbuyer@gmail.com").count() == 1
    assert SocialIdentity.objects.count() == 1


@pytest.mark.parametrize("hosted_domain", [None, "example.test"])
@patch("accounts.services.verify_google_id_token")
def test_google_sign_in_does_not_auto_link_even_authoritative_email(
    verify_token, api_client, user, hosted_domain
):
    user.email = "existing@gmail.com"
    user.save(update_fields=("email",))
    verify_token.return_value = google_claims(
        email="existing@gmail.com", hosted_domain=hosted_domain
    )

    result = api_client.post(
        reverse("google-login"),
        {"id_token": "valid-google-id-token"},
        format="json",
    )
    assert result.status_code == 409
    assert result.data["error"]["code"] == "google_link_required"
    assert not SocialIdentity.objects.exists()
    user.refresh_from_db()
    assert user.check_password("Strong-Test-Password-123!")


@patch("accounts.services.verify_google_id_token")
def test_google_sign_in_does_not_auto_link_third_party_email(verify_token, api_client, user):
    verify_token.return_value = google_claims(email=user.email)

    result = api_client.post(
        reverse("google-login"),
        {"id_token": "valid-google-id-token"},
        format="json",
    )
    assert result.status_code == 409
    assert result.data["error"]["code"] == "google_link_required"
    assert not SocialIdentity.objects.exists()


@pytest.mark.parametrize(
    ("claims", "expected_code"),
    [
        (google_claims(verified=False), "google_email_unverified"),
        (google_claims(issuer="https://attacker.invalid"), "invalid_google_token"),
        (google_claims(subject=""), "invalid_google_token"),
        (google_claims(subject=None), "invalid_google_token"),
        (google_claims(subject="x" * 256), "invalid_google_token"),
        (google_claims(email=None), "invalid_google_token"),
        (google_claims(email="not-an-email"), "invalid_google_token"),
        (google_claims(email=("x" * 245) + "@gmail.com"), "invalid_google_token"),
    ],
)
@patch("accounts.services.verify_google_id_token")
def test_google_sign_in_rejects_untrusted_claims(verify_token, api_client, claims, expected_code):
    verify_token.return_value = claims
    result = api_client.post(
        reverse("google-login"),
        {"id_token": "untrusted-token"},
        format="json",
    )
    assert result.status_code == 401
    assert result.data["error"]["code"] == expected_code
    assert not User.objects.exists()


def test_google_sign_in_requires_server_configuration(api_client, settings):
    settings.GOOGLE_CLIENT_ID = ""
    result = api_client.post(
        reverse("google-login"),
        {"id_token": "cannot-be-verified"},
        format="json",
    )
    assert result.status_code == 503
    assert result.data["error"]["code"] == "google_sign_in_unavailable"


@pytest.mark.parametrize("provider_failure", ["wrong audience", "expired credential"])
@patch("accounts.services.google_id_token.verify_oauth2_token")
def test_google_sign_in_rejects_provider_validation_failures(
    verify_oauth2_token, api_client, settings, provider_failure
):
    settings.GOOGLE_CLIENT_ID = "expected-client.apps.googleusercontent.com"
    verify_oauth2_token.side_effect = ValueError(provider_failure)

    result = api_client.post(
        reverse("google-login"),
        {"id_token": "rejected-google-id-token"},
        format="json",
    )

    assert result.status_code == 401
    assert result.data["error"]["code"] == "invalid_google_token"
    assert not User.objects.exists()
    assert verify_oauth2_token.call_args.args[2] == settings.GOOGLE_CLIENT_ID


@pytest.mark.parametrize(
    ("active", "role", "staff", "expected_code"),
    [
        (False, User.Role.CUSTOMER, False, "inactive_account"),
        (True, User.Role.ADMIN, True, "google_customer_required"),
        (True, User.Role.STAFF, True, "google_customer_required"),
        (True, User.Role.PHARMACIST, True, "google_customer_required"),
        (True, User.Role.CUSTOMER, True, "google_customer_required"),
    ],
)
@patch("accounts.services.verify_google_id_token")
def test_google_sign_in_preserves_restrictions_for_linked_account(
    verify_token, api_client, user, active, role, staff, expected_code
):
    user.is_active = active
    user.role = role
    user.is_staff = staff
    user.save()
    SocialIdentity.objects.create(
        user=user,
        provider=SocialIdentity.Provider.GOOGLE,
        subject="google-subject-1",
        email_at_link=user.email,
    )
    verify_token.return_value = google_claims()
    result = api_client.post(reverse("google-login"), {"id_token": "verified"}, format="json")
    assert result.status_code == 401
    assert result.data["error"]["code"] == expected_code
    assert "access" not in result.data


@patch("accounts.services.verify_google_id_token")
def test_google_subject_lookup_preserves_edited_profile_and_ignores_client_identity(
    verify_token, api_client, user
):
    user.first_name = "Customer edited name"
    user.last_name = "Customer edited surname"
    user.phone = "+93700123456"
    user.preferred_language = User.Language.ENGLISH
    user.save()
    identity = SocialIdentity.objects.create(
        user=user,
        provider=SocialIdentity.Provider.GOOGLE,
        subject="google-subject-1",
        email_at_link=user.email,
    )
    verify_token.return_value = google_claims(email="changed-google-address@gmail.com")
    result = api_client.post(
        reverse("google-login"),
        {"id_token": "verified", "email": "attacker@gmail.com", "role": "ADMIN", "id": "fake"},
        format="json",
    )
    assert result.status_code == 200
    assert result.data["user"]["id"] == str(user.id)
    assert result.data["account_created"] is False
    user.refresh_from_db()
    assert user.first_name == "Customer edited name"
    assert user.last_name == "Customer edited surname"
    assert user.email == "buyer@example.test"
    assert user.phone == "+93700123456"
    assert user.preferred_language == User.Language.ENGLISH
    assert user.role == User.Role.CUSTOMER
    identity.refresh_from_db()
    assert identity.email_at_link == "changed-google-address@gmail.com"


@patch("accounts.services.verify_google_id_token")
def test_concurrent_same_subject_creation_retries_existing_identity(verify_token, user):
    from django.db import IntegrityError

    identity = SocialIdentity.objects.create(
        user=user,
        provider=SocialIdentity.Provider.GOOGLE,
        subject="google-subject-1",
        email_at_link=user.email,
    )
    verify_token.return_value = google_claims()
    # Simulate another transaction committing between the first lookup and
    # the constrained insert. The savepoint must leave the winning user intact.
    with (
        patch("accounts.services._existing_identity", side_effect=[None, identity]),
        patch.object(User.objects, "create_user", side_effect=IntegrityError("subject race")),
    ):
        result = authenticate_google_identity_result("verified")
    assert result.user.id == user.id
    assert result.account_created is False
    assert User.objects.count() == 1
    assert SocialIdentity.objects.count() == 1


@patch("accounts.services.verify_google_id_token")
def test_same_subject_commit_before_email_lookup_returns_customer_not_link_conflict(
    verify_token, user
):
    identity = SocialIdentity.objects.create(
        user=user,
        provider=SocialIdentity.Provider.GOOGLE,
        subject="google-subject-1",
        email_at_link=user.email,
    )
    verify_token.return_value = google_claims(email=user.email)
    # The winning subject appears after the first subject lookup and before
    # our email-row query. It is a returning identity, never an email auto-link.
    with patch("accounts.services._existing_identity", side_effect=[None, identity]):
        result = authenticate_google_identity_result("verified")
    assert result.user.id == user.id
    assert result.account_created is False
    assert User.objects.count() == 1
    assert SocialIdentity.objects.count() == 1


@patch("accounts.services.verify_google_id_token")
def test_failed_identity_insert_rolls_back_unlinked_customer(verify_token, api_client):
    from django.db import IntegrityError

    verify_token.return_value = google_claims()
    with patch.object(
        SocialIdentity.objects, "create", side_effect=IntegrityError("different subject race")
    ):
        result = api_client.post(reverse("google-login"), {"id_token": "verified"}, format="json")
    assert result.status_code == 409
    assert not User.objects.exists()
    assert not SocialIdentity.objects.exists()


@pytest.fixture(scope="module")
def signing_material():
    key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    private_pem = key.private_bytes(
        serialization.Encoding.PEM,
        serialization.PrivateFormat.PKCS8,
        serialization.NoEncryption(),
    )
    public_pem = key.public_key().public_bytes(
        serialization.Encoding.PEM, serialization.PublicFormat.SubjectPublicKeyInfo
    )
    return crypt.RSASigner.from_string(private_pem, key_id="test-key"), public_pem.decode()


@pytest.mark.parametrize("invalid_claim", [None, "audience", "expiry", "issuer", "signature"])
def test_real_verifier_checks_signature_audience_expiry_and_issuer(
    api_client, settings, signing_material, invalid_claim
):
    settings.GOOGLE_CLIENT_ID = "expected-web.apps.googleusercontent.com"
    signer, public_pem = signing_material
    now = int(time.time())
    claims = google_claims()
    claims.update(aud=settings.GOOGLE_CLIENT_ID, iat=now - 5, exp=now + 120)
    if invalid_claim == "audience":
        claims["aud"] = "attacker-client.apps.googleusercontent.com"
    elif invalid_claim == "expiry":
        claims["iat"] = now - 3600
        claims["exp"] = now - 1
    elif invalid_claim == "issuer":
        claims["iss"] = "https://attacker.invalid"
    token = jwt.encode(signer, claims).decode()
    if invalid_claim == "signature":
        pieces = token.split(".")
        pieces[-1] = ("A" if pieces[-1][0] != "A" else "B") + pieces[-1][1:]
        token = ".".join(pieces)
    cert_response = SimpleNamespace(status=200, data=json.dumps({"test-key": public_pem}).encode())
    with patch("accounts.services.google_requests.Request") as transport:
        transport.return_value.return_value = cert_response
        result = api_client.post(reverse("google-login"), {"id_token": token}, format="json")
    if invalid_claim is None:
        assert result.status_code == 200
        assert User.objects.count() == 1
    else:
        assert result.status_code == 401
        assert result.data["error"]["code"] == "invalid_google_token"
        assert not User.objects.exists()


def native_challenge(api_client, settings):
    settings.GOOGLE_CLIENT_ID = "expected-web.apps.googleusercontent.com"
    result = api_client.post(reverse("google-sign-in-challenge"), {}, format="json")
    assert result.status_code == 201
    return result.data


@patch("accounts.services.verify_google_id_token")
def test_native_google_challenge_is_single_use_and_repeat_sign_in_uses_same_customer(
    verify_token, api_client, settings
):
    challenge = native_challenge(api_client, settings)
    claims = google_claims()
    claims["nonce"] = challenge["nonce"]
    verify_token.return_value = claims
    request = {"id_token": "verified-native-id-token", "challenge_id": challenge["id"]}
    first = api_client.post(reverse("google-login"), request, format="json")
    assert first.status_code == 200
    assert first.data["account_created"] is True
    saved = GoogleSignInChallenge.objects.get(pk=challenge["id"])
    assert saved.consumed_at is not None
    assert saved.nonce_hash != challenge["nonce"]

    replay = api_client.post(reverse("google-login"), request, format="json")
    assert replay.status_code == 401
    assert replay.data["error"]["code"] == "google_challenge_invalid"
    bypass = api_client.post(
        reverse("google-login"), {"id_token": "verified-native-id-token"}, format="json"
    )
    assert bypass.status_code == 401
    assert bypass.data["error"]["code"] == "google_challenge_invalid"

    next_challenge = native_challenge(api_client, settings)
    claims["nonce"] = next_challenge["nonce"]
    repeat = api_client.post(
        reverse("google-login"),
        {"id_token": "fresh-native-id-token", "challenge_id": next_challenge["id"]},
        format="json",
    )
    assert repeat.status_code == 200
    assert repeat.data["account_created"] is False
    assert repeat.data["user"]["id"] == first.data["user"]["id"]
    assert User.objects.count() == 1
    assert SocialIdentity.objects.count() == 1


@pytest.mark.parametrize("failure", ["expired", "mismatch", "missing", "empty", "unknown"])
@patch("accounts.services.verify_google_id_token")
def test_native_google_rejects_unbound_or_expired_challenge(
    verify_token, api_client, settings, failure
):
    import uuid

    challenge = native_challenge(api_client, settings)
    claims = google_claims()
    claims["nonce"] = challenge["nonce"]
    challenge_id = challenge["id"]
    if failure == "expired":
        GoogleSignInChallenge.objects.filter(pk=challenge_id).update(
            expires_at=timezone.now() - timedelta(seconds=1)
        )
    elif failure == "mismatch":
        claims["nonce"] = "attacker-provided-nonce"
    elif failure == "missing":
        del claims["nonce"]
    elif failure == "empty":
        claims["nonce"] = ""
    elif failure == "unknown":
        challenge_id = str(uuid.uuid4())
    verify_token.return_value = claims
    result = api_client.post(
        reverse("google-login"),
        {"id_token": "verified", "challenge_id": challenge_id},
        format="json",
    )
    assert result.status_code == 401
    assert result.data["error"]["code"] == "google_challenge_invalid"
    assert not User.objects.exists()
    assert GoogleSignInChallenge.objects.get(pk=challenge["id"]).consumed_at is None


@patch("accounts.services.verify_google_id_token")
def test_account_conflict_does_not_consume_native_challenge_or_link_identity(
    verify_token, api_client, settings, user
):
    challenge = native_challenge(api_client, settings)
    claims = google_claims(email=user.email)
    claims["nonce"] = challenge["nonce"]
    verify_token.return_value = claims
    result = api_client.post(
        reverse("google-login"),
        {"id_token": "verified", "challenge_id": challenge["id"]},
        format="json",
    )
    assert result.status_code == 409
    assert not SocialIdentity.objects.exists()
    assert GoogleSignInChallenge.objects.get(pk=challenge["id"]).consumed_at is None


def test_native_challenge_requires_config_and_prunes_only_old_ephemeral_attempts(
    api_client, settings
):
    import hashlib

    old = GoogleSignInChallenge.objects.create(
        nonce_hash=hashlib.sha256(b"old").hexdigest(),
        expires_at=timezone.now() - timedelta(days=2),
    )
    recent = GoogleSignInChallenge.objects.create(
        nonce_hash=hashlib.sha256(b"recent").hexdigest(),
        expires_at=timezone.now() - timedelta(seconds=1),
    )
    settings.GOOGLE_CLIENT_ID = ""
    missing_config = api_client.post(reverse("google-sign-in-challenge"), {}, format="json")
    assert missing_config.status_code == 503
    assert GoogleSignInChallenge.objects.count() == 2
    native_challenge(api_client, settings)
    assert not GoogleSignInChallenge.objects.filter(pk=old.pk).exists()
    assert GoogleSignInChallenge.objects.filter(pk=recent.pk).exists()


@patch("accounts.services.google_id_token.verify_oauth2_token")
def test_google_provider_network_failure_remains_recoverable(verify, api_client, settings):
    settings.GOOGLE_CLIENT_ID = "expected-web.apps.googleusercontent.com"
    verify.side_effect = google_exceptions.TransportError("cert fetch unavailable")
    result = api_client.post(reverse("google-login"), {"id_token": "not-logged"}, format="json")
    assert result.status_code == 503
    assert result.data["error"]["code"] == "google_sign_in_unavailable"
    assert not User.objects.exists()
