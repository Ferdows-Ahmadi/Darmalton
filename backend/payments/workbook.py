"""Complete, branch-authorized ledger. The interactive screen displays only recent events."""

from decimal import Decimal

from django.http import HttpResponse
from django.utils import timezone
from openpyxl import Workbook
from openpyxl.styles import Font, PatternFill


def statement(data, start, end):
    book = Workbook()
    summary = book.active
    summary.title = "Summary"
    summary.append(["Kabul reporting period", str(start), str(end)])
    for key, value in data.items():
        if key not in {"transactions", "as_of", "performance"}:
            summary.append(
                [key.replace("_", " ").title(), Decimal(value) if value else None, "AFN"]
            )
    summary.append(["As of (Kabul)", timezone.localtime(data["as_of"]).replace(tzinfo=None)])
    events = book.create_sheet("Transactions")
    events.append(["Kabul time", "Order", "Method", "Event", "Amount (AFN)"])
    for line in data["transactions"]:
        events.append(
            [
                timezone.localtime(line["at"]).replace(tzinfo=None),
                line["order_number"],
                line["method"].replace("_", " "),
                line["status"].replace("_", " "),
                Decimal(line["amount"]) if line["amount"] is not None else None,
            ]
        )
        for col in range(2, 5):
            events.cell(events.max_row, col).data_type = "s"
    products = book.create_sheet("Products")
    products.append(["Product", "Units sold", "Line sales (AFN)"])
    for item in data.get("performance", []):
        products.append([item["name"], item["units"], Decimal(item["sales"])])
        products.cell(products.max_row, 1).data_type = "s"
    for sheet in book:
        sheet.freeze_panes = "A2"
        for cell in sheet[1]:
            sheet.column_dimensions[cell.column_letter].width = 26
            cell.font = Font(color="FFFFFF", bold=True)
            cell.fill = PatternFill("solid", fgColor="165848")
        for row in sheet.iter_rows(min_row=2):
            for cell in row:
                if isinstance(cell.value, Decimal):
                    cell.number_format = "#,##0.00;[Red](#,##0.00);0.00"
    events.auto_filter.ref = events.dimensions
    response = HttpResponse(
        content_type="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
    )
    response["Content-Disposition"] = f'attachment; filename="Darmalton-{start}-{end}.xlsx"'
    response["Cache-Control"] = "private, no-store"
    book.save(response)
    return response
