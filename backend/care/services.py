from django.db import transaction
from django.utils import timezone
from rest_framework.exceptions import PermissionDenied, ValidationError

from prescriptions.models import Notification
from prescriptions.permissions import is_pharmacy_reviewer

from .models import Conversation, Message


@transaction.atomic
def record_message(*, conversation, actor, client_id, body="", document=None, staff=False):
    locked = Conversation.objects.select_for_update().get(pk=conversation.pk)
    if staff:
        if not is_pharmacy_reviewer(actor):
            raise PermissionDenied()
    elif actor.pk != locked.customer_id:
        raise PermissionDenied()
    existing = locked.messages.filter(author=actor, client_id=client_id).first()
    if existing:
        return existing
    if locked.closed:
        raise ValidationError({"conversation": "This conversation is closed."})
    if len(body.strip()) > 3000:
        raise ValidationError({"body": "Keep your message under 3001 characters."})
    if not body.strip() and not document:
        raise ValidationError({"body": "Add a message or an attachment."})
    message = Message.objects.create(
        conversation=locked,
        author=actor,
        from_staff=staff,
        client_id=client_id,
        body=body.strip(),
        document=document or "",
        mime=document.content_type if document else "",
    )
    locked.updated_at = timezone.now()
    locked.save(update_fields=["updated_at"])
    if staff:
        Notification.objects.create(
            user_id=locked.customer_id,
            kind="SUPPORT_REPLY",
            support_id=locked.pk,
            title="پاسخ جدید از پشتیبانی",
            title_en="New support reply",
            message="برای خواندن پاسخ، گفت‌وگوی خود را باز کنید.",
            message_en="Open your conversation to read the reply.",
        )
    return message


@transaction.atomic
def start_conversation(*, customer, topic, client_id, **content):
    if topic not in Conversation.Topic.values:
        raise ValidationError({"topic": "Choose an available support topic."})
    conversation, created = Conversation.objects.get_or_create(
        customer=customer, client_id=client_id, defaults={"topic": topic}
    )
    if created:
        record_message(conversation=conversation, actor=customer, client_id=client_id, **content)
    return conversation
