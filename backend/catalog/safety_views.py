from django.db.models import Exists, OuterRef
from drf_spectacular.utils import extend_schema
from rest_framework import generics, mixins, serializers, viewsets
from rest_framework.decorators import action
from rest_framework.response import Response

from .dispensing import dispensing_status
from .models import InventoryBatch, Medicine, MedicineImage, PharmacyBranch
from .pricing import prime_catalogue_quotes
from .recall_models import BatchRecall, RecallFollowup
from .recalls import (
    clinical_branches,
    complete_followup,
    open_recall,
    resolve_recall,
    scoped_recalls,
)


class RecallSerializer(serializers.ModelSerializer):
    class Meta:
        model = BatchRecall
        fields = (
            "id",
            "batch",
            "reference",
            "reason",
            "opened_by",
            "created_at",
            "resolved_by",
            "resolved_at",
            "disposition",
        )


class RecallInput(serializers.Serializer):
    batch = serializers.UUIDField()
    reference = serializers.CharField(max_length=100)
    reason = serializers.CharField(max_length=460)


class FollowupSerializer(serializers.ModelSerializer):
    order_number = serializers.CharField(source="order.order_number", read_only=True)

    class Meta:
        model = RecallFollowup
        fields = (
            "id",
            "order",
            "order_number",
            "initial_status",
            "completed_at",
            "completed_by",
            "outcome",
        )


class FollowupInput(serializers.Serializer):
    order = serializers.UUIDField()
    outcome = serializers.CharField(max_length=460)


class ResolutionInput(serializers.Serializer):
    disposition = serializers.CharField(max_length=460)


class ClinicalBranchSerializer(serializers.ModelSerializer):
    class Meta:
        model = PharmacyBranch
        fields = ("id", "name")


class RecallBatchSerializer(serializers.ModelSerializer):
    sku = serializers.CharField(source="medicine.sku")
    branch = serializers.CharField(source="branch.name")

    class Meta:
        model = InventoryBatch
        fields = ("id", "branch", "sku", "batch_number", "expiry_date")


class RecallViewSet(mixins.ListModelMixin, mixins.RetrieveModelMixin, viewsets.GenericViewSet):
    serializer_class = RecallSerializer
    lookup_value_regex = "[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}"
    queryset = BatchRecall.objects.none()

    def get_queryset(self):
        if getattr(self, "swagger_fake_view", False):
            return self.queryset
        return scoped_recalls(self.request.user).order_by("-created_at", "-id")

    @extend_schema(responses=ClinicalBranchSerializer(many=True))
    @action(detail=False, methods=["get"], pagination_class=None)
    def branches(self, request):
        rows = PharmacyBranch.objects.filter(pk__in=clinical_branches(request.user)).order_by(
            "name"
        )
        return Response(ClinicalBranchSerializer(rows, many=True).data)

    @extend_schema(responses=RecallBatchSerializer(many=True))
    @action(detail=False, methods=["get"])
    def batches(self, request):
        query = request.query_params.get("search", "").strip()[:100]
        batches = (
            InventoryBatch.objects.filter(branch_id__in=clinical_branches(request.user))
            .select_related("branch", "medicine")
            .order_by("batch_number", "id")
        )
        if query:
            from django.db.models import Q

            batches = batches.filter(
                Q(batch_number__icontains=query) | Q(medicine__sku__icontains=query)
            )
        data = RecallBatchSerializer(self.paginate_queryset(batches), many=True).data
        return self.get_paginated_response(data)

    @extend_schema(request=RecallInput, responses={201: RecallSerializer})
    def create(self, request):
        data = RecallInput(data=request.data)
        data.is_valid(raise_exception=True)
        values = data.validated_data
        recall = open_recall(
            actor=request.user,
            batch_id=values["batch"],
            reference=values["reference"],
            reason=values["reason"],
        )
        return Response(RecallSerializer(recall).data, status=201)

    @extend_schema(responses=FollowupSerializer(many=True))
    @action(detail=True, methods=["get"])
    def followups(self, request, pk=None):
        rows = self.get_object().followups.select_related("order").order_by("id")
        return self.get_paginated_response(
            FollowupSerializer(self.paginate_queryset(rows), many=True).data
        )

    @extend_schema(request=FollowupInput, responses=FollowupSerializer)
    @action(detail=True, methods=["post"], url_path="follow-up")
    def follow_up(self, request, pk=None):
        data = FollowupInput(data=request.data)
        data.is_valid(raise_exception=True)
        values = data.validated_data
        row = complete_followup(
            actor=request.user, recall_id=pk, order_id=values["order"], outcome=values["outcome"]
        )
        return Response(FollowupSerializer(row).data)

    @extend_schema(request=ResolutionInput, responses=RecallSerializer)
    @action(detail=True, methods=["post"])
    def resolve(self, request, pk=None):
        data = ResolutionInput(data=request.data)
        data.is_valid(raise_exception=True)
        row = resolve_recall(
            actor=request.user, recall_id=pk, disposition=data.validated_data["disposition"]
        )
        return Response(RecallSerializer(row).data)


class ReadinessSerializer(serializers.Serializer):
    id = serializers.UUIDField()
    sku = serializers.CharField()
    blockers = serializers.ListField(child=serializers.CharField())
    checks = serializers.ListField(child=serializers.CharField())


class PackReadinessView(generics.ListAPIView):
    serializer_class = ReadinessSerializer

    def get_queryset(self):
        return (
            Medicine.objects.select_related(
                "manufacturer", "dosage_form", "current_dispensing_review"
            )
            .annotate(
                has_upload=Exists(
                    MedicineImage.objects.filter(medicine_id=OuterRef("pk")).exclude(image="")
                )
            )
            .order_by("sku")
        )

    def list(self, request, branch_id):
        from django.utils import timezone
        from rest_framework.exceptions import NotFound

        branch = PharmacyBranch.objects.filter(
            pk=branch_id, pk__in=clinical_branches(request.user)
        ).first()
        if branch is None:
            raise NotFound()
        rows = self.paginate_queryset(self.get_queryset())
        now = timezone.now()
        prime_catalogue_quotes(rows, branch, "web", now)
        results = []
        for row in rows:
            blockers = []
            if row.status != Medicine.Status.ACTIVE:
                blockers.append("pack_inactive")
            if dispensing_status(row) == "unverified":
                blockers.append("dispensing_unverified")
            batches = row._eligible_batch_cache.get(str(branch.pk), [])
            if not batches:
                blockers.append("no_eligible_batch")
            elif batches[0].selling_price <= 0:
                blockers.append("missing_positive_price")
            checks = ["verify_image_rights", "verify_physical_pack"]
            if not row.has_upload:
                checks.append("no_catalogue_photo_uploaded")
            if not row.manufacturer_id:
                checks.append("missing_manufacturer")
            if not row.pack_size:
                checks.append("missing_pack_size")
            results.append({"id": row.pk, "sku": row.sku, "blockers": blockers, "checks": checks})
        return self.get_paginated_response(ReadinessSerializer(results, many=True).data)
