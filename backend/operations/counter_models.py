"""Posted walk-in events. Never mutate or cancel an existing receipt to issue a refund."""

from django.conf import settings
from django.db import models
from django.db.models import F, Q

from common.models import TimeStampedUUIDModel


class CounterTransaction(TimeStampedUUIDModel):
    class Kind(models.TextChoices):
        PURCHASE = "PURCHASE", "Purchase"
        SALE = "SALE", "In-store sale"
        REFUND = "REFUND", "In-store refund"

    class Method(models.TextChoices):
        CASH = "CASH", "Cash"
        BANK = "BANK", "Verified bank transfer"
        CREDIT = "CREDIT", "Payable"

    branch = models.ForeignKey("catalog.PharmacyBranch", on_delete=models.PROTECT)
    actor = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.PROTECT, related_name="+")
    customer = models.ForeignKey(
        settings.AUTH_USER_MODEL, null=True, on_delete=models.PROTECT, related_name="counter_sales"
    )
    prescription = models.OneToOneField(
        "prescriptions.Prescription",
        on_delete=models.PROTECT,
        null=True,
        related_name="counter_sale",
    )
    original = models.OneToOneField(
        "self", related_name="refund", on_delete=models.PROTECT, null=True
    )
    kind = models.CharField(max_length=12, choices=Kind.choices)
    date = models.DateField()
    reference = models.CharField(max_length=32, unique=True)
    key = models.UUIDField(unique=True)
    fingerprint = models.CharField(max_length=64)
    supplier = models.CharField(max_length=180, blank=True)
    invoice = models.CharField(max_length=100, blank=True)
    notes = models.CharField(max_length=500, blank=True)
    method = models.CharField(max_length=10, choices=Method.choices)
    payment_reference = models.CharField(max_length=100, blank=True)
    subtotal = models.DecimalField(max_digits=22, decimal_places=2)
    discount = models.DecimalField(max_digits=22, decimal_places=2, default=0)
    total = models.DecimalField(max_digits=22, decimal_places=2)
    cost = models.DecimalField(max_digits=22, decimal_places=2)
    received = models.DecimalField(max_digits=22, decimal_places=2)
    change = models.DecimalField(max_digits=22, decimal_places=2, default=0)

    class Meta:
        indexes = [models.Index(fields=("branch", "kind", "date"))]
        constraints = [
            models.CheckConstraint(
                condition=Q(
                    total__gt=0, cost__gte=0, discount__gte=0, received__gte=0, change__gte=0
                )
                & Q(total=F("subtotal") - F("discount")),
                name="counter_amounts_valid",
            ),
            models.CheckConstraint(
                condition=Q(kind="REFUND", original__isnull=False)
                | Q(kind__in=["PURCHASE", "SALE"], original__isnull=True),
                name="counter_refund_origin",
            ),
            models.UniqueConstraint(
                fields=("branch", "payment_reference"),
                condition=Q(method="BANK", kind="SALE"),
                name="counter_transfer_once",
            ),
        ]

    def __str__(self):
        return self.reference


class CounterLine(TimeStampedUUIDModel):
    """One FEFO allocation. An incomplete purchase remains a physical receipt, not a free lot."""

    transaction = models.ForeignKey(
        CounterTransaction, related_name="lines", on_delete=models.PROTECT
    )
    medicine = models.ForeignKey("catalog.Medicine", on_delete=models.PROTECT)
    movement = models.OneToOneField(
        "operations.InventoryTransaction",
        null=True,
        related_name="counter_line",
        on_delete=models.PROTECT,
    )
    name = models.CharField(max_length=400)
    unit = models.CharField(max_length=100)
    quantity = models.PositiveIntegerField()
    unit_price = models.DecimalField(max_digits=14, decimal_places=2)
    unit_cost = models.DecimalField(max_digits=14, decimal_places=2)
    amount = models.DecimalField(max_digits=22, decimal_places=2)
    batch_number = models.CharField(max_length=100, blank=True)
    expiry_date = models.DateField(null=True)
    promotion = models.ForeignKey("catalog.AutomaticPromotion", null=True, on_delete=models.PROTECT)
    discount = models.DecimalField(max_digits=22, decimal_places=2, default=0)

    class Meta:
        constraints = [
            models.CheckConstraint(
                condition=Q(quantity__gt=0, unit_price__gt=0, amount__gt=0, unit_cost__gte=0),
                name="counter_positive_units",
            ),
        ]

    def __str__(self):
        return self.name


class CounterOffer(TimeStampedUUIDModel):
    """The finance lead can explicitly extend a specific web offer to the counter."""

    promotion = models.OneToOneField("catalog.AutomaticPromotion", on_delete=models.PROTECT)
    version = models.DateTimeField()
    actor = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.PROTECT)
    enabled = models.BooleanField(default=False)

    def __str__(self):
        return str(self.promotion_id)
