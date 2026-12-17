"""Invalidate existing workforce sessions whenever the authority behind them changes."""

from uuid import uuid4

from django.contrib.auth.models import Group, Permission
from django.db import transaction
from django.db.models.signals import m2m_changed, post_delete, post_save, pre_delete
from django.dispatch import receiver

from .models import User
from .security_models import SecurityEvent, StaffFactor

SENSITIVE = ("role", "email", "password", "is_active", "is_staff", "is_superuser")


def revoke(user_ids, *, using, retire=False):
    factors = StaffFactor.objects.using(using).filter(user_id__in=user_ids)
    touched = list(
        factors.select_for_update().order_by("user_id").values_list("user_id", flat=True)
    )
    if not touched:
        return
    updates = {"version": uuid4(), "invitation": "", "expires_at": None}
    if retire:
        updates["confirmed"] = False
    StaffFactor.objects.using(using).filter(user_id__in=touched).update(**updates)
    SecurityEvent.objects.using(using).bulk_create(
        [
            SecurityEvent(
                resource_type="staff_factor",
                resource_id=user_id,
                action="sessions_revoked",
                purpose="authority_changed",
            )
            for user_id in touched
        ]
    )


def invalidate_changed_identity(user, fields, using):
    previous = (
        User.objects.using(using).select_for_update().filter(pk=user.pk).values(*fields).first()
    )
    if not previous or all(getattr(user, field) == value for field, value in previous.items()):
        return
    retire = not user.is_active or (
        user.role == User.Role.CUSTOMER and not user.is_staff and not user.is_superuser
    )
    revoke([user.pk], using=using, retire=retire)


@receiver(m2m_changed, sender=User.user_permissions.through)
@receiver(m2m_changed, sender=User.groups.through)
@receiver(m2m_changed, sender=Group.permissions.through)
def authority_changed(sender, instance, action, reverse, pk_set, using, **kwargs):
    if action not in {"pre_add", "pre_remove", "pre_clear"} or pk_set == set():
        return
    accounts = User.objects.using(using)
    if sender == Group.permissions.through:
        if reverse:
            groups = pk_set if pk_set is not None else instance.group_set.using(using).all()
        else:
            groups = [instance.pk]
        ids = accounts.filter(groups__in=groups).values("pk")
    elif not reverse:
        ids = [instance.pk]
    elif pk_set is not None:
        ids = pk_set
    else:
        ids = instance.user_set.using(using).values("pk")
    revoke(ids, using=using)


@receiver(pre_delete, sender=Group)
@receiver(pre_delete, sender=Permission)
def authority_removed(instance, using, **kwargs):
    revoke(instance.user_set.using(using).values("pk"), using=using)
    if isinstance(instance, Permission):
        revoke(
            User.objects.using(using).filter(groups__permissions=instance).values("pk"), using=using
        )


def duty_changed(instance, using, created=None, update_fields=None, raw=False, **kwargs):
    if raw or (created is False and update_fields and set(update_fields) <= {"available"}):
        return
    with transaction.atomic(using=using):
        revoke([instance.user_id], using=using)


# Static role checks also apply in installations without the optional courier module.
memberships = getattr(User, "delivery_memberships", None)
if memberships is not None:
    post_save.connect(duty_changed, sender=memberships.rel.related_model)
    post_delete.connect(duty_changed, sender=memberships.rel.related_model)


post_save.connect(duty_changed, sender="catalog.ClinicalBranchAssignment")
post_delete.connect(duty_changed, sender="catalog.ClinicalBranchAssignment")
