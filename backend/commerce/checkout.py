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


def delivery_quote(
    *, address, snapshot, prices, delivery_method="STANDARD", payment_method="CASH_ON_DELIVERY"
):
    deliveries = {"STANDARD": settings.DELIVERY_FEE_AFN}
    if (
        settings.EXPRESS_DELIVERY_FEE_AFN
        and address.country_code.upper() == "AF"
        and address.city.strip().casefold() in settings.EXPRESS_DELIVERY_CITIES
    ):
        deliveries["EXPRESS"] = settings.EXPRESS_DELIVERY_FEE_AFN
    payments = ["CASH_ON_DELIVERY"]
    if settings.BANK_TRANSFER_INSTRUCTIONS:
        payments.append("BANK_TRANSFER")
    if delivery_method not in deliveries:
        raise ValidationError(
            {"delivery_method": "That delivery method is unavailable for this address."}
        )
    if payment_method not in payments:
        raise ValidationError({"payment_method": "That payment method is unavailable."})
    # The existing local fulfillment policy is free delivery. One server policy
    # supplies both checkout review and placement, including a future flat fee.
    fee = Decimal(str(deliveries[delivery_method]))
    if not fee.is_finite() or fee < 0 or fee != fee.quantize(Decimal("0.01")):
        raise ImproperlyConfigured("Delivery fee must be a nonnegative AFN amount in hundredths.")
    subtotal = Decimal(prices["subtotal"])
    discount = Decimal(prices["discount_total"])
    quote = {
        "address_id": str(address.pk),
        "pricing_version": prices["pricing_version"],
        "currency_code": "AFN",
        "delivery_method": delivery_method,
        "delivery_options": list(deliveries),
        "payment_method": payment_method,
        "payment_options": payments,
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
