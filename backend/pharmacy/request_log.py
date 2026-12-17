import json
import logging
import time
from uuid import uuid4

logger = logging.getLogger("darmalton.requests")


class RequestLogMiddleware:
    """Log a route name and timing; query strings, headers and bodies stay private."""

    def __init__(self, get_response):
        self.get_response = get_response

    def __call__(self, request):
        started = time.monotonic()
        request.request_id = uuid4().hex
        response = self.get_response(request)
        response["X-Request-ID"] = request.request_id
        match = getattr(request, "resolver_match", None)
        logger.info(
            json.dumps(
                {
                    "event": "http_request",
                    "id": request.request_id,
                    "route": match.view_name if match else None,
                    "method": request.method,
                    "status": response.status_code,
                    "duration_ms": round((time.monotonic() - started) * 1000),
                },
                separators=(",", ":"),
            )
        )
        return response
