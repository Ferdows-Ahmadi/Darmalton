from django.db import transaction
from django.shortcuts import get_object_or_404
from drf_spectacular.utils import extend_schema
from rest_framework import filters, generics, mixins, response, status, viewsets
from rest_framework.decorators import action

from catalog.pricing import request_pricing_context
from operations.permissions import IsOperationsStaff

from .models import Cart, CartItem, CustomerAddress, Order
from .pricing import remember_initial_cart_quotes
from .serializers import (
    AddressSerializer,
    CartItemSerializer,
    CartSerializer,
    CheckoutAddressSerializer,
    CheckoutQuoteSerializer,
    CheckoutSerializer,
    OrderSerializer,
    OrderStatusHistorySerializer,
    StaffOrderSerializer,
)
from .services import create_order, get_or_create_cart, transition_order_status


class CartView(generics.GenericAPIView):
    serializer_class = CartSerializer

    def get(self, request):
        request_pricing_context(request)
        cart = get_or_create_cart(request.user)
        _, channel = request_pricing_context(request)
        prices = remember_initial_cart_quotes(cart, channel=channel)
        return response.Response(
            CartSerializer(
                cart,
                context={"request": request, "channel": channel, "cart_pricing": prices},
            ).data
        )


class CartItemCreateView(generics.GenericAPIView):
    serializer_class = CartItemSerializer

    def post(self, request):
        request_pricing_context(request)
        get_or_create_cart(request.user)
        return self.add_item(request)

    @transaction.atomic
    def add_item(self, request):
        cart = get_or_create_cart(request.user, lock=True)
        # A first request may create a Cart; revalidate against that authority
        # before creating/updating any line or recording its initial quote.
        _, channel = request_pricing_context(request)
        existing = cart.items.filter(medicine_id=request.data.get("medicine_id")).first()
        payload = request.data.copy()
        if existing:
            try:
                payload["quantity"] = existing.quantity + int(request.data.get("quantity", 0))
            except (TypeError, ValueError):
                payload["quantity"] = request.data.get("quantity")
        serializer = CartItemSerializer(
            existing,
            data=payload,
            context={"request": request, "cart": cart, "channel": channel},
        )
        serializer.is_valid(raise_exception=True)
        if existing:
            item = serializer.save()
        else:
            item = serializer.save(cart=cart)
        return response.Response(
            CartItemSerializer(item, context={"request": request, "channel": channel}).data,
            status=status.HTTP_200_OK if existing else status.HTTP_201_CREATED,
        )


class CartItemDetailView(generics.GenericAPIView):
    serializer_class = CartItemSerializer

    def get_object(self, request, pk):
        cart = get_object_or_404(
            Cart.objects.select_for_update(of=("self",)),
            customer=request.user,
            status=Cart.Status.ACTIVE,
            items__pk=pk,
        )
        return get_object_or_404(
            CartItem.objects.select_related("cart", "medicine", "prescription"),
            pk=pk,
            cart=cart,
        )

    @transaction.atomic
    def patch(self, request, pk):
        item = self.get_object(request, pk)
        _, channel = request_pricing_context(request)
        serializer = CartItemSerializer(
            item,
            data=request.data,
            partial=True,
            context={"request": request, "cart": item.cart, "channel": channel},
        )
        serializer.is_valid(raise_exception=True)
        item = serializer.save()
        return response.Response(
            CartItemSerializer(item, context={"request": request, "channel": channel}).data
        )

    @transaction.atomic
    def delete(self, request, pk):
        self.get_object(request, pk).delete()
        return response.Response(status=status.HTTP_204_NO_CONTENT)


class AddressViewSet(viewsets.ModelViewSet):
    serializer_class = AddressSerializer
    queryset = CustomerAddress.objects.none()

    def get_queryset(self):
        return CustomerAddress.objects.filter(user=self.request.user)

    def perform_destroy(self, instance):
        with transaction.atomic():
            user = instance.user
            was_default = instance.is_default
            instance.delete()
            if was_default:
                replacement = user.addresses.order_by("-created_at").first()
                if replacement is not None:
                    replacement.is_default = True
                    replacement.save(update_fields=("is_default", "updated_at"))


class OrderViewSet(
    mixins.CreateModelMixin,
    mixins.ListModelMixin,
    mixins.RetrieveModelMixin,
    viewsets.GenericViewSet,
):
    serializer_class = OrderSerializer
    queryset = Order.objects.none()

    def get_queryset(self):
        return (
            Order.objects.filter(customer=self.request.user)
            .select_related("branch", "prescription")
            .prefetch_related("items", "status_history")
        )

    @extend_schema(request=CheckoutAddressSerializer, responses={200: CheckoutQuoteSerializer})
    @action(detail=False, methods=["post"], serializer_class=CheckoutAddressSerializer)
    def quote(self, request):
        form = self.get_serializer(data=request.data)
        form.is_valid(raise_exception=True)
        return response.Response(
            create_order(
                customer=request.user,
                address=form.validated_data["address"],
                channel=form.checkout_channel(form.validated_data),
                preview=True,
            )
        )

    @extend_schema(request=CheckoutSerializer, responses={201: OrderSerializer})
    def create(self, request, *args, **kwargs):
        input_serializer = CheckoutSerializer(data=request.data, context={"request": request})
        input_serializer.is_valid(raise_exception=True)
        order = input_serializer.save()
        return response.Response(
            OrderSerializer(order, context={"request": request}).data,
            status=status.HTTP_201_CREATED,
        )

    @action(detail=True, methods=["get"], url_path="status-history")
    def status_history(self, request, pk=None):
        order = self.get_object()
        return response.Response(
            OrderStatusHistorySerializer(order.status_history.all(), many=True).data
        )

    @action(detail=True, methods=["post"])
    def cancel(self, request, pk=None):
        from .services import cancel_pending_order

        order = cancel_pending_order(order_id=self.get_object().pk, customer=request.user)
        return response.Response(self.get_serializer(order).data)


class StaffOrderViewSet(
    mixins.ListModelMixin,
    mixins.RetrieveModelMixin,
    viewsets.GenericViewSet,
):
    permission_classes = (IsOperationsStaff,)
    serializer_class = StaffOrderSerializer
    queryset = Order.objects.all()
    filter_backends = (filters.SearchFilter, filters.OrderingFilter)
    search_fields = (
        "order_number",
        "customer__email",
        "customer__phone",
        "delivery_address",
    )
    ordering_fields = ("placed_at", "grand_total", "updated_at")
    ordering = ("-placed_at",)

    def get_queryset(self):
        queryset = (
            super()
            .get_queryset()
            .select_related("customer", "branch", "prescription")
            .prefetch_related("items", "status_history")
        )
        for field in ("status", "payment_status", "branch"):
            value = self.request.query_params.get(field)
            if value:
                queryset = queryset.filter(**{field: value})
        return queryset

    @action(detail=True, methods=("post",))
    def transition(self, request, pk=None):
        new_status = str(request.data.get("status", "")).strip().upper()
        if new_status not in Order.Status.values:
            return response.Response(
                {"status": ["Choose a valid order status."]},
                status=status.HTTP_400_BAD_REQUEST,
            )
        order = transition_order_status(
            order=self.get_object(),
            new_status=new_status,
            actor=request.user,
            note=str(request.data.get("note", "")).strip(),
        )
        return response.Response(self.get_serializer(order).data)
