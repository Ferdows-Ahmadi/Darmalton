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

    customer = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.PROTECT)
    topic = models.CharField(max_length=24, choices=Topic.choices)
    closed = models.BooleanField(default=False)
    client_id = models.UUIDField()

    class Meta:
        ordering = ("-updated_at", "-id")
        constraints = [
            models.UniqueConstraint(
                fields=["customer", "client_id"], name="care_customer_conversation_key"
            )
        ]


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
