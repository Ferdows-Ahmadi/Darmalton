"""Fail closed for a configured pilot, without blocking receipt replay or returns."""

from datetime import timedelta
from datetime import timezone as tz
from decimal import Decimal
from math import asin, cos, radians, sin, sqrt
from uuid import UUID

from django.conf import settings
from django.core.exceptions import ValidationError as Invalid
from django.utils import timezone
from rest_framework.exceptions import ValidationError

from .models import Delivery, PilotPolicy, StoreControls

KABUL = tz(timedelta(hours=4, minutes=30))


def configured():
    return settings.PILOT_REQUIRED or bool(settings.PILOT_BRANCH_ID)


def policy(*, lock=False):
    try:
        branch = UUID(
            str(
                settings.PILOT_BRANCH_ID
                or StoreControls.objects.filter(pk=1).values_list("branch_id", flat=True).first()
            )
        )
        qs = PilotPolicy.objects
        if lock:
            qs = qs.select_for_update()
        result = qs.get(branch_id=branch, branch__status="ACTIVE")
        result.full_clean()
        return result
    except (Invalid, ValueError, PilotPolicy.DoesNotExist) as exc:
        raise ValidationError(
            "Service configuration is incomplete. Please try again later."
        ) from exc


def open_now(options):
    now = timezone.now().astimezone(KABUL)
    return (
        not options.suspended
        and options.opens <= now.time() < options.closes
        and now.date().isoformat() not in options.holidays
    )


def check_order(*, branch, medicines, address, method, delivery, quote):
    if not configured():
        return
    options = policy(lock=True)
    if options.branch_id != branch.pk or not open_now(options):
        raise ValidationError("This branch is not accepting orders now.")
    if (
        method != "CASH_ON_DELIVERY"
        or delivery != "STANDARD"
        or Decimal(quote["delivery_fee"]) != options.fee
    ):
        raise ValidationError("Only standard cash on delivery is available for this pilot.")
    if not options.minimum <= Decimal(quote["total"]) <= options.maximum:
        raise ValidationError("The order total is outside this branch's limits.")
    eligible = set(options.packs.values_list("pk", flat=True))
    if not 10 <= len(eligible) <= 15 or not set(medicines) <= eligible:
        raise ValidationError("This selection is unavailable for the pilot.")
    check_radius(options, address)


def check_radius(options, address):
    if address.latitude is None or address.longitude is None:
        raise ValidationError("Confirm a delivery pin.")
    if not (-90 <= address.latitude <= 90 and -180 <= address.longitude <= 180):
        raise ValidationError("Confirm a valid delivery pin.")
    lat1, lon1, lat2, lon2 = map(
        radians,
        map(float, (options.latitude, options.longitude, address.latitude, address.longitude)),
    )
    a = sin((lat2 - lat1) / 2) ** 2 + cos(lat1) * cos(lat2) * sin((lon2 - lon1) / 2) ** 2
    if 12742000 * asin(sqrt(min(1, a))) > options.radius_m:
        raise ValidationError("The delivery pin is outside this branch's service area.")


def check_assignment(order, courier_id):
    if not configured():
        return
    # assign_delivery holds this courier's membership lock across the count and write.
    options = policy(lock=True)
    active = (
        Delivery.objects.filter(
            courier_id=courier_id, state__in=[Delivery.State.ASSIGNED, Delivery.State.IN_TRANSIT]
        )
        .exclude(order=order)
        .count()
    )
    if options.branch_id != order.branch_id or active >= options.courier_limit:
        raise ValidationError("Choose a courier with available capacity in this branch.")
