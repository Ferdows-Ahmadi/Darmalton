import json
import os
from datetime import timedelta

from django.conf import settings
from django.core.management.base import BaseCommand, CommandError
from django.utils import timezone

from operations.jobs import run_jobs
from operations.models import CourierLocation, ScheduledJobRun


def positive_int(name, default, maximum):
    try:
        value = int(os.environ.get(name, default))
    except (ValueError, TypeError):
        raise CommandError(f"Set {name} to an approved positive integer.") from None
    if not 1 <= value <= maximum:
        raise CommandError(f"{name} must be between 1 and {maximum}.")
    return value


class Command(BaseCommand):
    help = "Expire eligible orders and prescriptions with durable history and inbox notifications."

    def add_arguments(self, parser):
        parser.add_argument("--check-health", action="store_true")

    def handle(self, *args, **options):
        if options["check_health"]:
            if not ScheduledJobRun.objects.filter(
                name="pharmacy_expiration",
                last_success_at__gte=timezone.now() - timedelta(minutes=5),
            ).exists():
                raise CommandError("No successful expiration run in the past five minutes.")
            return "Expiration scheduler healthy."
        # Keep clinical expiry active even before a business cancellation policy
        # has been approved. A blank deployment variable is also unconfigured.
        policy = "DARMALTON_PENDING_ORDER_HOURS"
        if os.environ.get(policy, "").strip():
            hours = positive_int(policy, None, 8760)
        else:
            hours = None if settings.PRODUCTION else 4
        limit = positive_int("DARMALTON_JOB_BATCH_SIZE", 100, 5000)
        CourierLocation.objects.filter(
            recorded_at__lt=timezone.now() - timedelta(minutes=5)
        ).delete()
        return json.dumps(run_jobs(hours, limit))
