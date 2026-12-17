"""Authoritative exact-SKU pricing, shared by catalogue, Cart and order services.

Reference price is the current approved FEFO batch's existing selling_price,
never Medicine.list_price markup. Money rounds HALF_UP to two decimals. The
display percentage floors savings calculated from those final rounded prices.
"""

import hashlib
import json
from collections import defaultdict
from datetime import timedelta
from decimal import ROUND_FLOOR, ROUND_HALF_UP, Decimal
from uuid import UUID

from django.db import transaction
from django.utils import timezone
from rest_framework.exceptions import ValidationError

from .models import AutomaticPromotion, InventoryBatch, Medicine, PharmacyBranch

MONEY_PRECISION = Decimal("0.01")
QUOTE_TTL_SECONDS = 60


def resolve_branch(branch=None):
    if branch is not None:
        branch_id = getattr(branch, "pk", branch)
        return PharmacyBranch.objects.filter(
            pk=branch_id, status=PharmacyBranch.Status.ACTIVE
        ).first()
    return (
        PharmacyBranch.objects.filter(status=PharmacyBranch.Status.ACTIVE)
        .order_by("created_at", "id")
        .first()
    )


def request_channel(request):
    channel = (
        request.headers.get("X-Darmalton-Channel", "web").strip().lower() if request else "web"
    )
    if channel not in AutomaticPromotion.Channel.values:
        raise ValidationError({"channel": "Use mobile or web."})
    return channel


def request_pricing_context(request):
    """An owned active Cart is the fulfillment authority, never another user's Cart."""
    from commerce.models import Cart

    cart = None
    if request and request.user and request.user.is_authenticated:
        cart = (
            Cart.objects.filter(customer=request.user, status=Cart.Status.ACTIVE)
            .select_related("branch")
            .first()
        )
    raw_header = request.headers.get("X-Darmalton-Branch", "").strip() if request else ""
    raw_query = request.query_params.get("branch", "").strip() if request else ""
    if raw_header and raw_query and raw_header != raw_query:
        raise ValidationError({"branch": "The header and query branch must agree."})
    raw = raw_header or raw_query
    if raw:
        try:
            UUID(raw)
        except ValueError as exc:
            raise ValidationError({"branch": "Choose an active fulfillment branch."}) from exc
        selected = resolve_branch(raw)
        if selected is None:
            raise ValidationError({"branch": "Choose an active fulfillment branch."})
        if cart and selected.pk != cart.branch_id:
            raise ValidationError(
                {"branch": "The requested branch does not match your current Cart."}
            )
    else:
        selected = cart.branch if cart else resolve_branch()
    return selected, request_channel(request)


def _branch_stock(branch, now):
    if branch is None or branch.status != PharmacyBranch.Status.ACTIVE:
        return InventoryBatch.objects.none()
    return InventoryBatch.objects.filter(
        branch=branch,
        is_active=True,
        quality_status=InventoryBatch.QualityStatus.APPROVED,
        expiry_date__gt=timezone.localdate(now),
        available_quantity__gt=0,
    ).order_by("expiry_date", "created_at", "id")


def eligible_batches(medicine, branch, now=None, lock=False):
    batches = _branch_stock(branch, now or timezone.now()).filter(medicine=medicine)
    return batches.select_for_update() if lock else batches


def prime_catalogue_quotes(medicines, branch, channel, now, *, quantities=None):
    """Price a group of exact SKUs at one instant. Caches live on this request's objects."""
    if not medicines:
        return
    ids = [medicine.pk for medicine in medicines]
    branch_id = str(branch.pk) if branch else None
    if branch and branch.status != PharmacyBranch.Status.ACTIVE:
        branch = None
    batches = defaultdict(list)
    for batch in _branch_stock(branch, now).filter(medicine_id__in=ids):
        batches[batch.medicine_id].append(batch)
    active = defaultdict(list)
    future = {}
    promotions = AutomaticPromotion.objects.filter(
        medicine_id__in=ids, branch=branch, channel=channel, enabled=True, ends_at__gt=now
    ).order_by("starts_at", "id")
    for promotion in promotions:
        if promotion.starts_at <= now:
            active[promotion.medicine_id].append(promotion)
        else:
            future.setdefault(promotion.medicine_id, promotion)
    for medicine in medicines:
        stock = batches[medicine.pk]
        quantity = quantities[medicine.pk] if quantities is not None else 1
        quote = _build_quote(
            medicine,
            branch,
            channel,
            quantity,
            now,
            stock,
            active[medicine.pk],
            future.get(medicine.pk),
        )
        medicine._eligible_batch_cache = {branch_id or "none": stock}
        medicine._price_quote_cache = {(branch_id, channel): quote}


def quote_price(medicine, branch=None, channel="mobile", quantity=1, now=None, lock=False):
    if channel not in AutomaticPromotion.Channel.values:
        raise ValidationError({"channel": "Use mobile or web."})
    if isinstance(quantity, bool) or not isinstance(quantity, int) or quantity < 1:
        raise ValidationError({"quantity": "Use a positive whole quantity."})
    now = now or timezone.now()
    branch = resolve_branch(branch)
    if lock:
        if not transaction.get_connection().in_atomic_block:
            raise RuntimeError("Locked pricing requires an atomic transaction.")
        medicine = Medicine.objects.select_for_update().get(pk=medicine.pk)
    batches = list(eligible_batches(medicine, branch, now, lock=lock))
    candidates = AutomaticPromotion.objects.filter(
        medicine=medicine,
        branch=branch,
        channel=channel,
        enabled=True,
        starts_at__lte=now,
        ends_at__gt=now,
    )
    if lock:
        candidates = candidates.select_for_update()
    candidates = list(candidates[:2])
    future = (
        AutomaticPromotion.objects.filter(
            medicine=medicine, branch=branch, channel=channel, enabled=True, starts_at__gt=now
        )
        .order_by("starts_at")
        .first()
    )
    return _build_quote(medicine, branch, channel, quantity, now, batches, candidates, future)


def _build_quote(medicine, branch, channel, quantity, now, batches, candidates, future):
    batch = batches[0] if batches else None
    regular = batch.selling_price if batch else medicine.list_price
    regular = (
        regular.quantize(MONEY_PRECISION, rounding=ROUND_HALF_UP) if regular is not None else None
    )
    selling = regular
    stock = sum(item.available_quantity for item in batches)
    promotion = None
    percent = None
    # Fail closed if malformed direct SQL or a legacy import created a conflict.
    if (
        len(candidates) == 1
        and batch
        and medicine.status == Medicine.Status.ACTIVE
        and stock >= quantity
        and regular is not None
        and regular > 0
    ):
        from .dispensing import dispensing_status

        candidate = candidates[0]
        percent_valid = (
            candidate.percent_off is not None
            and 0 < candidate.percent_off < 100
            and candidate.fixed_off is None
        )
        fixed_valid = (
            candidate.fixed_off is not None
            and 0 < candidate.fixed_off < regular
            and candidate.percent_off is None
        )
        if (
            (percent_valid or fixed_valid)
            and candidate.starts_at < candidate.ends_at
            and dispensing_status(medicine) == "non_prescription"
        ):
            proposed = (
                regular - candidate.fixed_off
                if fixed_valid
                else regular * (Decimal("100") - candidate.percent_off) / Decimal("100")
            ).quantize(MONEY_PRECISION, rounding=ROUND_HALF_UP)
            display = int(
                ((regular - proposed) * 100 / regular).to_integral_value(rounding=ROUND_FLOOR)
            )
            if Decimal("0") < proposed < regular and display >= 1:
                promotion, selling, percent = candidate, proposed, display
    expiry = now + timedelta(seconds=QUOTE_TTL_SECONDS)
    if promotion:
        expiry = min(expiry, promotion.ends_at)
    # Scheduled promotions invalidate a currently ordinary quote when they start.
    if future:
        expiry = min(expiry, future.starts_at)
    version_parts = [
        str(medicine.pk),
        str(branch.pk) if branch else None,
        channel,
        str(batch.pk) if batch else None,
        str(regular),
        str(selling),
        str(promotion.pk) if promotion else None,
        promotion.updated_at.isoformat() if promotion else None,
        medicine.status,
        stock >= quantity,
    ]
    version = hashlib.sha256(json.dumps(version_parts).encode()).hexdigest()
    return {
        "sku_id": str(medicine.pk),
        "sku": medicine.sku,
        "branch_id": str(branch.pk) if branch else None,
        "channel": channel,
        "regular_price": f"{regular:.2f}" if regular is not None else None,
        "selling_price": f"{selling:.2f}" if selling is not None else None,
        "currency_code": "AFN",
        "decimal_places": 2,
        "promotion_id": str(promotion.pk) if promotion else None,
        "pricing_version": version,
        "discount_percent": percent,
        "starts_at": promotion.starts_at.isoformat() if promotion else None,
        "ends_at": promotion.ends_at.isoformat() if promotion else None,
        "quote_expires_at": expiry.isoformat(),
        "server_time": now.isoformat(),
        "eligible": promotion is not None,
        "is_development_test": bool(promotion and promotion.is_development_test),
    }
