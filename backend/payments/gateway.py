"""Merchant access is a deployment capability, never a checkbox or callback claim."""

import re
from dataclasses import dataclass
from datetime import timedelta
from decimal import Decimal
from urllib.parse import urlsplit
from uuid import UUID

import requests
from django.db import transaction
from django.utils import timezone
from rest_framework.exceptions import ValidationError

from commerce.models import Order

from .models import Attempt, Entry, Method

# Currency lists describe documented electronic checkout support only.
REGISTRY = {
    "CASH_ON_DELIVERY": ("Cash on delivery", "cash", ["AFN"]),
    "BANK_TRANSFER": ("Bank transfer", "manual", ["AFN"]),
    "HESABPAY": ("HesabPay", "gateway", ["AFN"]),
    "LASPAY": ("LasPay", "wallet", []),
    "AFPAY": ("AfPay", "network", []),
    "AURUMPAY": ("AurumPay", "wallet", []),
    "ATOMA_PAY": ("ATOMA Pay", "wallet", []),
    "EAND_MONEY": ("e& money / M-Hawala", "wallet", []),
    "MY_MONEY": ("AWCC My Money", "wallet", []),
    "M_PAISA": ("Roshan M-Paisa", "wallet", []),
    "AIB": ("Afghanistan International Bank", "gateway", ["AFN", "USD"]),
}


class GatewayError(Exception):
    """Indeterminate responses require merchant reconciliation, never a blind retry."""


@dataclass(frozen=True)
class Evidence:
    transaction: str
    reference: str
    amount: Decimal
    currency: str
    confirmed: bool


class HesabPay:
    """Documented server calls. Not registered for trading without merchant certification."""

    def __init__(self, *, key, receiver, checkout_host, sandbox=True):
        self.key = key
        self.receiver = receiver
        self.host = checkout_host
        self.api = (
            "https://api-sandbox.hesab.com" if sandbox else "https://api.hesab.com"
        ) + "/api/v1"

    def _call(self, path, body=None):
        if not self.key or not self.receiver:
            raise GatewayError()
        try:
            result = requests.request(
                "GET" if body is None else "POST",
                self.api + path,
                headers={"Authorization": f"API-KEY {self.key}"},
                json=body,
                timeout=(3, 8),
                allow_redirects=False,
            )
            if result.status_code != 200:
                raise GatewayError()
            payload = result.json(parse_float=Decimal)
            if not isinstance(payload, dict) or payload.get("success") is not True:
                raise GatewayError()
            return payload
        except (requests.RequestException, ValueError):
            raise GatewayError() from None

    def create(self, attempt):
        order = attempt.order
        if order.currency_code != "AFN" or not Decimal(0) < order.grand_total <= Decimal(
            "999999.99"
        ):
            raise GatewayError()
        # Opaque reference, no patient, medicine or prescription information.
        payload = self._call(
            "/payment/create-session",
            {
                "user_id": str(attempt.pk),
                "items": [
                    {"id": str(attempt.pk), "name": "Order", "price": float(order.grand_total)}
                ],
            },
        )
        try:
            link = payload["url"]
            session = str(UUID(payload["session_id"]))
            parts = urlsplit(link)
            if (
                parts.scheme != "https"
                or parts.netloc != self.host
                or not self.host
                or "@" in self.host
            ):
                raise GatewayError()
            return session, link
        except (KeyError, ValueError, TypeError, AttributeError):
            raise GatewayError() from None

    def check(self, tx, signature, timestamp):
        if not re.fullmatch(r"[A-Za-z0-9_-]{1,128}", tx) or not signature or not timestamp:
            raise GatewayError()
        self._call(
            "/hesab/webhooks/verify-signature", {"signature": signature, "timestamp": timestamp}
        )
        data = self._call("/hesab/get/transaction-detail/" + tx).get("data")
        if (
            not isinstance(data, dict)
            or data.get("hesab_transaction_id") != tx
            or data.get("to_account_number") != self.receiver
        ):
            raise GatewayError()
        # No documented binding of signature to the merchant reference in this lookup.
        # Never infer success from the illustrative status code or a matching amount.
        return data


# Populate only after merchant-specific evidence binding, certification and release approval.
# Test adapters are injected only in isolated tests.
CERTIFIED = {}


def enabled():
    if not CERTIFIED:
        return []
    return list(
        Method.objects.filter(enabled=True, code__in=CERTIFIED)
        .exclude(merchant_reference="")
        .values_list("code", flat=True)
    )


def begin(order_id, customer):
    # Commit the claim before the outbound request. A crash or ambiguous timeout
    # cannot silently cause a second gateway session.
    with transaction.atomic():
        order = Order.objects.select_for_update().get(pk=order_id, customer=customer)
        if (
            order.status != "PENDING"
            or order.payment_status != "PENDING"
            or order.payment_method not in enabled()
        ):
            raise ValidationError("Payment is unavailable.")
        attempt, created = Attempt.objects.get_or_create(
            order=order,
            defaults={
                "provider": order.payment_method,
                "expires_at": timezone.now() + timedelta(minutes=15),
            },
        )
        if not created:
            raise ValidationError("This order already has a payment attempt.")
    try:
        session, link = CERTIFIED[attempt.provider].create(attempt)
        with transaction.atomic():
            locked = Order.objects.select_for_update().get(pk=order_id)
            if locked.status != "PENDING" or locked.payment_status != "PENDING":
                raise GatewayError()
            attempt.session_id = session
            attempt.save(update_fields=["session_id"])
        return link
    except GatewayError:
        Attempt.objects.filter(pk=attempt.pk, state="PENDING").update(state="REVIEW")
        raise ValidationError("Payment needs reconciliation.") from None


def reconcile(provider, notification):
    """A provider's authenticated *server* response is the only accepted evidence."""
    if provider not in CERTIFIED:
        raise ValidationError("Unavailable payment method.")
    evidence = CERTIFIED[provider].verify(notification)
    if (
        not isinstance(evidence, Evidence)
        or not evidence.transaction
        or len(evidence.transaction) > 100
        or not isinstance(evidence.amount, Decimal)
        or not evidence.amount.is_finite()
        or evidence.amount < 0
        or evidence.amount > Decimal("999999999999.99")
        or evidence.amount.as_tuple().exponent < -2
        or type(evidence.confirmed) is not bool
    ):
        raise ValidationError("Invalid payment evidence.")
    with transaction.atomic():
        order = Order.objects.select_for_update().get(
            electronic_attempt__pk=evidence.reference, payment_method=provider
        )
        attempt = Attempt.objects.select_for_update().get(order=order, provider=provider)
        if (
            attempt.transaction_id == evidence.transaction
            and (
                (attempt.state in {"PAID", "REFUNDED", "PARTIAL"} and evidence.confirmed)
                or (attempt.state == "FAILED" and not evidence.confirmed)
            )
            and evidence.amount == order.grand_total
            and evidence.currency == order.currency_code
        ):
            return attempt
        if (
            attempt.state != "PENDING"
            or not attempt.session_id
            or order.status != "PENDING"
            or order.payment_status != "PENDING"
            or timezone.now() >= attempt.expires_at
            or evidence.amount != order.grand_total
            or evidence.currency != order.currency_code
            or Attempt.objects.filter(
                provider=provider, transaction_id=evidence.transaction
            ).exists()
        ):
            if attempt.state in {"PAID", "REFUNDED", "PARTIAL"}:
                Entry.objects.get_or_create(
                    branch=order.branch,
                    order=order,
                    action="REVIEW",
                    reference=f"{attempt.pk}-{evidence.transaction}",
                    defaults={"amount": evidence.amount},
                )
                return attempt
            attempt.state = "REVIEW"
        else:
            attempt.transaction_id = evidence.transaction
            attempt.state = "PAID" if evidence.confirmed is True else "FAILED"
            order.payment_status = attempt.state
            if evidence.confirmed is True:
                order.payment_verified_at = timezone.now()
            order.save(update_fields=["payment_verified_at", "payment_status", "updated_at"])
        attempt.save(update_fields=["transaction_id", "state", "updated_at"])
        Entry.objects.get_or_create(
            branch=order.branch,
            order=order,
            action=attempt.state,
            reference=f"{attempt.pk}-{evidence.transaction}",
            defaults={"amount": evidence.amount},
        )
        return attempt
