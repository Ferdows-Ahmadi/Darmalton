"""Authentication and privacy controls. No clinical document content belongs here."""

import uuid

from django.conf import settings
from django.db import models


class RateBucket(models.Model):
    key = models.CharField(max_length=64, primary_key=True)
    expires = models.BigIntegerField(db_index=True)
    hits = models.PositiveIntegerField()

    def __str__(self):
        return "Rate bucket"


class StaffFactor(models.Model):
    user = models.OneToOneField(settings.AUTH_USER_MODEL, on_delete=models.CASCADE)
    version = models.UUIDField(default=uuid.uuid4)
    secret = models.BinaryField(blank=True)

    last_step = models.BigIntegerField(default=-1)
    recovery = models.JSONField(default=list)
    invitation = models.CharField(max_length=64, blank=True)
    expires_at = models.DateTimeField(null=True)
    confirmed = models.BooleanField(default=False)

    class Meta:
        permissions = [
            ("manage_clinical_grants", "May administer privileged and pharmaceutical accounts")
        ]

    def __str__(self):
        return f"Staff factor for {self.user_id}"


class StaffActivation(models.Model):
    """One-use invitation. Neither passwords nor bearer codes are stored."""

    id = models.UUIDField(default=uuid.uuid4, primary_key=True, editable=False)
    # A null target is permitted only for the first operator-commissioned owner.
    target = models.OneToOneField(
        settings.AUTH_USER_MODEL,
        null=True,
        on_delete=models.CASCADE,
        related_name="pending_activation",
    )
    issuer = models.ForeignKey(
        settings.AUTH_USER_MODEL, null=True, on_delete=models.CASCADE, related_name="+"
    )
    owner_decision = models.UUIDField(null=True)
    new_owner = models.BooleanField(default=False)
    expires_at = models.DateTimeField()
    ticket = models.CharField(max_length=64, unique=True)
    version = models.UUIDField(null=True)
    binding = models.CharField(max_length=64, blank=True)
    secret = models.BinaryField(blank=True)

    class Meta:
        default_permissions = ()
        constraints = [
            models.CheckConstraint(
                condition=(
                    models.Q(owner_decision__isnull=False, issuer__isnull=True)
                    | models.Q(
                        owner_decision__isnull=True, issuer__isnull=False, target__isnull=False
                    )
                ),
                name="workforce_invitation_origin",
            )
        ]

    def __str__(self):
        return "Pending staff setup"


class SecurityEvent(models.Model):
    actor = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.PROTECT, null=True)
    resource_type = models.CharField(max_length=32)
    resource_id = models.UUIDField(db_index=True)
    action = models.CharField(max_length=40)
    purpose = models.CharField(max_length=40)
    at = models.DateTimeField(auto_now_add=True)

    class Meta:
        default_permissions = ("view",)
        ordering = ("-at",)

    def __str__(self):
        return f"{self.resource_type} {self.action}"


class RetentionReview(models.Model):
    resource_type = models.CharField(max_length=20)
    resource_id = models.UUIDField()
    held = models.BooleanField(default=False)
    approved_by = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, on_delete=models.PROTECT)
    approved_at = models.DateTimeField(null=True)
    removed_at = models.DateTimeField(null=True)
    pending_file = models.CharField(max_length=255, blank=True)

    class Meta:
        constraints = [
            models.UniqueConstraint(
                fields=["resource_type", "resource_id"], name="unique_private_retention_review"
            )
        ]
        permissions = [("review_retention", "May review and authorize private file retention")]

    def __str__(self):
        return f"{self.resource_type} retention review {self.pk}"
