import hashlib

from django.core.cache import cache
from django.db import transaction
from rest_framework import generics, permissions, serializers
from rest_framework.exceptions import Throttled
from rest_framework.response import Response
from rest_framework.throttling import SimpleRateThrottle
from rest_framework_simplejwt.exceptions import TokenError
from rest_framework_simplejwt.tokens import RefreshToken

from .email_actions import confirm, ensure_delivery, issue
from .models import AccountDeletionRequest, User
from .serializers import DeactivateAccountSerializer


class IdentityThrottle(SimpleRateThrottle):
    rate = "20/hour"
    scope = "identity_actions"

    def get_cache_key(self, request, view):
        return self.cache_format % {"scope": self.scope, "ident": self.get_ident(request)}


class RequestSerializer(serializers.Serializer):
    email = serializers.EmailField(max_length=254)
    mode = serializers.ChoiceField(choices=("verify", "reset"))


class ConfirmSerializer(serializers.Serializer):
    mode = serializers.ChoiceField(choices=("verify", "reset", "change"))
    token = serializers.CharField(min_length=32, max_length=128)
    new_password = serializers.CharField(required=False, trim_whitespace=False, max_length=1024)


class ChangeEmailSerializer(serializers.Serializer):
    email = serializers.EmailField(max_length=254)
    current_password = serializers.CharField(trim_whitespace=False, max_length=1024)


class RequestEmailActionView(generics.GenericAPIView):
    authentication_classes = ()
    permission_classes = (permissions.AllowAny,)
    throttle_classes = (IdentityThrottle,)
    serializer_class = RequestSerializer

    def post(self, request):
        data = self.get_serializer(data=request.data)
        data.is_valid(raise_exception=True)
        email = data.validated_data["email"].lower()
        mode = data.validated_data["mode"]
        ensure_delivery()
        key = "account-mail:" + hashlib.sha256((mode + email).encode()).hexdigest()
        if not cache.add(key, True, timeout=60):
            raise Throttled(wait=60)
        user = User.objects.filter(email=email, is_active=True, role=User.Role.CUSTOMER).first()
        if user and (
            (mode == "verify" and user.verification_required)
            or (mode == "reset" and (user.has_usable_password() or user.email_verified_at))
        ):
            issue(user, mode, email)
        return Response(status=202)


class ConfirmEmailActionView(generics.GenericAPIView):
    authentication_classes = ()
    permission_classes = (permissions.AllowAny,)
    serializer_class = ConfirmSerializer
    throttle_classes = (IdentityThrottle,)

    def post(self, request):
        data = self.get_serializer(data=request.data)
        data.is_valid(raise_exception=True)
        values = data.validated_data
        confirm(values["token"], values["mode"], values.get("new_password"))
        return Response(status=204)


class ChangeEmailView(generics.GenericAPIView):
    serializer_class = ChangeEmailSerializer
    throttle_classes = (IdentityThrottle,)

    def post(self, request):
        data = self.get_serializer(data=request.data)
        data.is_valid(raise_exception=True)
        user = request.user
        if not user.check_password(data.validated_data["current_password"]):
            raise serializers.ValidationError(
                {"current_password": "Current password is incorrect."}
            )
        target = data.validated_data["email"].strip().lower()
        if User.objects.filter(email=target).exists():
            raise serializers.ValidationError({"email": "Email is unavailable."})
        issue(user, "change", target)
        return Response(status=202)


class DeletionRequestView(generics.GenericAPIView):
    serializer_class = DeactivateAccountSerializer

    @transaction.atomic
    def post(self, request):
        data = self.get_serializer(data=request.data)
        data.is_valid(raise_exception=True)
        if request.user.role != User.Role.CUSTOMER or request.user.is_staff:
            raise serializers.ValidationError("Contact your account administrator.")
        AccountDeletionRequest.objects.get_or_create(user=request.user)
        request.user.is_active = False
        request.user.save(update_fields=["is_active", "updated_at"])
        return Response(status=202)


class LogoutSerializer(serializers.Serializer):
    refresh = serializers.CharField(max_length=8192, write_only=True)


class LogoutView(generics.GenericAPIView):
    serializer_class = LogoutSerializer

    def post(self, request):
        data = self.get_serializer(data=request.data)
        data.is_valid(raise_exception=True)
        try:
            token = RefreshToken(data.validated_data["refresh"])
            if str(token["user_id"]) == str(request.user.pk):
                token.blacklist()
        except TokenError:
            pass
        return Response(status=204)
