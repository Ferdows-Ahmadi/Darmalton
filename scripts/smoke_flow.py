import json
import os
import secrets
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "backend"))
os.environ.setdefault("DJANGO_SETTINGS_MODULE", "pharmacy.settings")
os.environ.setdefault("DJANGO_USE_SQLITE", "true")

import django  # noqa: E402

django.setup()

from accounts.models import User  # noqa: E402
from commerce.models import Order  # noqa: E402
from commerce.services import transition_order_status  # noqa: E402

BASE = os.getenv("SMOKE_API_BASE", "http://127.0.0.1:8000/api/v1")


def request(path, method="GET", data=None, token=None):
    body = json.dumps(data).encode() if data is not None else None
    headers = {"Accept": "application/json"}
    if body:
        headers["Content-Type"] = "application/json"
    if token:
        headers["Authorization"] = f"Bearer {token}"
    req = urllib.request.Request(
        f"{BASE}/{path.lstrip('/')}", data=body, method=method, headers=headers
    )
    try:
        with urllib.request.urlopen(req, timeout=20) as response:
            return json.loads(response.read() or b"{}")
    except urllib.error.HTTPError as error:
        raise RuntimeError(f"{method} {path} failed with HTTP {error.code}") from error


def main():
    suffix = str(int(time.time()))
    email = f"smoke-{suffix}@example.test"
    password = secrets.token_urlsafe(24) + "9!"
    if urlsplit(BASE).hostname not in {"localhost", "127.0.0.1", "::1"}:
        raise RuntimeError("The local smoke test accepts only a loopback API origin.")
    if (
        os.getenv("DJANGO_EMAIL_BACKEND")
        != "django.core.mail.backends.filebased.EmailBackend"
    ):
        raise RuntimeError("Use the isolated file-mail backend for smoke testing.")
    registered = request(
        "auth/register/",
        "POST",
        {
            "email": email,
            "password": password,
            "first_name": "Smoke",
            "last_name": "Customer",
        },
    )
    if registered.get("verification_required"):
        # This harness is only for isolated fixtures. Never bypass verification
        # or inspect a real mailbox or send an external message.
        from email import policy
        from email.parser import BytesParser
        from urllib.parse import parse_qs

        folder = os.getenv("DJANGO_EMAIL_FILE_PATH")
        if (
            not folder
            or os.getenv("DJANGO_EMAIL_BACKEND")
            != "django.core.mail.backends.filebased.EmailBackend"
        ):
            raise RuntimeError(
                "Smoke registration requires a private local file-mail backend."
            )
        for mail in Path(folder).glob("*.log"):
            msg = BytesParser(policy=policy.default).parsebytes(mail.read_bytes())
            if msg.get("To") != email:
                continue
            body = msg.get_body(preferencelist=("plain",)).get_content()
            link = next(
                line
                for line in body.splitlines()
                if line.startswith(("http://", "https://"))
            )
            action = {k: v[0] for k, v in parse_qs(urlsplit(link).fragment).items()}
            request("auth/email/confirm/", "POST", action)
            break
        token = request("auth/login/", "POST", {"email": email, "password": password})[
            "access"
        ]
    else:
        token = registered["access"]
    if exact := os.getenv("SMOKE_MEDICINE_ID"):
        from uuid import UUID

        medicine = request(f"medicines/{UUID(exact)}/")
    else:
        medicines = request("medicines/?search=Paracetamol")
        medicine = next(
            m
            for m in medicines["results"]
            if m["in_stock"] and m["dispensing_status"] == "non_prescription"
        )

    request(
        "cart/items/", "POST", {"medicine_id": medicine["id"], "quantity": 1}, token
    )
    address = request(
        "addresses/",
        "POST",
        {
            "label": "Home",
            "recipient_name": "Smoke Customer",
            "recipient_phone": "+93-700-000-001",
            "country_code": "AF",
            "province": "Kabul",
            "city": "Kabul",
            "district": "",
            "street_address": "Smoke Test Street",
            "landmark": "",
            "is_default": True,
        },
        token,
    )
    quote = request("orders/quote/", "POST", {"address_id": address["id"]}, token)
    order_payload = request(
        "orders/",
        "POST",
        {
            "address_id": address["id"],
            "pricing_version": quote["pricing_version"],
            "checkout_version": quote["checkout_version"],
        },
        token,
    )
    assert order_payload["grand_total"] == quote["total"]
    order = Order.objects.get(pk=order_payload["id"])
    admin = User.objects.get(email=os.getenv("DEMO_ADMIN_EMAIL", "admin@example.test"))
    transition_order_status(
        order=order,
        new_status=Order.Status.CONFIRMED,
        actor=admin,
        note="Integrated smoke test",
    )
    refreshed = request(f"orders/{order.id}/", token=token)
    assert refreshed["status"] == "CONFIRMED"
    assert refreshed["status_history"][-1]["to_status"] == "CONFIRMED"
    print(
        json.dumps(
            {
                "registration": "pass",
                "catalogue": "pass",
                "cart": "pass",
                "address": "pass",
                "checkout": "pass",
                "admin_transition": "pass",
                "customer_status_refresh": "pass",
                "order_number": refreshed["order_number"],
            },
            indent=2,
        )
    )


if __name__ == "__main__":
    main()
