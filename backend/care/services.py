from django.conf import settings
from django.db import transaction
from django.utils import timezone
from rest_framework.exceptions import PermissionDenied, ValidationError

from accounts.models import User
from common.capabilities import pharmaceutical_users
from prescriptions.models import Notification
from prescriptions.permissions import is_pharmacy_reviewer

from .models import Conversation, ConversationEvent, Message


def support_state():
    from operations.pilot import configured, open_now, policy

    enabled = settings.SUPPORT_MESSAGES_ENABLED
    if configured():
        try:
            site = policy()
        except ValidationError:
            return False, settings.SUPPORT_PHONE, None
        return (
            enabled and site.messages and open_now(site),
            site.support_phone,
            site.support_owner_id,
        )
    return enabled and pharmaceutical_users().exists(), settings.SUPPORT_PHONE, None


def intake():
    from operations.pilot import configured

    active, _, owner = support_state()
    if not active and (
        settings.PRODUCTION or configured() or not settings.SUPPORT_MESSAGES_ENABLED
    ):
        raise ValidationError({"conversation": "Messaging is currently unavailable."})
    return owner


def _log(thread, action, actor=None):
    ConversationEvent.objects.create(
        conversation=thread, actor=actor, action=action, assignee_id=thread.assigned_to_id
    )


def _reviewer(actor):
    person = User.objects.select_for_update().filter(pk=actor.pk, is_active=True).first()
    if not person or not is_pharmacy_reviewer(person):
        raise PermissionDenied()
    return person


@transaction.atomic
def handoff(*, conversation, actor, assignee, updated_at, escalate=False):
    # Lock accounts by key before checking current authority and thread revision.
    people = {
        u.pk: u
        for u in User.objects.select_for_update()
        .filter(pk__in=(actor.pk, assignee), is_active=True)
        .order_by("pk")
    }
    if not is_pharmacy_reviewer(people.get(actor.pk)):
        raise PermissionDenied()
    target = people.get(assignee)
    if not target or not pharmaceutical_users().filter(pk=assignee).exists():
        raise ValidationError({"assignee": "Choose an active clinical reviewer."})
    obj = Conversation.objects.select_for_update().get(pk=conversation.pk)
    if obj.closed or obj.updated_at != updated_at:
        raise ValidationError({"conversation": "Refresh the conversation before assigning."})
    if (escalate or obj.escalated) and target.role != User.Role.PHARMACIST:
        raise ValidationError({"assignee": "Escalations require a pharmacist."})
    if obj.assigned_to_id == target.pk and (not escalate or obj.escalated):
        return obj
    obj.assigned_to = target
    obj.escalated = obj.escalated or escalate
    obj.save(update_fields=["assigned_to", "escalated", "updated_at"])
    action = ConversationEvent.Action
    _log(obj, action.ESCALATED if escalate else action.ASSIGNED, actor)
    return obj


@transaction.atomic
def resolve(*, conversation, actor, reopen=False):
    actor = _reviewer(actor)
    obj = Conversation.objects.select_for_update().get(pk=conversation.pk)
    if obj.escalated and actor.role != User.Role.PHARMACIST:
        raise PermissionDenied()
    if obj.closed == reopen:
        obj.closed = not reopen
        obj.resolved_by = None if reopen else actor
        obj.resolved_at = None if reopen else timezone.now()
        obj.save(update_fields=["closed", "updated_at", "resolved_at", "resolved_by"])
        action = ConversationEvent.Action
        _log(obj, action.REOPENED if reopen else action.CLOSED, actor)
    return obj


@transaction.atomic
def record_message(*, conversation, actor, client_id, body="", document=None, staff=False):
    if staff:
        actor = _reviewer(actor)
    locked = Conversation.objects.select_for_update().get(pk=conversation.pk)
    if staff:
        if locked.escalated and actor.role != User.Role.PHARMACIST:
            raise PermissionDenied()
    elif actor.pk != locked.customer_id:
        raise PermissionDenied()
    existing = locked.messages.filter(author=actor, client_id=client_id).first()
    if existing:
        return existing
    if locked.closed:
        raise ValidationError({"conversation": "This conversation is closed."})
    if not staff:
        intake()
    elif not locked.assigned_to_id:
        locked.assigned_to = actor
        locked.save(update_fields=["assigned_to"])
        _log(locked, ConversationEvent.Action.ASSIGNED, actor)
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
def start_conversation(*, customer, topic, client_id, order_id=None, **content):
    from commerce.models import Order

    if topic not in Conversation.Topic.values:
        raise ValidationError({"topic": "Choose an available support topic."})
    previous = Conversation.objects.filter(customer=customer, client_id=client_id).first()
    if previous:
        return previous
    owner = intake()
    if order_id and not Order.objects.filter(pk=order_id, customer=customer).exists():
        raise ValidationError({"order_id": "Choose one of your orders."})
    conversation, created = Conversation.objects.get_or_create(
        customer=customer,
        client_id=client_id,
        defaults={"topic": topic, "order_id": order_id, "assigned_to_id": owner},
    )
    if created:
        if owner:
            _log(conversation, ConversationEvent.Action.ASSIGNED)
        record_message(conversation=conversation, actor=customer, client_id=client_id, **content)
    return conversation
