import json
import logging

import pytest
from django.test import RequestFactory
from django.urls import reverse

from pharmacy.request_log import RequestLogMiddleware


@pytest.mark.django_db
def test_request_log_uses_route_and_omits_sensitive_request_values(api_client, caplog):
    from django.http import HttpResponse
    from django.urls import resolve

    path = reverse("health")
    request = RequestFactory().get(path, {"email": "private@example.invalid"})
    request.resolver_match = resolve(path)
    with caplog.at_level(logging.INFO, logger="darmalton.requests"):
        response = RequestLogMiddleware(lambda req: HttpResponse())(request)
    event = json.loads(caplog.records[-1].message)
    assert event["route"] == "health"
    assert event["id"] == response["X-Request-ID"]
    assert "private@" not in caplog.records[-1].message
