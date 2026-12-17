from uuid import UUID

from django.db.models import Q
from django.utils import timezone
from drf_spectacular.utils import extend_schema
from rest_framework import filters, mixins, response, status, viewsets
from rest_framework.decorators import action
from rest_framework.exceptions import ValidationError
from rest_framework.parsers import FormParser, JSONParser, MultiPartParser

from accounts.throttles import UploadThrottle
from catalog.pricing import request_pricing_context

from .documents import private_response
from .models import Notification, Prescription
from .permissions import IsPharmacistOrAdministrator
from .serializers import (
    ApprovalSerializer,
    ApprovedCartResultSerializer,
    ApprovedCartSelectionSerializer,
    ClarificationRequestSerializer,
    ClarificationResponseSerializer,
    NotificationSerializer,
    PrescriptionCustomerSerializer,
    PrescriptionStaffSerializer,
    ReviewNoteSerializer,
)
from .services import (
    add_authorized_medicines_to_cart,
    cancel_prescription,
    respond_to_clarification,
    transition_prescription,
)


class PrescriptionFileMixin:
    def file_response(self, request, prescription):
        return private_response(
            request,
            prescription,
            kind="prescription",
            download=request.query_params.get("download") == "1",
        )


class PrescriptionViewSet(
    PrescriptionFileMixin,
    mixins.CreateModelMixin,
    mixins.ListModelMixin,
    mixins.RetrieveModelMixin,
    viewsets.GenericViewSet,
):
    throttle_classes = (UploadThrottle,)
    serializer_class = PrescriptionCustomerSerializer
    parser_classes = (MultiPartParser, FormParser, JSONParser)
    queryset = Prescription.objects.none()

    def get_queryset(self):
        records = (
            Prescription.objects.filter(customer=self.request.user)
            .select_related("reviewer", "authorization_order")
            .prefetch_related(
                "history",
                "authorized_medicines__medicine__images",
                "authorized_medicines__medicine__dosage_form",
                "cart_items__cart",
            )
        )
        medicine_id = self.request.query_params.get("medicine_id")
        if self.action == "list" and medicine_id is not None:
            try:
                exact_id = UUID(medicine_id)
            except ValueError:
                raise ValidationError({"medicine_id": "Select a valid medicine."}) from None
            records = records.filter(
                status=Prescription.Status.APPROVED,
                expires_at__gt=timezone.now(),
                authorization_order__isnull=True,
                authorized_medicines__medicine_id=exact_id,
            )
        return records

    @action(detail=True, methods=["get"])
    def file(self, request, pk=None):
        return self.file_response(request, self.get_object())

    @action(detail=True, methods=["post"])
    def respond(self, request, pk=None):
        serializer = ClarificationResponseSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        prescription = respond_to_clarification(
            prescription=self.get_object(),
            customer=request.user,
            response=serializer.validated_data["response"],
        )
        return response.Response(
            self.get_serializer(prescription).data,
            status=status.HTTP_200_OK,
        )

    @action(detail=True, methods=["post"])
    def cancel(self, request, pk=None):
        prescription = cancel_prescription(
            prescription=self.get_object(),
            customer=request.user,
        )
        return response.Response(self.get_serializer(prescription).data)

    @extend_schema(request=None, responses={200: ApprovedCartResultSerializer})
    @action(detail=True, methods=["post"], url_path="add-authorized-to-cart")
    def add_authorized_to_cart(self, request, pk=None):
        if request.data != {}:
            raise ValidationError("Use the selected medicine action for an individual pack.")
        return self._add_to_cart(request)

    @extend_schema(
        request=ApprovedCartSelectionSerializer, responses={200: ApprovedCartResultSerializer}
    )
    @action(detail=True, methods=["post"], url_path="add-selected-to-cart")
    def add_selected_to_cart(self, request, pk=None):
        selection = ApprovedCartSelectionSerializer(data=request.data)
        selection.is_valid(raise_exception=True)
        return self._add_to_cart(request, medicine_id=selection.validated_data["medicine_id"])

    def _add_to_cart(self, request, medicine_id=None):
        prescription = self.get_object()
        branch, channel = request_pricing_context(request)
        cart, added, already_present = add_authorized_medicines_to_cart(
            prescription=prescription,
            customer=request.user,
            medicine_id=medicine_id,
            branch=branch,
            channel=channel,
        )
        result = ApprovedCartResultSerializer(
            {
                "cart": cart,
                "added_count": added,
                "already_present_count": already_present,
            },
            context={"request": request},
        )
        return response.Response(result.data)


class StaffPrescriptionViewSet(
    PrescriptionFileMixin,
    mixins.ListModelMixin,
    mixins.RetrieveModelMixin,
    viewsets.GenericViewSet,
):
    serializer_class = PrescriptionStaffSerializer
    permission_classes = (IsPharmacistOrAdministrator,)
    queryset = Prescription.objects.all()
    filter_backends = (filters.SearchFilter, filters.OrderingFilter)
    search_fields = (
        "customer__email",
        "customer__phone",
        "patient_name",
        "contact_phone",
        "reviewer__email",
    )
    ordering_fields = ("created_at", "updated_at", "review_started_at", "reviewed_at")
    ordering = ("created_at",)

    def get_queryset(self):
        if getattr(self, "swagger_fake_view", False):
            return Prescription.objects.none()
        queryset = (
            Prescription.objects.select_related("customer", "reviewer")
            .prefetch_related("history__actor", "authorized_medicines__medicine")
            .filter(
                Q(reviewer=self.request.user)
                | Q(status=Prescription.Status.SUBMITTED, reviewer__isnull=True)
            )
        )
        if self.request.query_params.get("search") or self.request.query_params.get("customer"):
            # Filtering on hidden names or identifiers must not leak an unclaimed case.
            queryset = queryset.filter(reviewer=self.request.user)
        for field in ("status", "reviewer", "customer"):
            value = self.request.query_params.get(field)
            if value:
                if field != "status":
                    try:
                        value = UUID(value)
                    except ValueError:
                        raise ValidationError({field: "Invalid UUID."}) from None
                queryset = queryset.filter(**{field: value})
        return queryset

    @action(detail=True, methods=["get"])
    def file(self, request, pk=None):
        return self.file_response(request, self.get_object())

    def _note_data(self, request):
        serializer = ReviewNoteSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        return serializer.validated_data

    @action(detail=True, methods=["post"], url_path="start-review")
    def start_review(self, request, pk=None):
        notes = self._note_data(request)
        prescription = transition_prescription(
            prescription=self.get_object(),
            actor=request.user,
            new_status=Prescription.Status.UNDER_REVIEW,
            action="review_started",
            **notes,
        )
        return response.Response(self.get_serializer(prescription).data)

    @action(detail=True, methods=["post"])
    def approve(self, request, pk=None):
        serializer = ApprovalSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        prescription = transition_prescription(
            prescription=self.get_object(),
            actor=request.user,
            new_status=Prescription.Status.APPROVED,
            action="approved",
            **serializer.validated_data,
        )
        return response.Response(self.get_serializer(prescription).data)

    @action(detail=True, methods=["post"])
    def reject(self, request, pk=None):
        notes = self._note_data(request)
        prescription = transition_prescription(
            prescription=self.get_object(),
            actor=request.user,
            new_status=Prescription.Status.REJECTED,
            action="rejected",
            **notes,
        )
        return response.Response(self.get_serializer(prescription).data)

    @action(detail=True, methods=["post"], url_path="request-clarification")
    def request_clarification(self, request, pk=None):
        serializer = ClarificationRequestSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        prescription = transition_prescription(
            prescription=self.get_object(),
            actor=request.user,
            new_status=Prescription.Status.CLARIFICATION_REQUESTED,
            action="clarification_requested",
            **serializer.validated_data,
        )
        return response.Response(self.get_serializer(prescription).data)

    @action(detail=True, methods=["post"])
    def expire(self, request, pk=None):
        notes = self._note_data(request)
        prescription = transition_prescription(
            prescription=self.get_object(),
            actor=request.user,
            new_status=Prescription.Status.EXPIRED,
            action="expired_by_staff",
            customer_visible_note=notes.get(
                "customer_visible_note", "اعتبار نسخه پایان یافته است."
            ),
            internal_staff_note=notes.get("internal_staff_note", ""),
        )
        return response.Response(self.get_serializer(prescription).data)


class NotificationViewSet(
    mixins.ListModelMixin,
    mixins.RetrieveModelMixin,
    viewsets.GenericViewSet,
):
    serializer_class = NotificationSerializer
    queryset = Notification.objects.none()

    @action(detail=False, methods=["get"], url_path="unread-count")
    def unread_count(self, request):
        return response.Response(
            {"count": Notification.objects.filter(user=request.user, read_at__isnull=True).count()}
        )

    def get_queryset(self):
        queryset = Notification.objects.filter(user=self.request.user).select_related(
            "prescription", "order"
        )
        topic = self.request.query_params.get("topic")
        if topic == "orders":
            queryset = queryset.filter(order__isnull=False)
        elif topic == "prescriptions":
            queryset = queryset.filter(prescription__isnull=False)
        elif topic == "support":
            queryset = queryset.filter(support_id__isnull=False)
        if self.request.query_params.get("unread") == "true":
            queryset = queryset.filter(read_at__isnull=True)
        return queryset

    @action(detail=False, methods=["post"], url_path="read-all")
    def read_all(self, request):
        # This snapshot cutoff leaves events committed after the action unread.
        cutoff = timezone.now()
        updated = (
            self.get_queryset()
            .filter(read_at__isnull=True)
            .filter(created_at__lte=cutoff)
            .update(read_at=timezone.now(), updated_at=timezone.now())
        )
        return response.Response({"updated": updated})

    @action(detail=True, methods=["post"])
    def read(self, request, pk=None):
        notification = self.get_object()
        if notification.read_at is None:
            notification.read_at = timezone.now()
            notification.save(update_fields=("read_at", "updated_at"))
        return response.Response(self.get_serializer(notification).data)
