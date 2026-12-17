from ipaddress import ip_address

from django.conf import settings


class TrustedForwardingMiddleware:
    """Accept scheme and forwarded host assertions only from configured ingress peers."""

    def __init__(self, get_response):
        self.get_response = get_response

    def __call__(self, request):
        try:
            peer = ip_address(request.META.get("REMOTE_ADDR", ""))
            trusted = any(peer in network for network in settings.TRUSTED_PROXY_NETWORKS)
            # The in-container probe reaches this endpoint over loopback.
            probe = peer.is_loopback and request.path == "/api/v1/health/"
        except ValueError:
            trusted, probe = False, False
        if not trusted:
            request.META.pop("HTTP_X_FORWARDED_HOST", None)
            request.META.pop("HTTP_X_FORWARDED_FOR", None)
            if not probe:
                request.META.pop("HTTP_X_FORWARDED_PROTO", None)
        return self.get_response(request)
