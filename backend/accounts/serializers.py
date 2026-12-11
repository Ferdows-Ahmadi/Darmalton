from pathlib import PurePosixPath

from django.contrib.auth import authenticate
from django.contrib.auth.password_validation import validate_password
from django.db import IntegrityError, transaction
from rest_framework import serializers
from rest_framework_simplejwt.exceptions import AuthenticationFailed
from rest_framework_simplejwt.serializers import TokenRefreshSerializer
from rest_framework_simplejwt.settings import api_settings
from rest_framework_simplejwt.tokens import RefreshToken
from rest_framework_simplejwt.utils import get_md5_hash_password

from common.phones import normalize_afghan_phone

from .models import CustomerProfile, User


class UserSerializer(serializers.ModelSerializer):
    avatar_revision = serializers.SerializerMethodField()

    class Meta:
        model = User
        fields = (
            "id",
            "email",
            "phone",
            "first_name",
            "last_name",
            "role",
            "email_verified_at",
            "preferred_language",
            "avatar_revision",
        )
        read_only_fields = ("id", "email", "email_verified_at", "role")

    def validate_phone(self, value):
        return normalize_afghan_phone(value, allow_blank=True) or None

    def get_avatar_revision(self, user) -> str | None:
        return PurePosixPath(user.avatar.name).stem if user.avatar else None


class ChangePasswordSerializer(serializers.Serializer):
    current_password = serializers.CharField(write_only=True)
    new_password = serializers.CharField(write_only=True, min_length=8)

    def validate_current_password(self, value):
        if not self.context["request"].user.check_password(value):
            raise serializers.ValidationError("Current password is incorrect.")
        return value

    def validate_new_password(self, value):
        validate_password(value, self.context["request"].user)
        return value

    def save(self, **kwargs):
        user = self.context["request"].user
        user.set_password(self.validated_data["new_password"])
        user.save(update_fields=("password", "updated_at"))
        return user


class DeactivateAccountSerializer(serializers.Serializer):
    current_password = serializers.CharField(
        write_only=True,
        required=False,
        allow_blank=True,
    )
    confirmation = serializers.CharField(write_only=True)

    def validate_confirmation(self, value):
        user = self.context["request"].user
        if value.strip().casefold() != user.email.casefold():
            raise serializers.ValidationError("Enter your account email to confirm.")
        return value

    def validate_current_password(self, value):
        user = self.context["request"].user
        if user.has_usable_password() and not user.check_password(value):
            raise serializers.ValidationError("Current password is incorrect.")
        return value

    def validate(self, attrs):
        user = self.context["request"].user
        if user.has_usable_password() and not attrs.get("current_password"):
            raise serializers.ValidationError({"current_password": "Current password is required."})
        return attrs


class StaffCustomerSerializer(UserSerializer):
    order_count = serializers.IntegerField(read_only=True)
    total_spent = serializers.DecimalField(max_digits=16, decimal_places=2, read_only=True)

    class Meta(UserSerializer.Meta):
        fields = UserSerializer.Meta.fields + (
            "is_active",
            "created_at",
            "order_count",
            "total_spent",
        )
        read_only_fields = fields


class StaffUserSerializer(serializers.ModelSerializer):
    password = serializers.CharField(write_only=True, required=False, min_length=8)

    class Meta:
        model = User
        fields = (
            "id",
            "email",
            "phone",
            "first_name",
            "last_name",
            "role",
            "preferred_language",
            "is_active",
            "is_staff",
            "last_login",
            "date_joined",
            "created_at",
            "updated_at",
            "password",
        )
        read_only_fields = (
            "id",
            "is_staff",
            "last_login",
            "date_joined",
            "created_at",
            "updated_at",
        )

    def validate_email(self, value):
        return value.lower().strip()

    def validate_phone(self, value):
        return normalize_afghan_phone(value, allow_blank=True) or None

    def validate_password(self, value):
        validate_password(value, self.instance)
        return value

    def validate(self, attrs):
        request = self.context["request"]
        instance = self.instance
        role = attrs.get("role", instance.role if instance else None)
        if instance is None and role == User.Role.CUSTOMER:
            raise serializers.ValidationError(
                {"role": "Create customer accounts through customer registration."}
            )
        if instance is None and not attrs.get("password"):
            raise serializers.ValidationError({"password": "A temporary password is required."})
        if instance and instance.pk == request.user.pk:
            if attrs.get("is_active") is False:
                raise serializers.ValidationError(
                    {"is_active": "You cannot deactivate your own account."}
                )
            if role != User.Role.ADMIN:
                raise serializers.ValidationError(
                    {"role": "You cannot remove your own administrator role."}
                )
        return attrs

    def create(self, validated_data):
        password = validated_data.pop("password")
        role = validated_data["role"]
        return User.objects.create_user(
            password=password,
            is_staff=role in {User.Role.STAFF, User.Role.PHARMACIST, User.Role.ADMIN},
            **validated_data,
        )

    def update(self, instance, validated_data):
        password = validated_data.pop("password", "")
        role = validated_data.get("role", instance.role)
        validated_data["is_staff"] = role in {
            User.Role.STAFF,
            User.Role.PHARMACIST,
            User.Role.ADMIN,
        }
        updated = super().update(instance, validated_data)
        if password:
            updated.set_password(password)
            updated.save(update_fields=("password", "updated_at"))
        return updated


class CustomerMedicalProfileSerializer(serializers.ModelSerializer):
    class Meta:
        model = CustomerProfile
        fields = (
            "allergies",
            "blood_group",
            "chronic_conditions",
            "emergency_phone",
            "medical_notes",
            "updated_at",
        )
        read_only_fields = ("updated_at",)

    @staticmethod
    def _clean_entries(value):
        if not isinstance(value, list):
            raise serializers.ValidationError("Enter a list of text entries.")
        if len(value) > 50:
            raise serializers.ValidationError("Record no more than 50 entries.")
        normalized = []
        seen = set()
        for entry in value:
            if not isinstance(entry, str):
                raise serializers.ValidationError("Each entry must be text.")
            entry = entry.strip()
            if not entry or len(entry) > 120:
                raise serializers.ValidationError("Each entry must contain 1 to 120 characters.")
            key = entry.casefold()
            if key not in seen:
                normalized.append(entry)
                seen.add(key)
        return normalized

    def validate_allergies(self, value):
        return self._clean_entries(value)

    def validate_chronic_conditions(self, value):
        return self._clean_entries(value)

    def validate_emergency_phone(self, value):
        return normalize_afghan_phone(value, allow_blank=True)

    def validate_medical_notes(self, value):
        normalized = value.strip()
        if len(normalized) > 2000:
            raise serializers.ValidationError("Medical notes must be 2000 characters or fewer.")
        return normalized


def token_payload(user):
    refresh = RefreshToken.for_user(user)
    return {
        "user": UserSerializer(user).data,
        "access": str(refresh.access_token),
        "refresh": str(refresh),
    }


class RegisterSerializer(serializers.ModelSerializer):
    email = serializers.EmailField()
    password = serializers.CharField(write_only=True, min_length=8)

    class Meta:
        model = User
        fields = ("email", "phone", "password", "first_name", "last_name", "preferred_language")

    def validate_password(self, value):
        validate_password(value)
        return value

    def validate_email(self, value):
        normalized = value.lower().strip()
        if User.objects.filter(email__iexact=normalized).exists():
            raise serializers.ValidationError("A user with this email already exists.")
        return normalized

    def validate_phone(self, value):
        return normalize_afghan_phone(value, allow_blank=True) or None

    def create(self, validated_data):
        password = validated_data.pop("password")
        try:
            with transaction.atomic():
                user = User.objects.create_user(password=password, **validated_data)
                CustomerProfile.objects.create(user=user)
        except IntegrityError as exc:
            # The uniqueness check can race another registration. Keep the
            # existing validation contract rather than exposing a server error.
            field = "email"
            if (
                validated_data.get("phone")
                and User.objects.filter(phone=validated_data["phone"]).exists()
            ):
                field = "phone"
            raise serializers.ValidationError(
                {field: f"A user with this {field} already exists."}
            ) from exc
        return user


class LoginSerializer(serializers.Serializer):
    email = serializers.EmailField()
    password = serializers.CharField(write_only=True)

    def validate(self, attrs):
        user = authenticate(
            request=self.context.get("request"),
            email=attrs["email"].lower(),
            password=attrs["password"],
        )
        if not user or not user.is_active:
            raise serializers.ValidationError("Invalid email or password.")
        attrs["user"] = user
        return attrs


class GoogleLoginSerializer(serializers.Serializer):
    id_token = serializers.CharField(write_only=True, trim_whitespace=True, max_length=16384)
    challenge_id = serializers.UUIDField(write_only=True, required=False)


class GoogleSignInChallengeSerializer(serializers.Serializer):
    id = serializers.UUIDField(read_only=True)
    nonce = serializers.CharField(read_only=True)
    expires_at = serializers.DateTimeField(read_only=True)


class AccountRefreshSerializer(TokenRefreshSerializer):
    """Enforce password revocation on rotation as well as API access."""

    def validate(self, attrs):
        token = self.token_class(attrs["refresh"])
        user = User.objects.filter(pk=token.get("user_id"), is_active=True).first()
        if not user or token.get(api_settings.REVOKE_TOKEN_CLAIM) != get_md5_hash_password(
            user.password
        ):
            raise AuthenticationFailed("Session expired.", code="session_expired")
        return super().validate(attrs)
