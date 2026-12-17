"""Administer the existing locked SKU pricing rules with branch finance authority."""

from django.core.exceptions import ValidationError as InvalidOffer
from django.db import transaction
from django.shortcuts import get_object_or_404
from django.utils import timezone
from drf_spectacular.types import OpenApiTypes
from drf_spectacular.utils import extend_schema
from rest_framework import serializers
from rest_framework.exceptions import ValidationError
from rest_framework.response import Response
from rest_framework.views import APIView

from catalog.dispensing import confirmed_nonprescription
from catalog.models import AutomaticPromotion, Medicine, PharmacyBranch

from .finance import finance_branches
from .models import Entry


class Offer(serializers.ModelSerializer):
    channel = serializers.ChoiceField(choices=AutomaticPromotion.Channel.values)

    class Meta:
        model = AutomaticPromotion
        fields = (
            "id",
            "medicine",
            "branch",
            "channel",
            "name",
            "percent_off",
            "fixed_off",
            "starts_at",
            "ends_at",
            "enabled",
            "updated_at",
        )
        read_only_fields = ("id", "updated_at")


def eligible_packs():
    return confirmed_nonprescription(Medicine.objects.filter(status="ACTIVE"))


class Promotions(APIView):
    @extend_schema(responses=OpenApiTypes.OBJECT)
    def get(self, request):
        scope = finance_branches(request.user)
        offers = AutomaticPromotion.objects.filter(branch_id__in=scope, is_development_test=False)
        return Response(
            {
                "offers": Offer(offers, many=True).data,
                "branches": list(PharmacyBranch.objects.filter(pk__in=scope).values("id", "name")),
                "packs": list(
                    eligible_packs()
                    .values("id", "sku", "brand_name", "strength", "pack_size")
                    .order_by("sku")
                ),
            },
            headers={"Cache-Control": "private, no-store"},
        )

    @extend_schema(request=Offer, responses=Offer)
    @transaction.atomic
    def post(self, request):
        scope = finance_branches(request.user)
        existing = None
        if "id" in request.data:
            key = serializers.UUIDField().run_validation(request.data["id"])
            existing = get_object_or_404(
                AutomaticPromotion.objects.select_for_update(),
                id=key,
                branch_id__in=scope,
                is_development_test=False,
            )
            version = serializers.DateTimeField().run_validation(request.data.get("updated_at"))
            if version != existing.updated_at:
                raise ValidationError("This offer has changed. Refresh and review it.")
        form = Offer(existing, data=request.data)
        form.fields["branch"].queryset = PharmacyBranch.objects.filter(pk__in=scope)
        form.fields["medicine"].queryset = eligible_packs()
        if existing:
            # A withdrawn pack can always have its offer switched off.
            form.fields["medicine"].queryset = Medicine.objects.filter(pk=existing.medicine_id)
            form.fields["branch"].queryset = PharmacyBranch.objects.filter(pk=existing.branch_id)
            form.fields["channel"].read_only = True
        form.is_valid(raise_exception=True)
        try:
            row = form.save()
        except InvalidOffer as exc:
            raise ValidationError(exc.messages) from exc
        Entry.objects.create(
            branch=row.branch,
            actor=request.user,
            action="PROMOTION_CHANGED",
            reference=f"{row.id}-{timezone.now().isoformat()}",
            description=(
                f"{row.medicine_id} {row.channel} {row.percent_off or row.fixed_off} "
                f"{'%' if row.percent_off else 'AFN'} {row.enabled} "
                f"{row.starts_at.isoformat()} {row.ends_at.isoformat()}"
            ),
        )
        return Response(Offer(row).data, headers={"Cache-Control": "private, no-store"})
