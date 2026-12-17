import base64
import secrets
import time
from datetime import timedelta
from io import StringIO
from uuid import uuid4

import pytest
from cryptography.fernet import Fernet
from django.contrib.auth.models import Permission
from django.core.management import call_command
from django.core.management.base import CommandError
from django.utils import timezone
from rest_framework.exceptions import PermissionDenied, ValidationError
from rest_framework.test import APIClient

from accounts.authority import appointed_grant_manager
from accounts.mfa import EnrollmentRequired, StaffMfaRequired, totp
from accounts.models import User
from accounts.private_keys import private_cipher
from accounts.security_models import SecurityEvent, StaffActivation, StaffFactor
from accounts.throttles import digest
from accounts.workforce import activate, manage, owner_ticket
from catalog.recall_models import ClinicalBranchAssignment
from common.capabilities import has_pharmaceutical_authority
from operations.models import DeliveryMembership

pytestmark = pytest.mark.django_db
ACTIVATE = "/api/v1/auth/staff/activate/"
ACCESS = "/api/v1/auth/staff/access/"


@pytest.fixture(autouse=True)
def private_key(tmp_path, settings):
    path = tmp_path / "factor"
    path.write_bytes(Fernet.generate_key())
    settings.PRIVATE_KEY_FILE = str(path)
    settings.PASSWORD_HASHERS = ["django.contrib.auth.hashers.MD5PasswordHasher"]


def otp(secret):
    return totp(secret, int(time.time()) // 30)


@pytest.fixture
def manager():
    user = User.objects.create_user(
        "owner@example.test", role="ADMIN", password=secrets.token_urlsafe(), is_staff=True
    )
    user.user_permissions.add(
        *Permission.objects.filter(
            codename__in=[
                "manage_clinical_grants",
                "add_deliverymembership",
                "delete_deliverymembership",
                "view_securityevent",
            ]
        )
    )
    secret = secrets.token_bytes(20)
    factor = StaffFactor.objects.create(
        user=user, confirmed=True, secret=private_cipher("darmalton-staff-totp-v1").encrypt(secret)
    )
    return user, secret, factor


def begin(client, params):
    response = client.post(ACTIVATE, params, format="json")
    assert response.status_code == 200, response.status_code
    assert "no-store" in response["Cache-Control"]
    assert response.data.keys() == {"secret", "confirmation"}
    return {
        **params,
        "ticket": response.data["confirmation"],
        "code": otp(base64.b32decode(response.data["secret"])),
    }


def test_owner_and_pharmacist_complete_personal_setup(api_client, tmp_path, branch):
    decision = uuid4()
    output = tmp_path / "private"
    log = StringIO()
    call_command(
        "issue_owner_activation",
        str(output),
        "--decision",
        str(decision),
        "--new-owner",
        stdout=log,
    )
    ticket = output.read_text()
    pending = StaffActivation.objects.get()
    assert pending.ticket != ticket and ticket not in log.getvalue()
    assert User.objects.count() == 0
    owner = {"ticket": ticket, "email": "founder@example.test", "password": secrets.token_urlsafe()}
    confirmation = begin(api_client, owner)
    assert api_client.post(ACTIVATE, owner, format="json").status_code == 403
    assert User.objects.count() == 0
    result = api_client.post(ACTIVATE, confirmation, format="json")
    assert result.status_code == 200
    assert len(result.data["recovery_codes"]) == 8
    assert not StaffActivation.objects.exists()
    owner_user = User.objects.get(email=owner["email"])
    assert owner_user.is_staff and not owner_user.is_superuser
    assert appointed_grant_manager(owner_user) and not has_pharmaceutical_authority(owner_user)
    assert not owner_user.delivery_memberships.exists()
    assert api_client.post(ACTIVATE, confirmation, format="json").status_code == 403
    with pytest.raises(PermissionDenied):
        owner_ticket(uuid4())
    auth = api_client.post(
        "/api/v1/auth/login/",
        {**owner, "mfa_code": result.data["recovery_codes"][0]},
        format="json",
    )
    assert auth.status_code == 200
    api_client.credentials(HTTP_AUTHORIZATION="Bearer " + auth.data["access"])
    assert api_client.get(ACCESS).data["grant"]
    enrolled = StaffFactor.objects.get(user=owner_user)
    secret = private_cipher("darmalton-staff-totp-v1").decrypt(bytes(enrolled.secret))
    invitation = api_client.post(
        ACCESS,
        {
            "action": "create",
            "first_name": "Local",
            "email": "pharmacist@example.test",
            "role": "PHARMACIST",
            "branch": str(branch.pk),
            "duty": "PHARMACY",
            "approval": totp(secret, enrolled.last_step + 1),
        },
        format="json",
    )
    assert invitation.status_code == 200
    assert "no-store" in invitation["Cache-Control"]
    pharmacist = User.objects.get(role="PHARMACIST")
    assert not pharmacist.has_usable_password()
    assert ClinicalBranchAssignment.objects.filter(user=pharmacist, branch=branch).exists()
    login = {"email": pharmacist.email, "password": secrets.token_urlsafe()}
    private = APIClient()
    staff = begin(private, {**login, "ticket": invitation.data["ticket"]})
    receipt = private.post(ACTIVATE, staff, format="json")
    assert receipt.status_code == 200
    assert private.post("/api/v1/auth/login/", login, format="json").status_code == 403
    login["mfa_code"] = receipt.data["recovery_codes"].pop()
    response = private.post("/api/v1/auth/login/", login, format="json")
    assert response.status_code == 200
    private.credentials(HTTP_AUTHORIZATION="Bearer " + response.data["access"])
    assert private.get("/api/v1/auth/me/").data["can_review_prescriptions"]
    assert private.get(ACCESS).status_code == 403
    details = api_client.get(ACCESS, {"employee": pharmacist.pk})
    assert details.data["status"] == "active"
    assert details.data["assignments"][0]["name"] == branch.name
    assert any(event["action"] == "staff_login" for event in details.data["activity"])
    assert all(
        key not in str(details.data) for key in ["ticket", "recovery_codes", staff["ticket"]]
    )
    assert (
        api_client.patch(
            f"/api/v1/auth/staff/users/{pharmacist.pk}/", {"is_active": False}, format="json"
        ).status_code
        == 200
    )
    assert private.get("/api/v1/auth/me/").status_code == 401
    assert not User.objects.get(pk=pharmacist.pk).is_active


def test_appointed_owner_cannot_be_replaced_even_after_revocation(manager):
    user, _, _ = manager
    with pytest.raises(PermissionDenied):
        owner_ticket(uuid4())
    SecurityEvent.objects.create(
        actor=user,
        resource_id=user.pk,
        resource_type="administrator",
        action="initial_manager_appointed",
        purpose=str(uuid4()),
    )
    user.user_permissions.clear()
    with pytest.raises(PermissionDenied):
        owner_ticket(uuid4())


def test_commissioning_expiry_replacement_and_unrelated_identity(tmp_path, user):
    decision = uuid4()
    first = owner_ticket(decision, new_owner=True)
    with pytest.raises(ValidationError):
        owner_ticket(decision)
    with pytest.raises(PermissionDenied):
        owner_ticket(decision, user.pk, replace=True)
    guard = tmp_path / "existing"
    guard.write_text("unchanged")
    with pytest.raises(CommandError):
        call_command(
            "issue_owner_activation",
            str(guard),
            "--decision",
            str(decision),
            "--replace",
            "--new-owner",
        )
    assert guard.read_text() == "unchanged"
    params = {"email": user.email, "password": secrets.token_urlsafe(), "ticket": first}
    with pytest.raises(EnrollmentRequired):
        activate(**params)
    params["email"] = "owner@example.test"
    ticket = owner_ticket(decision, replace=True, new_owner=True)
    with pytest.raises(EnrollmentRequired):
        activate(**params)
    StaffActivation.objects.update(expires_at=timezone.now() - timedelta(seconds=5))
    with pytest.raises(EnrollmentRequired):
        activate(**{**params, "ticket": ticket})
    assert User.objects.count() == 1


def test_default_owner_ticket_only_accepts_existing_superuser(api_client, user):
    with pytest.raises(PermissionDenied):
        owner_ticket(uuid4())
    password = secrets.token_urlsafe()
    owner = User.objects.create_superuser("existing@example.test", password=password)
    ticket = owner_ticket(uuid4())
    with pytest.raises(EnrollmentRequired):
        activate(ticket=ticket, email="new@example.test", password=password)
    with pytest.raises(EnrollmentRequired):
        activate(ticket=ticket, email=user.email, password=password)
    with pytest.raises(EnrollmentRequired):
        activate(ticket=ticket, email=owner.email, password=secrets.token_urlsafe())
    assert User.objects.count() == 2 and not appointed_grant_manager(owner)
    claim = begin(api_client, {"email": owner.email, "password": password, "ticket": ticket})
    assert not appointed_grant_manager(owner)
    assert api_client.post(ACTIVATE, claim, format="json").status_code == 200
    assert appointed_grant_manager(owner)
    assert User.objects.count() == 2
    assert User.objects.get(pk=owner.pk).password == owner.password


def test_lost_device_recovery_needs_password_and_an_unused_code(manager, api_client):
    user, raw, factor = manager
    password = secrets.token_urlsafe()
    user.set_password(password)
    user.save()
    factor.refresh_from_db()
    version = factor.version
    recovery = secrets.token_hex(8).upper()
    factor.recovery = [digest("mfa-recovery:" + str(user.pk), recovery)]
    factor.save()
    params = {"ticket": recovery, "email": user.email, "password": password}
    with pytest.raises(EnrollmentRequired):
        activate(**{**params, "password": secrets.token_urlsafe()})
    with pytest.raises(EnrollmentRequired):
        activate(**{**params, "ticket": secrets.token_hex(8)})
    proof = begin(api_client, params)
    with pytest.raises(EnrollmentRequired):
        activate(**params)
    factor.refresh_from_db()
    assert factor.version == version and factor.confirmed and not factor.recovery
    with pytest.raises(EnrollmentRequired):
        activate(**{**proof, "password": secrets.token_urlsafe()})
    codes = activate(**proof)["recovery_codes"]
    factor.refresh_from_db()
    assert len(codes) == 8 and factor.confirmed and version != factor.version
    assert private_cipher("darmalton-staff-totp-v1").decrypt(bytes(factor.secret)) != raw
    assert appointed_grant_manager(user) and not StaffActivation.objects.exists()
    assert User.objects.get(pk=user.pk).password == user.password
    with pytest.raises(EnrollmentRequired):
        activate(**proof)


def test_nominated_administrator_proves_existing_password_and_factor():
    password = secrets.token_urlsafe()
    owner = User.objects.create_user(
        "current@example.test", password=password, role="ADMIN", is_staff=True, is_superuser=True
    )
    raw = secrets.token_bytes(20)
    StaffFactor.objects.create(
        user=owner, confirmed=True, secret=private_cipher("darmalton-staff-totp-v1").encrypt(raw)
    )
    ticket = owner_ticket(uuid4(), owner.pk)
    with pytest.raises(EnrollmentRequired):
        activate(email=owner.email, password=secrets.token_urlsafe(), ticket=ticket)
    data = activate(email=owner.email, password=password, ticket=ticket)
    assert data.keys() == {"existing", "confirmation"}
    assert not appointed_grant_manager(owner)
    result = activate(
        email=owner.email, password=password, ticket=data["confirmation"], code=otp(raw)
    )
    assert result == {"activated": True}
    assert appointed_grant_manager(owner)
    owner.refresh_from_db()
    assert owner.is_superuser and User.objects.count() == 1


def test_duties_require_direct_grants_and_dedicated_roles(manager, branch):
    actor, raw, factor = manager
    clerk = User.objects.create_user("clerk@example.test", role="STAFF", is_staff=True)
    actor.user_permissions.remove(Permission.objects.get(codename="add_deliverymembership"))
    info = dict(target=clerk.pk, branch=branch.pk, duty="DISPATCH", approval=otp(raw))
    with pytest.raises(PermissionDenied):
        manage(actor, action="assign", **info)
    actor.user_permissions.add(Permission.objects.get(codename="add_deliverymembership"))
    with pytest.raises(ValidationError):
        manage(actor, action="assign", **{**info, "duty": "COURIER"})
    manage(actor, action="assign", **info)
    assert DeliveryMembership.objects.filter(user=clerk, duty="DISPATCH", branch=branch).exists()
    factor.refresh_from_db()
    info["approval"] = totp(raw, factor.last_step + 1)
    with pytest.raises(ValidationError):
        manage(actor, action="assign", **{**info, "duty": "FINANCE"})
    manage(actor, action="revoke", **info)
    assert not clerk.delivery_memberships.exists()


@pytest.mark.parametrize("action", ["reset", "invite", "assign"])
def test_staff_cannot_grant_self_or_take_over_manager(manager, action, branch):
    user, secret, _ = manager
    with pytest.raises(PermissionDenied):
        manage(
            user,
            action=action,
            target=user.pk,
            approval=otp(secret),
            branch=branch.pk,
            duty="FINANCE",
        )
    stranger = User.objects.create_superuser("other@example.test", password=secrets.token_urlsafe())
    with pytest.raises(PermissionDenied):
        manage(user, action="reset", target=stranger.pk, approval=otp(secret))
    with pytest.raises(PermissionDenied):
        manage(
            user,
            action="assign",
            target=stranger.pk,
            approval=otp(secret),
            branch=branch.pk,
            duty="FINANCE",
        )
    assert not StaffActivation.objects.exists()


def test_recovery_revokes_old_factor_and_restricts_employee(manager):
    actor, secret, _ = manager
    employee = User.objects.create_user(
        "courier@example.test", role="COURIER", password=secrets.token_urlsafe()
    )
    factor = StaffFactor.objects.create(user=employee, confirmed=True)
    previous = factor.version
    with pytest.raises(StaffMfaRequired):
        manage(actor, action="reset", target=employee.pk, approval="invalid")
    with pytest.raises(ValidationError):
        manage(actor, action="invite", target=employee.pk, approval=otp(secret))
    result = manage(actor, action="reset", target=employee.pk, approval=otp(secret))
    factor.refresh_from_db()
    assert factor.version != previous and not factor.confirmed
    credentials = dict(
        email=employee.email, password=secrets.token_urlsafe(), ticket=result["ticket"]
    )
    started = activate(**credentials)
    employee.is_active = False
    employee.save()
    with pytest.raises(EnrollmentRequired):
        activate(
            **{**credentials, "ticket": started["confirmation"]},
            code=otp(base64.b32decode(started["secret"])),
        )


def test_unconfirmed_invitation_requires_active_issuer_and_bound_credentials(manager):
    actor, secret, _ = manager
    employee = User.objects.create_user("employee@example.test", role="STAFF", is_staff=True)
    result = manage(actor, action="invite", target=employee.pk, approval=otp(secret))
    credentials = dict(
        email=employee.email, password=secrets.token_urlsafe(), ticket=result["ticket"]
    )
    started = activate(**credentials)
    credentials["ticket"] = started["confirmation"]
    code = otp(base64.b32decode(started["secret"]))
    with pytest.raises(EnrollmentRequired):
        activate(**{**credentials, "password": secrets.token_urlsafe()}, code=code)
    actor.user_permissions.clear()
    with pytest.raises(PermissionDenied):
        activate(**credentials, code=code)
    assert not employee.stafffactor.confirmed
