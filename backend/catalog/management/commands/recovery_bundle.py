from pathlib import Path

from django.core.management.base import BaseCommand

from pharmacy.recovery import create_bundle, restore_bundle


class Command(BaseCommand):
    help = "Create an encrypted PostgreSQL and media bundle or restore it to fresh destinations."

    def add_arguments(self, parser):
        modes = parser.add_subparsers(dest="mode", required=True)
        create = modes.add_parser("create")
        create.add_argument("directory", type=Path)
        create.add_argument("--recipient-file", required=True, type=Path)
        create.add_argument("--release", required=True)
        create.add_argument("--mirror", type=Path)
        restore = modes.add_parser("restore")
        restore.add_argument("bundle", type=Path)
        restore.add_argument("new_database")
        restore.add_argument("new_media", type=Path)

    def handle(self, mode, **options):
        if mode == "create":
            return create_bundle(
                options["directory"],
                options["recipient_file"],
                options["release"],
                options["mirror"],
            )
        count = restore_bundle(options["bundle"], options["new_database"], options["new_media"])
        return f"Restored and verified {count} distinct file references."
