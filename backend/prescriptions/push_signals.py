from django.db.models.signals import post_save
from django.dispatch import receiver

from .models import Notification, PushDelivery, PushInstallation


@receiver(post_save, sender=Notification, dispatch_uid="notification_push_outbox")
def enqueue_notification(sender, instance, created, raw=False, using="default", **kwargs):
    if not created or raw:
        return
    # Canonical workflow services create the inbox and these rows in the same
    # transaction. The worker cannot observe them before the event commits.
    devices = PushInstallation.objects.using(using).filter(user=instance.user, active=True)
    PushDelivery.objects.using(using).bulk_create(
        [
            PushDelivery(notification=instance, installation=device, binding=device.binding)
            for device in devices
        ],
        ignore_conflicts=True,
    )
