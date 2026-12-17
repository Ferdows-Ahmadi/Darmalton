from base64 import urlsafe_b64encode
from datetime import timedelta
from urllib.parse import urlencode, urlsplit

from django.conf import settings
from django.core.mail import EmailMessage
from django.db import connection, transaction
from django.utils import timezone
from django.utils.crypto import salted_hmac

from .models import EmailAction

SUBJECTS = {
    "verify": {
        "fa": "ایمیل درملتون خود را تأیید کنید",
        "ps": "د درملتون برېښنالیک مو تایید کړئ",
        "en": "Confirm your Darmalton email",
    },
    "reset": {
        "fa": "رمز عبور درملتون خود را تغییر دهید",
        "ps": "د درملتون پټنوم مو بدل کړئ",
        "en": "Reset your Darmalton password",
    },
    "change": {
        "fa": "ایمیل جدید درملتون خود را تأیید کنید",
        "ps": "د درملتون نوی برېښنالیک مو تایید کړئ",
        "en": "Confirm your new Darmalton email",
    },
}
EXPIRY_COPY = {
    "en": "This link expires in 30 minutes. Ignore it if you did not request it.",
    "fa": "این لینک تا ۳۰ دقیقه اعتبار دارد. اگر شما درخواست نداده‌اید، این پیام را نادیده بگیرید.",
    "ps": (
        "دا لینک تر ۳۰ دقیقو پورې اعتبار لري. که دا غوښتنه مو نه وي کړې، دا پیغام له پامه وغورځوئ."
    ),
}


def link_token(nonce):
    # Preserve the 43-character, unpadded link contract in both shipped clients.
    digest = salted_hmac("accounts.queued-email-link", nonce, algorithm="sha256").digest()
    return urlsafe_b64encode(digest).rstrip(b"=").decode("ascii")


def deliver(action, raw):
    language = action.user.preferred_language
    language = language if language in EXPIRY_COPY else "fa"
    subject = SUBJECTS[action.purpose][language]
    url = settings.ACCOUNT_LINK_URL + "#" + urlencode({"mode": action.purpose, "token": raw})
    message = EmailMessage(
        subject,
        f"{subject}\n\n{url}\n\n{EXPIRY_COPY[language]}",
        settings.DEFAULT_FROM_EMAIL or "qa@localhost",
        [action.target],
        headers={"Message-ID": f"<{action.pk}@{urlsplit(settings.ACCOUNT_LINK_URL).hostname}>"},
    )
    if message.send() != 1:
        raise OSError("Email transport did not acknowledge the message.")


@transaction.atomic
def dispatch_account_email():
    now = timezone.now()
    due = EmailAction.objects.filter(next_delivery_at__lte=now, expires_at__gt=now)
    row = (
        due.select_for_update(skip_locked=connection.features.has_select_for_update_skip_locked)
        .order_by("next_delivery_at", "pk")
        .first()
    )
    if row is None:
        return False
    row.delivery_attempts += 1
    try:
        deliver(row, link_token(row.delivery_nonce))
    except Exception:
        # SMTP transport diagnostics may contain the recipient.
        row.delivery_failed = row.delivery_attempts >= 5
        delay = 30 * 2 ** (row.delivery_attempts - 1)
        row.next_delivery_at = None if row.delivery_failed else now + timedelta(seconds=delay)
    else:
        row.next_delivery_at = None
        row.delivery_nonce = ""
    row.save(
        update_fields=["delivery_attempts", "delivery_failed", "next_delivery_at", "delivery_nonce"]
    )
    return True
