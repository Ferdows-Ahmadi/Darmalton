from django.conf import settings
from django.core.exceptions import ValidationError
from django.db import models

from common.models import TimeStampedUUIDModel


class Method(models.Model):
    code = models.CharField(max_length=24, primary_key=True)
    merchant_reference = models.CharField(max_length=48, blank=True)
    enabled = models.BooleanField(default=False)

    def __str__(self):
        return self.code


class Attempt(TimeStampedUUIDModel):
    class State(models.TextChoices):
        PENDING = "PENDING", "Pending"
        PAID = "PAID", "Confirmed"
        FAILED = "FAILED", "Failed"
        CANCELLED = "CANCELLED", "Cancelled"
        REVIEW = "REVIEW", "Reconciliation required"
        PARTIAL = "PARTIAL", "Partially refunded"
        REFUNDED = "REFUNDED", "Refunded"

    order = models.OneToOneField(
        "commerce.Order", on_delete=models.PROTECT, related_name="electronic_attempt"
    )
    provider = models.CharField(max_length=24)
    session_id = models.CharField(max_length=128, blank=True)
    transaction_id = models.CharField(max_length=128, null=True)
    expires_at = models.DateTimeField()
    state = models.CharField(max_length=12, choices=State.choices, default=State.PENDING)

    class Meta:
        constraints = [
            models.UniqueConstraint(
                fields=["provider", "transaction_id"], name="single_gateway_tx"
            ),
            models.UniqueConstraint(
                fields=["provider", "session_id"],
                condition=~models.Q(session_id=""),
                name="single_gateway_session",
            ),
        ]

    def __str__(self):
        return str(self.pk)


class Entry(TimeStampedUUIDModel):
    """Append-only financial events. Never include wallet credentials or clinical data."""

    branch = models.ForeignKey("catalog.PharmacyBranch", on_delete=models.PROTECT)
    order = models.ForeignKey(
        "commerce.Order", null=True, on_delete=models.PROTECT, related_name="financial_entries"
    )
    actor = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, on_delete=models.PROTECT)
    action = models.CharField(max_length=32)
    reference = models.CharField(max_length=160)
    amount = models.DecimalField(max_digits=14, decimal_places=2, null=True)
    day = models.DateField(null=True)
    description = models.CharField(max_length=160, blank=True)

    class Meta:
        constraints = [
            models.UniqueConstraint(
                fields=["branch", "action", "reference"], name="single_finance_event"
            )
        ]
        indexes = [models.Index(fields=["branch", "created_at"])]

    def __str__(self):
        return str(self.pk)

    def save(self, *args, **kwargs):
        if not self._state.adding:
            raise ValidationError("Use a correcting event.")
        return super().save(*args, **kwargs)

    def delete(self, *args, **kwargs):
        raise ValidationError("Financial events cannot be deleted.")
