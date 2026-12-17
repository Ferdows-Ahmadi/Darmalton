from decimal import Decimal

from django.contrib.auth import get_user_model
from django.db import transaction
from django.db.models import Q, Sum
from django.utils import timezone
from drf_spectacular.utils import extend_schema_field
from rest_framework import serializers

from catalog.dispensing import purchase_requires_prescription, require_dispensing_clearance
from catalog.models import InventoryBatch, Medicine
from catalog.package_derivatives import retired_review_thumbnail
from catalog.pricing import quote_price, request_channel, request_pricing_context
from catalog.serializers import MedicineSerializer
from common.phones import normalize_afghan_phone
from prescriptions.models import Prescription
from prescriptions.services import (
    customer_authorization_status,
    validate_prescription_authorization,
)

from .models import Cart, CartItem, CustomerAddress, Order, OrderItem, OrderStatusHistory
from .pricing import cart_pricing, quote_has_changed
from .services import create_order


def medicine_stock(medicine, branch):
    return (
        InventoryBatch.objects.filter(
            Q(selling_price__isnull=False) | Q(medicine__list_price__isnull=False),
            medicine=medicine,
            branch=branch,
            is_active=True,
            quality_status=InventoryBatch.QualityStatus.APPROVED,
            expiry_date__gt=timezone.localdate(),
        ).aggregate(total=Sum("available_quantity"))["total"]
        or 0
    )


def medicine_price(medicine, branch, channel="web"):
    from decimal import Decimal

    price = quote_price(medicine, branch=branch, channel=channel)["selling_price"]
    return Decimal(price) if price is not None else None


class AddressSerializer(serializers.ModelSerializer):
    class Meta:
        model = CustomerAddress
        exclude = ("user",)
        read_only_fields = ("id", "created_at", "updated_at")

        extra_kwargs = {
            name: {"required": False, "allow_blank": True}
            for name in ("recipient_phone", "province", "city", "street_address")
        }

    def validate_recipient_phone(self, value):
        return normalize_afghan_phone(value, allow_blank=True)

    def validate(self, attrs):
        def value(key):
            return attrs.get(key, getattr(self.instance, key, None))

        lat, lon = value("latitude"), value("longitude")
        if (lat is None) != (lon is None) or ("latitude" in attrs) != ("longitude" in attrs):
            raise serializers.ValidationError({"latitude": "Select a complete map position."})
        if lat is None:
            missing = {
                key: "Required for a manual address."
                for key in ("recipient_phone", "province", "city", "street_address")
                if not (value(key) or "").strip()
            }
            if missing:
                raise serializers.ValidationError(missing)
        else:
            if not value("recipient_phone"):
                attrs["recipient_phone"] = self.context["request"].user.phone or ""
            if "latitude" in attrs and (
                not self.instance or (lat, lon) != (self.instance.latitude, self.instance.longitude)
            ):
                # Never keep directions or street names belonging to a previous pin.
                for key in (
                    "province",
                    "city",
                    "district",
                    "street_address",
                    "landmark",
                    "delivery_instructions",
                ):
                    attrs.setdefault(key, "")
        return attrs

    @transaction.atomic
    def create(self, validated_data):
        user = get_user_model().objects.select_for_update().get(pk=self.context["request"].user.pk)
        if not user.addresses.exists():
            validated_data["is_default"] = True
        if validated_data.get("is_default") is True:
            user.addresses.update(is_default=False)
        return CustomerAddress.objects.create(user=user, **validated_data)

    @transaction.atomic
    def update(self, instance, validated_data):
        get_user_model().objects.select_for_update().get(pk=instance.user_id)
        instance = CustomerAddress.objects.select_for_update().get(
            pk=instance.pk, user_id=instance.user_id
        )
        if validated_data.get("is_default") is True:
            instance.user.addresses.exclude(pk=instance.pk).update(is_default=False)
        return super().update(instance, validated_data)


class CartItemSerializer(serializers.ModelSerializer):
    medicine = MedicineSerializer(read_only=True)
    medicine_id = serializers.PrimaryKeyRelatedField(
        source="medicine", queryset=Medicine.objects.all(), write_only=True
    )
    prescription = serializers.UUIDField(source="prescription.id", allow_null=True, read_only=True)
    prescription_id = serializers.PrimaryKeyRelatedField(
        source="prescription",
        queryset=Prescription.objects.all(),
        write_only=True,
        required=False,
        allow_null=True,
    )
    unit_price = serializers.SerializerMethodField()
    line_total = serializers.SerializerMethodField()
    available_quantity = serializers.SerializerMethodField()
    pricing = serializers.SerializerMethodField()
    review_required = serializers.SerializerMethodField()
    authorization = serializers.SerializerMethodField()

    class Meta:
        model = CartItem
        fields = (
            "id",
            "medicine",
            "medicine_id",
            "prescription",
            "prescription_id",
            "quantity",
            "unit_price",
            "line_total",
            "available_quantity",
            "pricing",
            "review_required",
            "authorization",
        )
        read_only_fields = ("id",)

    def _cart(self):
        return self.context.get("cart") or getattr(self.instance, "cart", None)

    @extend_schema_field(serializers.JSONField(allow_null=True))
    def get_authorization(self, obj):
        if not obj.prescription_id or not obj.medicine.prescription_required:
            return None
        rx = obj.prescription
        grant = next(
            (
                grant
                for grant in rx.authorized_medicines.all()
                if grant.medicine_id == obj.medicine_id
            ),
            None,
        )
        status = customer_authorization_status(rx)
        if not grant or rx.customer_id != obj.cart.customer_id:
            return None
        return {
            "status": status,
            "max_quantity": grant.max_quantity,
            "remaining_quantity": max(0, grant.max_quantity - obj.quantity)
            if status == "APPROVED"
            else 0,
            "expires_at": rx.expires_at,
        }

    def _channel(self):
        return self.context.get("channel") or request_channel(self.context.get("request"))

    def _pricing(self, obj):
        cached = self.context.get("cart_pricing", {}).get("quotes", {})
        if str(obj.pk) in cached:
            return cached[str(obj.pk)]
        key = (
            str(obj.pk),
            str(obj.medicine_id),
            obj.quantity,
            str(obj.cart.branch_id),
            self._channel(),
        )
        cache = getattr(self, "_line_quote_cache", {})
        if key not in cache:
            cache[key] = quote_price(
                obj.medicine,
                branch=obj.cart.branch,
                channel=self._channel(),
                quantity=obj.quantity,
            )
            self._line_quote_cache = cache
        return cache[key]

    def to_representation(self, instance):
        # One response must not split a promotion across its expiry boundary:
        # nested medicine, unit price, total and pricing metadata share one quote.
        quote = self._pricing(instance)
        key = (str(instance.cart.branch_id), self._channel())
        cache = getattr(instance.medicine, "_price_quote_cache", {}).copy()
        cache[key] = quote
        instance.medicine._price_quote_cache = cache
        self.fields["medicine"]._pricing_scope = (instance.cart.branch, self._channel())
        return super().to_representation(instance)

    def validate_quantity(self, value):
        if value <= 0:
            raise serializers.ValidationError("Quantity must be greater than zero.")
        return value

    def validate(self, attrs):
        medicine = attrs.get("medicine") or getattr(self.instance, "medicine", None)
        if self.instance and medicine.pk != self.instance.medicine_id:
            raise serializers.ValidationError(
                {"medicine_id": "Add the new strength or pack as a separate cart item."}
            )
        prescription = attrs.get("prescription", getattr(self.instance, "prescription", None))
        cart = self._cart()
        if medicine:
            require_dispensing_clearance(medicine)
        if medicine and medicine.status != Medicine.Status.ACTIVE:
            raise serializers.ValidationError({"medicine_id": "This medicine is inactive."})
        if medicine and (
            purchase_requires_prescription(medicine)
            or (medicine.prescription_required and prescription)
        ):
            if not prescription:
                raise serializers.ValidationError(
                    {"prescription_id": "برای این دوا نسخه تأییدشده لازم است."}
                )
            if cart:
                validate_prescription_authorization(
                    prescription=prescription,
                    customer=cart.customer,
                    medicine=medicine,
                    quantity=attrs.get("quantity", getattr(self.instance, "quantity", 0)),
                )
        elif prescription and "prescription" in attrs:
            raise serializers.ValidationError({"prescription_id": "این دوا به نسخه نیاز ندارد."})
        elif prescription:
            # A legacy link can survive a pharmacist's catalogue reclassification.
            attrs["prescription"] = None
        if medicine and cart:
            available = medicine_stock(medicine, cart.branch)
            if attrs.get("quantity", getattr(self.instance, "quantity", 0)) > available:
                raise serializers.ValidationError(
                    {"quantity": f"Only {available} units are available."}
                )
            self._validated_pricing = quote_price(
                medicine,
                branch=cart.branch,
                channel=self._channel(),
                quantity=attrs.get("quantity", getattr(self.instance, "quantity", 0)),
            )
            if self._validated_pricing["selling_price"] is None:
                raise serializers.ValidationError({"medicine_id": "Price is not available."})
        return attrs

    def create(self, validated_data):
        validated_data["pricing_baseline"] = self._validated_pricing
        return super().create(validated_data)

    def update(self, instance, validated_data):
        # Quantity edits are not consent to an expired/changed promotion price.
        if not instance.pricing_baseline:
            validated_data["pricing_baseline"] = self._validated_pricing
        return super().update(instance, validated_data)

    @extend_schema_field(serializers.DecimalField(max_digits=12, decimal_places=2, allow_null=True))
    def get_unit_price(self, obj):
        return self._pricing(obj)["selling_price"]

    @extend_schema_field(serializers.DecimalField(max_digits=12, decimal_places=2, allow_null=True))
    def get_line_total(self, obj):
        from decimal import Decimal

        price = self._pricing(obj)["selling_price"]
        return f"{Decimal(price) * obj.quantity:.2f}" if price is not None else None

    @extend_schema_field(serializers.JSONField())
    def get_pricing(self, obj):
        return self._pricing(obj)

    @extend_schema_field(serializers.BooleanField())
    def get_review_required(self, obj):
        return quote_has_changed(obj, self._pricing(obj))

    @extend_schema_field(serializers.IntegerField(min_value=0))
    def get_available_quantity(self, obj):
        cached = getattr(obj.medicine, "_eligible_batch_cache", {}).get(str(obj.cart.branch_id))
        if cached is not None:
            return sum(
                batch.available_quantity
                for batch in cached
                if batch.selling_price is not None or obj.medicine.list_price is not None
            )
        return medicine_stock(obj.medicine, obj.cart.branch)


class CartSerializer(serializers.ModelSerializer):
    items = serializers.SerializerMethodField()
    item_count = serializers.SerializerMethodField()
    subtotal = serializers.SerializerMethodField()
    discount_total = serializers.SerializerMethodField()
    pricing_version = serializers.SerializerMethodField()
    quote_expires_at = serializers.SerializerMethodField()
    server_time = serializers.SerializerMethodField()
    review_required = serializers.SerializerMethodField()
    channel = serializers.SerializerMethodField()

    class Meta:
        model = Cart
        fields = (
            "id",
            "branch_id",
            "items",
            "item_count",
            "subtotal",
            "discount_total",
            "pricing_version",
            "quote_expires_at",
            "server_time",
            "review_required",
            "channel",
        )

    def to_representation(self, instance):
        self.context["channel"] = self.context.get("channel") or request_channel(
            self.context.get("request")
        )
        self.context["cart_pricing"] = self.context.get("cart_pricing") or cart_pricing(
            instance, channel=self.context["channel"]
        )
        return super().to_representation(instance)

    @extend_schema_field(CartItemSerializer(many=True))
    def get_items(self, obj):
        return CartItemSerializer(
            self.context["cart_pricing"]["items"], many=True, context=self.context
        ).data

    @extend_schema_field(serializers.IntegerField(min_value=0))
    def get_item_count(self, obj):
        return sum(item.quantity for item in self.context["cart_pricing"]["items"])

    @extend_schema_field(serializers.DecimalField(max_digits=12, decimal_places=2))
    def get_subtotal(self, obj):
        return self.context["cart_pricing"]["subtotal"]

    @extend_schema_field(serializers.DecimalField(max_digits=14, decimal_places=2))
    def get_discount_total(self, obj):
        return self.context["cart_pricing"]["discount_total"]

    @extend_schema_field(serializers.CharField())
    def get_pricing_version(self, obj):
        return self.context["cart_pricing"]["pricing_version"]

    @extend_schema_field(serializers.DateTimeField(allow_null=True))
    def get_quote_expires_at(self, obj):
        return self.context["cart_pricing"]["quote_expires_at"]

    @extend_schema_field(serializers.DateTimeField())
    def get_server_time(self, obj):
        return self.context["cart_pricing"]["server_time"]

    @extend_schema_field(serializers.BooleanField())
    def get_review_required(self, obj):
        return self.context["cart_pricing"]["review_required"]

    @extend_schema_field(serializers.CharField())
    def get_channel(self, obj):
        return self.context["cart_pricing"]["channel"]


class OrderStatusHistorySerializer(serializers.ModelSerializer):
    class Meta:
        model = OrderStatusHistory
        fields = ("id", "from_status", "to_status", "note", "created_at")


class OrderItemSerializer(serializers.ModelSerializer):
    medicine_id = serializers.UUIDField(source="medicine.id", allow_null=True, read_only=True)
    pack = serializers.SerializerMethodField()

    @extend_schema_field(serializers.JSONField())
    def get_pack(self, obj):
        frozen = (obj.pricing_snapshot or {}).get("pack")
        if frozen:
            # Keep the receipt exactly as recorded. Only withdraw the display
            # permission for a retired illustration, never substitute today's pack.
            if retired_review_thumbnail(frozen.get("thumbnail_url")):
                return {**frozen, "thumbnail_url": None}
            return frozen
        # Older receipts have only these historical labels. Never substitute today's pack.
        return {
            "name_en": obj.medicine_name,
            "strength": obj.strength,
            "dosage_form": obj.dosage_form,
        }

    class Meta:
        model = OrderItem
        fields = (
            "id",
            "medicine_id",
            "medicine_name",
            "strength",
            "dosage_form",
            "quantity",
            "unit_price",
            "line_total",
            "pricing_snapshot",
            "pack",
        )


class OrderSerializer(serializers.ModelSerializer):
    items = OrderItemSerializer(many=True, read_only=True)
    status_history = OrderStatusHistorySerializer(many=True, read_only=True)
    product_count = serializers.SerializerMethodField()
    pack_count = serializers.SerializerMethodField()
    gross_subtotal = serializers.SerializerMethodField()

    def get_product_count(self, obj) -> int:
        return len(obj.items.all())

    def get_pack_count(self, obj) -> int:
        return sum(item.quantity for item in obj.items.all())

    def get_gross_subtotal(self, obj) -> str:
        return f"{Decimal(obj.subtotal) + Decimal(obj.discount_total):.2f}"

    prescription_id = serializers.UUIDField(
        source="prescription.id", allow_null=True, read_only=True
    )

    class Meta:
        model = Order
        fields = (
            "id",
            "order_number",
            "status",
            "payment_method",
            "payment_status",
            "currency_code",
            "subtotal",
            "delivery_fee",
            "discount_total",
            "grand_total",
            "product_count",
            "pack_count",
            "gross_subtotal",
            "delivery_address",
            "delivery_method",
            "transfer_instructions",
            "prescription_id",
            "prescription_status_snapshot",
            "prescription_expires_at_snapshot",
            "items",
            "status_history",
            "placed_at",
        )


class StaffOrderSerializer(OrderSerializer):
    branch_id = serializers.UUIDField(read_only=True)
    assigned_delivery = serializers.SerializerMethodField()

    courier_name = serializers.SerializerMethodField()

    def get_courier_name(self, obj) -> str:
        courier = getattr(getattr(obj, "delivery", None), "courier", None)
        return courier.get_full_name() if courier else ""

    def get_assigned_delivery(self, obj) -> bool:
        return hasattr(obj, "delivery")

    customer_id = serializers.UUIDField(source="customer.id", read_only=True)
    customer_email = serializers.EmailField(source="customer.email", read_only=True)
    customer_phone = serializers.CharField(source="customer.phone", allow_null=True, read_only=True)
    branch_name = serializers.CharField(source="branch.name", read_only=True)

    class Meta(OrderSerializer.Meta):
        fields = OrderSerializer.Meta.fields + (
            "assigned_delivery",
            "courier_name",
            "branch_id",
            "customer_id",
            "customer_email",
            "customer_phone",
            "branch_name",
        )


class CheckoutAddressSerializer(serializers.Serializer):
    delivery_method = serializers.ChoiceField(
        choices=Order.DeliveryMethod.choices, default="STANDARD"
    )
    payment_method = serializers.ChoiceField(
        choices=Order.PaymentMethod.choices, default="CASH_ON_DELIVERY"
    )

    address_id = serializers.PrimaryKeyRelatedField(
        source="address", queryset=CustomerAddress.objects.none()
    )
    channel = serializers.ChoiceField(choices=("mobile", "web"), required=False)

    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        request = self.context.get("request")
        if request and request.user.is_authenticated:
            self.fields["address_id"].queryset = request.user.addresses.all()

    def validate(self, attrs):
        # Resolve stale/invalid branch headers before any order mutation. The
        # active customer-owned Cart remains the fulfillment authority.
        request_pricing_context(self.context.get("request"))
        return attrs

    def checkout_channel(self, validated_data):
        return validated_data.get("channel") or request_channel(self.context.get("request"))


class CheckoutSerializer(CheckoutAddressSerializer):
    replay = serializers.BooleanField(default=False)

    pricing_version = serializers.CharField(required=False, allow_blank=False, max_length=64)
    checkout_version = serializers.CharField(required=False, allow_blank=False, max_length=64)

    def create(self, validated_data):
        return create_order(
            customer=self.context["request"].user,
            address=validated_data["address"],
            pricing_version=validated_data.get("pricing_version"),
            checkout_version=validated_data.get("checkout_version"),
            replay=validated_data["replay"],
            delivery_method=validated_data["delivery_method"],
            payment_method=validated_data["payment_method"],
            channel=self.checkout_channel(validated_data),
        )


class CheckoutQuoteSerializer(serializers.Serializer):
    payment_options = serializers.ListField(child=serializers.CharField())
    delivery_options = serializers.ListField(child=serializers.CharField())
    payment_method = serializers.CharField()
    delivery_method = serializers.CharField()

    address_id = serializers.UUIDField()
    pricing_version = serializers.CharField()
    checkout_version = serializers.CharField()
    currency_code = serializers.CharField()
    product_count = serializers.IntegerField()
    pack_count = serializers.IntegerField()
    gross_subtotal = serializers.DecimalField(max_digits=14, decimal_places=2)
    subtotal = serializers.DecimalField(max_digits=14, decimal_places=2)
    discount_total = serializers.DecimalField(max_digits=14, decimal_places=2)
    delivery_fee = serializers.DecimalField(max_digits=14, decimal_places=2)
    total = serializers.DecimalField(max_digits=14, decimal_places=2)


class ReorderedCartSerializer(serializers.Serializer):
    cart_id = serializers.UUIDField()


class ManualPaymentReceiptSerializer(serializers.Serializer):
    reference = serializers.CharField(max_length=120)
