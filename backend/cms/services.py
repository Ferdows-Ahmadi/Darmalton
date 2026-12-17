from django.db import transaction
from django.utils import timezone
from rest_framework.exceptions import ValidationError

from common.capabilities import require_pharmaceutical_authority

from .models import ContentPage, PublicationStatus


def is_article(instance):
    return (
        isinstance(instance, ContentPage)
        and instance.content_type == ContentPage.ContentType.HEALTH_ARTICLE
    )


def mark_draft(instance):
    instance.status = PublicationStatus.DRAFT
    instance.publish_from = None
    instance.publish_until = None
    instance.published_at = None
    instance.published_by = None


@transaction.atomic
def unpublish_content(*, instance, actor):
    instance = instance.__class__.objects.select_for_update().get(pk=instance.pk)
    mark_draft(instance)
    instance.updated_by = actor
    instance.save()
    return instance


@transaction.atomic
def publish_content(
    *, instance, actor, publish_from=None, publish_until=None, reviewed_version=None
):
    reviewed_version = reviewed_version or instance.updated_at
    instance = instance.__class__.objects.select_for_update().get(pk=instance.pk)
    if is_article(instance):
        require_pharmaceutical_authority(actor)
        if not instance.author_source.strip():
            raise ValidationError({"author_source": "Provide the source of this health article."})
        if reviewed_version != instance.updated_at:
            raise ValidationError({"reviewed_version": "Review the latest version first."})
    instance.status = PublicationStatus.PUBLISHED
    instance.publish_from = publish_from or timezone.now()
    instance.publish_until = publish_until
    instance.published_by = actor
    instance.published_at = timezone.now()
    instance.updated_by = actor
    instance.full_clean()
    instance.save(
        update_fields=(
            "status",
            "publish_from",
            "publish_until",
            "published_by",
            "published_at",
            "updated_by",
            "updated_at",
        )
    )
    return instance


@transaction.atomic
def archive_content(*, instance, actor):
    instance = instance.__class__.objects.select_for_update().get(pk=instance.pk)
    instance.status = PublicationStatus.ARCHIVED
    instance.updated_by = actor
    instance.full_clean()
    instance.save(update_fields=("status", "updated_by", "updated_at"))
    return instance
