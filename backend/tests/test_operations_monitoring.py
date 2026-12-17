import json
from datetime import timedelta
from io import StringIO

import pytest
from django.core.exceptions import ImproperlyConfigured
from django.core.management import call_command
from django.core.management.base import CommandError
from django.utils import timezone

from catalog.models import InventoryBatch
from operations.monitoring import operational_counts
from operations.services import record_inventory_change


@pytest.mark.django_db
def test_monitor_distinguishes_untracked_stock_from_ledger_drift(medicine, user, monkeypatch):
    batch = medicine.batches.get()
    monkeypatch.setenv("DARMALTON_LOW_STOCK_UNITS", "4")
    counts = operational_counts()
    assert counts["untracked_stock_batches"] == 1
    assert not counts["ledger_mismatches"] and not counts["low_stock_batches"]
    record_inventory_change(
        batch=batch, transaction_type="DAMAGE", direction="DEDUCTION", quantity=1, actor=user
    )
    InventoryBatch.objects.filter(pk=batch.pk).update(
        expiry_date=timezone.localdate() + timedelta(days=2)
    )
    output = StringIO()
    call_command("monitor_pharmacy", stdout=output)
    data = json.loads(output.getvalue())
    assert data["near_expiry_batches"] == data["low_stock_batches"] == 1
    assert not data["ledger_mismatches"] and not data["untracked_stock_batches"]
    assert user.email not in output.getvalue() and batch.batch_number not in output.getvalue()
    InventoryBatch.objects.filter(pk=batch.pk).update(available_quantity=3)
    with pytest.raises(CommandError, match="reconciliation"):
        call_command("monitor_pharmacy", stdout=output)
    InventoryBatch.objects.filter(pk=batch.pk).update(expiry_date=timezone.localdate())
    assert operational_counts()["expired_batches"] == 1
    assert not operational_counts()["near_expiry_batches"]


@pytest.mark.django_db
def test_invalid_inventory_threshold_fails_closed(monkeypatch):
    monkeypatch.setenv("DARMALTON_EXPIRY_ALERT_DAYS", "-1")
    with pytest.raises(ImproperlyConfigured):
        operational_counts()
