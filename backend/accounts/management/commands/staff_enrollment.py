import os
import sys
from getpass import getpass
from pathlib import Path

from django.core.exceptions import ValidationError
from django.core.management.base import BaseCommand, CommandError
from django.db import transaction
from rest_framework.exceptions import APIException

from accounts.mfa import issue_invitation
from accounts.models import User


class Command(BaseCommand):
    help = (
        "Issue a short-lived enrollment invitation after attended operator identity verification."
    )

    def add_arguments(self, parser):
        parser.add_argument("user_id")
        parser.add_argument("output", type=Path)
        parser.add_argument("--reset", action="store_true")
        parser.add_argument("--approved-by")

    @transaction.atomic
    def handle(self, user_id, output, reset, approved_by=None, **options):
        if reset and (not approved_by or not sys.stdin.isatty()):
            raise CommandError("Reset requires --approved-by and an attended secure terminal.")
        try:
            user = User.objects.get(pk=user_id)
            approver = User.objects.get(pk=approved_by) if reset else None
            code = getpass("Approving manager's one-time code: ") if reset else None
            ticket = issue_invitation(user, reset=reset, approver=approver, approval_code=code)
            with os.fdopen(os.open(output, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "w") as f:
                f.write(ticket)
        except (OSError, ValueError, User.DoesNotExist, ValidationError, APIException):
            raise CommandError(
                "Could not issue an invitation. Check authority, account and new output file."
            ) from None
        return (
            "An enrollment invitation was written. Deliver it privately to the verified operator."
        )
