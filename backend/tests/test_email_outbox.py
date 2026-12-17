import re
from datetime import timedelta
from unittest.mock import patch
from urllib.parse import parse_qs, urlsplit

import pytest
from django.utils import timezone

from accounts.email_actions import confirm, issue
from accounts.email_outbox import dispatch_account_email
from accounts.models import EmailAction

pytestmark = pytest.mark.django_db


def test_queued_mail_retries_same_link_and_honors_customer_language(user, settings, mailoutbox):
    settings.ACCOUNT_EMAIL_QUEUED = True
    user.preferred_language = "ps"
    user.save()
    issue(user, "verify", user.email)
    assert not mailoutbox
    with patch("accounts.email_outbox.EmailMessage.send", side_effect=OSError):
        assert dispatch_account_email()
    row = EmailAction.objects.get()
    assert row.delivery_attempts == 1 and row.next_delivery_at > timezone.now()
    assert not dispatch_account_email()
    EmailAction.objects.update(next_delivery_at=timezone.now())
    assert dispatch_account_email() and not dispatch_account_email()
    assert len(mailoutbox) == 1 and "تایید" in mailoutbox[0].subject
    url = next(line for line in mailoutbox[0].body.splitlines() if line.startswith("https:"))
    token = parse_qs(urlsplit(url).fragment)["token"][0]
    assert re.fullmatch(r"[A-Za-z0-9_-]{43}", token)
    assert token not in (row.pk, row.delivery_nonce)
    confirm(token, "verify")
    assert not EmailAction.objects.exists()


def test_superseded_or_expired_actions_are_not_delivered(user, settings, mailoutbox):
    settings.ACCOUNT_EMAIL_QUEUED = True
    issue(user, "verify", user.email)
    issue(user, "verify", user.email)
    assert EmailAction.objects.count() == 1
    EmailAction.objects.update(expires_at=timezone.now() - timedelta(seconds=1))
    assert not dispatch_account_email() and not mailoutbox


def test_bounded_retries_record_terminal_failure(user, settings):
    settings.ACCOUNT_EMAIL_QUEUED = True
    issue(user, "verify", user.email)
    with patch("accounts.email_outbox.EmailMessage.send", return_value=0):
        for _ in range(5):
            EmailAction.objects.update(next_delivery_at=timezone.now())
            assert dispatch_account_email()
    row = EmailAction.objects.get()
    assert row.delivery_failed and row.delivery_attempts == 5 and row.next_delivery_at is None
    assert not dispatch_account_email()
