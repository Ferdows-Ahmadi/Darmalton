import base64
import ipaddress
import time
from concurrent.futures import ThreadPoolExecutor

import pytest
from cryptography.fernet import Fernet
from django.contrib.auth.models import Permission
from django.db import connection, connections
from django.test import RequestFactory
from django.urls import reverse
from rest_framework.exceptions import PermissionDenied, Throttled

from accounts.mfa import enroll, issue_invitation, totp
from accounts.models import User
from accounts.security_models import SecurityEvent
from accounts.throttles import client_address, consume


def test_staff_enrollment_recovery_and_session_revocation(user, api_client, tmp_path, settings):
    key = tmp_path / "synthetic.key"
    key.write_bytes(Fernet.generate_key())
    settings.PRIVATE_KEY_FILE = key
    user.role = User.Role.PHARMACIST
    user.save()
    creds = {"email": user.email, "password": "Strong-Test-Password-123!"}
    assert api_client.post(reverse("login"), creds, format="json").status_code == 403
    ticket = issue_invitation(user)
    info = enroll(None, **creds, ticket=ticket)
    step = int(time.time()) // 30
    code = totp(base64.b32decode(info["secret"]), step)
    recovery = enroll(None, **creds, ticket=ticket, code=code)["recovery_codes"][0]
    assert (
        api_client.post(reverse("login"), {**creds, "mfa_code": code}, format="json").status_code
        == 403
    )
    payload = api_client.post(reverse("login"), {**creds, "mfa_code": recovery}, format="json")
    assert payload.status_code == 200
    assert (
        api_client.post(
            reverse("login"), {**creds, "mfa_code": recovery}, format="json"
        ).status_code
        == 403
    )
    api_client.credentials(HTTP_AUTHORIZATION="Bearer " + payload.data["access"])
    assert api_client.get(reverse("me")).status_code == 200
    with pytest.raises(PermissionDenied):
        issue_invitation(user, reset=True)
    with pytest.raises(PermissionDenied):
        issue_invitation(user, reset=True, approver=user, approval_code=recovery)
    manager = User.objects.create_user(
        "manager@example.test",
        password=creds["password"],
        role=User.Role.ADMIN,
    )
    manager_credentials = {"email": manager.email, "password": creds["password"]}
    ticket = issue_invitation(manager)
    secret = enroll(None, **manager_credentials, ticket=ticket)["secret"]
    approved = totp(base64.b32decode(secret), int(time.time()) // 30)
    manager_recovery = enroll(None, **manager_credentials, ticket=ticket, code=approved)[
        "recovery_codes"
    ][0]
    with pytest.raises(PermissionDenied):
        issue_invitation(user, reset=True, approver=manager, approval_code=manager_recovery)
    manager.user_permissions.add(Permission.objects.get(codename="manage_clinical_grants"))
    with pytest.raises(PermissionDenied):
        issue_invitation(user, reset=True, approver=manager, approval_code="invalid")
    issue_invitation(user, reset=True, approver=manager, approval_code=manager_recovery)
    assert SecurityEvent.objects.filter(
        actor=manager, action="factor_reset", resource_id=user.pk
    ).exists()
    assert api_client.get(reverse("me")).status_code == 401
    api_client.credentials()
    assert (
        api_client.post(
            reverse("token-refresh"), {"refresh": payload.data["refresh"]}, format="json"
        ).status_code
        == 401
    )
    assert SecurityEvent.objects.filter(action="recovery_used", actor=user).count() == 1


def test_proxy_identity_requires_trusted_immediate_peer(settings):
    settings.TRUSTED_PROXY_NETWORKS = (ipaddress.ip_network("10.0.0.0/24"),)
    rf = RequestFactory()
    direct = rf.get("/", REMOTE_ADDR="192.0.2.11", HTTP_X_FORWARDED_FOR="192.0.2.12")
    assert str(client_address(direct)) == "192.0.2.11"
    proxied = rf.get("/", REMOTE_ADDR="10.0.0.2", HTTP_X_FORWARDED_FOR="192.0.2.11, 10.0.0.3")
    assert str(client_address(proxied)) == "192.0.2.11"


@pytest.mark.django_db(transaction=True)
def test_independent_connections_share_one_capped_bucket():
    if connection.vendor != "postgresql":
        pytest.skip("Requires independent PostgreSQL writers")

    def hit(_):
        try:
            consume("test", "synthetic-account", 4, 180)
            return True
        except Throttled:
            return False
        finally:
            connections.close_all()

    with ThreadPoolExecutor(8) as pool:
        assert sum(pool.map(hit, range(16))) == 4


@pytest.mark.parametrize("role", ["STAFF", "PHARMACIST", "ADMIN", "COURIER"])
def test_workforce_requires_enrollment_and_rejects_preexisting_customer_tokens(
    user, api_client, role
):
    from rest_framework_simplejwt.tokens import RefreshToken

    old = RefreshToken.for_user(user)
    user.role = role
    user.save()
    creds = {"email": user.email, "password": "Strong-Test-Password-123!"}
    assert api_client.post(reverse("login"), creds, format="json").status_code == 403
    assert (
        api_client.post(reverse("token-refresh"), {"refresh": str(old)}, format="json").status_code
        == 401
    )
    api_client.credentials(HTTP_AUTHORIZATION="Bearer " + str(old.access_token))
    assert api_client.get(reverse("me")).status_code == 401


def test_admin_boundary_requires_explicit_network(settings):
    from django.contrib.auth.models import AnonymousUser
    from django.http import HttpResponse

    from accounts.admin_security import AdminBoundaryMiddleware

    settings.PRODUCTION = True
    settings.ADMIN_NETWORKS = ()
    req = RequestFactory().get("/admin/", REMOTE_ADDR="192.0.2.3")
    req.user = AnonymousUser()
    boundary = AdminBoundaryMiddleware(lambda r: HttpResponse())
    assert boundary(req).status_code == 404
    settings.ADMIN_NETWORKS = (ipaddress.ip_network("192.0.2.3/32"),)
    assert boundary(req).status_code == 200
