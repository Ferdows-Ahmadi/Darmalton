from django.conf import settings
from django.http import FileResponse, Http404
from django.shortcuts import get_object_or_404
from drf_spectacular.types import OpenApiTypes
from drf_spectacular.utils import OpenApiParameter, extend_schema
from rest_framework import mixins, serializers, viewsets
from rest_framework.decorators import action
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.views import APIView

from accounts.models import User
from prescriptions.permissions import IsPharmacistOrAdministrator
from prescriptions.validators import validate_prescription_document

from .models import Conversation, Message
from .services import record_message, start_conversation


class ConversationInfo(serializers.ModelSerializer):
    class Meta:
        model = Conversation
        fields = ("id", "topic", "closed", "created_at", "updated_at")


class MessageInfo(serializers.ModelSerializer):
    class Meta:
        model = Message
        fields = ("id", "from_staff", "body", "mime", "created_at")


class MessageInput(serializers.Serializer):
    client_id = serializers.UUIDField()
    body = serializers.CharField(max_length=3000, required=False, allow_blank=True)
    document = serializers.FileField(required=False, validators=[validate_prescription_document])


class ThreadInput(MessageInput):
    topic = serializers.ChoiceField(choices=Conversation.Topic.choices)


class Channels(serializers.Serializer):
    accepting_messages = serializers.BooleanField()
    phone = serializers.CharField(allow_blank=True)


class SupportChannels(APIView):
    permission_classes = [AllowAny]

    @extend_schema(responses=Channels)
    def get(self, request):
        return Response(
            {
                "accepting_messages": User.objects.filter(
                    is_active=True, role__in=[User.Role.ADMIN, User.Role.PHARMACIST]
                ).exists(),
                "phone": settings.SUPPORT_PHONE,
            }
        )


class ThreadViews(mixins.ListModelMixin, mixins.RetrieveModelMixin, viewsets.GenericViewSet):
    queryset = Conversation.objects.none()
    serializer_class = ConversationInfo
    staff_channel = False

    def get_queryset(self):
        if self.staff_channel:
            return Conversation.objects.all()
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
        if not item.document:
            raise Http404
        try:
            handle = item.document.open("rb")
        except FileNotFoundError as exc:
            raise Http404 from exc
        response = FileResponse(
            handle,
            filename="attachment." + item.document.name.split(".")[-1],
            content_type=item.mime,
        )
        response["Cache-Control"] = "private, no-store"
        response["X-Content-Type-Options"] = "nosniff"
        return response


class CustomerThreads(ThreadViews):
    @extend_schema(request=ThreadInput, responses={201: ConversationInfo})
    def create(self, request):
        data = ThreadInput(data=request.data)
        data.is_valid(raise_exception=True)
        obj = start_conversation(customer=request.user, **data.validated_data)
        return Response(ConversationInfo(obj).data, status=201)


class StaffThreads(ThreadViews):
    permission_classes = [IsPharmacistOrAdministrator]
    staff_channel = True

    @action(detail=True, methods=["post"])
    def close(self, request, pk=None):
        obj = self.get_object()
        obj.closed = True
        obj.save(update_fields=["closed", "updated_at"])
        return Response(ConversationInfo(obj).data)
