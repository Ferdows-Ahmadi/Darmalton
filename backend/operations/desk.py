"""Role-scoped staff landing page, with the same filters as the destination lists."""

from django.conf import settings
from django.utils import timezone
from drf_spectacular.utils import extend_schema
from rest_framework.exceptions import PermissionDenied
from rest_framework.response import Response
from rest_framework.views import APIView

from accounts.workforce import is_manager
from catalog.models import PharmacyBranch
from commerce.models import Order
from common.capabilities import has_pharmaceutical_authority
from payments.finance import report

from .delivery import Duty, duties
from .permissions import is_operations_staff


def access(user):
    if not user.is_active or user.role not in {
        "PHARMACIST",
        "ADMIN",
        "STAFF",
        "CONTENT",
        "COURIER",
    }:
        raise PermissionDenied()
    admin = user.role == "ADMIN"
    pharmacy = (
        has_pharmaceutical_authority(user)
        and user.clinicalbranchassignment_set.filter(
            branch__status="ACTIVE", branch__pharmacy__status="ACTIVE"
        ).exists()
    )
    finance = duties(user, Duty.FINANCE)
    reports = admin and finance.exists()
    complete = (
        reports
        and not PharmacyBranch.objects.filter(status="ACTIVE")
        .exclude(pk__in=finance.values("branch_id"))
        .exists()
    )
    return {
        "manager": admin and is_manager(user),
        "content": user.role in {"ADMIN", "CONTENT", "STAFF", "PHARMACIST"},
        "products": admin or pharmacy,
        "pharmacy": pharmacy,
        "finance": reports,
        "payments": complete,
        "dispatch": duties(user, Duty.DISPATCH).exists(),
        "settle": finance.exists(),
        "counter_open": settings.COUNTER_SALES_OPEN,
    }


class Workspace(APIView):
    @extend_schema(responses=dict)
    def get(self, request):
        return Response(access(request.user), headers={"Cache-Control": "private, no-store"})


class Today(APIView):
    @extend_schema(responses=dict)
    def get(self, request):
        user = request.user
        if not is_operations_staff(user):
            raise PermissionDenied()
        rights = access(user)
        today = timezone.localdate()
        orders = Order.objects.all()
        payload = {
            "today": today,
            "online": orders.filter(placed_at__date=today).count(),
            "pending": orders.filter(status=Order.Status.PENDING).count(),
            "recent": list(
                orders.order_by("-placed_at")[:6].values(
                    "id", "order_number", "status", "placed_at"
                )
            ),
        }
        if rights["products"]:
            from catalog.unified import overview

            payload["stock"] = overview(user)
        if rights["finance"]:
            branches = duties(user, Duty.FINANCE).values_list("branch_id", flat=True)
            data = report(branches, today, today, limit=5)
            payload["finance"] = {key: data[key] for key in ("sales", "purchases", "transactions")}
        return Response(payload, headers={"Cache-Control": "private, no-store"})
