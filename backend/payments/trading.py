"""Combine only posted in-store receipts and distinct online business events."""

from decimal import Decimal

from django.db.models import F, Sum
from django.utils import timezone

from catalog.models import InventoryBatch
from commerce.models import OrderItem
from operations.counter_models import CounterLine, CounterTransaction
from operations.models import InventoryTransaction


def combine(branches, start, end, earnings, cod, payments, lines, limit):
    from .finance import money, total

    counter = CounterTransaction.objects.filter(branch_id__in=branches)
    older = InventoryTransaction.objects.filter(
        batch__branch_id__in=branches,
        transaction_type="PURCHASE",
        direction="ADDITION",
        counter_line__isnull=True,
    )
    if start:
        counter = counter.filter(date__gte=start)
        older = older.filter(created_at__date__gte=start)
    if end:
        counter = counter.filter(date__lte=end)
        older = older.filter(created_at__date__lte=end)
    sales = counter.filter(kind="SALE")
    purchases = counter.filter(kind="PURCHASE")
    in_store = total(sales, "total")
    online_sales = total(earnings, "grand_total")
    purchase_value = (
        None
        if older.filter(unit_cost__isnull=True).exists()
        else (total(purchases, "total") + total(older, F("unit_cost") * F("quantity")))
    )
    stock = InventoryBatch.objects.filter(branch_id__in=branches, available_quantity__gt=0)
    value = total(stock, F("purchase_price") * F("available_quantity"))
    value += total(
        CounterLine.objects.filter(
            transaction__branch_id__in=branches, transaction__kind="PURCHASE", movement__isnull=True
        ),
        F("unit_cost") * F("quantity"),
    )
    performance = {}

    def sold(rows, title, amount):
        for item in rows.values("medicine_id", title).annotate(
            units=Sum("quantity"), revenue=Sum(amount)
        ):
            key = item["medicine_id"] or item[title]
            entry = performance.setdefault(
                key, {"name": item[title], "units": 0, "sales": Decimal(0)}
            )
            entry["units"] += item["units"]
            entry["sales"] += item["revenue"]

    sold(OrderItem.objects.filter(order__in=earnings), "medicine_name", "line_total")
    sold(CounterLine.objects.filter(transaction__in=sales), "name", "amount")
    ranked = sorted(performance.values(), key=lambda entry: -entry["sales"])[:limit]
    for item in ranked:
        item["sales"] = money(item["sales"])
    for row in counter.order_by("-date", "-created_at")[:limit]:
        when = timezone.make_aware(
            timezone.datetime.combine(row.date, timezone.localtime(row.created_at).time())
        )
        lines.append(
            {
                "order_number": row.reference,
                "method": row.method,
                "status": row.kind,
                "amount": money(row.total if row.kind == "SALE" else -row.total),
                "at": when,
            }
        )
    for row in older.order_by("-created_at")[:limit]:
        lines.append(
            {
                "order_number": row.reference or "—",
                "method": "PURCHASE",
                "status": "PURCHASE",
                "amount": money(
                    -row.unit_cost * row.quantity if row.unit_cost is not None else None
                ),
                "at": row.created_at,
            }
        )
    return (
        {
            "sales": money(online_sales + in_store),
            "online": money(online_sales),
            "in_store": money(in_store),
            "purchases": money(purchase_value),
            "payable": money(total(purchases.filter(method="CREDIT"), "total")),
            "cash_received": money(
                total(cod, "amount")
                + total(payments.filter(payment_method="CASH_ON_DELIVERY"), "grand_total")
                + total(sales.filter(method="CASH"), "total")
            ),
            "inventory_value": money(value),
            "performance": ranked,
        },
        total(sales, "cost"),
        total(counter.filter(kind="REFUND"), "total"),
    )
