"""Authoritative cart quotes and explicit acceptance of changed checkout prices."""

import hashlib
import json
from decimal import Decimal

from django.utils import timezone
from rest_framework.exceptions import ValidationError

from catalog.pricing import prime_catalogue_quotes, quote_price


class PricingChanged(ValidationError):
    default_code = "pricing_changed"

    def __init__(self, cart_data):
        # Keep booleans and numeric cart fields typed in the recoverable API response.
        self.detail = {
            "code": "pricing_changed",
            "message": "Prices changed. Review the updated cart total before placing your order.",
            "cart": cart_data,
        }


def quote_has_changed(item, quote):
    baseline = item.pricing_baseline or {}
    if not baseline:
        return bool(quote["promotion_id"])
    # Membership edits, disabled/expired offers and regular-price edits all require review.
    return any(
        baseline.get(field) != quote.get(field)
        for field in (
            "branch_id",
            "channel",
            "regular_price",
            "selling_price",
            "promotion_id",
            "pricing_version",
        )
    )


def cart_pricing(cart, *, channel="web", items=None, now=None, lock=False):
    now = now or timezone.now()
    if items is None:
        items = cart.items.select_related(
            "medicine__category",
            "medicine__dosage_form",
            "medicine__manufacturer",
            "prescription__authorization_order",
        ).prefetch_related("medicine__images", "prescription__authorized_medicines")
    items = list(items)
    if lock:
        quotes = {
            str(item.pk): quote_price(
                item.medicine,
                branch=cart.branch,
                channel=channel,
                quantity=item.quantity,
                now=now,
                lock=True,
            )
            for item in items
        }
    else:
        prime_catalogue_quotes(
            [item.medicine for item in items],
            cart.branch,
            channel,
            now,
            quantities={item.medicine_id: item.quantity for item in items},
        )
        key = (str(cart.branch_id), channel)
        quotes = {str(item.pk): item.medicine._price_quote_cache[key] for item in items}
    subtotal = Decimal("0.00")
    discount_total = Decimal("0.00")
    expiry = []
    for item in items:
        quote = quotes[str(item.pk)]
        if quote["selling_price"] is not None:
            selling = Decimal(quote["selling_price"])
            subtotal += selling * item.quantity
            discount_total += (Decimal(quote["regular_price"]) - selling) * item.quantity
        if quote.get("quote_expires_at"):
            expiry.append(quote["quote_expires_at"])
    authority = {
        "cart_id": str(cart.pk),
        "branch_id": str(cart.branch_id),
        "channel": channel,
        "lines": sorted(
            (
                str(item.pk),
                str(item.medicine_id),
                item.quantity,
                quotes[str(item.pk)]["pricing_version"],
            )
            for item in items
        ),
        "subtotal": f"{subtotal:.2f}",
        "discount_total": f"{discount_total:.2f}",
    }
    version = hashlib.sha256(
        json.dumps(authority, sort_keys=True, separators=(",", ":")).encode()
    ).hexdigest()
    return {
        "quotes": quotes,
        "items": items,
        "subtotal": f"{subtotal:.2f}",
        "discount_total": f"{discount_total:.2f}",
        "channel": channel,
        "pricing_version": version,
        "quote_expires_at": min(expiry) if expiry else None,
        "server_time": now.isoformat(),
        "review_required": any(quote_has_changed(item, quotes[str(item.pk)]) for item in items),
        "requires_acceptance": any(
            quotes[str(item.pk)]["promotion_id"]
            or (item.pricing_baseline or {}).get("promotion_id")
            or quote_has_changed(item, quotes[str(item.pk)])
            for item in items
        ),
    }


def remember_initial_cart_quotes(cart, *, channel="web"):
    """Record a legacy line's first observed authority, never acknowledge a change.

    Existing rows have no price history after migration. Remembering the first
    customer-owned Cart GET prevents a displayed offer expiring unnoticed for an
    old client that omits the accepted pricing version. No quantity or price is
    changed, and a competing first reader can only initialize an empty baseline.
    """
    prices = cart_pricing(cart, channel=channel)
    for item in prices["items"]:
        if item.pricing_baseline:
            continue
        quote = prices["quotes"][str(item.pk)]
        updated = cart.items.filter(
            pk=item.pk,
            cart__customer_id=cart.customer_id,
            cart__status=cart.Status.ACTIVE,
            pricing_baseline={},
        ).update(pricing_baseline=quote)
        if updated:
            item.pricing_baseline = quote
        else:
            stored = (
                cart.items.filter(pk=item.pk).values_list("pricing_baseline", flat=True).first()
            )
            if stored is None:
                # A concurrent checkout/remove won; serialize the remaining cart.
                return cart_pricing(cart, channel=channel)
            item.pricing_baseline = stored
    prices["review_required"] = any(
        quote_has_changed(item, prices["quotes"][str(item.pk)]) for item in prices["items"]
    )
    prices["requires_acceptance"] = any(
        prices["quotes"][str(item.pk)]["promotion_id"]
        or (item.pricing_baseline or {}).get("promotion_id")
        or quote_has_changed(item, prices["quotes"][str(item.pk)])
        for item in prices["items"]
    )
    return prices
