import uuid
from datetime import timedelta
from io import StringIO
from unittest.mock import Mock, patch

import pytest
from django.core.management import call_command
from django.db import transaction
from django.utils import timezone
from rest_framework.test import APIClient

from prescriptions.models import Notification, PushDelivery, PushInstallation
from prescriptions.push_dispatch import dispatch_one, message_for

pytestmark = pytest.mark.django_db


def device(user):
    return PushInstallation.objects.create(
        installation_id=uuid.uuid4(),
        secret_hash="f" * 64,
        user=user,
        token="isolated-test-token",
        token_hash=uuid.uuid4().hex,
        binding=uuid.uuid4(),
    )


def event(user, **kwargs):
    return Notification.objects.create(
        user=user,
        kind=Notification.Kind.ORDER_STATUS_CHANGED,
        title="Private test title",
        message="Private medicine and address",
        **kwargs,
    )


def test_event_and_outbox_roll_back_together(user):
    device(user)
    with pytest.raises(RuntimeError), transaction.atomic():
        event(user)
        assert PushDelivery.objects.count() == 1
        raise RuntimeError("Business rollback")
    assert Notification.objects.count() == PushDelivery.objects.count() == 0


def test_same_event_save_does_not_duplicate_dispatch(user):
    device(user)
    item = event(user)
    item.save()
    assert PushDelivery.objects.count() == 1


def test_owner_scoped_multiple_devices_only(user, other_user):
    device(user)
    device(user)
    device(other_user)
    event(user)
    assert PushDelivery.objects.count() == 2


@pytest.mark.django_db(transaction=True)
def test_send_outside_transaction_acceptance_is_not_device_receipt(user):
    device(user)
    event(user)
    sender = Mock()

    def send(row):
        from django.db import connection

        assert not connection.in_atomic_block
        return "accepted", ""

    sender.send.side_effect = send
    dispatch_one(sender)
    row = PushDelivery.objects.get()
    assert row.accepted_at is not None and row.state == "accepted"
    assert row.attempts == 1
    assert dispatch_one(sender) is None


def test_transient_failures_retry_bounded_and_preserve_inbox(user):
    device(user)
    item = event(user)
    sender = Mock()
    sender.send.return_value = ("retry", "NETWORK")
    now = timezone.now()
    for _ in range(5):
        assert dispatch_one(sender, now=now)
        now += timedelta(minutes=2)
    assert PushDelivery.objects.get().state == "failed"
    assert sender.send.call_count == 5
    assert Notification.objects.filter(pk=item.pk).exists()
    assert dispatch_one(sender, now=now) is None


@pytest.mark.django_db(transaction=True)
def test_worker_command_drains_one_durable_event_with_isolated_transport(user):
    device(user)
    item = event(user)
    sender = Mock()
    sender.send.return_value = ("accepted", "")
    output = StringIO()
    with patch("prescriptions.management.commands.push_worker.FcmSender", return_value=sender):
        call_command("push_worker", once=True, stdout=output)
    assert PushDelivery.objects.get().state == "accepted"
    assert str(item.id) in output.getvalue()
    assert "isolated-test-token" not in output.getvalue()


def test_crashed_worker_lease_is_recovered_and_rate_limit_waits(user):
    device(user)
    event(user)
    now = timezone.now()
    PushDelivery.objects.update(state="sending", attempts=1, lease_until=now - timedelta(seconds=1))
    sender = Mock()
    sender.send.return_value = ("retry", "HTTP_429")
    dispatch_one(sender, now=now)
    row = PushDelivery.objects.get()
    assert row.state == "pending" and row.attempts == 2
    assert row.due_at >= now + timedelta(seconds=60)
    assert dispatch_one(sender, now=now + timedelta(seconds=59)) is None


def test_invalid_token_deactivated_without_retry(user):
    installation = device(user)
    event(user)
    sender = Mock()
    sender.send.return_value = ("invalid", "UNREGISTERED")
    dispatch_one(sender)
    installation.refresh_from_db()
    assert not installation.active and installation.token == ""
    assert PushDelivery.objects.get().state == "invalid"


def test_rotated_token_survives_late_invalid_response(user):
    installation = device(user)
    event(user)
    sender = Mock()

    def rotate_while_sending(row):
        PushInstallation.objects.filter(pk=installation.pk).update(token="replacement")
        return "invalid", "UNREGISTERED"

    sender.send.side_effect = rotate_while_sending
    dispatch_one(sender)
    installation.refresh_from_db()
    assert installation.active and installation.token == "replacement"
    assert PushDelivery.objects.get().state == "pending"
    sender.send.side_effect = None
    sender.send.return_value = ("accepted", "")
    assert dispatch_one(sender)["outcome"] == "accepted"
    assert sender.send.call_args.args[0].installation.token == "replacement"
    assert PushDelivery.objects.get().attempts == 2


def test_old_worker_cannot_overwrite_reclaimed_delivery(user):
    installation = device(user)
    event(user)
    sender = Mock()
    now = timezone.now()

    def reclaim_while_sending(row):
        PushDelivery.objects.filter(pk=row.pk).update(
            attempts=row.attempts + 1, lease_until=now + timedelta(minutes=4)
        )
        return "invalid", "UNREGISTERED"

    sender.send.side_effect = reclaim_while_sending
    assert dispatch_one(sender, now=now) is None
    assert PushDelivery.objects.get().state == "sending"
    installation.refresh_from_db()
    assert installation.active
    sender.send.side_effect = None
    sender.send.return_value = ("accepted", "")
    assert dispatch_one(sender, now=now + timedelta(minutes=5))["attempt"] == 3
    assert PushDelivery.objects.get().state == "accepted"


def test_switch_account_skips_previous_pending_delivery(user, other_user):
    installation = device(user)
    event(user)
    installation.user = other_user
    installation.binding = uuid.uuid4()
    installation.save()
    sender = Mock()
    dispatch_one(sender)
    sender.send.assert_not_called()
    assert PushDelivery.objects.get().state == "skipped"


def test_private_payload_is_minimal_localized_and_priority_selective(user):
    user.preferred_language = "en"
    user.save()
    device(user)
    event(user, event_status="OUT_FOR_DELIVERY")
    row = PushDelivery.objects.select_related("notification__user", "installation").get()
    payload = message_for(row)["message"]
    assert payload["android"]["priority"] == "HIGH"
    assert payload["data"]["title"] == "Your order is out for delivery"
    assert "Private" not in str(payload) and str(user.id) not in str(payload)
    assert set(payload["data"]) == {"notification_id", "binding", "title", "body", "channel"}
    assert "notification" not in payload  # Native gate before any OS display.
    row.notification.event_status = "PREPARING"
    row.notification.user.preferred_language = "fa"
    payload = message_for(row)["message"]
    assert payload["android"]["priority"] == "NORMAL"
    assert payload["data"]["body"] == "برای مشاهده جزئیات، درملتون را باز کنید."


def test_registration_ownership_secret_and_unregister(
    authenticated_client, user, other_user, api_client
):
    identity = {
        "installation_id": str(uuid.uuid4()),
        "secret": "a" * 64,
        "token": "isolated-opaque-test-token",
        "binding": str(uuid.uuid4()),
    }
    result = authenticated_client.post("/api/v1/push/registration/", identity, format="json")
    assert result.status_code == 200
    assert PushInstallation.objects.get().user_id == user.id
    assert "token" not in result.data
    api_client = APIClient()
    api_client.force_authenticate(other_user)
    wrong = {**identity, "secret": "b" * 64}
    assert api_client.post("/api/v1/push/registration/", wrong, format="json").status_code == 403
    assert api_client.post("/api/v1/push/registration/", identity, format="json").status_code == 200
    authenticated_client.post("/api/v1/push/unregister/", identity, format="json")
    assert PushInstallation.objects.get().active  # Old account cannot revoke new owner.
    assert api_client.post("/api/v1/push/unregister/", identity, format="json").status_code == 204
    assert not PushInstallation.objects.get().active


def test_read_counts_are_owner_scoped_beyond_one_page(authenticated_client, user, other_user):
    events = [event(user) for _ in range(14)]
    private = event(other_user)
    result = authenticated_client.get("/api/v1/notifications/?unread=true")
    assert result.data["count"] == 14 and len(result.data["results"]) == 12
    assert authenticated_client.post(f"/api/v1/notifications/{private.id}/read/").status_code == 404
    assert (
        authenticated_client.post(f"/api/v1/notifications/{events[0].id}/read/").status_code == 200
    )
    assert authenticated_client.get("/api/v1/notifications/unread-count/").data["count"] == 13
    assert authenticated_client.post("/api/v1/notifications/read-all/").data["updated"] == 13
    private.refresh_from_db()
    assert private.read_at is None
