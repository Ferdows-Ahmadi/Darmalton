from decimal import Decimal

from django.conf import settings
from django.core.exceptions import ValidationError as DjangoValidationError
from django.db import IntegrityError, transaction
from django.shortcuts import get_object_or_404
from django.urls import path
from django.utils import timezone
from drf_spectacular.types import OpenApiTypes
from drf_spectacular.utils import extend_schema
from rest_framework import serializers
from rest_framework.exceptions import NotFound, PermissionDenied, ValidationError
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.views import APIView

from catalog.models import PharmacyBranch
from commerce.models import Order
from operations.models import DeliveryEvent, PharmacyActivity

from .finance import finance_branches, report
from .gateway import CERTIFIED, REGISTRY, GatewayError, begin, reconcile
from .models import Attempt, Entry, Method
from .promotions import Promotions


class Day(serializers.Serializer):
    branch_id = serializers.UUIDField()
    day = serializers.DateField(default=timezone.localdate)

    def validate_day(self, day):
        if day > timezone.localdate():
            raise ValidationError("Future dates are unavailable.")
        return day


class Expense(Day):
    reference = serializers.RegexField(r"^[a-zA-Z0-9._-]{1,96}$")
    amount = serializers.DecimalField(min_value=Decimal("0.01"), max_digits=14, decimal_places=2)
    description = serializers.CharField(max_length=160)


def owned_branch(user, values):
    return get_object_or_404(
        PharmacyBranch.objects.select_for_update(),
        pk=values["branch_id"],
        id__in=finance_branches(user),
    )


def private(data):
    return Response(data, headers={"Cache-Control": "private, no-store"})


class Finance(APIView):
    @extend_schema(responses=OpenApiTypes.OBJECT)
    def get(self, request):
        dates = serializers.DateField()
        start, end = [
            dates.run_validation(request.query_params[k]) if k in request.query_params else None
            for k in ["from", "to"]
        ]
        if start and end and start > end:
            raise ValidationError("Invalid dates.")
        branches = finance_branches(request.user)
        if request.query_params.get("export") == "xlsx":
            from .workbook import statement

            if not start or not end or (end - start).days > 365:
                raise ValidationError("Choose a period of up to one year.")
            return statement(report(branches, start, end, limit=None), start, end)
        return private(report(branches, start, end))

    @extend_schema(request=Expense, responses={204: None})
    @transaction.atomic
    def post(self, request):
        form = Expense(data=request.data)
        form.is_valid(raise_exception=True)
        values = form.validated_data
        branch = owned_branch(request.user, values)
        event, created = Entry.objects.get_or_create(
            branch=branch,
            action="EXPENSE",
            reference=values["reference"],
            defaults={
                **{k: values[k] for k in ("description", "amount", "day")},
                "actor": request.user,
            },
        )
        if not created and (
            event.actor != request.user
            or any(getattr(event, k) != values[k] for k in ("description", "amount", "day"))
        ):
            raise ValidationError("Expense reference already used.")
        return Response(status=204)


class Close(APIView):
    @extend_schema(request=Day, responses={204: None})
    @transaction.atomic
    def post(self, request):
        form = Day(data=request.data)
        form.is_valid(raise_exception=True)
        branch = owned_branch(request.user, form.validated_data)
        day = form.validated_data["day"]
        if day >= timezone.localdate():
            raise ValidationError("Close only completed Kabul days.")
        last = (
            Entry.objects.filter(branch=branch, action="EXPENSE", day=day)
            .order_by("-created_at")
            .first()
        )
        Entry.objects.get_or_create(
            branch=branch,
            day=day,
            action="EXPENSE_CLOSE",
            reference=f"{day}-{last.pk if last else 'zero'}",
            defaults={"actor": request.user},
        )
        return Response(status=204)


class Change(serializers.Serializer):
    enabled = serializers.BooleanField(required=False)
    merchant_reference = serializers.RegexField(
        r"^[a-zA-Z0-9._-]{1,48}$", required=False, allow_blank=True
    )


def method(code, config):
    title, kind, currencies = REGISTRY[code]
    manual = code == "CASH_ON_DELIVERY" or (
        code == "BANK_TRANSFER" and bool(settings.BANK_TRANSFER_INSTRUCTIONS)
    )
    configured = manual or code in CERTIFIED
    ref = config.merchant_reference if config else ""
    active = manual or bool(config and config.enabled and configured and ref)
    return dict(
        code=code,
        name=title,
        kind=kind,
        currencies=currencies,
        configured=configured,
        available=active,
        enabled=active,
        merchant_reference=ref,
    )


class Methods(APIView):
    def scope(self, user):
        branches = finance_branches(user)
        if PharmacyBranch.objects.filter(status="ACTIVE").exclude(pk__in=branches).exists():
            raise PermissionDenied()
        return branches

    @extend_schema(responses=OpenApiTypes.OBJECT)
    def get(self, request):
        self.scope(request.user)
        configs = Method.objects.in_bulk()
        return private([method(code, configs.get(code)) for code in REGISTRY])


class Configure(Methods):
    http_method_names = ["patch", "options"]

    @extend_schema(request=Change, responses=OpenApiTypes.OBJECT)
    @transaction.atomic
    def patch(self, request, code):
        scope = self.scope(request.user)
        if code not in REGISTRY:
            raise NotFound()
        if code in {"CASH_ON_DELIVERY", "BANK_TRANSFER"}:
            raise ValidationError("Deployment-managed method.")
        form = Change(data=request.data)
        form.is_valid(raise_exception=True)
        config, _ = Method.objects.select_for_update().get_or_create(code=code)
        updated = form.validated_data.get("merchant_reference", config.merchant_reference)
        if updated != config.merchant_reference:
            config.enabled = False
        config.merchant_reference = updated
        config.enabled = form.validated_data.get("enabled", config.enabled)
        if config.enabled and (code not in CERTIFIED or not config.merchant_reference):
            raise ValidationError("Merchant verification required.")
        config.save()
        for branch in scope:
            Entry.objects.create(
                branch_id=branch,
                actor=request.user,
                action="METHOD_CHANGED",
                reference=code + "-" + timezone.now().isoformat(),
                description="on" if config.enabled else "off",
            )
        return private(method(code, config))


class Activity(APIView):
    @extend_schema(responses=OpenApiTypes.OBJECT)
    def get(self, request):
        scope = finance_branches(request.user)
        events = []
        for rows, field in [
            (DeliveryEvent.objects.filter(delivery__order__branch_id__in=scope), "delivery_id"),
            (Entry.objects.filter(branch_id__in=scope), "id"),
            (PharmacyActivity.objects.filter(batch__branch_id__in=scope), "medicine_id"),
        ]:
            for e in rows.order_by("-created_at")[:50]:
                events.append(
                    {
                        "action": e.action,
                        "at": e.created_at,
                        "actor_id": e.actor_id,
                        "reference": str(getattr(e, field)),
                    }
                )
        return private(sorted(events, key=lambda x: x["at"], reverse=True)[:50])


class Hosted(APIView):
    @extend_schema(request=None, responses=OpenApiTypes.OBJECT)
    def post(self, request, pk):
        order = get_object_or_404(Order.objects.filter(customer=request.user), pk=pk)
        return private({"url": begin(order.pk, request.user)})


class Callback(APIView):
    # Verification is entirely provider-side. Never authorize using a customer token.
    authentication_classes = ()
    permission_classes = (AllowAny,)

    @extend_schema(request=OpenApiTypes.OBJECT, responses=OpenApiTypes.OBJECT)
    def post(self, request, code):
        if code not in CERTIFIED:
            raise NotFound()
        try:
            attempt = reconcile(code, request.data)
        except (
            Order.DoesNotExist,
            Attempt.DoesNotExist,
            DjangoValidationError,
            GatewayError,
            IntegrityError,
        ) as error:
            raise ValidationError("Unverified payment notification.") from error
        if attempt.state == "REVIEW":
            return Response({"accepted": False}, status=409)
        return Response({"accepted": True})


urlpatterns = [
    path("staff/promotions/", Promotions.as_view()),
    path("payments/notify/<str:code>/", Callback.as_view()),
    path("staff/finance/", Finance.as_view()),
    path("staff/finance/close/", Close.as_view()),
    path("staff/payment-methods/", Methods.as_view()),
    path("staff/payment-methods/<str:code>/", Configure.as_view()),
    path("staff/activity/", Activity.as_view()),
    path("payments/<uuid:pk>/checkout/", Hosted.as_view()),
]
