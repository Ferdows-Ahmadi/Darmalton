from django.core.management.base import BaseCommand

from accounts.email_outbox import dispatch_account_email


class Command(BaseCommand):
    help = "Send up to 25 due verification or recovery messages from the durable queue."

    def handle(self, **options):
        count = 0
        while count < 25 and dispatch_account_email():
            count += 1
        self.stdout.write(f"Account mail tasks processed: {count}")
