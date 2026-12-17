"""Opt-in, synthetic Django → Flutter → PostgreSQL acceptance on a loopback live server."""

import base64
import os
import secrets
import shutil
import subprocess
import time
from pathlib import Path
from urllib.parse import urlparse

import pytest
from accounts.mfa import enroll, issue_invitation, totp
from cryptography.fernet import Fernet
from django.db import connection
from operations.models import CourierLocation
from tests.conftest import branch, isolated_account_mail, medicine, user  # noqa: F401
from tests.test_delivery import assigned, ready_order, team  # noqa: F401

target = urlparse(os.environ.get("DATABASE_URL", ""))
if (
    target.hostname != "127.0.0.1"
    or target.path != "/integratedrider"
    or os.environ.get("DJANGO_PRODUCTION", "false").lower() != "false"
):
    pytest.skip("Requires the disposable loopback PostgreSQL database.", allow_module_level=True)
pytestmark = pytest.mark.django_db(transaction=True)


def credentials(actor):
    password = secrets.token_urlsafe(24)
    actor.set_password(password)
    actor.save()
    login = {"email": actor.email, "password": password}
    ticket = issue_invitation(actor)
    secret = enroll(None, **login, ticket=ticket)["secret"]
    code = totp(base64.b32decode(secret), int(time.time()) // 30)
    recovery = enroll(None, **login, ticket=ticket, code=code)["recovery_codes"][0]
    return {**login, "mfa_code": recovery}


def test_loopback_contract(live_server, settings, tmp_path, assigned, team):  # noqa: F811
    assert not settings.PRODUCTION
    assert connection.vendor == "postgresql"
    assert connection.settings_dict["HOST"] == "127.0.0.1"
    assert connection.settings_dict["NAME"] == "test_integratedrider"
    assert urlparse(live_server.url).hostname in {"localhost", "127.0.0.1"}
    settings.STATIC_ROOT = str(tmp_path / "collected")
    Path(settings.STATIC_ROOT).mkdir()
    key = tmp_path / "synthetic.key"
    key.write_bytes(Fernet.generate_key())
    settings.PRIVATE_KEY_FILE = key
    try:
        _run(live_server.url, tmp_path, assigned, team)
    finally:
        key.unlink(missing_ok=True)


def _run(url, tmp, delivery, actors):
    rider, admin = actors["rider"], actors["cashier"]
    admin.role = "ADMIN"
    customer = delivery.order.customer
    # Only disposable test data and single-use codes cross the process boundary.
    env = {k: v for k, v in os.environ.items() if not k.startswith(("DJANGO", "PG", "DATABASE"))}
    env["LOOPBACK"] = url
    env["BARRIER"] = str(tmp)
    env["ORDER_ID"] = str(delivery.order_id)
    env["BUYER_EMAIL"] = customer.email
    env["BUYER_PASSWORD"] = secrets.token_urlsafe(24)
    customer.set_password(env["BUYER_PASSWORD"])
    customer.save()
    for role, actor in [("RIDER", rider), ("ADMIN", admin)]:
        for field, value in credentials(actor).items():
            env[role + "_" + field.upper()] = value
    command = [
        shutil.which("flutter"),
        "test",
        "--no-pub",
        "-r",
        "expanded",
        "integration/real.dart",
    ]
    with subprocess.Popen(command, cwd=Path(__file__).parents[1], env=env) as child:
        deadline = time.monotonic() + 150
        revoked = False
        while child.poll() is None:
            if time.monotonic() > deadline:
                child.terminate()
                raise TimeoutError("Courier integration test exceeded the time budget")
            if not revoked and (tmp / "revoke").exists():
                rider.is_active = False
                rider.save(update_fields=["is_active"])
                revoked = True
                (tmp / "revoked").touch()
            time.sleep(0.1)
        assert child.wait() == 0
        assert revoked
    delivery.refresh_from_db()
    assert delivery.state == "DELIVERED"
    assert delivery.collected == delivery.remitted == delivery.expected
    assert not CourierLocation.objects.filter(delivery=delivery).exists()
    assert list(delivery.events.values_list("action", flat=True)) == [
        "ASSIGN",
        "ACCEPT",
        "PICKUP",
        "START",
        "DELIVER",
        "HANDOVER_CASH",
        "SETTLE",
    ]
