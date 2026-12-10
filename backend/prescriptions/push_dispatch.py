"""Durable FCM HTTP v1 dispatch, using the existing google-auth dependency."""

import os
from datetime import timedelta

import google.auth
from django.db import connection, transaction
from django.db.models import Q
from django.utils import timezone
from google.auth.transport.requests import AuthorizedSession
from requests import RequestException

from .models import PushDelivery, PushInstallation

MAX_ATTEMPTS = 5
URGENT = {"OUT_FOR_DELIVERY", "CANCELLED", "REJECTED", "CLARIFICATION_REQUESTED"}


def privacy_copy(notification, language):
    if language == "ps":
        return "ستاسو لپاره نوې خبرتیا ده", "د جزئیاتو لپاره درملتون پرانیزئ."
    status = notification.event_status or notification.kind
    english = language == "en"
    titles = {
        "OUT_FOR_DELIVERY": ("سفارش شما در حال ارسال است", "Your order is out for delivery"),
        "DELIVERED": ("سفارش شما تحویل شد", "Your order was delivered"),
        "CONFIRMED": ("سفارش شما تأیید شد", "Your order was confirmed"),
        "CANCELLED": ("سفارش شما لغو شد", "Your order was cancelled"),
        "REJECTED": ("به‌روزرسانی سفارش", "Order update"),
    }
    title = titles.get(status, ("به‌روزرسانی درخواست", "Request update"))[english]
    body = ("برای مشاهده جزئیات، درملتون را باز کنید.", "Open Darmalton to view the update.")[
        english
    ]
    return title, body


def message_for(delivery):
    event = delivery.notification
    title, body = privacy_copy(event, event.user.preferred_language)
    urgent = (event.event_status or event.kind) in URGENT
    return {
        "message": {
            "token": delivery.installation.token,
            # Data-only deliberately gives our native service a chance to check the
            # current binding before Android displays anything. No private fields.
            "data": {
                "notification_id": str(event.id),
                "binding": str(delivery.binding),
                "title": title,
                "body": body,
                "channel": "darmalton_attention" if urgent else "darmalton_updates",
            },
            "android": {
                "priority": "HIGH" if urgent else "NORMAL",
                "ttl": "86400s",
                "restricted_package_name": os.getenv(
                    "FCM_ANDROID_PACKAGE", "com.darmalton.pharmacy.dev"
                ),
            },
        }
    }


class FcmSender:
    def __init__(self):
        self.project = os.getenv("FCM_PROJECT_ID", "").strip()
        if not self.project:
            raise RuntimeError("FCM_PROJECT_ID and backend sending identity are required.")
        credentials, _ = google.auth.default(
            scopes=["https://www.googleapis.com/auth/firebase.messaging"]
        )
        self.session = AuthorizedSession(credentials, refresh_timeout=5, max_refresh_attempts=1)

    def send(self, delivery):
        try:
            result = self.session.post(
                f"https://fcm.googleapis.com/v1/projects/{self.project}/messages:send",
                json=message_for(delivery),
                timeout=5,
            )
        except RequestException:
            return "retry", "NETWORK"
        if result.status_code == 200:
            return "accepted", ""
        try:
            codes = {
                entry.get("errorCode", "")
                for entry in result.json().get("error", {}).get("details", [])
                if isinstance(entry, dict)
            }
        except (ValueError, AttributeError):
            codes = set()
        if "UNREGISTERED" in codes:
            return "invalid", "UNREGISTERED"
        if result.status_code in {429, 500, 502, 503, 504}:
            return "retry", f"HTTP_{result.status_code}"
        # Never store provider bodies, tokens or credential diagnostics.
        return "failed", f"HTTP_{result.status_code}"


def dispatch_one(sender, *, now=None):
    now = now or timezone.now()
    with transaction.atomic():
        rows = PushDelivery.objects.filter(
            Q(state="pending", due_at__lte=now) | Q(state="sending", lease_until__lte=now)
        ).order_by("due_at", "created_at")
        if connection.features.has_select_for_update_skip_locked:
            rows = rows.select_for_update(skip_locked=True)
        else:
            rows = rows.select_for_update()
        row = rows.first()
        if row is None:
            return None
        row.state = "sending"
        row.attempts += 1
        # Leave enough time for credentials + HTTP; expired leases survive a crash.
        lease = now + timedelta(minutes=2)
        attempt = row.attempts
        row.lease_until = lease
        row.save(update_fields=("state", "attempts", "lease_until", "updated_at"))
    # No remote I/O within the claim transaction.
    claim = PushDelivery.objects.filter(
        pk=row.pk, state="sending", lease_until=lease, attempts=attempt
    )
    row = claim.select_related("notification__user", "installation").first()
    if row is None:
        return None
    device = row.installation
    if (
        not device.active
        or device.binding != row.binding
        or device.user_id != row.notification.user_id
        or not row.notification.user.is_active
    ):
        outcome, code = "skipped", "SESSION_CHANGED"
    elif row.notification.created_at < now - timedelta(days=1) or row.attempts > MAX_ATTEMPTS:
        outcome, code = "failed", "EXPIRED"
    else:
        try:
            outcome, code = sender.send(row)
        except Exception:
            outcome, code = "retry", "TRANSPORT"
    retry = outcome == "retry" and row.attempts < MAX_ATTEMPTS
    delay = max(60 if code == "HTTP_429" else 0, 2**row.attempts)
    with transaction.atomic():
        completed = claim.update(
            state="pending" if retry else ("failed" if outcome == "retry" else outcome),
            failure_code=code,
            lease_until=None,
            due_at=now + timedelta(seconds=delay),
            accepted_at=timezone.now() if outcome == "accepted" else None,
        )
        if not completed:
            return None
        if outcome == "invalid":
            installation = PushInstallation.objects.filter(
                pk=device.pk, binding=row.binding, user_id=row.notification.user_id, active=True
            )
            deactivated = installation.filter(token=device.token).update(active=False, token="")
            if (
                not deactivated
                and attempt < MAX_ATTEMPTS
                and installation.exclude(token="").exists()
            ):
                # The provider rejected the old token while this same session refreshed it.
                PushDelivery.objects.filter(pk=row.pk).update(
                    state="pending", failure_code="TOKEN_ROTATED", due_at=now
                )
                outcome = "retry"
    return {
        "delivery_id": str(row.pk),
        "event_id": str(row.notification_id),
        "outcome": outcome,
        "attempt": row.attempts,
    }
