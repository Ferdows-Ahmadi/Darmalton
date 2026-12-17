from datetime import timedelta
from decimal import Decimal

from django.core.management.base import BaseCommand, CommandError
from django.db import transaction
from django.utils import timezone

from catalog.development_offers import DEVELOPMENT_TAG, verify_development_database
from catalog.dispensing import dispensing_status
from catalog.models import AutomaticPromotion, Medicine
from catalog.pricing import eligible_batches, quote_price, resolve_branch


class Command(BaseCommand):
    help = "Seed eligible tagged seven-day offers in the explicitly isolated development catalogue."

    @transaction.atomic
    def handle(self, *args, **options):
        path = verify_development_database()
        branch = resolve_branch()
        if branch is None:
            raise CommandError("The isolated catalogue has no active fulfillment branch.")
        now = timezone.now()
        rows = []
        for sku, percent in (("MED-0058", 10), ("MED-0008", 15), ("MED-0016", 20)):
            medicine = Medicine.objects.filter(sku=sku, status=Medicine.Status.ACTIVE).first()
            if not medicine or not eligible_batches(medicine, branch).exists():
                raise CommandError(
                    f"Genuine active SKU {sku} has no eligible stock in the designated branch."
                )
            if dispensing_status(medicine) != "non_prescription":
                continue
            regular = quote_price(medicine, branch=branch)["regular_price"]
            if regular is None or Decimal(regular) <= 0:
                raise CommandError(f"Genuine SKU {sku} has no legitimate positive regular price.")
            promotion = AutomaticPromotion.objects.filter(
                medicine=medicine,
                branch=branch,
                channel="mobile",
                is_development_test=True,
                development_tag=DEVELOPMENT_TAG,
            ).first()
            if promotion is None:
                promotion = AutomaticPromotion(
                    name=f"Development test offer {percent}%",
                    medicine=medicine,
                    branch=branch,
                    channel="mobile",
                    percent_off=percent,
                    enabled=True,
                    starts_at=now,
                    ends_at=now + timedelta(days=7),
                    is_development_test=True,
                    development_tag=DEVELOPMENT_TAG,
                )
                promotion.save()
            # Repeated invocation preserves the original seven-day clock window;
            # expired fixtures require explicit cleanup before a fresh review seed.
            rows.append((sku, quote_price(medicine, branch=branch)))
        self.stdout.write(f"Designated database: {path}")
        for sku, quote in rows:
            self.stdout.write(
                f"{sku}: {quote['regular_price']} -> {quote['selling_price']} AFN "
                f"({quote['discount_percent']}%; expires {quote['ends_at']})"
            )
