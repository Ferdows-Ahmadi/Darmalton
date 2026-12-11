import hashlib
import secrets
from dataclasses import dataclass
from datetime import timedelta
from uuid import UUID

from django.conf import settings
from django.core.exceptions import ValidationError
from django.core.validators import validate_email
from django.db import IntegrityError, transaction
from django.utils import timezone
from google.auth import exceptions as google_exceptions
from google.auth.transport import requests as google_requests
from google.oauth2 import id_token as google_id_token
from rest_framework.exceptions import APIException, AuthenticationFailed

from .models import CustomerProfile, GoogleSignInChallenge, SocialIdentity, User


class GoogleIdentityUnavailable(APIException):
    status_code = 503
    default_detail = "Google sign-in is temporarily unavailable. Please try again."
    default_code = "google_sign_in_unavailable"


class GoogleIdentityConflict(APIException):
    status_code = 409
    default_detail = "This email already has an account. Sign in with your password."
    default_code = "google_link_required"


class InvalidGoogleIdentity(AuthenticationFailed):
    default_detail = "Google could not verify this sign-in. Please try again."
    default_code = "invalid_google_token"


class GoogleEmailUnverified(AuthenticationFailed):
    default_detail = "Google did not provide a verified email address."
    default_code = "google_email_unverified"


class InactiveGoogleAccount(AuthenticationFailed):
    default_detail = "This account is inactive."
    default_code = "inactive_account"


class GoogleCustomerRequired(AuthenticationFailed):
    default_detail = "Use your existing staff sign-in method for this account."
    default_code = "google_customer_required"


class InvalidGoogleChallenge(AuthenticationFailed):
    default_detail = "This Google sign-in attempt expired. Please try again."
    default_code = "google_challenge_invalid"


@dataclass(frozen=True)
class GoogleClaims:
    subject: str
    email: str
    first_name: str
    last_name: str
    nonce: str | None


@dataclass(frozen=True)
class GoogleAuthentication:
    user: User
    account_created: bool


def verify_google_id_token(encoded_token: str) -> dict:
    if not settings.GOOGLE_CLIENT_ID:
        raise GoogleIdentityUnavailable("Google sign-in is not configured on this environment.")
    try:
        return google_id_token.verify_oauth2_token(
            encoded_token,
            google_requests.Request(),
            settings.GOOGLE_CLIENT_ID,
        )
    except google_exceptions.TransportError as exc:
        raise GoogleIdentityUnavailable() from exc
    except (ValueError, KeyError, google_exceptions.GoogleAuthError) as exc:
        raise InvalidGoogleIdentity() from exc


def _validated_claims(encoded_token: str) -> GoogleClaims:
    payload = verify_google_id_token(encoded_token)
    subject = payload.get("sub", "")
    email = payload.get("email", "")
    if not isinstance(subject, str) or not subject.strip() or len(subject) > 255:
        raise InvalidGoogleIdentity()
    if not isinstance(email, str) or len(email.strip()) > 254:
        raise InvalidGoogleIdentity()
    subject = subject.strip()
    email = email.strip().lower()
    email_verified = payload.get("email_verified") in (True, "true", "True")
    if not email or not email_verified:
        raise GoogleEmailUnverified()
    try:
        validate_email(email)
    except ValidationError as exc:
        raise InvalidGoogleIdentity() from exc
    issuer = str(payload.get("iss", "")).strip()
    if issuer not in {"accounts.google.com", "https://accounts.google.com"}:
        raise InvalidGoogleIdentity()
    return GoogleClaims(
        subject=subject,
        email=email,
        first_name=_profile_name(payload.get("given_name")),
        last_name=_profile_name(payload.get("family_name")),
        nonce=_signed_nonce(payload),
    )


def _signed_nonce(payload: dict) -> str | None:
    if "nonce" not in payload:
        return None
    nonce = payload["nonce"]
    if not isinstance(nonce, str) or not nonce or len(nonce) > 512:
        raise InvalidGoogleChallenge()
    return nonce


def create_google_sign_in_challenge() -> tuple[GoogleSignInChallenge, str]:
    if not settings.GOOGLE_CLIENT_ID:
        raise GoogleIdentityUnavailable("Google sign-in is not configured on this environment.")
    now = timezone.now()
    # Challenges are ephemeral, not customer/history records. Retain at most
    # one day of expired attempts without adding another worker dependency.
    GoogleSignInChallenge.objects.filter(expires_at__lt=now - timedelta(days=1)).delete()
    nonce = secrets.token_urlsafe(32)
    challenge = GoogleSignInChallenge.objects.create(
        nonce_hash=hashlib.sha256(nonce.encode()).hexdigest(),
        expires_at=now + timedelta(minutes=5),
    )
    return challenge, nonce


def _locked_challenge(claims: GoogleClaims, challenge_id: UUID | None):
    if claims.nonce is None and challenge_id is None:
        # Existing website Google Identity Services clients have no native
        # challenge contract. Preserve their verified ID-token exchange.
        return None
    if claims.nonce is None or challenge_id is None:
        # A signed native nonce must never bypass replay protection via the
        # legacy website request shape.
        raise InvalidGoogleChallenge()
    challenge = GoogleSignInChallenge.objects.select_for_update().filter(pk=challenge_id).first()
    if (
        challenge is None
        or challenge.consumed_at is not None
        or challenge.expires_at <= timezone.now()
        or not secrets.compare_digest(
            challenge.nonce_hash, hashlib.sha256(claims.nonce.encode()).hexdigest()
        )
    ):
        raise InvalidGoogleChallenge()
    return challenge


def _profile_name(value) -> str:
    return value.strip()[:150] if isinstance(value, str) else ""


def _existing_identity(subject: str) -> SocialIdentity | None:
    return (
        SocialIdentity.objects.select_for_update()
        .select_related("user")
        .filter(provider=SocialIdentity.Provider.GOOGLE, subject=subject)
        .first()
    )


def _eligible_customer(user: User):
    if not user.is_active:
        raise InactiveGoogleAccount()
    if user.role != User.Role.CUSTOMER or user.is_staff or user.is_superuser:
        raise GoogleCustomerRequired()


def _returning_identity(identity: SocialIdentity, claims: GoogleClaims) -> GoogleAuthentication:
    _eligible_customer(identity.user)
    if identity.user.email_verified_at is None and claims.email == identity.user.email:
        identity.user.email_verified_at = timezone.now()
        identity.user.save(update_fields=["email_verified_at", "updated_at"])
    identity.email_at_link = claims.email
    identity.last_login_at = timezone.now()
    identity.save(update_fields=("email_at_link", "last_login_at"))
    # Customer-edited names, contact details and language remain authoritative.
    return GoogleAuthentication(user=identity.user, account_created=False)


def _authenticate_customer(claims: GoogleClaims) -> GoogleAuthentication:
    identity = _existing_identity(claims.subject)
    if identity:
        return _returning_identity(identity, claims)

    user = User.objects.select_for_update().filter(email=claims.email).first()
    if user:
        # A same-subject transaction can commit after our initial lookup but
        # before the email query. Recheck the verified subject before deciding
        # that this is an unlinked password-account conflict.
        identity = _existing_identity(claims.subject)
        if identity:
            return _returning_identity(identity, claims)
        _eligible_customer(user)
        # A verified Google email is not consent or proof of ownership of an
        # existing Darmalton password account. Never merge solely by email.
        raise GoogleIdentityConflict()

    try:
        with transaction.atomic():
            user = User.objects.create_user(
                email=claims.email,
                password=None,
                email_verified_at=timezone.now(),
                first_name=claims.first_name,
                last_name=claims.last_name,
            )
            CustomerProfile.objects.create(user=user)
            SocialIdentity.objects.create(
                user=user,
                provider=SocialIdentity.Provider.GOOGLE,
                subject=claims.subject,
                email_at_link=claims.email,
            )
    except IntegrityError as exc:
        # A concurrent exchange may have created this exact provider subject.
        # The nested savepoint rolls back our unlinked user before retrying.
        identity = _existing_identity(claims.subject)
        if identity:
            return _returning_identity(identity, claims)
        raise GoogleIdentityConflict(
            "This email already has an account. Sign in with your password."
        ) from exc
    return GoogleAuthentication(user=user, account_created=True)


@transaction.atomic
def _authenticate_claims(claims: GoogleClaims, challenge_id: UUID | None) -> GoogleAuthentication:
    challenge = _locked_challenge(claims, challenge_id)
    authentication = _authenticate_customer(claims)
    if challenge is not None:
        challenge.consumed_at = timezone.now()
        challenge.save(update_fields=("consumed_at",))
    return authentication


def authenticate_google_identity_result(
    encoded_token: str, *, challenge_id: UUID | None = None
) -> GoogleAuthentication:
    # Signature, audience and expiry verification runs before database locks.
    return _authenticate_claims(_validated_claims(encoded_token), challenge_id)


def authenticate_google_identity(encoded_token: str) -> User:
    """Preserve the existing service contract for any non-HTTP callers."""
    return authenticate_google_identity_result(encoded_token).user
