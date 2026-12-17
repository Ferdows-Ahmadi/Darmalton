from django.utils import timezone
from drf_spectacular.utils import extend_schema, extend_schema_field
from rest_framework import generics, permissions, serializers
from rest_framework.exceptions import PermissionDenied
from rest_framework.response import Response

from catalog.models import PharmacyBranch
from common.phones import normalize_afghan_phone
from operations.models import DeliveryMembership

from .authority import appointed_grant_manager
from .models import User
from .security_models import SecurityEvent, StaffActivation, StaffFactor
from .throttles import IdentityThrottle, consume
from .workforce import (
    CLINICAL,
    EMPLOYEE_ROLES,
    activate,
    delivery_manager,
    duty_choices,
    is_manager,
    manage,
)


class SetupInput(serializers.Serializer):
    email = serializers.EmailField(max_length=254)
    password = serializers.CharField(max_length=1024, trim_whitespace=False, write_only=True)
    ticket = serializers.CharField(max_length=128, write_only=True)
    code = serializers.RegexField(
        r"^(?:[0-9]{6}|[a-fA-F0-9]{16})$", required=False, write_only=True
    )

    def validate_password(self, value):
        # Existing clients strip surrounding whitespace on password sign-in.
        if value != value.strip():
            raise serializers.ValidationError("Avoid leading and trailing spaces.")
        return value


class SetupResponse(serializers.Serializer):
    confirmation = serializers.CharField(required=False)
    secret = serializers.CharField(required=False)
    existing = serializers.BooleanField(required=False)
    activated = serializers.BooleanField(required=False)
    recovery_codes = serializers.ListField(child=serializers.CharField(), required=False)


class StaffSetup(generics.GenericAPIView):
    authentication_classes = ()
    permission_classes = (permissions.AllowAny,)
    security_scope = "mfa_enroll"
    throttle_classes = (IdentityThrottle,)
    serializer_class = SetupInput

    @extend_schema(responses=SetupResponse)
    def post(self, request):
        data = self.get_serializer(data=request.data)
        data.is_valid(raise_exception=True)
        consume("staff:setup", data.validated_data["ticket"], 10, 300)
        result = Response(activate(**data.validated_data))
        result["Cache-Control"] = "private, no-store"
        return result


@extend_schema_field(
    {"type": "string", "enum": list(EMPLOYEE_ROLES)}, component_name="InvitedEmployeeRole"
)
class EmployeeRoleField(serializers.ChoiceField):
    def __init__(self, **kwargs):
        super().__init__(choices=EMPLOYEE_ROLES, **kwargs)


class StaffAccessInput(serializers.Serializer):
    action = serializers.ChoiceField(choices=["create", "invite", "reset", "assign", "revoke"])
    approval = serializers.RegexField(r"^[0-9]{6}$", write_only=True)
    target = serializers.UUIDField(required=False)
    branch = serializers.UUIDField(required=False)
    duty = serializers.ChoiceField(
        choices=[CLINICAL, *DeliveryMembership.Duty.values], required=False
    )
    role = EmployeeRoleField(required=False)
    email = serializers.EmailField(max_length=254, required=False)
    first_name = serializers.CharField(required=False, allow_blank=True, max_length=150)
    last_name = serializers.CharField(required=False, allow_blank=True, max_length=150)
    phone = serializers.CharField(required=False, allow_blank=True, max_length=32)
    preferred_language = serializers.ChoiceField(choices=User.Language.choices, required=False)

    def validate_phone(self, value):
        return normalize_afghan_phone(value, allow_blank=True) or None

    def validate(self, attrs):
        if attrs["action"] == "create":
            if "target" in attrs or not attrs.get("first_name"):
                raise serializers.ValidationError({"first_name": "Enter the employee's name."})
        elif not attrs.get("target"):
            raise serializers.ValidationError({"target": "Select an employee."})
        return attrs


class StaffAccessResult(serializers.Serializer):
    ticket = serializers.CharField(required=False)
    expires_at = serializers.DateTimeField(required=False)
    updated = serializers.BooleanField(required=False)


class StaffAccess(generics.GenericAPIView):
    serializer_class = StaffAccessInput

    def check_permissions(self, request):
        super().check_permissions(request)
        if not (
            request.user.is_active
            and request.user.is_staff
            and request.user.role == User.Role.ADMIN
        ):
            raise PermissionDenied()

    @extend_schema(responses=StaffAccessResult)
    def post(self, request):
        data = self.get_serializer(data=request.data)
        data.is_valid(raise_exception=True)
        consume("staff:change", str(request.user.pk), 12, 300)
        result = Response(manage(request.user, **data.validated_data))
        result["Cache-Control"] = "private, no-store"
        return result

    @extend_schema(responses=dict)
    def get(self, request):
        actor = request.user
        manager = is_manager(actor)
        grant = delivery_manager(actor, "add")
        remove = delivery_manager(actor, "delete")
        access = dict(manager=manager, grant=grant, remove=remove)
        if not (manager or grant or remove):
            return Response(access, headers={"Cache-Control": "private, no-store"})
        access["branches"] = list(
            PharmacyBranch.objects.filter(status=PharmacyBranch.Status.ACTIVE)
            .order_by("name")
            .values("id", "name")
        )
        if "employee" in request.query_params:
            key = serializers.UUIDField().run_validation(request.query_params.get("employee"))
            target = User.objects.filter(pk=key, role__in=EMPLOYEE_ROLES).first()
            if not target:
                raise PermissionDenied()
            access.update(employee_access(actor, target, manager))
        return Response(access, headers={"Cache-Control": "private, no-store"})


def employee_access(actor, target, manager):
    employee = {}
    employee["duties"] = duty_choices(target)
    employee["assignments"] = [
        {
            "branch": str(m.branch_id),
            "name": m.branch.name,
            "duty": m.duty,
            "available": m.available,
        }
        for m in target.delivery_memberships.select_related("branch").order_by("branch__name")
    ]
    if manager:
        employee["assignments"] += [
            {"branch": str(m.branch_id), "name": m.branch.name, "duty": CLINICAL}
            for m in target.clinicalbranchassignment_set.select_related("branch")
        ]
    employee["protected"] = bool(
        target.pk == actor.pk or target.is_superuser or appointed_grant_manager(target)
    )
    if manager:
        factor = StaffFactor.objects.filter(user=target).first()
        employee["status"] = "new"
        if factor:
            if factor.confirmed:
                employee["status"] = "active"
            elif factor.secret and not factor.invitation:
                employee["status"] = "retired"
            elif StaffActivation.objects.filter(
                target=target, version=factor.version, expires_at__gt=timezone.now()
            ).exists() or (
                factor.invitation and factor.expires_at and factor.expires_at > timezone.now()
            ):
                employee["status"] = "pending"
    if actor.user_permissions.filter(
        content_type__app_label="accounts", codename="view_securityevent"
    ).exists():
        activity = SecurityEvent.objects.filter(
            resource_id=target.pk,
            resource_type__in=("staff_factor", "staff_access", "administrator"),
        ).select_related("actor")[:20]
        branches = {str(b.pk): b.name for b in PharmacyBranch.objects.all()}
        employee["activity"] = [
            {
                "at": event.at,
                "action": event.action,
                "actor": event.actor.get_full_name() or event.actor.email if event.actor else "",
                "branch_name": branches.get(event.purpose, ""),
            }
            for event in activity
        ]
    return employee
