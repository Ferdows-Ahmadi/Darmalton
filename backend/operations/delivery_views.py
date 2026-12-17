from django.db.models import Q, Sum
from django.utils import timezone
from drf_spectacular.utils import extend_schema
from rest_framework import mixins, serializers, viewsets
from rest_framework.decorators import action
from rest_framework.exceptions import PermissionDenied
from rest_framework.response import Response

from commerce.models import Order

from .delivery import Duty, assign_delivery, delivery_event, duties, visible_deliveries
from .models import Delivery, DeliveryEvent, DeliveryMembership, ReturnRequest
from .tracking_urls import LocationFix, TrackingResult, update_location


class DeliveryAssignment(serializers.Serializer):
    order_id = serializers.UUIDField()
    courier_id = serializers.UUIDField()
    reference = serializers.CharField(max_length=120)


class DeliveryAction(serializers.Serializer):
    action = serializers.ChoiceField(
        choices=(
            "ACCEPT",
            "DECLINE",
            "START",
            "HANDOVER_CASH",
            "REJECT_HANDOVER",
            "PICKUP",
            "DELIVER",
            "FAIL",
            "REFUSE",
            "RECEIVE_RETURN",
            "ADJUST",
            "CANCEL_DISPATCH",
            "DISPOSE",
        )
    )
    reference = serializers.CharField(max_length=120)
    amount = serializers.DecimalField(max_digits=14, decimal_places=2, required=False)
    reason = serializers.CharField(max_length=240, required=False, allow_blank=True)


class Settlement(serializers.Serializer):
    amount = serializers.DecimalField(max_digits=14, decimal_places=2, min_value=0)
    reference = serializers.CharField(max_length=120)
    reason = serializers.CharField(max_length=240, allow_blank=True, required=False)


class Availability(serializers.Serializer):
    branch_id = serializers.UUIDField()
    available = serializers.BooleanField()


class DeliveryRecord(serializers.ModelSerializer):
    order_id = serializers.UUIDField(read_only=True)
    order_number = serializers.CharField(source="order.order_number", read_only=True)
    courier_id = serializers.UUIDField(read_only=True)
    branch_id = serializers.UUIDField(source="order.branch_id", read_only=True)
    destination = serializers.SerializerMethodField()
    payment_method = serializers.CharField(source="order.payment_method", read_only=True)
    payment_status = serializers.CharField(source="order.payment_status", read_only=True)
    delivery_fee = serializers.DecimalField(
        source="order.delivery_fee", max_digits=14, decimal_places=2, read_only=True
    )
    accepted_at = serializers.DateTimeField(read_only=True, allow_null=True)
    started_at = serializers.DateTimeField(read_only=True, allow_null=True)
    requested_amount = serializers.DecimalField(
        max_digits=14, decimal_places=2, read_only=True, allow_null=True
    )
    handover_status = serializers.CharField(read_only=True)

    def to_representation(self, instance):
        instance.accepted_at = instance.started_at = instance.requested_amount = None
        instance.handover_status = "NONE"
        for event in instance.events.all():
            if event.action == "ASSIGN":
                instance.accepted_at = instance.started_at = None
            elif event.action == "ACCEPT":
                instance.accepted_at = event.created_at
            elif (
                event.action == "START"
                and instance.state == "IN_TRANSIT"
                and instance.order.status == "OUT_FOR_DELIVERY"
            ):
                instance.started_at = event.created_at
            elif event.action == "HANDOVER_CASH":
                instance.handover_status = "PENDING"
                instance.requested_amount = event.amount
            elif event.action == "REJECT_HANDOVER":
                instance.handover_status = "REJECTED"
            elif event.action == "SETTLE":
                instance.handover_status = "CONFIRMED"
        return super().to_representation(instance)

    outstanding = serializers.DecimalField(max_digits=14, decimal_places=2, read_only=True)
    settlement_difference = serializers.DecimalField(
        max_digits=14, decimal_places=2, read_only=True
    )

    class Meta:
        model = Delivery
        fields = (
            "id",
            "order_id",
            "order_number",
            "courier_id",
            "branch_id",
            "state",
            "expected",
            "collected",
            "outstanding",
            "remitted",
            "settled_at",
            "settlement_difference",
            "payment_method",
            "payment_status",
            "delivery_fee",
            "accepted_at",
            "started_at",
            "requested_amount",
            "handover_status",
            "destination",
            "updated_at",
        )

    def get_destination(self, delivery) -> dict:
        if delivery.courier_id != self.context["request"].user.pk or delivery.state not in {
            Delivery.State.ASSIGNED,
            Delivery.State.IN_TRANSIT,
        }:
            return {}
        address = delivery.order.delivery_address
        allowed = (
            "recipient_name",
            "recipient_phone",
            "province",
            "city",
            "district",
            "street_address",
            "landmark",
            "delivery_instructions",
            "latitude",
            "longitude",
        )
        return {key: address[key] for key in allowed if address.get(key)}


class CourierOption(serializers.Serializer):
    user_id = serializers.UUIDField()
    branch_id = serializers.UUIDField()
    name = serializers.CharField()
    available = serializers.BooleanField()


class CashSummary(serializers.Serializer):
    courier_id = serializers.UUIDField()
    branch_id = serializers.UUIDField()
    collected = serializers.DecimalField(max_digits=16, decimal_places=2)
    expected = serializers.DecimalField(max_digits=16, decimal_places=2)


class EventRecord(serializers.ModelSerializer):
    actor_id = serializers.UUIDField(read_only=True)

    class Meta:
        model = DeliveryEvent
        fields = ("action", "actor_id", "amount", "reference", "reason", "created_at")
        read_only_fields = fields


class CourierTotals(serializers.Serializer):
    completed_today = serializers.IntegerField()
    collected_today = serializers.DecimalField(max_digits=22, decimal_places=2)
    remitted_today = serializers.DecimalField(max_digits=22, decimal_places=2)
    held = serializers.DecimalField(max_digits=22, decimal_places=2)
    outstanding = serializers.DecimalField(max_digits=22, decimal_places=2)


class CashDay(serializers.Serializer):
    date = serializers.DateField(required=False, default=timezone.localdate)


class PersonalTransaction(serializers.Serializer):
    order_number = serializers.CharField(source="delivery.order.order_number")
    action = serializers.CharField()
    amount = serializers.DecimalField(max_digits=14, decimal_places=2, allow_null=True)
    created_at = serializers.DateTimeField()


class DailyStatement(CashSummary):
    date = serializers.DateField()
    remitted = serializers.DecimalField(max_digits=16, decimal_places=2)
    settlement_difference = serializers.DecimalField(max_digits=16, decimal_places=2)
    refunds = serializers.DecimalField(max_digits=16, decimal_places=2)


class DeliveryContext(serializers.ModelSerializer):
    branch_id = serializers.UUIDField(read_only=True)
    branch_name = serializers.CharField(source="branch.name", read_only=True)

    class Meta:
        model = DeliveryMembership
        fields = ("branch_id", "branch_name", "duty", "available")


class ReadyOrder(serializers.Serializer):
    order_id = serializers.UUIDField(source="pk")
    order_number = serializers.CharField()
    branch_id = serializers.UUIDField()


class DeliveryViewSet(mixins.ListModelMixin, mixins.RetrieveModelMixin, viewsets.GenericViewSet):
    lookup_value_regex = "[0-9a-fA-F]{8}(?:-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}"
    serializer_class = DeliveryRecord
    queryset = Delivery.objects.none()

    def finalize_response(self, request, response, *args, **kwargs):
        result = super().finalize_response(request, response, *args, **kwargs)
        result["Cache-Control"] = "private, no-store"
        return result

    def get_queryset(self):
        if getattr(self, "swagger_fake_view", False):
            return self.queryset
        rows = (
            visible_deliveries(self.request.user).select_related("order").prefetch_related("events")
        )
        if self.action == "list" and (order := self.request.query_params.get("order")):
            rows = rows.filter(order_id=serializers.UUIDField().run_validation(order))
        if self.action == "list" and self.request.query_params.get("active") == "true":
            rows = rows.filter(
                Q(state__in=["ASSIGNED", "IN_TRANSIT", "FAILED", "REFUSED"])
                | Q(
                    state="DECLINED",
                    order__branch__in=duties(self.request.user, Duty.DISPATCH).values("branch"),
                )
                | Q(
                    state="DELIVERED",
                    settled_at__isnull=True,
                    order__payment_method="CASH_ON_DELIVERY",
                )
            )
        return rows.order_by("-updated_at", "pk")

    @extend_schema(request=LocationFix, responses=TrackingResult)
    @action(detail=True, methods=["post"])
    def location(self, request, pk=None):
        return update_location(request.user, pk, request.data)

    @extend_schema(responses=PersonalTransaction(many=True))
    @action(detail=False, methods=["get"], pagination_class=None)
    def updates(self, request):
        """Recent dispatch and finance decisions, limited to this courier's own duties."""
        branches = duties(request.user, Duty.COURIER)
        if not branches.exists():
            raise PermissionDenied()
        rows = (
            DeliveryEvent.objects.filter(
                delivery__courier=request.user,
                delivery__order__branch__in=branches.values("branch"),
                action__in=["ASSIGN", "CANCEL_DISPATCH", "SETTLE", "REJECT_HANDOVER"],
            )
            .filter(~Q(action="ASSIGN") | Q(reason=str(request.user.pk)))
            .select_related("delivery__order")
            .order_by("-created_at", "-pk")[:25]
        )
        return Response(PersonalTransaction(rows, many=True).data)

    @extend_schema(parameters=[CashDay], responses=PersonalTransaction(many=True))
    @action(detail=False, methods=["get"], pagination_class=None)
    def transactions(self, request):
        query = CashDay(data=request.query_params)
        query.is_valid(raise_exception=True)
        branches = duties(request.user, Duty.COURIER)
        if not branches.exists():
            raise PermissionDenied()
        rows = (
            DeliveryEvent.objects.filter(
                delivery__courier=request.user,
                delivery__order__branch__in=branches.values("branch"),
                created_at__date=query.validated_data["date"],
                action__in=["DELIVER", "ADJUST", "HANDOVER_CASH", "REJECT_HANDOVER", "SETTLE"],
            )
            .select_related("delivery__order")
            .order_by("-created_at", "-id")
        )
        return Response(PersonalTransaction(rows, many=True).data)

    @extend_schema(responses=CourierTotals)
    @action(detail=False, methods=["get"], pagination_class=None)
    def finances(self, request):
        branches = duties(request.user, Duty.COURIER)
        if not branches.exists():
            raise PermissionDenied()
        completed = Delivery.objects.filter(
            courier=request.user, order__branch__in=branches.values("branch"), state="DELIVERED"
        )
        today = timezone.localdate()
        events = DeliveryEvent.objects.filter(delivery__in=completed, created_at__date=today)
        money = completed.filter(order__payment_method="CASH_ON_DELIVERY", settled_at__isnull=True)
        held = money.aggregate(value=Sum("collected", default=0))["value"]
        due = money.aggregate(value=Sum("expected", default=0))["value"]
        return Response(
            CourierTotals(
                {
                    "completed_today": events.filter(action="DELIVER").count(),
                    "collected_today": events.filter(action__in=["DELIVER", "ADJUST"]).aggregate(
                        value=Sum("amount", default=0)
                    )["value"],
                    "remitted_today": events.filter(action="SETTLE").aggregate(
                        value=Sum("amount", default=0)
                    )["value"],
                    "held": held,
                    "outstanding": due,
                }
            ).data
        )

    @extend_schema(responses=DeliveryContext(many=True))
    @action(detail=False, methods=["get"], pagination_class=None)
    def context(self, request):
        rows = (
            (
                duties(request.user, Duty.COURIER)
                | duties(request.user, Duty.DISPATCH)
                | duties(request.user, Duty.FINANCE)
            )
            .select_related("branch")
            .order_by("branch_id", "duty")
        )
        return Response(DeliveryContext(rows, many=True).data)

    @extend_schema(responses=ReadyOrder(many=True))
    @action(detail=False, methods=["get"], pagination_class=None)
    def ready(self, request):
        branches = duties(request.user, Duty.DISPATCH).values("branch")
        rows = Order.objects.filter(
            branch__in=branches, status=Order.Status.READY_FOR_DELIVERY, delivery__isnull=True
        ).order_by("placed_at", "id")
        return Response(ReadyOrder(rows, many=True).data)

    @extend_schema(request=DeliveryAssignment, responses={201: DeliveryRecord})
    def create(self, request):
        form = DeliveryAssignment(data=request.data)
        form.is_valid(raise_exception=True)
        delivery = assign_delivery(actor=request.user, **form.validated_data)
        return Response(self.get_serializer(delivery).data, status=201)

    @extend_schema(request=DeliveryAction, responses=DeliveryRecord)
    @action(detail=True, methods=["post"])
    def event(self, request, pk=None):
        form = DeliveryAction(data=request.data)
        form.is_valid(raise_exception=True)
        delivery = delivery_event(delivery_id=pk, actor=request.user, **form.validated_data)
        return Response(self.get_serializer(delivery).data)

    @extend_schema(request=Settlement, responses=DeliveryRecord)
    @action(detail=True, methods=["post"])
    def settle(self, request, pk=None):
        form = Settlement(data=request.data)
        form.is_valid(raise_exception=True)
        delivery = delivery_event(
            delivery_id=pk, actor=request.user, action="SETTLE", **form.validated_data
        )
        return Response(self.get_serializer(delivery).data)

    @extend_schema(request=Availability, responses={204: None})
    @action(detail=False, methods=["post"])
    def availability(self, request):
        form = Availability(data=request.data)
        form.is_valid(raise_exception=True)
        changed = (
            duties(request.user, Duty.COURIER)
            .filter(branch_id=form.validated_data["branch_id"])
            .update(available=form.validated_data["available"])
        )
        if not changed:
            raise PermissionDenied()
        return Response(status=204)

    @extend_schema(responses=CourierOption(many=True))
    @action(detail=False, methods=["get"], pagination_class=None)
    def couriers(self, request):
        branches = duties(request.user, Duty.DISPATCH).values("branch")
        rows = (
            DeliveryMembership.objects.filter(
                branch__in=branches,
                duty=Duty.COURIER,
                user__is_active=True,
                user__role="COURIER",
                user__is_staff=False,
                user__is_superuser=False,
            )
            .select_related("user")
            .order_by("branch_id", "user_id")
        )
        return Response(
            CourierOption(
                [
                    {
                        "user_id": r.user_id,
                        "branch_id": r.branch_id,
                        "name": r.user.get_full_name(),
                        "available": r.available,
                    }
                    for r in rows
                ],
                many=True,
            ).data
        )

    @extend_schema(responses=CashSummary(many=True))
    @action(detail=False, methods=["get"], pagination_class=None)
    def balances(self, request):
        branches = duties(request.user, Duty.FINANCE).values("branch")
        rows = (
            Delivery.objects.filter(
                order__branch__in=branches,
                state=Delivery.State.DELIVERED,
                settled_at__isnull=True,
                order__payment_method="CASH_ON_DELIVERY",
            )
            .values("courier_id", "order__branch_id")
            .annotate(collected_total=Sum("collected"), expected_total=Sum("expected"))
            .order_by("order__branch_id", "courier_id")
        )
        return Response(
            CashSummary(
                [
                    {
                        "courier_id": r["courier_id"],
                        "branch_id": r["order__branch_id"],
                        "collected": r["collected_total"],
                        "expected": r["expected_total"],
                    }
                    for r in rows
                ],
                many=True,
            ).data
        )

    @extend_schema(responses=EventRecord(many=True))
    @action(detail=True, methods=["get"], pagination_class=None)
    def history(self, request, pk=None):
        delivery = self.get_object()
        branch = delivery.order.branch_id
        if not any(
            duties(request.user, duty).filter(branch_id=branch).exists()
            for duty in (Duty.FINANCE, Duty.DISPATCH)
        ):
            raise PermissionDenied()
        return Response(EventRecord(delivery.events.all(), many=True).data)

    @extend_schema(parameters=[CashDay], responses=DailyStatement(many=True))
    @action(detail=False, methods=["get"], pagination_class=None)
    def daily(self, request):
        """Cash closed and refunds paid on a Kabul calendar day, grouped by courier."""
        query = CashDay(data=request.query_params)
        query.is_valid(raise_exception=True)
        day = query.validated_data["date"]
        branches = duties(request.user, Duty.FINANCE).values("branch")
        closed = (
            Delivery.objects.filter(
                order__branch__in=branches,
                settled_at__date=day,
                order__payment_method=Order.PaymentMethod.CASH_ON_DELIVERY,
            )
            .values("courier_id", "order__branch_id")
            .annotate(total=Sum("expected"), received=Sum("collected"), paid=Sum("remitted"))
        )
        # Aggregate independently so multiple later refunds never multiply a
        # remittance or disappear when the order was settled on a different day.
        returned = (
            ReturnRequest.objects.filter(
                order__branch__in=branches,
                order__delivery__isnull=False,
                order__payment_method=Order.PaymentMethod.CASH_ON_DELIVERY,
                refund_status=ReturnRequest.RefundStatus.COMPLETED,
                refunded_at__date=day,
            )
            .values("order__delivery__courier_id", "order__branch_id")
            .annotate(paid=Sum("approved_refund_amount"))
        )
        statements = {}
        for row in closed:
            key = (row["order__branch_id"], row["courier_id"])
            statements[key] = (row["total"], row["received"], row["paid"], 0)
        for row in returned:
            key = (row["order__branch_id"], row["order__delivery__courier_id"])
            statements[key] = (*statements.get(key, (0, 0, 0))[:3], row["paid"])
        return Response(
            DailyStatement(
                [
                    {
                        "branch_id": branch,
                        "courier_id": courier,
                        "date": day,
                        "expected": expected,
                        "collected": collected,
                        "remitted": remitted,
                        "settlement_difference": remitted - collected,
                        "refunds": refunded,
                    }
                    for (branch, courier), (expected, collected, remitted, refunded) in sorted(
                        statements.items()
                    )
                ],
                many=True,
            ).data
        )
