from decimal import Decimal

import pytest
from rest_framework.exceptions import ValidationError

from commerce.checkout import delivery_quote
from commerce.models import CustomerAddress

pytestmark = pytest.mark.django_db


def test_pin_requires_only_name_and_pair(authenticated_client, user, settings):
    path = "/api/v1/addresses/"
    pin = {"recipient_name": "Example", "latitude": "34.511123", "longitude": "69.102345"}
    response = authenticated_client.post(path, pin, format="json")
    assert response.status_code == 201, response.data
    saved = CustomerAddress.objects.get(pk=response.data["id"], user=user)
    assert saved.latitude == Decimal(pin["latitude"]) and saved.longitude == Decimal(
        pin["longitude"]
    )
    assert (
        not saved.street_address and not saved.city and saved.recipient_phone == (user.phone or "")
    )
    for data in (
        {"recipient_name": "Example"},
        {**pin, "longitude": None},
        {**pin, "latitude": "91"},
        {**pin, "recipient_name": ""},
    ):
        assert authenticated_client.post(path, data, format="json").status_code == 400
    assert (
        authenticated_client.patch(
            f"{path}{saved.pk}/", {"latitude": None}, format="json"
        ).status_code
        == 400
    )
    params = dict(
        address=saved,
        snapshot={},
        prices=dict(subtotal="5", discount_total="0", pricing_version="a", items=[]),
    )
    settings.DELIVERY_PIN_ZONES = "35,69,36,70"
    with pytest.raises(ValidationError):
        delivery_quote(**params)
    settings.DELIVERY_PIN_ZONES = "34,69,35,70"
    assert delivery_quote(**params)["delivery_options"] == ["STANDARD"]
