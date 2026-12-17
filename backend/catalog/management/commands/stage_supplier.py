import json
from decimal import InvalidOperation
from zipfile import BadZipFile

from django.core.exceptions import ValidationError
from django.core.management.base import BaseCommand, CommandError
from django.db import IntegrityError

from catalog.supplier import manifest, reconcile, require_stage


class Command(BaseCommand):
    help = (
        "Validate a reviewed supplier manifest on dedicated local PostgreSQL. Dry-run by default."
    )

    def add_arguments(self, parser):
        parser.add_argument("manifest")
        parser.add_argument("--workbook", required=True)
        parser.add_argument("--archive", required=True)
        action = parser.add_mutually_exclusive_group()
        action.add_argument("--apply", action="store_true")
        action.add_argument("--dry-run", action="store_true")
        parser.add_argument("--rollback", action="store_true")

    def handle(self, *args, **options):
        try:
            require_stage()
            data = manifest(options["manifest"], options["workbook"], options["archive"])
            result = reconcile(data, apply=options["apply"], rollback=options["rollback"])
        except ValidationError as exc:
            raise CommandError(" ".join(exc.messages)) from exc
        except (
            KeyError,
            TypeError,
            ValueError,
            InvalidOperation,
            IndexError,
            OSError,
            BadZipFile,
            IntegrityError,
        ) as exc:
            raise CommandError(
                "Invalid or conflicting supplier evidence. No change committed."
            ) from exc
        self.stdout.write(json.dumps(result, ensure_ascii=False, indent=2))
