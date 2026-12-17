"""Two-person, individually reviewed retention for clinical and support documents."""

from datetime import timedelta

from django.conf import settings
from django.db import transaction
from django.utils import timezone
from rest_framework.exceptions import NotFound, PermissionDenied, ValidationError

from care.models import Conversation, Message
from commerce.models import Order
from prescriptions.documents import audit_document
from prescriptions.models import Prescription

from .security_models import RetentionReview


def require_reviewer(actor):
    if not (
        actor.is_active
        and actor.is_staff
        and actor.user_permissions.filter(
            content_type__app_label="accounts", codename="review_retention"
        ).exists()
    ):
        raise PermissionDenied()


def eligible(obj):
    days = settings.PRIVATE_RETENTION_DAYS
    if days <= 0:
        return False
    cutoff = timezone.now() - timedelta(days=days)
    if isinstance(obj, Prescription):
        if obj.status not in {"EXPIRED", "CANCELLED", "REJECTED"} or obj.updated_at > cutoff:
            return False
        return (
            not Order.objects.filter(prescription=obj)
            .exclude(status__in=("CANCELLED", "DELIVERED", "REJECTED"))
            .exists()
        )
    thread = Conversation.objects.select_for_update().get(pk=obj.conversation_id)
    return thread.closed and thread.updated_at <= cutoff


@transaction.atomic
def review_document(*, actor, kind, resource_id, action):
    require_reviewer(actor)
    model = {"prescription": Prescription, "message": Message}.get(kind)
    if not model:
        raise NotFound()
    obj = model.objects.select_for_update().filter(pk=resource_id).first()
    if not obj:
        raise NotFound()
    review, _ = RetentionReview.objects.select_for_update().get_or_create(
        resource_id=obj.pk, resource_type=kind
    )
    if review.removed_at or not obj.document:
        raise NotFound()
    if action in ("hold", "release"):
        review.held = action == "hold"
        review.approved_by = review.approved_at = None
    elif action == "approve":
        if review.held or not eligible(obj):
            raise ValidationError(code="retention_not_eligible")
        review.approved_by, review.approved_at = actor, timezone.now()
    elif action == "remove":
        if not review.approved_at or review.held or review.approved_by_id == actor.pk:
            raise PermissionDenied()
        require_reviewer(review.approved_by)
        if not eligible(obj):
            raise ValidationError(code="retention_not_eligible")
        review.pending_file = obj.document.name
        obj.document = ""
        if isinstance(obj, Prescription):
            obj.original_filename = ""
            obj.size_bytes = 0
            obj.content_type = ""
        else:
            obj.mime = ""
        obj.save()
        review.removed_at = timezone.now()
    else:
        raise ValidationError(code="invalid_retention_action")
    review.save()
    audit_document(actor=actor, resource=obj, action=action, purpose="retention_review")
    if review.pending_file:
        transaction.on_commit(lambda: finish_removal(review.pk))
    return review


@transaction.atomic
def finish_removal(review_id):
    review = RetentionReview.objects.select_for_update().get(pk=review_id)
    if not review.removed_at or not review.pending_file or review.held:
        return
    storage = Prescription._meta.get_field("document").storage
    name = review.pending_file
    if (
        Prescription.objects.filter(document=name).exists()
        or Message.objects.filter(document=name).exists()
    ):
        return
    try:
        storage.delete(name)
    except OSError:
        # Keep the pending reference so a reviewed retry can finish cleanup.
        return
    review.pending_file = ""
    review.save(update_fields=["pending_file"])
