"""Routes available only on the isolated review API."""

from django.urls import re_path

from catalog.review_photos import product_photo
from pharmacy.urls import urlpatterns as shared_patterns

urlpatterns = [
    *shared_patterns,
    re_path(
        r"^review-product-photos/(?P<revision>[0-9a-f]{64})\.webp$",
        product_photo,
        name="review-product-photo",
    ),
]
