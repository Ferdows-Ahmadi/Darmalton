from django.db.models import Exists, OuterRef
from drf_spectacular.types import OpenApiTypes
from drf_spectacular.utils import OpenApiParameter, extend_schema
from rest_framework import mixins, serializers, viewsets
from rest_framework.decorators import action
from rest_framework.generics import get_object_or_404
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.views import APIView

from accounts.throttles import UploadThrottle
from common.capabilities import pharmaceutical_users
from prescriptions.documents import private_response
from prescriptions.permissions import IsPharmacistOrAdministrator
from prescriptions.validators import prepare_document

from .models import Conversation, Message
from .services import handoff, record_message, resolve, start_conversation, support_state


class ConversationInfo(serializers.ModelSerializer):
    can_download_attachments = serializers.SerializerMethodField()

    def get_can_download_attachments(self, obj) -> bool:
        # Only the clinical staff queryset supplies this annotation.
        return not obj.closed and bool(getattr(obj, "participating", False))

    class Meta:
        model = Conversation
        fields = (
            "id",
            "topic",
            "closed",
            "created_at",
            "updated_at",
            "can_download_attachments",
            "order",
            "resolved_at",
        )


class MessageInfo(serializers.ModelSerializer):
    class Meta:
        model = Message
        fields = ("id", "from_staff", "body", "mime", "created_at")


class MessageInput(serializers.Serializer):
    client_id = serializers.UUIDField()
    body = serializers.CharField(max_length=3000, required=False, allow_blank=True)
    document = serializers.FileField(required=False)

    def validate_document(self, value):
        return prepare_document(value)


class ThreadInput(MessageInput):
    order_id = serializers.UUIDField(required=False)
    topic = serializers.ChoiceField(choices=Conversation.Topic.choices)


class Channels(serializers.Serializer):
    accepting_messages = serializers.BooleanField()
    support_topics = serializers.ListField(child=serializers.CharField())
    phone = serializers.CharField(allow_blank=True)


class SupportChannels(APIView):
    permission_classes = [AllowAny]

    @extend_schema(responses=Channels)
    def get(self, request):
        accepting, phone, _ = support_state()
        return Response(
            {
                "accepting_messages": accepting,
                "phone": phone,
                "support_topics": Conversation.Topic.values,
            }
        )


class ThreadViews(mixins.ListModelMixin, mixins.RetrieveModelMixin, viewsets.GenericViewSet):
    queryset = Conversation.objects.none()
    throttle_classes = (UploadThrottle,)
    serializer_class = ConversationInfo
    staff_channel = False

    def get_queryset(self):
        if self.staff_channel:
            if getattr(self, "swagger_fake_view", False):
                return self.queryset
            return Conversation.objects.annotate(
                participating=Exists(
                    Message.objects.filter(
                        conversation_id=OuterRef("pk"), author=self.request.user, from_staff=True
                    )
                )
            )
        return Conversation.objects.filter(customer=self.request.user)

    @extend_schema(responses=MessageInfo(many=True), methods=["GET"])
    @extend_schema(request=MessageInput, responses={201: MessageInfo}, methods=["POST"])
    @action(detail=True, methods=["get", "post"])
    def messages(self, request, pk=None):
        conversation = self.get_object()
        if request.method == "GET":
            return self.get_paginated_response(
                MessageInfo(self.paginate_queryset(conversation.messages.all()), many=True).data
            )
        data = MessageInput(data=request.data)
        data.is_valid(raise_exception=True)
        message = record_message(
            conversation=conversation,
            actor=request.user,
            staff=self.staff_channel,
            **data.validated_data,
        )
        return Response(MessageInfo(message).data, status=201)

    @extend_schema(
        parameters=[OpenApiParameter("message_id", OpenApiTypes.UUID, OpenApiParameter.PATH)],
        responses={(200, "application/octet-stream"): OpenApiTypes.BINARY},
    )
    @action(detail=True, methods=["get"], url_path=r"attachments/(?P<message_id>[0-9a-fA-F-]{36})")
    def attachment(self, request, pk=None, message_id=None):
        item = get_object_or_404(self.get_object().messages, pk=message_id)
        return private_response(request, item, kind="support")


class CustomerThreads(ThreadViews):
    @extend_schema(request=ThreadInput, responses={201: ConversationInfo})
    def create(self, request):
        data = ThreadInput(data=request.data)
        data.is_valid(raise_exception=True)
        obj = start_conversation(customer=request.user, **data.validated_data)
        return Response(ConversationInfo(obj).data, status=201)


def reviewer_name(person):
    return person.get_full_name() or person.email if person else ""


class Assignment(serializers.Serializer):
    assignee = serializers.UUIDField()
    updated_at = serializers.DateTimeField()
    escalate = serializers.BooleanField(default=False)


class StaffSummary(ConversationInfo):
    assigned_name = serializers.SerializerMethodField()
    order_number = serializers.CharField(source="order.order_number", default="")

    def get_assigned_name(self, obj) -> str:
        return reviewer_name(obj.assigned_to)

    class Meta(ConversationInfo.Meta):
        fields = ConversationInfo.Meta.fields + ("assigned_name", "escalated", "order_number")


class StaffDetails(StaffSummary):
    resolved_name = serializers.SerializerMethodField()
    history = serializers.SerializerMethodField()
    reviewers = serializers.SerializerMethodField()
    can_respond = serializers.SerializerMethodField()

    def get_resolved_name(self, obj) -> str:
        return reviewer_name(obj.resolved_by)

    def get_history(self, obj) -> list[dict]:
        return [
            {
                "action": event.action,
                "at": event.created_at,
                "actor": reviewer_name(event.actor),
                "assignee": reviewer_name(event.assignee),
            }
            for event in obj.history.select_related("actor", "assignee")
        ]

    def get_reviewers(self, obj) -> list[dict]:
        if obj.closed:
            return []
        candidates = pharmaceutical_users().order_by("first_name", "last_name", "email")
        if obj.escalated:
            candidates = candidates.filter(role="PHARMACIST")
        return [
            {
                "id": u.pk,
                "name": reviewer_name(u),
                "pharmacist": u.role == "PHARMACIST",
                "self": u.pk == self.context["request"].user.pk,
            }
            for u in candidates
        ]

    def get_can_respond(self, obj) -> bool:
        return not obj.closed and (
            not obj.escalated or self.context["request"].user.role == "PHARMACIST"
        )

    class Meta(StaffSummary.Meta):
        fields = StaffSummary.Meta.fields + (
            "assigned_to",
            "resolved_name",
            "history",
            "reviewers",
            "can_respond",
        )


class StaffThreads(ThreadViews):
    permission_classes = [IsPharmacistOrAdministrator]
    staff_channel = True
    serializer_class = StaffSummary

    def get_serializer_class(self):
        return StaffDetails if self.action == "retrieve" else self.serializer_class

    def get_queryset(self):
        cases = super().get_queryset().select_related("assigned_to", "resolved_by", "order")
        if self.action == "list" and not getattr(self, "swagger_fake_view", False):
            if customer := self.request.query_params.get("customer"):
                cases = cases.filter(customer_id=serializers.UUIDField().run_validation(customer))
            filters = {
                "mine": {"assigned_to": self.request.user, "closed": False},
                "escalated": {"escalated": True, "closed": False},
                "open": {"closed": False},
                "closed": {"closed": True},
            }
            cases = cases.filter(**filters.get(self.request.query_params.get("queue"), {}))
        return cases

    @extend_schema(request=Assignment, responses=StaffSummary)
    @action(detail=True, methods=["post"])
    def assign(self, request, pk=None):
        data = Assignment(data=request.data)
        data.is_valid(raise_exception=True)
        obj = handoff(conversation=self.get_object(), actor=request.user, **data.validated_data)
        return Response(StaffSummary(obj).data)

    @extend_schema(request=None, responses=ConversationInfo)
    @action(detail=True, methods=["post"])
    def close(self, request, pk=None):
        obj = resolve(conversation=self.get_object(), actor=request.user)
        return Response(ConversationInfo(obj).data)
