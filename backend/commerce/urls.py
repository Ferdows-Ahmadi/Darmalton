from django.urls import include, path
from rest_framework.routers import DefaultRouter

from .views import (
    AddressViewSet,
    CartDraftView,
    CartItemCreateView,
    CartItemDetailView,
    CartView,
    OrderViewSet,
    StaffOrderViewSet,
)

router = DefaultRouter()
router.register("addresses", AddressViewSet, basename="address")
router.register("orders", OrderViewSet, basename="order")
router.register("staff/orders", StaffOrderViewSet, basename="staff-order")

urlpatterns = [
    path("cart/", CartView.as_view(), name="cart"),
    path("cart/draft/", CartDraftView.as_view(), name="cart-draft"),
    path("cart/items/", CartItemCreateView.as_view(), name="cart-item-create"),
    path("cart/items/<uuid:pk>/", CartItemDetailView.as_view(), name="cart-item-detail"),
    path("", include(router.urls)),
]
