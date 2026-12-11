import json

from django.core.exceptions import ValidationError
from django.core.management.base import BaseCommand, CommandError
from django.db import IntegrityError

from catalog.sourced_import import (
    import_sourced_catalogue,
    read_source_manifest,
    rollback_sourced_catalogue,
    verify_normal_development_catalogue,
)


class Command(BaseCommand):
    help = "Preview or import official-label candidates as unpublished normal-catalogue DRAFTs."

    def add_arguments(self, parser):
        parser.add_argument("manifest")
        parser.add_argument("--batch-id", required=True)
        mode = parser.add_mutually_exclusive_group()
        mode.add_argument("--apply", action="store_true")
        mode.add_argument("--dry-run", action="store_true")
        parser.add_argument(
            "--rollback",
            action="store_true",
            help="Preview archival of this exact batch; add --apply to archive eligible drafts.",
        )

    def handle(self, *args, **options):
        try:
            manifest = read_source_manifest(options["manifest"])
            if options["apply"]:
                verify_normal_development_catalogue()
            operation = (
                rollback_sourced_catalogue if options["rollback"] else import_sourced_catalogue
            )
            report = operation(manifest, batch_id=options["batch_id"], apply=options["apply"])
        except (ValidationError, OSError, ValueError) as exc:
            raise CommandError(str(exc)) from exc
        except IntegrityError as exc:
            raise CommandError(
                "Catalogue changed during import. No partial source batch was committed; "
                "run the preview again."
            ) from exc
        self.stdout.write(json.dumps(report, indent=2, ensure_ascii=False))
