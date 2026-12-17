import time
from pathlib import Path

from django.core.management.base import BaseCommand, CommandError
from django.db import close_old_connections

from prescriptions.push_dispatch import FcmSender, dispatch_one


class Command(BaseCommand):
    help = "Dispatch the database push outbox through FCM HTTP v1. No client polling."

    def add_arguments(self, parser):
        parser.add_argument("--once", action="store_true")
        parser.add_argument("--check-config", action="store_true")

    def handle(self, *args, **options):
        try:
            sender = FcmSender()
        except Exception:
            raise CommandError(
                "Push unavailable: set FCM_PROJECT_ID and private ADC sending identity."
            ) from None
        if options["check_config"]:
            self.stdout.write(
                "FCM sender configured; delivery still requires a registered test device."
            )
            return
        self.stdout.write("Push worker running (database scan every 200 ms while idle).")
        heartbeat = Path("/tmp/darmalton-push.ok")
        next_heartbeat = 0
        try:
            while True:
                close_old_connections()
                result = dispatch_one(sender)
                if not options["once"] and time.monotonic() >= next_heartbeat:
                    heartbeat.touch(mode=0o600)
                    next_heartbeat = time.monotonic() + 30
                if result:
                    self.stdout.write(
                        f"{result['event_id']} {result['outcome']} attempt={result['attempt']}"
                    )
                if options["once"]:
                    return
                if result is None:
                    time.sleep(0.2)
        except KeyboardInterrupt:
            self.stdout.write("Push worker stopped.")
