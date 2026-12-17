import hashlib
import secrets
from datetime import timedelta
from urllib.parse import urlsplit

from django.conf import settings
from django.contrib.auth.password_validation import validate_password
from django.core.exceptions import ValidationError as DjangoValidationError
from django.db import IntegrityError, transaction
from django.utils import timezone
from django.utils.crypto import constant_time_compare, salted_hmac
from rest_framework import serializers
from rest_framework.exceptions import APIException

from .email_outbox import deliver, link_token
from .models import EmailAction, User


class MailUnavailable(APIException):
    status_code = 503
    default_code = "account_email_unavailable"
    default_detail = "Account email is temporarily unavailable."


class VerificationRequired(APIException):
    status_code = 403
    default_code = "email_verification_required"
    default_detail = "Confirm your email before signing in."


class InvalidAction(APIException):
    status_code = 400
    default_code = "invalid_email_link"
    default_detail = "This link is invalid or has expired."


def ensure_delivery():
    base = urlsplit(settings.ACCOUNT_LINK_URL)
    local = base.hostname in {"localhost", "127.0.0.1"} and not settings.PRODUCTION
    if (
        not base.hostname
        or base.scheme != "https"
        and not (local and base.scheme == "http")
        or base.path != "/account/action"
        or base.query
        or base.fragment
        or base.username
        or base.password
    ):
        raise MailUnavailable()
    backend = settings.EMAIL_BACKEND
    if backend == "django.core.mail.backends.smtp.EmailBackend":
        if not settings.EMAIL_HOST or not settings.DEFAULT_FROM_EMAIL:
            raise MailUnavailable()
    elif settings.PRODUCTION or backend not in {
        "django.core.mail.backends.locmem.EmailBackend",
        "django.core.mail.backends.filebased.EmailBackend",
    }:
        raise MailUnavailable()


def _state(user):
    return salted_hmac(
        "accounts.email-action", user.email + ":" + user.password, algorithm="sha256"
    ).hexdigest()


def _digest(token):
    return hashlib.sha256(token.encode()).hexdigest()


@transaction.atomic
def issue(user, purpose, target):
    ensure_delivery()
    user = User.objects.select_for_update().get(pk=user.pk)
    nonce = secrets.token_urlsafe(32)
    raw = link_token(nonce)
    EmailAction.objects.filter(user=user, purpose=purpose).delete()
    queued = settings.ACCOUNT_EMAIL_QUEUED
    action = EmailAction.objects.create(
        delivery_nonce=nonce if queued else "",
        next_delivery_at=timezone.now() if queued else None,
        digest=_digest(raw),
        user=user,
        purpose=purpose,
        target=target.lower(),
        account_state=_state(user),
        expires_at=timezone.now() + timedelta(minutes=30),
    )
    if queued:
        return
    try:
        deliver(action, raw)
    except Exception as exc:
        raise MailUnavailable() from exc


@transaction.atomic
def confirm(token, purpose, password=None):
    candidate = EmailAction.objects.filter(pk=_digest(token), purpose=purpose).first()
    if not candidate:
        raise InvalidAction()
    user = User.objects.select_for_update().get(pk=candidate.user_id)
    action = EmailAction.objects.select_for_update().filter(pk=candidate.pk).first()
    if (
        not action
        or not user.is_active
        or action.expires_at <= timezone.now()
        or not constant_time_compare(action.account_state, _state(user))
    ):
        raise InvalidAction()
    if purpose == "reset":
        if not password:
            raise InvalidAction()
        try:
            validate_password(password, user)
        except DjangoValidationError as exc:
            raise serializers.ValidationError({"new_password": exc.messages}) from exc
        user.set_password(password)
        user.save(update_fields=["password", "updated_at"])
    else:
        if purpose == "change":
            user.email = action.target
        user.email_verified_at = timezone.now()
        user.verification_required = False
        try:
            user.save(
                update_fields=["email", "email_verified_at", "verification_required", "updated_at"]
            )
        except IntegrityError as exc:
            raise InvalidAction() from exc
    action.delete()
