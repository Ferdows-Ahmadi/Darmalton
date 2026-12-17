"""Strict staff payloads. Nested forms are validated before any write."""

from decimal import Decimal

from django.utils import timezone
from rest_framework import serializers

from .models import PharmacyProduct


class StrictForm(serializers.Serializer):
    def to_internal_value(self, data):
        if isinstance(data, dict):
            unknown = set(data).difference(self.fields)
            if unknown:
                raise serializers.ValidationError({key: "Unexpected field." for key in unknown})
        return super().to_internal_value(data)


def money(**kwargs):
    return serializers.DecimalField(
        max_digits=14, decimal_places=2, min_value=Decimal("0.01"), **kwargs
    )


class InlineSupplier(StrictForm):
    company_name = serializers.CharField(max_length=200)
    contact_name = serializers.CharField(max_length=160)
    primary_phone = serializers.CharField(max_length=32)
    address = serializers.CharField(max_length=500)
    pharmacy_license_number = serializers.CharField(max_length=100)
    pharmacy_license_expires_on = serializers.DateField()
    verified = serializers.BooleanField()

    def validate(self, attrs):
        if not attrs["verified"] or attrs["pharmacy_license_expires_on"] < timezone.localdate():
            raise serializers.ValidationError("Verify the supplier's current license.")
        return attrs


class InlineLocation(StrictForm):
    branch_id = serializers.UUIDField()
    warehouse_name = serializers.CharField(max_length=160)
    rack = serializers.CharField(max_length=40)
    shelf = serializers.CharField(max_length=40)


class ReceiptForm(StrictForm):
    quantity = serializers.IntegerField(min_value=1, max_value=2147483647)
    purchase_price = money()
    selling_price = money()
    batch_number = serializers.CharField(max_length=100)
    expiry_date = serializers.DateField()
    manufactured = serializers.DateField(required=False, allow_null=True)
    quality_status = serializers.ChoiceField(choices=["APPROVED", "QUARANTINED", "PENDING"])
    inspection_notes = serializers.CharField(max_length=460)
    invoice_number = serializers.CharField(max_length=100, required=False, allow_blank=True)
    supplier_id = serializers.UUIDField(required=False)
    supplier = InlineSupplier(required=False)
    storage_location_id = serializers.UUIDField(required=False)
    location = InlineLocation(required=False)

    def validate(self, attrs):
        for key, identifier in (("supplier", "supplier_id"), ("location", "storage_location_id")):
            if (key in attrs) == (identifier in attrs):
                raise serializers.ValidationError({key: "Select one existing or new record."})
        if attrs.get("manufactured") and attrs["manufactured"] > timezone.localdate():
            raise serializers.ValidationError(
                {"manufactured": "Manufacturing date cannot be in the future."}
            )
        if attrs["expiry_date"] <= timezone.localdate():
            raise serializers.ValidationError(
                {"expiry_date": "Enter a future expiry for a new lot."}
            )
        if attrs["purchase_price"] * attrs["quantity"] >= Decimal("1000000000000"):
            raise serializers.ValidationError({"quantity": "Receipt exceeds the AFN limit."})
        return attrs


class StockForm(ReceiptForm):
    version = serializers.CharField(max_length=64)
    selling_unit = serializers.CharField(max_length=100, required=False)


class ProductForm(StrictForm):
    version = serializers.CharField(max_length=64, required=False)
    sku = serializers.CharField(max_length=64, required=False, allow_blank=True)
    kind = serializers.ChoiceField(choices=PharmacyProduct.Kind.choices, required=False)
    brand_name = serializers.CharField(max_length=180, required=False)
    brand_name_dari = serializers.CharField(max_length=180, required=False, allow_blank=True)
    generic_name = serializers.CharField(max_length=180, required=False, allow_blank=True)
    manufacturer_id = serializers.UUIDField(required=False)
    manufacturer_name = serializers.CharField(max_length=180, required=False)
    category_id = serializers.UUIDField(required=False)
    category_name = serializers.CharField(max_length=120, required=False)
    dosage_form_id = serializers.UUIDField(required=False)
    dosage_form_name = serializers.CharField(max_length=80, required=False)
    country_of_manufacture = serializers.CharField(max_length=120, required=False, allow_blank=True)
    strength = serializers.CharField(max_length=100, required=False, allow_blank=True)
    pack_size = serializers.CharField(max_length=100, required=False)
    selling_unit = serializers.CharField(max_length=100, required=False)
    description = serializers.CharField(max_length=4000, required=False, allow_blank=True)
    storage_instructions = serializers.CharField(max_length=1500, required=False, allow_blank=True)
    selling_price = money(required=False)
    classification = serializers.ChoiceField(
        choices=["unverified", "prescription", "non_prescription"], required=False
    )
    evidence = serializers.CharField(max_length=300, required=False, allow_blank=True)
    status = serializers.ChoiceField(choices=["ACTIVE", "INACTIVE"], required=False)
    stock = ReceiptForm(required=False)
    photo_confirmed = serializers.BooleanField(required=False)

    def validate(self, attrs):
        for key in ("manufacturer", "dosage_form", "category"):
            if key + "_id" in attrs and key + "_name" in attrs:
                raise serializers.ValidationError({key: "Choose an existing or new record."})
        if "stock" in attrs and attrs.get("selling_price") != attrs["stock"]["selling_price"]:
            raise serializers.ValidationError({"selling_price": "Confirm the same selling price."})
        return attrs


class BatchForm(StrictForm):
    version = serializers.CharField(max_length=64)
    batch_id = serializers.UUIDField()
    notes = serializers.CharField(max_length=460)


class PricesForm(BatchForm):
    purchase_price = money()
    selling_price = money()


class SafetyForm(BatchForm):
    action = serializers.ChoiceField(
        choices=["DAMAGE", "EXPIRY", "RECALL", "APPROVE", "QUARANTINE", "REJECT"]
    )
    quantity = serializers.IntegerField(min_value=1, max_value=2147483647, required=False)
    reference = serializers.CharField(required=False, max_length=100)

    def validate(self, attrs):
        if attrs["action"] in ("DAMAGE", "EXPIRY") and "quantity" not in attrs:
            raise serializers.ValidationError({"quantity": "Enter affected units."})
        if attrs["action"] == "RECALL" and "reference" not in attrs:
            raise serializers.ValidationError({"reference": "Enter the recall reference."})
        return attrs
