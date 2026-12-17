"""Generate a single protected owner invitation. No account is created until activation."""

import os
from pathlib import Path
from uuid import UUID

from django.core.exceptions import ImproperlyConfigured
from django.core.management.base import BaseCommand, CommandError
from django.db import transaction
from rest_framework.exceptions import APIException

from accounts.workforce import owner_ticket


class Command(BaseCommand):
    help = "Create a one-use, 24-hour owner invitation for a site without an appointed manager."

    def add_arguments(self, parser):
        parser.add_argument("output", type=Path)
        parser.add_argument("--decision", required=True, type=UUID)
        parser.add_argument("--owner", type=UUID)
        parser.add_argument(
            "--new-owner",
            action="store_true",
            help="Explicitly commission a new owner who has no existing account.",
        )
        parser.add_argument("--replace", action="store_true")

    @transaction.atomic
    def handle(self, *, output, decision, owner, replace, new_owner, **options):
        try:
            ticket = owner_ticket(decision, owner, replace=replace, new_owner=new_owner)
            with os.fdopen(os.open(output, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600), "w") as fp:
                fp.write(ticket)
        except (OSError, ImproperlyConfigured, APIException) as exc:
            raise CommandError(
                "No new invitation issued. Check the protected output path, key, existing "
                "appointment, nominated administrator and pending invitation. Use --replace "
                "only to revoke a previous pending invitation."
            ) from exc
        return "Owner activation saved privately. Expires after 24 hours. No message was sent."
