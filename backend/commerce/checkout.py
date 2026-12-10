"""Values the customer reviews before authorizing a cash-on-delivery order."""

import hashlib
import json
from decimal import Decimal

from django.conf import settings
from django.core.exceptions import ImproperlyConfigured
from rest_framework.exceptions import ValidationError


class CheckoutChanged(ValidationError):
    default_code = "checkout_changed"

    def __init__(self, quote):
        self.detail = {
            "message": "Review the updated delivery address and total before placing your order.",
            "quote": quote,
        }


def delivery_quote(*, address, snapshot, prices):
    # The existing local fulfillment policy is free delivery. One server policy
    # supplies both checkout review and placement, including a future flat fee.
    fee = Decimal(str(getattr(settings, "DELIVERY_FEE_AFN", "0.00")))
    if not fee.is_finite() or fee < 0 or fee != fee.quantize(Decimal("0.01")):
        raise ImproperlyConfigured("Delivery fee must be a nonnegative AFN amount in hundredths.")
    subtotal = Decimal(prices["subtotal"])
    discount = Decimal(prices["discount_total"])
    quote = {
        "address_id": str(address.pk),
        "pricing_version": prices["pricing_version"],
        "currency_code": "AFN",
        "product_count": len(prices["items"]),
        "pack_count": sum(item.quantity for item in prices["items"]),
        "gross_subtotal": f"{subtotal + discount:.2f}",
        "subtotal": prices["subtotal"],
        "discount_total": prices["discount_total"],
        "delivery_fee": f"{fee:.2f}",
        "total": f"{subtotal + fee:.2f}",
    }
    payload = json.dumps([snapshot, quote], sort_keys=True, separators=(",", ":")).encode()
    return {**quote, "checkout_version": hashlib.sha256(payload).hexdigest()}
