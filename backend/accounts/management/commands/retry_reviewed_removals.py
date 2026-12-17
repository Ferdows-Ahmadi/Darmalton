from django.core.management.base import BaseCommand, CommandError

from accounts.retention import finish_removal
from accounts.security_models import RetentionReview


class Command(BaseCommand):
    help = "Retry file cleanup only for previously approved, detached documents."

    def handle(self, **options):
        pending = RetentionReview.objects.filter(removed_at__isnull=False, held=False).exclude(
            pending_file=""
        )
        for pk in pending.values_list("pk", flat=True).iterator():
            finish_removal(pk)
        if pending.exists():
            raise CommandError("One or more private file removals need operator review.")
        return "No pending reviewed private file removals."
