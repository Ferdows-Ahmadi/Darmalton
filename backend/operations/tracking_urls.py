"""Short-lived, order-scoped courier position. No trail or public map tokens."""

from datetime import timedelta
from decimal import Decimal

from django.db import transaction
from django.db.models import Q
from django.shortcuts import get_object_or_404
from django.urls import path
from django.utils import timezone
from drf_spectacular.utils import extend_schema
from rest_framework import serializers
from rest_framework.exceptions import PermissionDenied, ValidationError
from rest_framework.response import Response
from rest_framework.views import APIView

from commerce.models import Order

from .delivery import Duty, duties
from .models import CourierLocation, Delivery

STALE = timedelta(seconds=45)
RETENTION = timedelta(minutes=5)


class LocationFix(serializers.Serializer):
    latitude = serializers.DecimalField(
        max_digits=9, decimal_places=6, min_value=Decimal("-90"), max_value=Decimal("90")
    )
    longitude = serializers.DecimalField(
        max_digits=9, decimal_places=6, min_value=Decimal("-180"), max_value=Decimal("180")
    )
    accuracy = serializers.DecimalField(
        max_digits=7, decimal_places=1, min_value=Decimal("0"), max_value=Decimal("100000")
    )
    recorded_at = serializers.DateTimeField()


class TrackingResult(serializers.Serializer):
    active = serializers.BooleanField()
    stale = serializers.BooleanField()
    latitude = serializers.CharField(allow_null=True)
    longitude = serializers.CharField(allow_null=True)
    recorded_at = serializers.DateTimeField(allow_null=True)
    accuracy = serializers.FloatField(allow_null=True)


def authorized_start(delivery):
    if (
        delivery.state != Delivery.State.IN_TRANSIT
        or delivery.order.status != Order.Status.OUT_FOR_DELIVERY
        or not duties(delivery.courier, Duty.COURIER)
        .filter(branch_id=delivery.order.branch_id)
        .exists()
    ):
        return None
    return delivery.events.filter(actor_id=delivery.courier_id, action="START").last()


def response(active, fix):
    if not active or (fix and timezone.now() - fix.recorded_at > RETENTION):
        fix = None
    return Response(
        TrackingResult(
            {
                "active": active,
                "stale": active and (not fix or timezone.now() - fix.recorded_at > STALE),
                **{
                    key: getattr(fix, key, None)
                    for key in ("latitude", "longitude", "accuracy", "recorded_at")
                },
            }
        ).data,
        headers={"Cache-Control": "private, no-store"},
    )


@transaction.atomic
def update_location(actor, pk, data):
    form = LocationFix(data=data)
    form.is_valid(raise_exception=True)
    values = form.validated_data
    delivery = get_object_or_404(
        Delivery.objects.select_for_update(of=("self",)).select_related("order", "courier"),
        pk=pk,
        courier=actor,
    )
    start = authorized_start(delivery)
    if not start:
        raise PermissionDenied()
    instant = values["recorded_at"]
    now = timezone.now()
    if instant < start.created_at or not now - STALE <= instant <= now + timedelta(seconds=5):
        raise ValidationError("A fresh location after tracking began is required.")
    fix = CourierLocation.objects.filter(delivery=delivery).first()
    if fix and instant <= fix.recorded_at:
        if any(getattr(fix, k) != v for k, v in values.items()):
            raise ValidationError("Older or conflicting location.")
    else:
        fix, _ = CourierLocation.objects.update_or_create(delivery=delivery, defaults=values)
    return response(True, fix)


class Tracking(APIView):
    @extend_schema(responses=TrackingResult)
    def get(self, request, order_id):
        dispatch = duties(request.user, Duty.DISPATCH).values("branch")
        order = get_object_or_404(
            Order.objects.filter(Q(customer=request.user) | Q(branch__in=dispatch)), pk=order_id
        )
        delivery = Delivery.objects.select_related("order", "courier").filter(order=order).first()
        if not delivery or not authorized_start(delivery):
            return response(False, None)
        return response(True, CourierLocation.objects.filter(delivery=delivery).first())


urlpatterns = [path("tracking/<uuid:order_id>/", Tracking.as_view(), name="order-tracking")]
