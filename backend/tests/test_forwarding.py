from ipaddress import ip_network

from django.test import RequestFactory

from pharmacy.forwarding import TrustedForwardingMiddleware


def test_only_configured_ingress_can_supply_forwarding_metadata(settings):
    settings.TRUSTED_PROXY_NETWORKS = (ip_network("192.0.2.18/32"),)
    factory = RequestFactory()
    metadata = {
        "HTTP_X_FORWARDED_HOST": "shop.example.test",
        "HTTP_X_FORWARDED_PROTO": "https",
        "HTTP_X_FORWARDED_FOR": "198.51.100.21",
    }
    middleware = TrustedForwardingMiddleware(lambda req: req.META)
    direct = middleware(factory.get("/account/action", REMOTE_ADDR="198.51.100.21", **metadata))
    assert all(key not in direct for key in metadata)
    trusted = middleware(factory.get("/account/action", REMOTE_ADDR="192.0.2.18", **metadata))
    assert all(trusted[key] == value for key, value in metadata.items())


def test_loopback_probe_can_only_assert_scheme_on_public_health(settings):
    settings.TRUSTED_PROXY_NETWORKS = ()
    factory = RequestFactory()
    middleware = TrustedForwardingMiddleware(lambda req: req.META)
    for path, accepted in [("/api/v1/health/", True), ("/admin/", False)]:
        meta = middleware(
            factory.get(path, REMOTE_ADDR="127.0.0.1", HTTP_X_FORWARDED_PROTO="https")
        )
        assert ("HTTP_X_FORWARDED_PROTO" in meta) is accepted
