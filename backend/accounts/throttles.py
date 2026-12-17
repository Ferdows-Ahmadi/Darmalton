"""Shared capped counters. A bucket is updated atomically on PostgreSQL and SQLite."""

import hashlib
import hmac
import ipaddress
import time

from django.conf import settings
from django.db import connection
from rest_framework.exceptions import Throttled
from rest_framework.throttling import BaseThrottle, SimpleRateThrottle

from .security_models import RateBucket


def client_address(request):
    peer = request.META.get("REMOTE_ADDR", "")
    try:
        address = ipaddress.ip_address(peer)
        networks = settings.TRUSTED_PROXY_NETWORKS
        if any(address in net for net in networks):
            chain = request.META.get("HTTP_X_FORWARDED_FOR", "").split(",")
            if len(chain) <= 16:
                for hop in reversed(chain):
                    if not hop.strip() or not any(address in net for net in networks):
                        break
                    address = ipaddress.ip_address(hop.strip())
        return address
    except ValueError:
        return None


def digest(scope, value):
    return hmac.new(
        settings.SECRET_KEY.encode(), f"{scope}:{value}".encode(), hashlib.sha256
    ).hexdigest()


def consume(scope, identity, limit, seconds):
    key = digest(scope, identity)
    now = int(time.time())
    table = connection.ops.quote_name(RateBucket._meta.db_table)
    with connection.cursor() as cursor:
        cursor.execute(
            f"""INSERT INTO {table} (key, expires, hits) VALUES (%s, %s, 1)
                ON CONFLICT (key) DO UPDATE SET
                    hits = CASE WHEN {table}.expires <= %s THEN 1 ELSE {table}.hits + 1 END,
                    expires = CASE WHEN {table}.expires <= %s
                            THEN excluded.expires ELSE {table}.expires END
                WHERE {table}.expires <= %s OR {table}.hits < %s
                RETURNING hits""",
            [key, now + seconds, now, now, now, limit],
        )
        if cursor.fetchone() is None:
            cursor.execute(f"SELECT expires FROM {table} WHERE key=%s", [key])
            row = cursor.fetchone()
            raise Throttled(wait=max(1, row[0] - now) if row else 1)


class IdentityThrottle(BaseThrottle):
    def allow_request(self, request, view):
        scope = getattr(view, "security_scope", view.__class__.__name__)
        address = str(client_address(request) or "unknown")
        limit = 120 if scope == "refresh" else 60
        consume(scope + ":network", address, limit, 300)
        if scope in ("login", "register", "email_request", "mfa_enroll"):
            email = request.data.get("email", "") if hasattr(request.data, "get") else ""
            if isinstance(email, str) and 0 < len(email) <= 254:
                consume(scope + ":identity", email.strip().casefold(), 12, 300)
        return True


class SharedThrottle(BaseThrottle):
    def allow_request(self, request, view):
        if getattr(view, "security_healthcheck", False):
            return True
        user = request.user
        scope = "user" if user and user.is_authenticated else "anon"
        identity = str(user.pk if scope == "user" else client_address(request) or "unknown")
        rate = settings.REST_FRAMEWORK["DEFAULT_THROTTLE_RATES"][scope]
        limit, seconds = SimpleRateThrottle.parse_rate(None, rate)
        consume("api:" + scope, identity, limit, seconds)
        return True


class UploadThrottle(BaseThrottle):
    def allow_request(self, request, view):
        if request.method in ("POST", "PUT", "PATCH") and request.content_type.startswith(
            "multipart/"
        ):
            if request.user and request.user.is_authenticated:
                consume("upload:user", str(request.user.pk), 20, 600)
            else:
                consume("upload:network", str(client_address(request) or "unknown"), 20, 600)
        if settings.PRODUCTION:
            SharedThrottle().allow_request(request, view)
        return True
