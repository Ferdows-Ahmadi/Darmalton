import json

from django.core.management.base import BaseCommand, CommandError

from operations.monitoring import operational_counts


class Command(BaseCommand):
    help = "Emit redacted inventory, custody and communication counts for operator monitoring."

    def handle(self, **options):
        counts = operational_counts()
        self.stdout.write(json.dumps({"event": "pharmacy_monitor", **counts}, sort_keys=True))
        if counts["ledger_mismatches"]:
            raise CommandError("Inventory ledger balances require reconciliation.")
