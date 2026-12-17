"""Round-trip filtered products without publishing, adjusting stock or overriding receipts."""

from hashlib import sha256
from io import BytesIO

from django.db import transaction
from django.http import HttpResponse
from openpyxl import Workbook
from openpyxl.styles import Font, PatternFill
from openpyxl.utils import get_column_letter
from rest_framework.exceptions import PermissionDenied, ValidationError

from .models import CatalogueProposal, Medicine
from .unified import fields_for, filtered, permitted
from .unified_write import lock_product_writes, reject_duplicate
from .working_catalogue import COLUMNS, access, checked, new, save, sync
from .working_workbook import HEADERS, lines


def append(sheet, values, header=False):
    sheet.append(values)
    for cell in sheet[sheet.max_row]:
        if isinstance(cell.value, str):
            cell.data_type = "s"
            cell.number_format = "@"
        if header:
            cell.fill = PatternFill("solid", fgColor="155E58")
            cell.font = Font(color="FFFFFF", bold=True)
            sheet.column_dimensions[get_column_letter(cell.column)].width = max(
                len(cell.value) + 3, 20
            )


def export(actor, params):
    rows = filtered(actor, params)
    branches = permitted(actor, params.get("branch"))
    workbook = Workbook()
    products = workbook.active
    products.title = "Products"
    append(products, HEADERS, True)
    products.freeze_panes = "C2"
    proposals = {row.sku: row for row in CatalogueProposal.objects.all()}
    packs = {
        pack.pk: pack
        for pack in Medicine.objects.select_related(
            "pharmacy_product", "manufacturer", "dosage_form", "category"
        )
    }
    inventory = workbook.create_sheet("Inventory") if branches else None
    if inventory:
        append(
            inventory,
            [
                "Product",
                "Selling unit",
                "Available",
                "Physical",
                "Awaiting details",
                "Batch",
                "Batch physical",
                "Reserved",
                "Expiry",
                "Quality",
                "Cost AFN",
                "Price AFN",
            ],
            True,
        )
        inventory.freeze_panes = "B2"
    for result in rows:
        row = proposals.get(result["sku"])
        fields = fields_for(packs.get(result["id"]), row)
        append(
            products,
            [
                result["sku"],
                row.revision if row else 0,
                *[fields.get(k, "") if branches or k != "purchase_cost" else "" for k in COLUMNS],
            ],
        )
        if inventory:
            for i, lot in enumerate(result["batches"] or [{}]):
                append(
                    inventory,
                    [
                        result["name"],
                        result["selling_unit"],
                        result["available"] if not i else None,
                        result["physical"] if not i else None,
                        result["held"] if not i else None,
                        lot.get("batch"),
                        lot.get("physical"),
                        lot.get("reserved"),
                        lot.get("expiry"),
                        lot.get("status"),
                        lot.get("purchase_price"),
                        lot.get("selling_price"),
                    ],
                )
    products.auto_filter.ref = products.dimensions
    if inventory:
        inventory.auto_filter.ref = inventory.dimensions
    output = BytesIO()
    workbook.save(output)
    response = HttpResponse(
        output.getvalue(),
        content_type="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
    )
    response["Content-Disposition"] = 'attachment; filename="Darmalton-products.xlsx"'
    return response


@transaction.atomic
def upload(actor, file, digest):
    branches = access(actor)
    if not file or file.size > 5 * 1024 * 1024 or not file.name.lower().endswith(".xlsx"):
        raise ValidationError({"file": "Use a product workbook up to 5 MB."})
    content = file.read()
    key = sha256(content).hexdigest()
    if digest and digest != key:
        raise ValidationError({"file": "Preview this version first."})
    lock_product_writes()
    count = 0
    for index, sku, revision, fields in lines(content, sheet="Products"):
        if not branches:
            if fields.pop("purchase_cost", ""):
                raise PermissionDenied()
        if sku:
            item = CatalogueProposal.objects.filter(sku=sku).first()
            if not item and revision == 0:
                item = sync(actor, sku)
            elif item:
                item = checked(item.pk, revision)
            else:
                raise ValidationError(
                    {"file": f"Leave the code empty for a new product on row {index}."}
                )
            changed = {k: v for k, v in fields.items() if v != item.fields.get(k, "")}
            if not changed:
                continue
        else:
            if revision is not None:
                raise ValidationError({"file": f"Leave both first columns empty on row {index}."})
            item = new(actor, None, {})
            changed = fields
        reject_duplicate(fields, item)
        save(item, actor, changed)
        count += 1
    if not digest:
        transaction.set_rollback(True)
    return {"count": count, "digest": key, "applied": bool(digest)}
