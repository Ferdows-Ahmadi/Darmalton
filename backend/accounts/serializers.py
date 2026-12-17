from pathlib import PurePosixPath

from django.contrib.auth import authenticate
from django.contrib.auth.password_validation import validate_password
from django.db import IntegrityError, transaction
from rest_framework import serializers
from rest_framework.exceptions import PermissionDenied
from rest_framework.validators import UniqueValidator
from rest_framework_simplejwt.exceptions import AuthenticationFailed
from rest_framework_simplejwt.serializers import TokenRefreshSerializer
from rest_framework_simplejwt.settings import api_settings
from rest_framework_simplejwt.tokens import RefreshToken
from rest_framework_simplejwt.utils import get_md5_hash_password

from common.capabilities import has_pharmaceutical_authority
from common.phones import normalize_afghan_phone

from .authority import appointed_grant_manager, protected_account
from .mfa import validate_session, verify_staff
from .models import CustomerProfile, User
from .session_signals import SENSITIVE


def locked_actor(actor, target=None):
    # Lock both accounts in a consistent order even for reciprocal admin edits.
    ids = {actor.pk}
    if target is not None:
        ids.add(target.pk)
    rows = {
        row.pk: row for row in User.objects.select_for_update().filter(pk__in=ids).order_by("pk")
    }
    current = rows.get(actor.pk)
    if (
        not current
        or not current.is_active
        or any(getattr(current, field) != getattr(actor, field) for field in SENSITIVE)
    ):
        raise PermissionDenied()
    if target is None:
        return current, None
    fresh = rows.get(target.pk)
    if not fresh or any(getattr(fresh, key) != getattr(target, key) for key in SENSITIVE):
        raise PermissionDenied()
    return current, fresh


class UserSerializer(serializers.ModelSerializer):
    can_review_prescriptions = serializers.SerializerMethodField()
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
            "can_review_prescriptions",
        )
        read_only_fields = ("id", "email", "email_verified_at", "role")

    def validate_phone(self, value):
        return normalize_afghan_phone(value, allow_blank=True) or None

    @transaction.atomic
    def update(self, instance, validated_data):
        current, _ = locked_actor(instance)
        fields = {"phone", "first_name", "last_name", "preferred_language"} & validated_data.keys()
        if fields:
            for field in fields:
                setattr(current, field, validated_data[field])
            current.save(update_fields=(*fields, "updated_at"))
        return current

    def get_can_review_prescriptions(self, user) -> bool:
        return has_pharmaceutical_authority(user)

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

    @transaction.atomic
    def save(self, **kwargs):
        user, _ = locked_actor(self.context["request"].user)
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
    last_order = serializers.DateTimeField(read_only=True, allow_null=True)
    total_spent = serializers.DecimalField(max_digits=16, decimal_places=2, read_only=True)

    class Meta(UserSerializer.Meta):
        fields = UserSerializer.Meta.fields + (
            "is_active",
            "created_at",
            "order_count",
            "last_order",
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
        return self.validate_access(self.context["request"].user, self.instance, attrs)

    def validate_access(self, actor, instance, attrs):
        if not actor.is_active or not (actor.is_superuser or actor.role == User.Role.ADMIN):
            raise PermissionDenied()
        role = attrs.get("role", instance.role if instance else None)
        if (
            instance
            and actor.pk != instance.pk
            and (instance.is_superuser or appointed_grant_manager(instance))
        ):
            raise PermissionDenied()
        if (
            instance
            and role != instance.role
            and (
                instance.delivery_memberships.exists()
                or instance.clinicalbranchassignment_set.exists()
            )
        ):
            raise serializers.ValidationError({"role": "Remove branch assignments first."})
        if not appointed_grant_manager(actor) and (
            protected_account(instance) or role in (User.Role.PHARMACIST, User.Role.ADMIN)
        ):
            raise PermissionDenied()
        if (
            instance
            and instance.role == User.Role.CUSTOMER
            and (
                "password" in attrs
                or role != User.Role.CUSTOMER
                or any(
                    key in attrs and attrs[key] != getattr(instance, key)
                    for key in ("email", "phone")
                )
            )
        ):
            # Customer identity changes go through verified account recovery.
            raise PermissionDenied()
        if (instance is None or instance.role != User.Role.CUSTOMER) and role in (
            None,
            User.Role.CUSTOMER,
        ):
            raise serializers.ValidationError(
                {"role": "Create customer accounts through customer registration."}
            )
        if instance is None and not attrs.get("password"):
            raise serializers.ValidationError({"password": "A temporary password is required."})
        if instance and instance.pk == actor.pk:
            if attrs.get("is_active") is False:
                raise serializers.ValidationError(
                    {"is_active": "You cannot deactivate your own account."}
                )
            if role != User.Role.ADMIN:
                raise serializers.ValidationError(
                    {"role": "You cannot remove your own administrator role."}
                )
        return attrs

    @transaction.atomic
    def create(self, validated_data):
        actor, _ = locked_actor(self.context["request"].user)
        self.validate_access(actor, None, validated_data)
        password = validated_data.pop("password")
        role = validated_data["role"]
        user = User.objects.create_user(
            password=password,
            is_staff=role in {User.Role.STAFF, User.Role.PHARMACIST, User.Role.ADMIN},
            **validated_data,
        )
        from .workforce import audit

        audit(user, actor, "staff_created")
        return user

    @transaction.atomic
    def update(self, instance, validated_data):
        actor, current = locked_actor(self.context["request"].user, instance)
        self.validate_access(actor, current, validated_data)
        old_active, old_role = current.is_active, current.role
        if "role" in validated_data:
            validated_data["is_staff"] = validated_data["role"] in {
                User.Role.STAFF,
                User.Role.PHARMACIST,
                User.Role.ADMIN,
            }
        for field, value in validated_data.items():
            if field == "password":
                current.set_password(value)
            else:
                setattr(current, field, value)
        if validated_data:
            current.save(update_fields=(*validated_data, "updated_at"))
            if old_role != User.Role.CUSTOMER:
                from .workforce import audit

                if old_active != current.is_active:
                    audit(
                        current, actor, "staff_activated" if current.is_active else "staff_disabled"
                    )
                if old_role != current.role:
                    audit(current, actor, "role_changed")
                audit(
                    current,
                    actor,
                    "password_changed" if "password" in validated_data else "staff_updated",
                )
        return current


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


def token_payload(user, mfa_code=None):
    version = verify_staff(user, mfa_code)
    refresh = RefreshToken.for_user(user)
    if version:
        refresh["staff_factor"] = version
    return {
        "user": UserSerializer(user).data,
        "access": str(refresh.access_token),
        "refresh": str(refresh),
    }


class RegistrationConflict(Exception):
    """A verified-address registration received an existing identifier."""


class RegisterSerializer(serializers.ModelSerializer):
    email = serializers.EmailField()
    password = serializers.CharField(write_only=True, min_length=8)

    class Meta:
        model = User
        fields = ("email", "phone", "password", "first_name", "last_name", "preferred_language")

    def validate_password(self, value):
        validate_password(value)
        return value

    def get_fields(self):
        fields = super().get_fields()
        if self.context.get("neutral_receipt"):
            # Let the unique constraint make the decision after normal validation and hashing.
            phone = fields["phone"]
            phone.validators = [v for v in phone.validators if not isinstance(v, UniqueValidator)]
        return fields

    def validate_email(self, value):
        normalized = value.lower().strip()
        if (
            not self.context.get("neutral_receipt")
            and User.objects.filter(email__iexact=normalized).exists()
        ):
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
            if self.context.get("neutral_receipt"):
                if User.objects.filter(email__iexact=validated_data["email"]).exists() or (
                    validated_data.get("phone")
                    and User.objects.filter(phone=validated_data["phone"]).exists()
                ):
                    raise RegistrationConflict() from None
                raise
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
    mfa_code = serializers.CharField(
        write_only=True, max_length=64, required=False, allow_blank=True
    )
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
        validate_session(user, token.get("staff_factor"))
        return super().validate(attrs)
