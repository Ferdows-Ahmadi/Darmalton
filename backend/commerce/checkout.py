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
    pinned = (
        getattr(address, "latitude", None) is not None
        or getattr(address, "longitude", None) is not None
    )
    from operations.pilot import check_radius, configured, policy

    pilot = configured()
    if (
        pinned
        and pilot
        and settings.MANAGED_DELIVERY_RADIUS
        and not settings.DELIVERY_PIN_ZONES.strip()
    ):
        check_radius(policy(), address)
    elif pinned:
        try:
            covered = any(
                -90 <= south <= address.latitude <= north <= 90
                and -180 <= west <= address.longitude <= east <= 180
                for south, west, north, east in (
                    tuple(Decimal(x) for x in zone.split(","))
                    for zone in settings.DELIVERY_PIN_ZONES.split(";")
                    if zone.strip()
                )
            )
        except (TypeError, ValueError, ArithmeticError):
            covered = False
        if not covered:
            raise ValidationError(
                {"address_id": "Delivery coverage for this pin is not confirmed."}
            )
    standard = settings.DELIVERY_FEE_AFN
    if pilot and settings.PILOT_ADMIN_FEE:
        standard = policy(lock=True).fee
    deliveries = {"STANDARD": standard}
    if (
        not pilot
        and not pinned
        and settings.EXPRESS_DELIVERY_FEE_AFN
        and address.country_code.upper() == "AF"
        and address.city.strip().casefold() in settings.EXPRESS_DELIVERY_CITIES
    ):
        deliveries["EXPRESS"] = settings.EXPRESS_DELIVERY_FEE_AFN
    from payments.gateway import enabled

    payments = ["CASH_ON_DELIVERY"]
    if not pilot:
        payments.extend(enabled())
        if settings.BANK_TRANSFER_INSTRUCTIONS:
            payments.append("BANK_TRANSFER")
    if delivery_method not in deliveries:
        raise ValidationError(
            {"delivery_method": "That delivery method is unavailable for this address."}
        )
    if payment_method not in payments:
        raise ValidationError({"payment_method": "That payment method is unavailable."})
    # The same authoritative fee participates in both the quote and its replay key.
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
