"""Assigned pharmacist endpoints for the single-form catalogue and inventory workspace."""

import json

from django.db.models import Q
from django.shortcuts import get_object_or_404
from drf_spectacular.utils import OpenApiParameter, extend_schema
from rest_framework import serializers, viewsets
from rest_framework.decorators import action
from rest_framework.exceptions import ValidationError
from rest_framework.permissions import BasePermission, IsAuthenticated
from rest_framework.response import Response

from catalog.models import Medicine

from .pharmacy_catalogue import assignments, catalogue, product_data, references
from .pharmacy_inputs import PricesForm, ProductForm, SafetyForm, StockForm
from .pharmacy_workflow import save_product


class ProductFileForm(serializers.Serializer):
    payload = serializers.JSONField()
    photo = serializers.ImageField(required=False)


class ProductDetails(ProductForm):
    id = serializers.UUIDField()
    photo_url = serializers.URLField(allow_null=True)
    photo_kind = serializers.CharField()
    pharmacy_in_stock = serializers.BooleanField()
    available_quantity = serializers.IntegerField()
    prescription_required = serializers.BooleanField()
    completion = serializers.ListField(child=serializers.CharField())
    batches = serializers.ListField(child=serializers.DictField())
    stock = None
    photo_confirmed = None
    evidence = None


class AssignedProfessional(BasePermission):
    def has_permission(self, request, view):
        return bool(assignments(request.user))


class ReferenceChoices(serializers.Serializer):
    branches = serializers.ListField(child=serializers.DictField())
    locations = serializers.ListField(child=serializers.DictField())
    suppliers = serializers.ListField(child=serializers.DictField())
    manufacturers = serializers.ListField(child=serializers.DictField())
    categories = serializers.ListField(child=serializers.DictField())
    dosage_forms = serializers.ListField(child=serializers.DictField())


class PharmacyReferences(viewsets.ViewSet):
    permission_classes = (IsAuthenticated, AssignedProfessional)

    @extend_schema(responses=ReferenceChoices, operation_id="pharmacy_references")
    def list(self, request):
        return Response(references(request.user), headers={"Cache-Control": "private, no-store"})


PRODUCT_REQUEST = {"application/json": ProductForm, "multipart/form-data": ProductFileForm}


class PharmacyProducts(viewsets.GenericViewSet):
    permission_classes = (IsAuthenticated, AssignedProfessional)
    serializer_class = ProductDetails
    queryset = Medicine.objects.none()
    lookup_value_regex = "[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}"

    def get_queryset(self):
        if getattr(self, "swagger_fake_view", False):
            return self.queryset
        return catalogue(assignments(self.request.user))

    def finalize_response(self, request, response, *args, **kwargs):
        response = super().finalize_response(request, response, *args, **kwargs)
        response["Cache-Control"] = "private, no-store"
        return response

    @extend_schema(
        parameters=[
            OpenApiParameter("kind", str, enum=["medicine", "other"]),
            OpenApiParameter("search", str),
            OpenApiParameter("completion", bool),
        ],
        responses=ProductDetails(many=True),
    )
    def list(self, request):
        rows = self.get_queryset()
        search = request.query_params.get("search", "").strip()
        kind = request.query_params.get("kind", "")
        if kind == "other":
            rows = rows.filter(pharmacy_product__kind="other")
        elif kind == "medicine":
            rows = rows.exclude(pharmacy_product__kind="other")
        elif kind:
            raise ValidationError({"kind": "Choose medicine or other."})
        if search:
            rows = rows.filter(
                Q(brand_name__icontains=search)
                | Q(brand_name_dari__icontains=search)
                | Q(generic_name__icontains=search)
                | Q(sku__icontains=search)
                | Q(manufacturer__name__icontains=search)
            )
        if request.query_params.get("completion", "").lower() in ("true", "1"):
            # Completeness includes on-disk availability of exact pack photographs.
            incomplete = [
                item for row in rows if (item := product_data(row, request))["completion"]
            ]
            return self.get_paginated_response(self.paginate_queryset(incomplete))
        return self.get_paginated_response(
            [product_data(row, request) for row in self.paginate_queryset(rows)]
        )

    def retrieve(self, request, pk=None):
        return Response(product_data(self.get_object(), request))

    def _submit(self, request, operation, pk=None):
        payload = request.data
        photo = None
        if request.content_type.startswith("multipart/form-data"):
            if (
                set(payload) - {"payload", "photo"}
                or len(payload.getlist("payload")) != 1
                or len(request.FILES.getlist("photo")) > 1
            ):
                raise ValidationError(
                    {"payload": "Provide one JSON payload and at most one photo."}
                )
            try:
                payload = json.loads(payload["payload"])
            except (TypeError, ValueError) as exc:
                raise ValidationError({"payload": "Provide a valid JSON object."}) from exc
            photo = request.FILES.get("photo")
        pack_id = save_product(
            actor=request.user, operation=operation, payload=payload, pack_id=pk, photo=photo
        )
        pack = get_object_or_404(self.get_queryset(), pk=pack_id)
        return Response(product_data(pack, request), status=201 if operation == "create" else 200)

    @extend_schema(request=PRODUCT_REQUEST, responses={201: ProductDetails})
    def create(self, request):
        return self._submit(request, "create")

    @extend_schema(request=PRODUCT_REQUEST, responses=ProductDetails)
    def partial_update(self, request, pk=None):
        return self._submit(request, "edit", pk)

    @extend_schema(request=StockForm, responses=ProductDetails)
    @action(detail=True, methods=["post"])
    def stock(self, request, pk=None):
        return self._submit(request, "stock", pk)

    @extend_schema(request=SafetyForm, responses=ProductDetails)
    @action(detail=True, methods=["post"])
    def safety(self, request, pk=None):
        return self._submit(request, "safety", pk)

    @extend_schema(request=PricesForm, responses=ProductDetails)
    @action(detail=True, methods=["post"])
    def prices(self, request, pk=None):
        return self._submit(request, "prices", pk)
