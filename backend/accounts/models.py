import uuid

from django.contrib.auth.base_user import BaseUserManager
from django.contrib.auth.models import AbstractUser
from django.db import models, router, transaction

from accounts.security_models import (  # noqa: F401
    RateBucket,
    RetentionReview,
    SecurityEvent,
    StaffActivation,
    StaffFactor,
)
from common.phones import normalize_afghan_phone
from prescriptions.storage import private_prescription_storage


class UserManager(BaseUserManager):
    use_in_migrations = True

    def create_user(self, email, password=None, **extra_fields):
        if not email:
            raise ValueError("An email address is required.")
        email = self.normalize_email(email).lower()
        user = self.model(email=email, **extra_fields)
        user.set_password(password)
        user.save(using=self._db)
        return user

    def create_superuser(self, email, password=None, **extra_fields):
        extra_fields.setdefault("is_staff", True)
        extra_fields.setdefault("is_superuser", True)
        extra_fields.setdefault("role", User.Role.ADMIN)
        if not extra_fields["is_staff"] or not extra_fields["is_superuser"]:
            raise ValueError("Superuser must have is_staff and is_superuser enabled.")
        return self.create_user(email, password, **extra_fields)


class User(AbstractUser):
    class Role(models.TextChoices):
        CUSTOMER = "CUSTOMER", "Customer"
        PHARMACIST = "PHARMACIST", "Pharmacist"
        STAFF = "STAFF", "Staff"
        CONTENT = "CONTENT", "Content manager"
        ADMIN = "ADMIN", "Administrator"
        COURIER = "COURIER", "Courier"

    class Language(models.TextChoices):
        DARI = "fa", "Dari"
        ENGLISH = "en", "English"
        PASHTO = "ps", "Pashto"

    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    verification_required = models.BooleanField(default=False)
    email_verified_at = models.DateTimeField(null=True, blank=True)
    username = None
    email = models.EmailField(unique=True)
    avatar = models.FileField(
        blank=True, storage=private_prescription_storage, upload_to="avatars/"
    )
    phone = models.CharField(max_length=32, unique=True, null=True, blank=True)
    role = models.CharField(max_length=16, choices=Role.choices, default=Role.CUSTOMER)
    preferred_language = models.CharField(
        max_length=2,
        choices=Language.choices,
        default=Language.DARI,
    )
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    USERNAME_FIELD = "email"
    REQUIRED_FIELDS = []
    objects = UserManager()

    def save(self, *args, **kwargs):
        self.email = self.email.lower().strip()
        self.phone = normalize_afghan_phone(self.phone, allow_blank=True) or None
        from .session_signals import SENSITIVE, invalidate_changed_identity

        update_fields = kwargs.get("update_fields")
        fields = [f for f in SENSITIVE if update_fields is None or f in update_fields]
        if self._state.adding or not fields:
            return super().save(*args, **kwargs)
        using = kwargs.get("using") or router.db_for_write(type(self), instance=self)
        with transaction.atomic(using=using):
            invalidate_changed_identity(self, fields, using)
            return super().save(*args, **kwargs)


class EmailAction(models.Model):
    """Only a digest is persisted. Links are bound to account state and purpose."""

    class Purpose(models.TextChoices):
        VERIFY = "verify", "Verify email"
        RESET = "reset", "Reset password"
        CHANGE = "change", "Confirm new email"

    digest = models.CharField(max_length=64, primary_key=True)
    user = models.ForeignKey(User, on_delete=models.CASCADE, related_name="email_actions")
    purpose = models.CharField(max_length=8, choices=Purpose.choices)
    target = models.EmailField()
    account_state = models.CharField(max_length=64)
    expires_at = models.DateTimeField(db_index=True)
    delivery_nonce = models.CharField(max_length=64, blank=True, default="", db_default="")
    next_delivery_at = models.DateTimeField(null=True, db_index=True)
    delivery_attempts = models.PositiveSmallIntegerField(default=0, db_default=0)
    delivery_failed = models.BooleanField(default=False, db_default=False)

    def __str__(self):
        return f"{self.purpose} action for account {self.user_id}"


class AccountDeletionRequest(models.Model):
    user = models.OneToOneField(User, on_delete=models.PROTECT, related_name="deletion_request")
    requested_at = models.DateTimeField(auto_now_add=True)
    reviewed_at = models.DateTimeField(null=True, blank=True)

    def __str__(self):
        return f"Account deletion request {self.pk}"


class Favorite(models.Model):
    user = models.ForeignKey(User, on_delete=models.CASCADE, related_name="favorites")
    medicine = models.ForeignKey("catalog.Medicine", on_delete=models.CASCADE)

    class Meta:
        constraints = [
            models.UniqueConstraint(fields=("user", "medicine"), name="unique_user_favorite_pack")
        ]

    def __str__(self):
        return f"Saved pack {self.medicine_id} for {self.user_id}"


class CustomerProfile(models.Model):
    class BloodGroup(models.TextChoices):
        O_POSITIVE = "O+", "O+"
        O_NEGATIVE = "O-", "O-"
        A_POSITIVE = "A+", "A+"
        A_NEGATIVE = "A-", "A-"
        B_POSITIVE = "B+", "B+"
        B_NEGATIVE = "B-", "B-"
        AB_POSITIVE = "AB+", "AB+"
        AB_NEGATIVE = "AB-", "AB-"
        UNKNOWN = "unknown", "Unknown"

    user = models.OneToOneField(User, on_delete=models.CASCADE, related_name="customer_profile")
    date_of_birth = models.DateField(null=True, blank=True)
    allergies = models.JSONField(default=list, blank=True)
    blood_group = models.CharField(max_length=7, choices=BloodGroup.choices, blank=True)
    chronic_conditions = models.JSONField(default=list, blank=True)
    emergency_phone = models.CharField(max_length=32, blank=True)
    medical_notes = models.TextField(blank=True)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    def __str__(self):
        return self.user.email


class SocialIdentity(models.Model):
    class Provider(models.TextChoices):
        GOOGLE = "GOOGLE", "Google"

    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    user = models.ForeignKey(User, on_delete=models.CASCADE, related_name="social_identities")
    provider = models.CharField(max_length=16, choices=Provider.choices)
    subject = models.CharField(max_length=255)
    email_at_link = models.EmailField()
    created_at = models.DateTimeField(auto_now_add=True)
    last_login_at = models.DateTimeField(auto_now=True)

    class Meta:
        constraints = [
            models.UniqueConstraint(
                fields=("provider", "subject"),
                name="unique_social_provider_subject",
            ),
            models.UniqueConstraint(
                fields=("provider", "user"),
                name="unique_social_provider_user",
            ),
        ]
        ordering = ("provider", "created_at")

    def __str__(self):
        return f"{self.get_provider_display()}: {self.user.email}"


class GoogleSignInChallenge(models.Model):
    """One-use, short-lived native sign-in nonce; no Google credentials are stored."""

    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    nonce_hash = models.CharField(max_length=64, unique=True)
    created_at = models.DateTimeField(auto_now_add=True)
    expires_at = models.DateTimeField(db_index=True)
    consumed_at = models.DateTimeField(null=True, blank=True)

    def __str__(self):
        return f"Google sign-in attempt {self.id}"
