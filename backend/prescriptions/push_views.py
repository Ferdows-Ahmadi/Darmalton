import hashlib
import secrets

from django.db import IntegrityError, transaction
from drf_spectacular.utils import extend_schema, inline_serializer
from rest_framework import response, serializers, status
from rest_framework.exceptions import PermissionDenied, ValidationError
from rest_framework.views import APIView

from .models import PushInstallation


class RegistrationSerializer(serializers.Serializer):
    installation_id = serializers.UUIDField()
    secret = serializers.CharField(min_length=32, max_length=128, write_only=True)
    token = serializers.CharField(min_length=20, max_length=4096, write_only=True)
    binding = serializers.UUIDField()


class UnregistrationSerializer(serializers.Serializer):
    installation_id = serializers.UUIDField()
    secret = serializers.CharField(min_length=32, max_length=128, write_only=True)


def digest(value):
    return hashlib.sha256(value.encode()).hexdigest()


class PushRegistrationView(APIView):
    @extend_schema(
        request=RegistrationSerializer,
        responses=inline_serializer(
            "PushRegistrationResult", {"registered": serializers.BooleanField()}
        ),
    )
    @transaction.atomic
    def post(self, request):
        serializer = RegistrationSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data
        hashed = digest(data["secret"])
        token_hash = digest(data["token"])
        installation = (
            PushInstallation.objects.select_for_update()
            .filter(installation_id=data["installation_id"])
            .first()
        )
        if installation and not secrets.compare_digest(installation.secret_hash, hashed):
            raise PermissionDenied("Installation verification failed.")
        if (
            PushInstallation.objects.filter(token_hash=token_hash)
            .exclude(installation_id=data["installation_id"])
            .exists()
        ):
            raise ValidationError("Registration is already assigned to another installation.")
        try:
            with transaction.atomic():
                if installation is None:
                    installation = PushInstallation.objects.create(
                        installation_id=data["installation_id"],
                        secret_hash=hashed,
                        user=request.user,
                        token=data["token"],
                        token_hash=token_hash,
                        binding=data["binding"],
                        active=True,
                    )
                else:
                    installation.user = request.user
                    installation.token = data["token"]
                    installation.token_hash = token_hash
                    installation.binding = data["binding"]
                    installation.active = True
                    installation.save()
        except IntegrityError:
            raise ValidationError(
                "Registration changed concurrently. Retry registration."
            ) from None
        return response.Response({"registered": True})

    @extend_schema(request=UnregistrationSerializer, responses={204: None})
    @transaction.atomic
    def delete(self, request):
        serializer = UnregistrationSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data
        installation = (
            PushInstallation.objects.select_for_update()
            .filter(installation_id=data["installation_id"], user=request.user)
            .first()
        )
        if installation:
            if not secrets.compare_digest(installation.secret_hash, digest(data["secret"])):
                raise PermissionDenied("Installation verification failed.")
            installation.active = False
            installation.token = ""
            installation.save(update_fields=("active", "token", "updated_at"))
        return response.Response(status=status.HTTP_204_NO_CONTENT)


class PushUnregistrationView(PushRegistrationView):
    @extend_schema(request=UnregistrationSerializer, responses={204: None})
    def post(self, request):
        return self.delete(request)
