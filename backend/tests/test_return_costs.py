"""Reversals follow inspected stock movements, independently of refund and sale dates."""

from datetime import timedelta

import pytest
from django.utils import timezone

from accounts.models import User
from commerce.models import Order, OrderStatusHistory
from operations.models import DeliveryMembership, InventoryTransaction
from operations.services import (
    approve_return_request,
    complete_return_refund,
    create_return_request,
    receive_return_request,
    verify_return_request,
)
from payments.finance import report
from tests.test_returns import delivered_order


@pytest.mark.parametrize("restock", [True, False])
def test_online_return_report_uses_original_sale_cost(user, branch, medicine, restock):
    actor = User.objects.create_user("return-staff@example.test", role="PHARMACIST")
    finance = User.objects.create_user("return-finance@example.test", role="ADMIN")
    DeliveryMembership.objects.create(user=finance, branch=branch, duty="FINANCE")
    order = delivered_order(user, branch, medicine)
    previous = timezone.now() - timedelta(days=2)
    today = timezone.localdate()
    Order.objects.filter(pk=order.pk).update(payment_status="PAID", payment_verified_at=previous)
    order.refresh_from_db()
    row = OrderStatusHistory.objects.create(order=order, to_status="DELIVERED")
    OrderStatusHistory.objects.filter(pk=row.pk).update(created_at=previous)
    batch = medicine.batches.get()
    # The current valuation of this lot is not the original sale cost.
    medicine.batches.update(purchase_price=9)
    request = create_return_request(
        order=order,
        customer=user,
        reason="One pack returned",
        items=[{"order_item": order.items.get(), "quantity": 1}],
    )
    item = request.items.get()
    approve_return_request(
        return_request=request,
        actor=actor,
        approved_items=[{"return_item": item, "quantity_approved": 1}],
    )
    receive_return_request(
        return_request=request,
        actor=actor,
        received_items=[{"return_item": item, "quantity_received": 1}],
    )
    verify_return_request(
        return_request=request,
        actor=actor,
        verified_items=[
            {
                "return_item": item,
                "condition": "UNOPENED" if restock else "DAMAGED",
                "restock_eligible": restock,
                "notes": "Inspection completed",
            }
        ],
    )
    complete_return_refund(return_request=request, actor=finance, reference="TEST-REFUND")
    batch.refresh_from_db()
    assert batch.available_quantity == (4 if restock else 3)
    prior_day = timezone.localdate(previous)
    original = report([branch.pk], prior_day, prior_day)
    current = report([branch.pk], today, today)
    lifetime = report([branch.pk], None, None)
    assert original["costs"] == "12.00" and original["gross_profit"] == "8.00"
    assert current["refunds"] == "10.00" and current["sales"] == "0.00"
    assert current["costs"] == ("-6.00" if restock else "0.00")
    assert current["gross_profit"] == ("-4.00" if restock else "-10.00")
    assert lifetime["costs"] == ("6.00" if restock else "12.00")
    assert lifetime["gross_profit"] == ("4.00" if restock else "-2.00")
    if restock:
        # Simulate a historical source row with no recorded cost.
        InventoryTransaction.objects.filter(order=order, transaction_type="SALE").update(
            unit_cost=None
        )
        missing = report([branch.pk], today, today)
        assert missing["refunds"] == "10.00"
        assert missing["costs"] is missing["gross_profit"] is None
