from django.core.management.base import BaseCommand
from django.db import transaction

from catalog.development_offers import DEVELOPMENT_TAG, verify_development_database
from catalog.models import AutomaticPromotion


class Command(BaseCommand):
    help = "Remove tagged Home test offers from the explicitly isolated development database."

    @transaction.atomic
    def handle(self, *args, **options):
        path = verify_development_database()
        rows = list(
            AutomaticPromotion.objects.filter(
                is_development_test=True, development_tag=DEVELOPMENT_TAG
            ).order_by("medicine_id", "pk")
        )
        for promotion in rows:
            promotion.delete()
        self.stdout.write(f"Removed {len(rows)} tagged development offer(s) from {path}.")
