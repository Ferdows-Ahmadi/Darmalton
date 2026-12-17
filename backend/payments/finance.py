from decimal import Decimal

from django.db.models import Count, DecimalField, F, Max, OuterRef, Subquery, Sum
from django.utils import timezone
from rest_framework.exceptions import PermissionDenied

from commerce.models import Order, OrderStatusHistory
from operations.delivery import Duty, duties
from operations.models import Delivery, DeliveryEvent, InventoryTransaction, ReturnRequest

from .models import Entry
from .trading import combine


def finance_branches(user):
    branches = duties(user, Duty.FINANCE)
    if user.role != "ADMIN" or not branches.exists():
        raise PermissionDenied()
    return branches.values_list("branch_id", flat=True)


def total(rows, field):
    return rows.aggregate(
        value=Sum(
            field,
            default=Decimal("0.00"),
            output_field=DecimalField(max_digits=24, decimal_places=2),
        )
    )["value"]


def money(v):
    return f"{v:.2f}" if v is not None else None


def report(branches, start, end, *, limit=100):
    """Kabul reporting period. Receipts use event dates, open balances use current state."""

    def period(rows, field):
        if start:
            rows = rows.filter(**{field + "__date__gte": start})
        if end:
            rows = rows.filter(**{field + "__date__lte": end})
        return rows

    orders = Order.objects.filter(branch_id__in=branches, currency_code="AFN")
    valid = orders.exclude(status__in=["CANCELLED", "REJECTED"])
    booked = period(valid, "placed_at")
    verified = orders.filter(
        payment_verified_at__isnull=False, payment_status__in=["PAID", "REFUNDED"]
    )
    completed = period(verified, "payment_verified_at")
    payments = completed.exclude(payment_method="CASH_ON_DELIVERY", delivery__isnull=False)
    cod = period(
        DeliveryEvent.objects.filter(
            delivery__order__in=orders,
            delivery__order__payment_method="CASH_ON_DELIVERY",
            action__in=["DELIVER", "ADJUST"],
        ),
        "created_at",
    )
    receipts = total(payments, "grand_total") + total(cod, "amount")
    returns = period(
        ReturnRequest.objects.filter(order__in=orders, refund_status="COMPLETED"), "refunded_at"
    )
    refunds = total(returns, "approved_refund_amount")
    expenses = Entry.objects.filter(branch_id__in=branches, action="EXPENSE")
    if start:
        expenses = expenses.filter(day__gte=start)
    if end:
        expenses = expenses.filter(day__lte=end)
    expense_total = total(expenses, "amount")
    delivered = period(OrderStatusHistory.objects.filter(to_status="DELIVERED"), "created_at")
    earnings = verified.filter(status="DELIVERED", pk__in=delivered.values("order_id"))
    costs = InventoryTransaction.objects.filter(
        order__in=earnings, transaction_type="SALE", direction="DEDUCTION"
    )
    quantities = earnings.aggregate(q=Sum("items__quantity", default=0))["q"]
    # An inspected return restores cost on the restocking day. A refund alone
    # (including a quarantined counter refund) does not return stock to sale.
    # Match the original order and exact lot. Never infer historical cost
    # from a later purchase or from an ambiguous/missing sale snapshot.
    original = (
        InventoryTransaction.objects.filter(
            order_id=OuterRef("order_id"),
            batch_id=OuterRef("batch_id"),
            quantity__gte=OuterRef("quantity"),
            transaction_type="SALE",
            direction="DEDUCTION",
        )
        .order_by()
        .values("order_id", "batch_id")
        .annotate(matches=Count("pk"), snapshot=Max("unit_cost"))
        .filter(matches=1)
        .values("snapshot")
    )
    restored = period(
        InventoryTransaction.objects.filter(
            order__in=verified.filter(status="DELIVERED"),
            transaction_type="CUSTOMER_RETURN",
            direction="ADDITION",
            return_request__isnull=False,
        ),
        "created_at",
    ).annotate(original_cost=Subquery(original))
    known = (
        not costs.filter(unit_cost__isnull=True).exists()
        and total(costs, "quantity") == quantities
        and not restored.filter(original_cost__isnull=True).exists()
    )
    cost = (
        total(costs, F("unit_cost") * F("quantity"))
        - total(restored, F("original_cost") * F("quantity"))
        if known
        else None
    )
    lines = []
    trade, counter_cost, counter_refunds = combine(
        branches, start, end, earnings, cod, payments, lines, limit
    )
    refunds += counter_refunds
    receipts += Decimal(trade["in_store"])
    cost = cost + counter_cost if known else None
    gross = Decimal(trade["sales"]) - refunds - cost if known else None
    # Expense completeness needs affirmative closing evidence for every business day.
    closed = False
    if start and end and end < timezone.localdate():
        closes = Entry.objects.filter(
            branch_id__in=branches, action="EXPENSE_CLOSE", day__range=(start, end)
        )
        proofs = {
            (r["branch_id"], r["day"]): r["last"]
            for r in closes.values("branch_id", "day").annotate(last=Max("created_at"))
        }
        closed = len(proofs) == ((end - start).days + 1) * len(branches) and all(
            proofs[(row.branch_id, row.day)] > row.created_at for row in expenses
        )
    unpaid = booked.exclude(payment_status__in=["PAID", "REFUNDED"])
    due = (
        total(unpaid, "grand_total")
        - total(
            Delivery.objects.filter(order__in=unpaid, collected__lte=F("expected")), "collected"
        )
        - total(Delivery.objects.filter(order__in=unpaid, collected__gt=F("expected")), "expected")
    )
    held = Delivery.objects.filter(order__in=orders, state="DELIVERED", settled_at__isnull=True)

    def line(order, method, status, amount, at):
        lines.append(
            {
                "order_number": order.order_number if order else "—",
                "method": method,
                "status": status,
                "amount": money(amount),
                "at": at,
            }
        )

    for row in payments.order_by("-payment_verified_at")[:limit]:
        line(row, row.payment_method, "PAID", row.grand_total, row.payment_verified_at)
    for row in (
        period(
            DeliveryEvent.objects.filter(
                delivery__order__in=orders,
                action__in=["HANDOVER_CASH", "SETTLE", "REJECT_HANDOVER"],
            ),
            "created_at",
        )
        .select_related("delivery__order")
        .order_by("-created_at")[:limit]
    ):
        line(row.delivery.order, "CASH_ON_DELIVERY", row.action, row.amount, row.created_at)
    for row in cod.select_related("delivery__order").order_by("-created_at")[:limit]:
        line(row.delivery.order, "CASH_ON_DELIVERY", row.action, row.amount, row.created_at)
    for row in returns.select_related("order").order_by("-refunded_at")[:limit]:
        line(
            row.order,
            row.order.payment_method,
            "REFUND",
            -row.approved_refund_amount,
            row.refunded_at,
        )
    for row in expenses.order_by("-created_at")[:limit]:
        line(
            None,
            "EXPENSE",
            row.action,
            -row.amount,
            timezone.make_aware(
                timezone.datetime.combine(row.day, timezone.localtime(row.created_at).time())
            ),
        )
    for row in unpaid.order_by("-placed_at")[:limit]:
        line(row, row.payment_method, row.payment_status, row.grand_total, row.placed_at)
    settled = period(
        Entry.objects.filter(branch_id__in=branches, action="ELECTRONIC_SETTLEMENT"), "created_at"
    )
    return {
        **trade,
        "order_value": money(total(booked, "grand_total")),
        "received": money(receipts),
        "unpaid": money(due),
        "delivery_income": money(total(earnings, "delivery_fee")),
        "refunds": money(refunds),
        "expenses": money(expense_total),
        "costs": money(cost),
        "gross_profit": money(gross),
        "net_profit": money(gross - expense_total if gross is not None and closed else None),
        "courier_cash": money(total(held, "collected")),
        "electronic_settled": money(total(settled, "amount")),
        "transactions": sorted(lines, key=lambda row: row["at"], reverse=True)[:limit],
        "as_of": timezone.now(),
    }
