from pathlib import Path
from uuid import uuid4

from django.conf import settings
from django.db import models

from common.models import TimeStampedUUIDModel
from prescriptions.storage import private_prescription_storage


def attachment_path(instance, filename):
    return f"support/{uuid4().hex}{Path(filename).suffix.lower()}"


class Conversation(TimeStampedUUIDModel):
    class Topic(models.TextChoices):
        PRESCRIPTION = "prescription", "Prescription or medicine"
        ORDER = "order", "Order or delivery"
        PAYMENT = "payment", "Payment"
        RETURN = "return", "Returns or feedback"
        ACCOUNT = "account", "Account assistance"
        AVAILABILITY = "availability", "Product availability"
        DELIVERY = "delivery", "Delivery problem"
        COMPLAINT = "complaint", "Complaint"
        GENERAL = "general", "General assistance"

    customer = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.PROTECT)
    topic = models.CharField(max_length=24, choices=Topic.choices)
    closed = models.BooleanField(default=False)
    escalated = models.BooleanField(default=False)
    order = models.ForeignKey(
        "commerce.Order",
        on_delete=models.PROTECT,
        null=True,
        blank=True,
        related_name="support_cases",
    )
    assigned_to = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.PROTECT,
        null=True,
        blank=True,
        related_name="support_assignments",
    )
    resolved_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.PROTECT,
        null=True,
        blank=True,
        related_name="support_resolutions",
    )
    resolved_at = models.DateTimeField(null=True, blank=True)
    client_id = models.UUIDField()

    class Meta:
        ordering = ("-updated_at", "-id")
        constraints = [
            models.UniqueConstraint(
                fields=["customer", "client_id"], name="care_customer_conversation_key"
            )
        ]


class ConversationEvent(TimeStampedUUIDModel):
    """Staff-only routing and resolution history. No message text or file references."""

    class Action(models.TextChoices):
        ASSIGNED = "assigned", "Assigned"
        ESCALATED = "escalated", "Escalated to pharmacist"
        CLOSED = "closed", "Resolved"
        REOPENED = "reopened", "Reopened"

    conversation = models.ForeignKey(Conversation, on_delete=models.PROTECT, related_name="history")
    actor = models.ForeignKey(
        settings.AUTH_USER_MODEL, null=True, on_delete=models.PROTECT, related_name="+"
    )
    assignee = models.ForeignKey(
        settings.AUTH_USER_MODEL, null=True, on_delete=models.PROTECT, related_name="+"
    )
    action = models.CharField(choices=Action.choices, max_length=16)

    class Meta:
        ordering = ("-created_at", "-pk")
        default_permissions = ()


class Message(TimeStampedUUIDModel):
    conversation = models.ForeignKey(
        Conversation, related_name="messages", on_delete=models.PROTECT
    )
    author = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.PROTECT)
    from_staff = models.BooleanField(default=False)
    body = models.CharField(max_length=3000, blank=True)
    document = models.FileField(
        blank=True, storage=private_prescription_storage, upload_to=attachment_path
    )
    mime = models.CharField(max_length=32, blank=True)
    client_id = models.UUIDField()

    class Meta:
        ordering = ("-created_at", "-id")
        constraints = [
            models.UniqueConstraint(
                fields=["conversation", "author", "client_id"], name="care_message_key"
            )
        ]
