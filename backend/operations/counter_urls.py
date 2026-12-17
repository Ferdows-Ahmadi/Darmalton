from django.urls import path

from . import counter_views as views

urlpatterns = [
    path("context/", views.Context.as_view(), name="counter-context"),
    path("products/", views.Products.as_view(), name="counter-products"),
    path("customers/", views.Customers.as_view(), name="counter-customers"),
    path("purchase/", views.Purchase.as_view(), name="counter-purchase"),
    path("sale/", views.Sale.as_view(), name="counter-sale"),
    path("refund/", views.Refund.as_view(), name="counter-refund"),
    path("complete/", views.Complete.as_view(), name="counter-complete"),
    path("history/", views.History.as_view(), name="counter-history"),
    path("receipt/<uuid:pk>/", views.Receipt.as_view(), name="counter-receipt"),
    path("offers/", views.Offers.as_view(), name="counter-offers"),
]
