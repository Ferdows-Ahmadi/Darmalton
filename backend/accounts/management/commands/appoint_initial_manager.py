"""Attended initial appointment on a commissioned site. Not an access recovery path."""

import os
import sys
from getpass import getpass
from uuid import UUID

from django.contrib.auth.models import Permission
from django.core.management.base import BaseCommand, CommandError
from django.db import transaction
from rest_framework.exceptions import APIException

from accounts.mfa import verify_staff
from accounts.models import User
from accounts.security_models import SecurityEvent


@transaction.atomic
def appoint(*, identity, decision, password, code):
    permission = Permission.objects.select_for_update().get(
        content_type__app_label="accounts", codename="manage_clinical_grants"
    )
    if (
        permission.user_set.exists()
        or SecurityEvent.objects.filter(action="initial_manager_appointed").exists()
    ):
        raise CommandError("Already commissioned. Use the existing manager or attended recovery.")
    admin = (
        User.objects.select_for_update()
        .filter(pk=identity, role=User.Role.ADMIN, is_active=True, is_staff=True, is_superuser=True)
        .first()
    )
    if not admin or not admin.check_password(password):
        raise CommandError("The named administrator could not be verified.")
    try:
        verify_staff(admin, code)
    except APIException:
        raise CommandError("Complete staff enrollment and verify the current factor.") from None
    admin.user_permissions.add(permission)
    SecurityEvent.objects.create(
        actor=admin,
        resource_type="administrator",
        resource_id=admin.pk,
        action="initial_manager_appointed",
        purpose=str(decision),
    )


class Command(BaseCommand):
    help = "Record the first appointment for an existing named administrator."

    def add_arguments(self, parser):
        parser.add_argument("identity", type=UUID)
        parser.add_argument("--decision", type=UUID, required=True)

    def handle(self, *, identity, decision, **options):
        if (
            not sys.stdin.isatty()
            or not decision.int
            or os.environ.get("DARMALTON_INITIAL_APPOINTMENT") != f"{identity}/{decision}"
        ):
            raise CommandError(
                "An attended terminal and matching owner-authorized appointment are required."
            )
        appoint(
            identity=identity,
            decision=decision,
            password=getpass("Administrator password "),
            code=getpass("Current second factor "),
        )
        self.stdout.write("Appointment recorded. Remove the temporary appointment setting.")
