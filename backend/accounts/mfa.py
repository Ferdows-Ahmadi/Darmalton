import base64
import hashlib
import hmac
import secrets
import struct
import time
import uuid
from datetime import timedelta
from functools import wraps

from cryptography.fernet import InvalidToken
from django.contrib.auth import authenticate
from django.core.exceptions import ImproperlyConfigured
from django.db import transaction
from django.utils import timezone
from rest_framework.exceptions import APIException, PermissionDenied
from rest_framework_simplejwt.authentication import JWTAuthentication
from rest_framework_simplejwt.exceptions import AuthenticationFailed

from .authority import appointed_grant_manager
from .models import User
from .private_keys import private_cipher
from .security_models import SecurityEvent, StaffFactor
from .throttles import digest


class StaffFactorUnavailable(APIException):
    status_code = 503
    default_code = "staff_factor_unavailable"
    default_detail = "Staff authentication is temporarily unavailable."


def require_factor_key(fn):
    @wraps(fn)
    def wrapped(*args, **kwargs):
        try:
            return fn(*args, **kwargs)
        except (ImproperlyConfigured, InvalidToken):
            raise StaffFactorUnavailable() from None

    return wrapped


class StaffMfaRequired(PermissionDenied):
    default_code = "staff_mfa_required"
    default_detail = "Staff sign-in requires an authenticator or recovery code."


class EnrollmentRequired(PermissionDenied):
    default_code = "staff_enrollment_required"
    default_detail = "Contact the authorized operator for staff enrollment."


def is_staff_identity(user):
    return user.is_staff or user.is_superuser or user.role != User.Role.CUSTOMER


def event(user_id, action, actor_id=None):
    SecurityEvent.objects.create(
        actor_id=actor_id,
        resource_type="staff_factor",
        resource_id=user_id,
        action=action,
        purpose="staff_authentication",
    )


def totp(secret, step):
    mac = hmac.new(secret, struct.pack(">Q", step), hashlib.sha1).digest()
    offset = mac[-1] & 15
    value = int.from_bytes(mac[offset : offset + 4], "big") & 0x7FFFFFFF
    return f"{value % 1000000:06}"


def accept_step(factor, code):
    now = int(time.time()) // 30
    secret = private_cipher("darmalton-staff-totp-v1").decrypt(bytes(factor.secret))
    for step in range(now - 1, now + 2):
        if step > factor.last_step and hmac.compare_digest(totp(secret, step), code):
            factor.last_step = step
            return True
    return False


@require_factor_key
@transaction.atomic
def verify_staff(user, code):
    if not is_staff_identity(user):
        return None
    factor = StaffFactor.objects.select_for_update().filter(user=user, confirmed=True).first()
    if not factor:
        raise EnrollmentRequired()
    code = (code or "").strip().upper()
    if not code or not code.isascii() or len(code) > 64:
        raise StaffMfaRequired()
    if len(code) == 6 and code.isdigit() and accept_step(factor, code):
        factor.save(update_fields=("last_step",))
        event(user.pk, "totp_verified", user.pk)
        return str(factor.version)
    candidate = digest("mfa-recovery:" + str(user.pk), code)
    if candidate in factor.recovery:
        factor.recovery.remove(candidate)
        factor.save(update_fields=("recovery",))
        event(user.pk, "recovery_used", user.pk)
        return str(factor.version)
    raise StaffMfaRequired()


@transaction.atomic
def issue_invitation(user, reset=False, *, approver=None, approval_code=None):
    if reset:
        if not approver or approver.pk == user.pk:
            raise PermissionDenied()
        approver = User.objects.select_for_update().get(pk=approver.pk)
        if not appointed_grant_manager(approver):
            raise PermissionDenied()
        verify_staff(approver, approval_code)
    user = User.objects.select_for_update().get(pk=user.pk)
    if not user.is_active or not is_staff_identity(user):
        raise ValueError("An active staff account is required.")
    factor, _ = StaffFactor.objects.select_for_update().get_or_create(user=user)
    if (factor.confirmed or (factor.secret and not factor.invitation)) and not reset:
        raise ValueError("The account already has an active authenticator.")
    ticket = secrets.token_urlsafe(32)
    factor.invitation = digest("mfa-invitation", ticket)
    factor.expires_at = timezone.now() + timedelta(minutes=15)
    factor.confirmed = False
    factor.last_step = -1
    factor.version = uuid.uuid4()
    factor.recovery = []
    factor.secret = b""
    factor.save()
    event(user.pk, "factor_reset" if reset else "invitation_issued", approver.pk if reset else None)
    return ticket


@require_factor_key
@transaction.atomic
def enroll(request, email, password, ticket, code=None):
    user = authenticate(request=request, email=email.lower(), password=password)
    if not user or not is_staff_identity(user):
        raise EnrollmentRequired()
    factor = StaffFactor.objects.select_for_update().filter(user=user, confirmed=False).first()
    if not (
        factor
        and factor.expires_at
        and factor.expires_at > timezone.now()
        and hmac.compare_digest(factor.invitation, digest("mfa-invitation", ticket))
    ):
        raise EnrollmentRequired()
    cipher = private_cipher("darmalton-staff-totp-v1")
    if code is None:
        if not factor.secret:
            raw = secrets.token_bytes(20)
            factor.secret = cipher.encrypt(raw)
            factor.save(update_fields=("secret",))
        else:
            raw = cipher.decrypt(bytes(factor.secret))
        return {"secret": base64.b32encode(raw).decode().rstrip("=")}
    if not factor.secret or not accept_step(factor, code):
        raise StaffMfaRequired()
    codes = [secrets.token_hex(8).upper() for _ in range(8)]
    factor.recovery = [digest("mfa-recovery:" + str(user.pk), c) for c in codes]
    factor.invitation = ""
    factor.expires_at = None
    factor.confirmed = True
    factor.save()
    event(user.pk, "enrollment_confirmed", user.pk)
    return {"recovery_codes": codes}


def validate_session(user, claim):
    if is_staff_identity(user):
        factor = (
            StaffFactor.objects.filter(user=user, confirmed=True)
            .values_list("version", flat=True)
            .first()
        )
        if not factor or not hmac.compare_digest(str(factor), str(claim)):
            raise AuthenticationFailed("Session expired.", code="session_expired")
    elif claim is not None:
        raise AuthenticationFailed("Session expired.", code="session_expired")


class StaffBoundJWTAuthentication(JWTAuthentication):
    def get_user(self, validated_token):
        user = super().get_user(validated_token)
        validate_session(user, validated_token.get("staff_factor"))
        return user
