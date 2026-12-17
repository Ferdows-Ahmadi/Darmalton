"""Commission an owner and delegate narrow workforce duties from the staff portal."""

import base64
import hmac
import re
import secrets
import uuid
from datetime import timedelta

from django.contrib.auth import authenticate
from django.contrib.auth.models import Permission
from django.contrib.auth.password_validation import validate_password
from django.core.exceptions import ValidationError as Invalid
from django.db import IntegrityError, transaction
from django.utils import timezone
from rest_framework.exceptions import PermissionDenied, ValidationError

from catalog.models import PharmacyBranch
from catalog.recall_models import ClinicalBranchAssignment
from operations.models import Delivery, DeliveryMembership

from .authority import appointed_grant_manager
from .mfa import EnrollmentRequired, StaffMfaRequired, accept_step, require_factor_key, verify_staff
from .models import User
from .private_keys import private_cipher
from .security_models import SecurityEvent, StaffActivation, StaffFactor
from .serializers import locked_actor
from .throttles import digest

CLINICAL = "PHARMACY"
Duty = DeliveryMembership.Duty
EMPLOYEE_ROLES = (
    User.Role.CONTENT,
    User.Role.STAFF,
    User.Role.PHARMACIST,
    User.Role.COURIER,
    User.Role.ADMIN,
)


def audit(user, actor, action, purpose="workforce"):
    SecurityEvent.objects.create(
        actor=actor,
        resource_type="staff_access",
        resource_id=user.pk,
        action=action,
        purpose=purpose,
    )


def delivery_manager(user, action):
    return (
        user.is_active
        and user.is_staff
        and user.role == User.Role.ADMIN
        and user.user_permissions.filter(
            content_type__app_label="operations",
            content_type__model="deliverymembership",
            codename=f"{action}_deliverymembership",
        ).exists()
    )


def is_manager(user):
    return user.is_staff and appointed_grant_manager(user)


def eligible_staff(user):
    return user.is_active and user.role in EMPLOYEE_ROLES and not user.verification_required


def ensure_initial():
    # Share the serialization point with the attended appointment command.
    permission = Permission.objects.select_for_update().get(
        content_type__app_label="accounts", codename="manage_clinical_grants"
    )
    if (
        permission.user_set.exists()
        or SecurityEvent.objects.filter(action="initial_manager_appointed").exists()
    ):
        raise PermissionDenied()
    return permission


@transaction.atomic
def owner_ticket(decision, owner_id=None, *, replace=False, new_owner=False):
    """Operator-only command. A nominated admin must prove their own original credentials."""
    if not decision.int or (owner_id and new_owner):
        raise PermissionDenied()
    private_cipher("darmalton-staff-totp-v1")
    ensure_initial()
    current = StaffActivation.objects.select_for_update().filter(owner_decision__isnull=False)
    if current.filter(expires_at__gt=timezone.now()).exists() and not replace:
        raise ValidationError("An owner invitation is pending. Use --replace to revoke it.")
    current.delete()
    target = None
    version = None
    eligible = User.objects.filter(
        is_active=True,
        role=User.Role.ADMIN,
        is_staff=True,
        is_superuser=True,
        verification_required=False,
    )
    if not new_owner and not eligible.exists():
        raise PermissionDenied()
    if owner_id:
        target = (
            eligible.select_for_update()
            .filter(
                pk=owner_id,
                is_active=True,
                role=User.Role.ADMIN,
                is_staff=True,
                verification_required=False,
            )
            .first()
        )
        if not target or not target.has_usable_password():
            raise PermissionDenied()
        factor, _ = StaffFactor.objects.select_for_update().get_or_create(user=target)
        if not factor.confirmed and (factor.secret or factor.invitation):
            raise PermissionDenied()
        version = factor.version
    ticket = secrets.token_urlsafe(32)
    invitation = StaffActivation.objects.create(
        target=target,
        new_owner=new_owner,
        version=version,
        owner_decision=decision,
        ticket=digest("staff-setup", ticket),
        expires_at=timezone.now() + timedelta(hours=24),
    )
    SecurityEvent.objects.create(
        resource_id=invitation.pk,
        resource_type="staff_invitation",
        action="owner_activation_issued",
        purpose=str(decision),
    )
    return ticket


def grant_owner(user, permission, decision):
    # Superuser, dispensing authority and finance duty are never implicit.
    grants = Permission.objects.filter(
        content_type__app_label="operations",
        content_type__model="deliverymembership",
        codename__in=("add_deliverymembership", "delete_deliverymembership"),
    )
    if grants.count() != 2:
        raise PermissionDenied()
    activity = Permission.objects.get(
        content_type__app_label="accounts", codename="view_securityevent"
    )
    user.user_permissions.add(permission, activity, *grants)
    SecurityEvent.objects.create(
        actor=user,
        resource_type="administrator",
        resource_id=user.pk,
        action="initial_manager_appointed",
        purpose=str(decision),
    )


def ensure_manageable(actor, user):
    if (
        not is_manager(actor)
        or user.pk == actor.pk
        or user.is_superuser
        or appointed_grant_manager(user)
        or not eligible_staff(user)
    ):
        raise PermissionDenied()


def issue_employee(actor, user, *, reset=False):
    """Called only after the administrator's personal step-up check."""
    ensure_manageable(actor, user)
    private_cipher("darmalton-staff-totp-v1")
    factor, _ = StaffFactor.objects.select_for_update().get_or_create(user=user)
    if bool(factor.confirmed or (factor.secret and not factor.invitation)) != reset:
        raise ValidationError({"action": "Refresh the account and check enrollment."})
    if StaffActivation.objects.filter(target=user, owner_decision__isnull=False).exists():
        raise PermissionDenied()
    # Retire all earlier login sessions, legacy setup codes and recovery codes.
    factor.invitation = ""
    factor.secret = b""
    factor.confirmed = False
    factor.last_step = -1
    factor.version = uuid.uuid4()
    factor.expires_at = None
    factor.recovery = []
    factor.save()
    code = secrets.token_urlsafe(32)
    expires = timezone.now() + timedelta(minutes=15)
    StaffActivation.objects.update_or_create(
        target=user,
        defaults={
            "ticket": digest("staff-setup", code),
            "version": factor.version,
            "issuer": actor,
            "expires_at": expires,
            "secret": b"",
            "binding": "",
        },
    )
    audit(user, actor, "factor_reset" if reset else "staff_invited")
    return {"ticket": code, "expires_at": expires}


def duty_choices(user):
    return {
        User.Role.PHARMACIST: [CLINICAL],
        User.Role.ADMIN: [Duty.FINANCE, Duty.DISPATCH],
        User.Role.STAFF: [Duty.DISPATCH, Duty.FINANCE],
        User.Role.COURIER: [Duty.COURIER],
    }.get(user.role, [])


def grant_branch(actor, user, duty, branch_id, *, remove=False):
    if (
        actor.pk == user.pk
        or user.role not in EMPLOYEE_ROLES
        or user.is_superuser
        or appointed_grant_manager(user)
    ):
        raise PermissionDenied()
    if not remove and (duty not in duty_choices(user) or not user.is_active):
        raise ValidationError({"duty": "Check the account role and branch."})
    branches = PharmacyBranch.objects.select_for_update()
    if not remove:
        branches = branches.filter(status=PharmacyBranch.Status.ACTIVE)
    branch = branches.filter(pk=branch_id).first()
    if not branch:
        raise ValidationError({"branch": "Select an available branch."})
    if duty == CLINICAL:
        if not is_manager(actor):
            raise PermissionDenied()
        items = ClinicalBranchAssignment.objects.filter(user=user, branch=branch)
    else:
        if not delivery_manager(actor, "delete" if remove else "add"):
            raise PermissionDenied()
        if user.role == User.Role.COURIER and (user.is_staff or user.is_superuser):
            raise PermissionDenied()
        memberships = DeliveryMembership.objects.filter(user=user, branch=branch)
        if not remove and memberships.exclude(duty=duty).exists():
            raise ValidationError({"duty": "Keep branch duties separate."})
        items = memberships.filter(duty=duty)
        if (
            remove
            and duty == Duty.COURIER
            and Delivery.objects.filter(
                courier=user,
                order__branch=branch,
                state__in=(Delivery.State.ASSIGNED, Delivery.State.IN_TRANSIT),
            ).exists()
        ):
            raise ValidationError({"work": "Resolve active deliveries first."})
    if remove:
        if not items.delete()[0]:
            raise ValidationError({"duty": "The assignment has already changed."})
    else:
        if items.exists():
            raise ValidationError({"duty": "Already assigned."})
        if duty == CLINICAL:
            ClinicalBranchAssignment.objects.create(user=user, branch=branch)
        else:
            DeliveryMembership.objects.create(user=user, branch=branch, duty=duty)
    audit(user, actor, ("revoked_" if remove else "assigned_") + duty.lower(), str(branch.pk))


@transaction.atomic
def manage(actor, *, action, approval, target=None, branch=None, duty=None, **account):
    candidate = None
    if action != "create":
        candidate = User.objects.filter(pk=target).exclude(role=User.Role.CUSTOMER).first()
        if not candidate:
            raise PermissionDenied()
    actor, user = locked_actor(actor, candidate)
    if not actor.is_staff or actor.role != User.Role.ADMIN or user == actor:
        raise PermissionDenied()
    verify_staff(actor, approval)
    if action == "create":
        if not is_manager(actor):
            raise PermissionDenied()
        if set(account) - {
            "role",
            "email",
            "phone",
            "first_name",
            "last_name",
            "preferred_language",
        }:
            raise PermissionDenied()
        if bool(branch) != bool(duty):
            raise ValidationError({"branch": "Choose a branch and duty together."})
        if not account.get("email") or account.get("role") not in EMPLOYEE_ROLES:
            raise ValidationError({"email": "Choose an employee address and role."})
        try:
            with transaction.atomic():
                user = User.objects.create_user(
                    **account,
                    is_staff=account["role"] not in (User.Role.COURIER, User.Role.CONTENT),
                )
        except IntegrityError as exc:
            raise ValidationError({"email": "That email or phone is already in use."}) from exc
        audit(user, actor, "staff_created")
        if branch:
            grant_branch(actor, user, duty, branch)
        return issue_employee(actor, user)
    if action in {"invite", "reset"}:
        return issue_employee(actor, user, reset=action == "reset")
    if action not in {"assign", "revoke"} or not branch or not duty:
        raise ValidationError({"branch": "Select a branch and duty."})
    grant_branch(actor, user, duty, branch, remove=action == "revoke")
    return {"updated": True}


def setup_digest(email, password):
    return digest("staff-proof", email + "\0" + password)


def validate_new(password, user):
    try:
        validate_password(password, user)
    except Invalid as exc:
        raise ValidationError({"password": exc.messages}) from exc


def finish_factor(user, factor):
    codes = [secrets.token_hex(8).upper() for _ in range(8)]
    factor.version = uuid.uuid4()
    factor.invitation = ""
    factor.expires_at = None
    factor.recovery = [digest("mfa-recovery:" + str(user.pk), c) for c in codes]
    factor.confirmed = True
    factor.save()
    audit(user, user, "enrollment_confirmed")
    return {"recovery_codes": codes}


def start_recovery(email, password, recovery):
    """A saved, single-use recovery code replaces a lost device without a prior session."""
    user = authenticate(email=email, password=password)
    if not user or not eligible_staff(user):
        raise EnrollmentRequired()
    current = User.objects.select_for_update().get(pk=user.pk)
    if current.password != user.password or current.email != email or not eligible_staff(current):
        raise EnrollmentRequired()
    try:
        version = verify_staff(current, recovery)
    except StaffMfaRequired as exc:
        raise EnrollmentRequired() from exc
    StaffActivation.objects.filter(target=current, expires_at__lte=timezone.now()).delete()
    if StaffActivation.objects.filter(target=current, owner_decision__isnull=False).exists():
        raise EnrollmentRequired()
    invitation, _ = StaffActivation.objects.update_or_create(
        target=current,
        defaults={
            "issuer": current,
            "version": version,
            "ticket": digest("staff-recovery", secrets.token_urlsafe(32)),
            "expires_at": timezone.now() + timedelta(minutes=15),
        },
    )
    return challenge(invitation, email, password)


def challenge(invitation, email, password):
    raw = secrets.token_bytes(20)
    confirmation = secrets.token_urlsafe(32)
    invitation.ticket = digest("staff-confirm", confirmation)
    invitation.binding = setup_digest(email, password)
    invitation.secret = private_cipher("darmalton-staff-totp-v1").encrypt(raw)
    invitation.expires_at = min(invitation.expires_at, timezone.now() + timedelta(minutes=15))
    invitation.save()
    return {"secret": base64.b32encode(raw).decode().rstrip("="), "confirmation": confirmation}


@require_factor_key
@transaction.atomic
def activate(*, ticket, email, password, code=None):
    """Exchange a bearer code once, then confirm the authenticator in the same browser."""
    email = email.strip().lower()
    if not code and re.fullmatch(r"[a-fA-F0-9]{16}", ticket):
        return start_recovery(email, password, ticket)
    key = digest("staff-confirm" if code else "staff-setup", ticket)
    hint = StaffActivation.objects.filter(ticket=key).first()
    if hint is None:
        raise EnrollmentRequired()
    permission = ensure_initial() if hint.owner_decision else None
    identities = {
        u.pk: u
        for u in User.objects.select_for_update()
        .filter(pk__in=[hint.target_id, hint.issuer_id])
        .order_by("pk")
    }
    user = identities.get(hint.target_id)
    actor = identities.get(hint.issuer_id)
    factor = None
    if hint.target_id:
        if not user or user.email != email or not eligible_staff(user):
            raise EnrollmentRequired()
        factor = (
            StaffFactor.objects.select_for_update().filter(user=user, version=hint.version).first()
        )
        if not factor:
            raise EnrollmentRequired()
    invitation = (
        StaffActivation.objects.select_for_update()
        .filter(pk=hint.pk, ticket=key, expires_at__gt=timezone.now(), version=hint.version)
        .first()
    )
    if not invitation:
        raise EnrollmentRequired()
    recovery = bool(actor and actor == user)
    if permission:
        if not invitation.new_owner and not user:
            user = (
                User.objects.select_for_update()
                .filter(
                    email=email,
                    is_active=True,
                    is_staff=True,
                    is_superuser=True,
                    role=User.Role.ADMIN,
                    verification_required=False,
                )
                .first()
            )
            if not user:
                raise EnrollmentRequired()
            StaffActivation.objects.filter(target=user, expires_at__lte=timezone.now()).delete()
            if StaffActivation.objects.filter(target=user).exists():
                raise EnrollmentRequired()
            factor, _ = StaffFactor.objects.select_for_update().get_or_create(user=user)
            if not factor.confirmed and (factor.secret or factor.invitation):
                raise EnrollmentRequired()
            invitation.target = user
            invitation.version = factor.version
        if user:
            if (
                user.role != User.Role.ADMIN
                or not user.is_superuser
                or not user.is_staff
                or not user.check_password(password)
            ):
                raise EnrollmentRequired()
            if factor.confirmed:
                if not code:
                    confirmation = secrets.token_urlsafe(32)
                    invitation.ticket = digest("staff-confirm", confirmation)
                    invitation.expires_at = min(
                        invitation.expires_at, timezone.now() + timedelta(minutes=15)
                    )
                    invitation.save()
                    return {"existing": True, "confirmation": confirmation}
                verify_staff(user, code)
                grant_owner(user, permission, invitation.owner_decision)
                invitation.delete()
                return {"activated": True}
        elif User.objects.filter(email__iexact=email).exists():
            raise EnrollmentRequired()
    elif recovery:
        if not code or not factor.confirmed or not user.check_password(password):
            raise EnrollmentRequired()
    else:
        if not actor or not user or factor.confirmed:
            raise EnrollmentRequired()
        ensure_manageable(actor, user)
    if not user or (not permission and not recovery):
        validate_new(password, user or User(email=email))
    if not code:
        return challenge(invitation, email, password)
    if not hmac.compare_digest(invitation.binding, setup_digest(email, password)):
        raise EnrollmentRequired()
    if not user:
        try:
            with transaction.atomic():
                user = User.objects.create_user(
                    email=email, password=password, role=User.Role.ADMIN, is_staff=True
                )
        except IntegrityError as exc:
            raise EnrollmentRequired() from exc
        factor = StaffFactor(user=user)
    factor.secret = bytes(invitation.secret)
    factor.last_step = -1
    if len(code) != 6 or not accept_step(factor, code):
        raise StaffMfaRequired()
    if recovery:
        audit(user, user, "factor_reset")
    elif not permission:
        user.set_password(password)
        user.save(update_fields=["password", "updated_at"])
    result = finish_factor(user, factor)
    if permission:
        grant_owner(user, permission, invitation.owner_decision)
    invitation.delete()
    return result
