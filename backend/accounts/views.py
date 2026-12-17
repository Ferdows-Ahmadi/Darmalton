from django.conf import settings
from django.db import transaction
from django.db.models import Count, DecimalField, Sum, Value
from django.db.models.functions import Coalesce
from django.utils import timezone
from rest_framework import filters, generics, permissions, response, status, viewsets
from rest_framework_simplejwt.views import TokenRefreshView

from operations.permissions import IsOperationsStaff

from .email_actions import VerificationRequired, ensure_delivery, issue
from .models import CustomerProfile, User
from .serializers import (
    AccountRefreshSerializer,
    ChangePasswordSerializer,
    CustomerMedicalProfileSerializer,
    DeactivateAccountSerializer,
    GoogleLoginSerializer,
    GoogleSignInChallengeSerializer,
    LoginSerializer,
    RegisterSerializer,
    RegistrationConflict,
    StaffCustomerSerializer,
    StaffUserSerializer,
    UserSerializer,
    token_payload,
)
from .services import authenticate_google_identity_result, create_google_sign_in_challenge
from .throttles import IdentityThrottle


class RegisterView(generics.GenericAPIView):
    security_scope = "register"
    throttle_classes = (IdentityThrottle,)
    permission_classes = [permissions.AllowAny]
    serializer_class = RegisterSerializer

    def post(self, request):
        neutral = settings.PRODUCTION and settings.REQUIRE_REGISTRATION_EMAIL_VERIFICATION
        serializer = RegisterSerializer(data=request.data, context={"neutral_receipt": neutral})
        serializer.is_valid(raise_exception=True)
        if not settings.REQUIRE_REGISTRATION_EMAIL_VERIFICATION:
            user = serializer.save()
            return response.Response(token_payload(user), status=status.HTTP_201_CREATED)
        ensure_delivery()
        receipt = {"verification_required": True}
        try:
            with transaction.atomic():
                user = serializer.save(verification_required=True)
                issue(user, "verify", user.email)
                if not neutral:
                    receipt["user"] = UserSerializer(user).data
        except RegistrationConflict:
            # A duplicate never signs in, modifies the existing account or triggers mail.
            if not neutral:
                raise
        return response.Response(receipt, status=status.HTTP_201_CREATED)


class LoginView(generics.GenericAPIView):
    security_scope = "login"
    throttle_classes = (IdentityThrottle,)
    permission_classes = [permissions.AllowAny]
    serializer_class = LoginSerializer

    def post(self, request):
        serializer = LoginSerializer(data=request.data, context={"request": request})
        serializer.is_valid(raise_exception=True)
        user = serializer.validated_data["user"]
        if user.verification_required:
            raise VerificationRequired()
        payload = token_payload(user, serializer.validated_data.get("mfa_code"))
        if user.role != User.Role.CUSTOMER:
            from .workforce import audit

            User.objects.filter(pk=user.pk).update(last_login=timezone.now())
            audit(user, user, "staff_login")
        return response.Response(payload)


class GoogleLoginView(generics.GenericAPIView):
    security_scope = "google_login"
    throttle_classes = (IdentityThrottle,)
    permission_classes = [permissions.AllowAny]
    serializer_class = GoogleLoginSerializer

    def post(self, request):
        serializer = self.get_serializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        authentication = authenticate_google_identity_result(
            serializer.validated_data["id_token"],
            challenge_id=serializer.validated_data.get("challenge_id"),
        )
        payload = token_payload(authentication.user)
        payload["account_created"] = authentication.account_created
        return response.Response(payload)


class GoogleSignInChallengeView(generics.GenericAPIView):
    security_scope = "google_challenge"
    throttle_classes = (IdentityThrottle,)
    permission_classes = [permissions.AllowAny]
    serializer_class = GoogleSignInChallengeSerializer

    def post(self, request):
        challenge, nonce = create_google_sign_in_challenge()
        return response.Response(
            {
                "id": str(challenge.id),
                "nonce": nonce,
                "expires_at": challenge.expires_at.isoformat(),
            },
            status=status.HTTP_201_CREATED,
        )


class MeView(generics.RetrieveUpdateAPIView):
    serializer_class = UserSerializer

    def get_object(self):
        return self.request.user


class ChangePasswordView(generics.GenericAPIView):
    serializer_class = ChangePasswordSerializer

    def post(self, request):
        serializer = self.get_serializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        serializer.save()
        return response.Response(
            {"detail": "Password changed successfully."},
            status=status.HTTP_200_OK,
        )


class DeactivateAccountView(generics.GenericAPIView):
    serializer_class = DeactivateAccountSerializer

    def post(self, request):
        serializer = self.get_serializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        request.user.is_active = False
        request.user.save(update_fields=("is_active", "updated_at"))
        return response.Response(status=status.HTTP_204_NO_CONTENT)


class StaffCustomerListView(generics.ListAPIView):
    serializer_class = StaffCustomerSerializer
    permission_classes = (IsOperationsStaff,)
    filter_backends = (filters.SearchFilter, filters.OrderingFilter)
    search_fields = ("email", "phone", "first_name", "last_name")
    ordering_fields = ("created_at", "email", "order_count", "total_spent")
    ordering = ("-created_at",)

    def get_queryset(self):
        return User.objects.filter(role=User.Role.CUSTOMER).annotate(
            order_count=Count("orders", distinct=True),
            total_spent=Coalesce(
                Sum("orders__grand_total"),
                Value(0),
                output_field=DecimalField(max_digits=16, decimal_places=2),
            ),
        )


class IsAdministrator(permissions.BasePermission):
    message = "Only administrators may manage user accounts."

    def has_permission(self, request, view):
        user = request.user
        return bool(
            user and user.is_authenticated and (user.is_superuser or user.role == User.Role.ADMIN)
        )


class StaffUserViewSet(viewsets.ModelViewSet):
    serializer_class = StaffUserSerializer
    permission_classes = (IsAdministrator,)
    filter_backends = (filters.SearchFilter, filters.OrderingFilter)
    search_fields = ("email", "phone", "first_name", "last_name")
    ordering_fields = ("created_at", "email", "last_login", "role")
    ordering = ("-created_at",)
    http_method_names = ("get", "post", "patch", "put", "head", "options")
    queryset = User.objects.all()

    def get_queryset(self):
        queryset = super().get_queryset()
        role = self.request.query_params.get("role", "").strip()
        active = self.request.query_params.get("is_active", "").strip().lower()
        if role:
            queryset = queryset.filter(role=role)
        if active in {"true", "false"}:
            queryset = queryset.filter(is_active=active == "true")
        return queryset


class CustomerMedicalProfileView(generics.RetrieveUpdateAPIView):
    serializer_class = CustomerMedicalProfileSerializer

    def get_object(self):
        profile, _ = CustomerProfile.objects.get_or_create(user=self.request.user)
        return profile


class RefreshView(TokenRefreshView):
    security_scope = "refresh"
    throttle_classes = (IdentityThrottle,)
    serializer_class = AccountRefreshSerializer
    permission_classes = [permissions.AllowAny]
