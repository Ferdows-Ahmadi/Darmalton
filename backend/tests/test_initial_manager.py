import secrets
import time
from unittest.mock import patch
from uuid import uuid4

import pytest
from cryptography.fernet import Fernet
from django.core.management import call_command
from django.core.management.base import CommandError

from accounts.authority import appointed_grant_manager
from accounts.management.commands.appoint_initial_manager import appoint
from accounts.mfa import totp
from accounts.models import User
from accounts.private_keys import private_cipher
from accounts.security_models import SecurityEvent, StaffFactor

pytestmark = pytest.mark.django_db


def test_initial_appointment_needs_attendance_and_matching_decision(monkeypatch):
    identity, decision = uuid4(), uuid4()
    monkeypatch.delenv("DARMALTON_INITIAL_APPOINTMENT", raising=False)
    with (
        patch("sys.stdin.isatty", return_value=True),
        pytest.raises(CommandError, match="attended"),
    ):
        call_command("appoint_initial_manager", str(identity), "--decision", str(decision))
    monkeypatch.setenv("DARMALTON_INITIAL_APPOINTMENT", f"{identity}/{decision}")
    with (
        patch("sys.stdin.isatty", return_value=False),
        pytest.raises(CommandError, match="attended"),
    ):
        call_command("appoint_initial_manager", str(identity), "--decision", str(decision))


def test_initial_appointment_is_verified_audited_and_cannot_reopen(settings, tmp_path):
    key = tmp_path / "factor.key"
    key.write_bytes(Fernet.generate_key())
    settings.PRIVATE_KEY_FILE = str(key)
    password = secrets.token_urlsafe()
    admin = User.objects.create_superuser(email="admin-test@example.test", password=password)
    assert not appointed_grant_manager(admin)
    secret = secrets.token_bytes(20)
    StaffFactor.objects.create(
        user=admin, confirmed=True, secret=private_cipher("darmalton-staff-totp-v1").encrypt(secret)
    )
    details = {"identity": admin.pk, "decision": uuid4(), "password": password}
    with pytest.raises(CommandError, match="factor"):
        appoint(**details, code="")
    with pytest.raises(CommandError, match="verified"):
        appoint(**{**details, "password": ""}, code="")
    assert not appointed_grant_manager(admin)
    appoint(**details, code=totp(secret, int(time.time()) // 30))
    assert appointed_grant_manager(admin)
    assert (
        SecurityEvent.objects.filter(
            actor=admin, action="initial_manager_appointed", purpose=str(details["decision"])
        ).count()
        == 1
    )
    admin.user_permissions.clear()
    with pytest.raises(CommandError, match="commissioned"):
        appoint(**details, code="")
    assert not appointed_grant_manager(admin)
