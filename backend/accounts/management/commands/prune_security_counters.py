import time

from django.core.management.base import BaseCommand

from accounts.security_models import RateBucket


class Command(BaseCommand):
    help = "Prune expired short-lived identity and API throttle counters."

    def handle(self, **options):
        count, _ = RateBucket.objects.filter(expires__lt=int(time.time()) - 3600).delete()
        return f"Expired counters removed: {count}"
