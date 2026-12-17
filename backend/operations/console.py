"""Role-scoped operating controls, workload indicators and protected Android delivery."""

from datetime import timedelta
from pathlib import Path

from django.conf import settings
from django.core.exceptions import ValidationError as Invalid
from django.db import transaction
from django.db.models import Count, Q, Sum
from django.http import FileResponse
from django.shortcuts import get_object_or_404
from django.urls import path
from django.utils import timezone
from drf_spectacular.utils import extend_schema
from rest_framework import serializers
from rest_framework.exceptions import NotFound, PermissionDenied, ValidationError
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from accounts.security_models import SecurityEvent
from care.models import Conversation
from catalog.models import CatalogueProposal, InventoryBatch, Medicine, PharmacyBranch
from catalog.recall_models import BatchRecall, ClinicalBranchAssignment
from catalog.recalls import clinical_branches
from commerce.models import Order
from common.capabilities import has_pharmaceutical_authority, pharmaceutical_users

from .models import (
    Delivery,
    DeliveryMembership,
    LotDetails,
    PharmacyActivity,
    PilotPolicy,
    StoreControls,
)
from .permissions import IsOperationsStaff
from .services import inspect_inventory_batch


def private(value):
    return Response(value, headers={"Cache-Control": "private, no-store"})


def admin(user):
    if user.role != "ADMIN":
        raise PermissionDenied()


def record(user, resource, action):
    SecurityEvent.objects.create(
        actor=user,
        resource_type="branch",
        resource_id=resource.pk,
        action=action,
        purpose="operations",
    )


def reviewers(branch):
    return pharmaceutical_users().filter(
        pk__in=ClinicalBranchAssignment.objects.filter(branch=branch).values("user_id")
    )


class PolicyFields(serializers.ModelSerializer):
    holidays = serializers.ListField(child=serializers.DateField(), max_length=370)
    packs = serializers.PrimaryKeyRelatedField(
        many=True, queryset=Medicine.objects.filter(status="ACTIVE")
    )

    class Meta:
        model = PilotPolicy
        fields = (
            "latitude",
            "longitude",
            "radius_m",
            "opens",
            "closes",
            "holidays",
            "minimum",
            "maximum",
            "fee",
            "courier_limit",
            "support_phone",
            "escalation_phone",
            "support_owner",
            "messages",
            "suspended",
            "packs",
        )


class ProfileFields(serializers.Serializer):
    branch = serializers.UUIDField()
    revision = serializers.IntegerField(min_value=0)
    pharmacy = serializers.CharField(max_length=160)
    name = serializers.CharField(max_length=160)
    phone = serializers.RegexField(r"^\+?[0-9][0-9 ()-]{6,30}$", allow_blank=True)
    address = serializers.CharField(max_length=1000, allow_blank=True)
    low_stock = serializers.IntegerField(min_value=0, max_value=1000000)
    warn_days = serializers.IntegerField(min_value=1, max_value=730)
    require_photo = serializers.BooleanField()
    policy = PolicyFields(required=False)
    pause = serializers.BooleanField(default=False)


class Business(APIView):
    permission_classes = [IsAuthenticated, IsOperationsStaff]

    @extend_schema(responses=dict)
    def get(self, request):
        admin(request.user)
        config = StoreControls.objects.filter(pk=1).first() or StoreControls()
        branches = (
            PharmacyBranch.objects.select_related("pharmacy")
            .filter(pharmacy__status="ACTIVE")
            .exclude(status="INACTIVE")
            .order_by("name")
        )
        sites = []
        for b in branches:
            rule = PilotPolicy.objects.filter(branch=b).first()
            sites.append(
                dict(
                    branch=b.pk,
                    name=b.name,
                    pharmacy=b.pharmacy.name,
                    phone=b.phone,
                    address=b.address_text,
                    policy=PolicyFields(rule).data if rule else None,
                    owners=[
                        {"id": p.pk, "name": p.get_full_name() or p.email} for p in reviewers(b)
                    ],
                )
            )
        return private(
            dict(
                branches=sites,
                revision=config.revision,
                low_stock=config.low_stock,
                warn_days=config.warn_days,
                require_photo=config.require_photo,
                released=settings.COMMERCIAL_ORDERING_OPEN,
                selected=settings.PILOT_BRANCH_ID or config.branch_id,
                locked=bool(settings.PILOT_BRANCH_ID),
                packs=[
                    {
                        "id": p.pk,
                        "name": " · ".join(filter(None, [p.brand_name, p.strength, p.pack_size])),
                    }
                    for p in Medicine.objects.filter(status="ACTIVE").order_by(
                        "brand_name", "strength", "pk"
                    )
                ],
            )
        )

    @extend_schema(request=ProfileFields, responses={204: None})
    @transaction.atomic
    def post(self, request):
        admin(request.user)
        f = ProfileFields(data=request.data)
        f.is_valid(raise_exception=True)
        v = f.validated_data
        config, _ = StoreControls.objects.select_for_update().get_or_create(pk=1)
        if config.revision != v["revision"]:
            raise ValidationError("Another administrator has saved changes. Refresh first.")
        b = get_object_or_404(
            PharmacyBranch.objects.select_related("pharmacy")
            .select_for_update()
            .filter(pharmacy__status="ACTIVE")
            .exclude(status="INACTIVE"),
            pk=v["branch"],
        )
        b.name, b.phone, b.address_text = v["name"], v["phone"], v["address"]
        b.pharmacy.name = v["pharmacy"]
        b.pharmacy.save(update_fields=["name", "updated_at"])
        b.save(update_fields=["name", "phone", "address_text", "updated_at"])
        for k in ("low_stock", "warn_days", "require_photo"):
            setattr(config, k, v[k])
        if v["pause"]:
            PilotPolicy.objects.filter(branch=b).update(suspended=True, updated_at=timezone.now())
        elif "policy" in v:
            if settings.PILOT_BRANCH_ID and str(b.pk) != str(settings.PILOT_BRANCH_ID):
                raise ValidationError("This deployment is pinned to another branch.")
            options = v["policy"]
            items = options.pop("packs")
            options["holidays"] = sorted(set(d.isoformat() for d in options["holidays"]))
            if not reviewers(b).filter(pk=options["support_owner"].pk).exists():
                raise ValidationError(
                    {"support_owner": "Choose a pharmacist assigned to this branch."}
                )
            if not options["suspended"] and (
                not settings.COMMERCIAL_ORDERING_OPEN or not 10 <= len({p.pk for p in items}) <= 15
            ):
                raise ValidationError(
                    {"suspended": "Opening requires a commercial release and 10–15 eligible packs."}
                )
            policy = PilotPolicy.objects.select_for_update().filter(
                branch=b
            ).first() or PilotPolicy(branch=b)
            for key, value in options.items():
                setattr(policy, key, value)
            try:
                policy.full_clean()
            except Invalid as exc:
                raise ValidationError(exc.message_dict) from exc
            policy.save()
            policy.packs.set(items)
            config.branch = b
        config.revision += 1
        config.save()
        record(request.user, b, "STORE_SETTINGS")
        return Response(status=204)


class Overview(APIView):
    permission_classes = [IsAuthenticated, IsOperationsStaff]

    @extend_schema(responses=dict)
    def get(self, request):
        u = request.user
        clinical = has_pharmaceutical_authority(u)
        branches = PharmacyBranch.objects.filter(status="ACTIVE")
        if u.role != "ADMIN":
            ids = DeliveryMembership.objects.filter(user=u).values_list("branch_id", flat=True)
            branches = branches.filter(
                Q(pk__in=ids)
                | Q(pk__in=ClinicalBranchAssignment.objects.filter(user=u).values("branch_id"))
            )
        orders = Order.objects.filter(branch__in=branches)
        today = timezone.localdate()
        controls = StoreControls.objects.filter(pk=1).first() or StoreControls()
        stocks = InventoryBatch.objects.filter(
            branch__in=branches, is_active=True, available_quantity__gt=0
        )
        good = stocks.filter(
            quality_status="APPROVED", expiry_date__gt=today, medicine__status="ACTIVE"
        )
        amounts = good.values("medicine_id").annotate(units=Sum("available_quantity"))
        deliveries = Delivery.objects.filter(order__branch__in=branches)
        result = dict(
            today=orders.filter(placed_at__date=today).count(),
            cancelled=orders.filter(status="CANCELLED", placed_at__date=today).count(),
            active=deliveries.filter(state__in=["ASSIGNED", "IN_TRANSIT"]).count(),
            declined=deliveries.filter(state="DECLINED").count(),
            delivered=deliveries.filter(state="DELIVERED").count(),
            low=amounts.filter(units__lte=controls.low_stock).count(),
            expiring=good.filter(expiry_date__lte=today + timedelta(days=controls.warn_days))
            .values("medicine_id")
            .distinct()
            .count(),
            expired=stocks.filter(expiry_date__lte=today).count(),
            out=Medicine.objects.filter(status="ACTIVE")
            .exclude(pk__in=good.values("medicine_id"))
            .count()
            if branches.exists()
            else None,
            closed=not settings.COMMERCIAL_ORDERING_OPEN,
            pending=CatalogueProposal.objects.filter(archived=False, pending=True).count()
            if clinical or u.role == "ADMIN"
            else None,
            messages=Conversation.objects.filter(closed=False).count() if clinical else None,
        )
        scope = DeliveryMembership.objects.filter(user=u, duty="DISPATCH").values("branch_id")
        finance = DeliveryMembership.objects.filter(user=u, duty="FINANCE").values("branch_id")
        result["cash_names"] = {
            str(pk): f"{first} {last}".strip()
            for pk, first, last in deliveries.filter(order__branch_id__in=finance)
            .values_list("courier_id", "courier__first_name", "courier__last_name")
            .distinct()
        }
        result["couriers"] = list(
            deliveries.filter(order__branch_id__in=scope)
            .values("courier_id", "courier__first_name", "courier__last_name")
            .annotate(
                completed=Count("pk", filter=Q(state="DELIVERED")),
                failed=Count(
                    "pk", filter=Q(state__in=["FAILED", "REFUSED", "DISPOSED", "QUARANTINED"])
                ),
                in_progress=Count("pk", filter=Q(state__in=["IN_TRANSIT", "ASSIGNED"])),
            )
        )
        return private(result)


class Correct(serializers.Serializer):
    number = serializers.CharField(max_length=100)
    manufactured = serializers.DateField(allow_null=True)
    expiry = serializers.DateField()
    updated = serializers.DateTimeField()
    reason = serializers.CharField(max_length=240)


class Lots(APIView):
    permission_classes = [IsAuthenticated, IsOperationsStaff]

    @extend_schema(responses=dict)
    def get(self, request):
        ids = clinical_branches(request.user)
        allocations = Q(
            order_allocations__order_item__order__status__in=[
                "PENDING",
                "CONFIRMED",
                "PREPARING",
                "READY_FOR_DELIVERY",
                "OUT_FOR_DELIVERY",
            ]
        )
        rows = (
            InventoryBatch.objects.filter(branch_id__in=ids)
            .select_related("medicine", "branch", "lotdetails")
            .annotate(reserved=Sum("order_allocations__quantity", filter=allocations))
            .order_by("expiry_date", "pk")
        )
        return private(
            [
                dict(
                    id=b.pk,
                    branch=b.branch.name,
                    name=b.medicine.brand_name,
                    strength=b.medicine.strength,
                    number=b.batch_number,
                    expiry=b.expiry_date,
                    manufactured=getattr(getattr(b, "lotdetails", None), "manufactured", None),
                    reserved=b.reserved or 0,
                    quantity=b.available_quantity,
                    updated=b.updated_at,
                )
                for b in rows
            ]
        )

    @extend_schema(request=Correct, responses={204: None})
    @transaction.atomic
    def post(self, request, pk):
        b = get_object_or_404(
            InventoryBatch.objects.select_for_update(),
            pk=pk,
            branch_id__in=clinical_branches(request.user),
        )
        f = Correct(data=request.data)
        f.is_valid(raise_exception=True)
        v = f.validated_data
        if (
            b.updated_at != v["updated"]
            or b.order_allocations.exists()
            or BatchRecall.objects.filter(batch=b).exists()
        ):
            raise ValidationError("Historical, recalled or changed lots cannot be relabelled.")
        m = v["manufactured"]
        if m and (m > (b.received_date or timezone.localdate()) or m >= v["expiry"]):
            raise ValidationError({"manufactured": "Check date order."})
        if (
            InventoryBatch.objects.filter(
                branch=b.branch, medicine=b.medicine, batch_number__iexact=v["number"]
            )
            .exclude(pk=b.pk)
            .exists()
        ):
            raise ValidationError({"number": "Lot already exists."})
        info, _ = LotDetails.objects.get_or_create(batch=b)
        old = [b.batch_number, str(b.expiry_date), str(info.manufactured)]
        b.batch_number, b.expiry_date, info.manufactured = v["number"], v["expiry"], m
        info.save()
        b.save(update_fields=["batch_number", "expiry_date", "updated_at"])
        inspect_inventory_batch(
            batch=b, decision="QUARANTINED", actor=request.user, notes=v["reason"]
        )
        PharmacyActivity.objects.create(
            medicine=b.medicine,
            actor=request.user,
            batch=b,
            action="CORRECT_LOT",
            notes=v["reason"],
            changes={"before": old, "after": [b.batch_number, str(b.expiry_date), str(m)]},
        )
        return Response(status=204)


class Download(APIView):
    permission_classes = [IsAuthenticated]

    @extend_schema(responses=bytes)
    def get(self, request, filename):
        role = request.user.role
        if role not in {"ADMIN", "PHARMACIST", "COURIER", "STAFF"} or not request.user.is_active:
            raise PermissionDenied()
        if filename not in {"customer.apk", "courier.apk", "customer.aab", "courier.aab"} or (
            filename.endswith(".aab") and role != "ADMIN"
        ):
            raise NotFound()
        file = Path(getattr(settings, "ANDROID_RELEASE_DIR", "/opt/darmalton/android")) / filename
        if not file.is_file():
            raise NotFound()
        response = FileResponse(
            file.open("rb"),
            as_attachment=True,
            filename="Darmalton-" + filename,
            content_type="application/vnd.android.package-archive"
            if filename.endswith(".apk")
            else "application/octet-stream",
        )
        response["Cache-Control"] = "private, no-store"
        return response


urlpatterns = [
    path("business/", Business.as_view()),
    path("overview/", Overview.as_view()),
    path("lots/", Lots.as_view(http_method_names=["get"])),
    path("lots/<uuid:pk>/", Lots.as_view(http_method_names=["post"])),
    path("downloads/<str:filename>/", Download.as_view()),
]
