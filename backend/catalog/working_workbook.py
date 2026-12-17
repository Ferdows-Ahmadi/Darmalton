"""Non-publishing .xlsx round trips. Match existing proposals by code and revision."""

import hashlib
import json
from io import BytesIO
from xml.etree.ElementTree import ParseError
from zipfile import BadZipFile, ZipFile

from django.db import transaction
from django.http import HttpResponse
from openpyxl import Workbook, load_workbook
from openpyxl.styles import Font, PatternFill
from openpyxl.utils import get_column_letter
from openpyxl.utils.exceptions import InvalidFileException
from rest_framework.exceptions import NotFound, PermissionDenied, ValidationError

from accounts.models import User

from .models import CatalogueEvidence, CatalogueProposal, InventoryBatch
from .working_catalogue import COLUMNS, checked, new, save, validated_fields

HEADERS = ("Product code", "Revision", *(key.replace("_", " ").title() for key in COLUMNS))


def original_book(actor):
    """The historical supplier file contains costs and quantities across locations."""
    if actor.role != User.Role.ADMIN:
        raise PermissionDenied()
    batch = CatalogueEvidence.objects.order_by("-created_at").first()
    if not batch or hashlib.sha256(batch.originals).hexdigest() != batch.package_sha256:
        raise NotFound()
    with ZipFile(BytesIO(batch.originals)) as package:
        evidence = json.loads(package.read("handoff.json"))
        raw = package.read(evidence["workbook"])
    if hashlib.sha256(raw).hexdigest() != batch.workbook_sha256:
        raise NotFound()
    response = HttpResponse(
        raw,
        content_type="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
    )
    response["Content-Disposition"] = 'attachment; filename="Darmalton-private-historical.xlsx"'
    return response


def stock_sheet(book, branches):
    page = book.create_sheet("Assigned lots")
    page.freeze_panes = "B2"
    page.append(
        [
            "Product code",
            "Product",
            "Branch",
            "Batch",
            "Expires",
            "Quantity",
            "Quality",
            "Active",
            "Purchase AFN",
            "Selling AFN",
            "Location",
        ]
    )
    for index, cell in enumerate(page[1], 1):
        page.column_dimensions[get_column_letter(index)].width = 24
        cell.fill = PatternFill("solid", fgColor="125E57")
        cell.font = Font(color="FFFFFF", bold=True)
    lots = (
        InventoryBatch.objects.filter(branch_id__in=branches)
        .select_related("medicine", "branch", "storage_location")
        .order_by("medicine__sku", "expiry_date")
    )
    for lot in lots.iterator():
        page.append(
            [
                lot.medicine.sku,
                lot.medicine.brand_name,
                lot.branch.name,
                lot.batch_number,
                lot.expiry_date,
                lot.available_quantity,
                lot.quality_status,
                lot.is_active,
                lot.purchase_price,
                lot.selling_price,
                getattr(lot.storage_location, "name", ""),
            ]
        )
        for cell in page[page.max_row]:
            if type(cell.value) is str:
                cell.data_type = "s"
    page.auto_filter.ref = page.dimensions


def export_book(branches):
    book = Workbook()
    page = book.active
    page.title = "Drafts"
    page.freeze_panes = "C2"
    page.append(HEADERS)
    for slot, name in enumerate(HEADERS, 1):
        pos = page.cell(1, slot)
        pos.fill = PatternFill("solid", fgColor="125E57")
        pos.font = Font(color="FFFFFF", bold=True)
        page.column_dimensions[get_column_letter(slot)].width = max(19, len(name) + 4)
    for row in CatalogueProposal.objects.filter(archived=False).order_by("sku"):
        page.append([row.sku, row.revision, *[row.fields.get(key, "") for key in COLUMNS]])
        for col in range(1, len(HEADERS) + 1):
            cell = page.cell(page.max_row, col)
            if type(cell.value) is str:
                cell.data_type = "s"
                cell.number_format = "@"
    page.auto_filter.ref = page.dimensions
    page.sheet_properties.pageSetUpPr.fitToPage = True
    page.page_setup.orientation = "landscape"
    if branches:
        stock_sheet(book, branches)
    instructions = book.create_sheet("Instructions")
    instructions.column_dimensions["A"].width = 110
    for note in (
        "Private pharmacy data. Store securely. Only the Drafts sheet is imported.",
        "Keep product codes and revisions intact. Blank cells clear the matching draft field.",
        "Add new codes with a blank revision. Preserve leading zeros by entering barcodes as text.",
        "Use medicine or other in Kind. Prices and proposed purchase costs are in AFN.",
        "Assigned pharmacy staff manage stock and dispensing approval separately.",
        "Assigned lots are a snapshot only, including inactive or uninspected stock.",
        "Review the preview in the dashboard before applying. No row can publish a product.",
    ):
        instructions.append([note])
    output = BytesIO()
    book.save(output)
    response = HttpResponse(
        output.getvalue(),
        content_type="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
    )
    response["Content-Disposition"] = 'attachment; filename="Darmalton-private-drafts.xlsx"'
    return response


def lines(raw, *, sheet="Drafts"):
    message = (
        "Use the exported Excel format with at most 1000 draft rows. Remove formulas and macros."
    )
    try:
        with ZipFile(BytesIO(raw)) as z:
            if (
                len(z.infolist()) > 120
                or sum(i.file_size for i in z.infolist()) > 15 * 1024 * 1024
                or any(i.filename.lower().endswith(".bin") for i in z.infolist())
            ):
                raise ValidationError(message)
            for part in z.infolist():
                if part.filename.endswith(".xml") and b"<!DOCTYPE" in z.read(part).upper():
                    raise ValidationError(message)
        book = load_workbook(BytesIO(raw), read_only=True, data_only=False, keep_links=False)
        try:
            page = book[sheet]
            if not page.max_row or page.max_row > 1001 or page.max_column != len(HEADERS):
                raise ValidationError(message)
            rows = iter(page.iter_rows())
            if tuple(c.value for c in next(rows)) != HEADERS:
                raise ValidationError(message)
            seen = set()
            for number, row in enumerate(rows, 2):
                if not any(c.value is not None for c in row):
                    continue
                if any(c.data_type in ("f", "e") for c in row):
                    raise ValidationError(message)
                sku = str(row[0].value or "").strip()
                if (not sku and sheet == "Drafts") or (sku and sku.casefold() in seen):
                    raise ValidationError({"file": f"Check the product code on row {number}."})
                seen.add(sku.casefold())
                yield (
                    number,
                    sku,
                    row[1].value,
                    validated_fields(
                        {
                            key: str(c.value).strip() if c.value is not None else ""
                            for key, c in zip(COLUMNS, row[2:], strict=True)
                        }
                    ),
                )
        finally:
            book.close()
    except (
        BadZipFile,
        KeyError,
        ValueError,
        TypeError,
        IndexError,
        OSError,
        RuntimeError,
        OverflowError,
        AttributeError,
        ParseError,
        InvalidFileException,
        StopIteration,
    ) as exc:
        raise ValidationError(message) from exc


@transaction.atomic
def import_book(actor, upload, confirm):
    if not upload or upload.size > 5 * 1024 * 1024 or not upload.name.lower().endswith(".xlsx"):
        raise ValidationError({"file": "Use a .xlsx workbook up to 5 MB."})
    raw = upload.read()
    digest = hashlib.sha256(raw).hexdigest()
    if confirm and confirm != digest:
        raise ValidationError({"file": "The file changed. Preview it again."})
    changes = []
    for number, sku, revision, fields in lines(raw):
        row = CatalogueProposal.objects.filter(sku=sku).first()
        if row:
            row = checked(row.pk, revision)
            dirty = {
                key: value for key, value in fields.items() if value != row.fields.get(key, "")
            }
            if not dirty:
                continue
            save(row, actor, dirty)
        else:
            if revision is not None:
                raise ValidationError({"file": f"Row {number} does not match a known draft."})
            new(actor, sku, fields)
        changes.append(
            {"sku": sku, "kind": "edit" if row else "new", "fields": list(dirty) if row else []}
        )
    if not confirm:
        transaction.set_rollback(True)
    return {"changes": changes, "digest": digest, "applied": bool(confirm)}
