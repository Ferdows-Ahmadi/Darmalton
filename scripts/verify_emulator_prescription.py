"""Exercise private documents, support and Rx checkout over the isolated emulator API."""

from datetime import timedelta
from io import BytesIO
import os
from pathlib import Path
import secrets
import sys
from uuid import uuid4

from PIL import Image
import requests


def main():
    root = Path(__file__).resolve().parents[1]
    sys.path.insert(0, str(root / "backend"))
    os.environ["DJANGO_SETTINGS_MODULE"] = "pharmacy.emulator_settings"
    os.environ["DJANGO_USE_SQLITE"] = "true"
    import django

    django.setup()
    from django.conf import settings
    from django.utils import timezone
    from accounts.models import User
    from catalog.models import Medicine

    db = Path(settings.DATABASES["default"]["NAME"]).resolve()
    if db != (root / "tmp/stitch-review/catalogue-review.sqlite3").resolve():
        raise RuntimeError("Dedicated emulator database required.")
    pack = str(Medicine.objects.get(sku="REVIEW-ONLY-RX").pk)
    base = "http://127.0.0.1:8147/api/v1/"
    client = requests.Session()
    client.trust_env = False

    def http(method, path, token=None, expected=(200, 201), **kw):
        headers = {"Authorization": "Bearer " + token} if token else {}
        r = client.request(
            method,
            base + path,
            headers=headers,
            timeout=20,
            allow_redirects=False,
            **kw,
        )
        if r.status_code not in expected:
            raise RuntimeError(
                f"{method} {path.split('/')[0]} returned {r.status_code}, expected {expected}"
            )
        return r

    accounts = []

    def login(role):
        password = secrets.token_urlsafe(24)
        user = User.objects.create_user(
            f"qa-{uuid4().hex}@example.test",
            password=password,
            role=role,
            email_verified_at=timezone.now(),
        )
        accounts.append(user)
        return http(
            "POST", "auth/login/", json={"email": user.email, "password": password}
        ).json()["access"]

    try:
        owner, other, reviewer = (
            login(role)
            for role in (User.Role.CUSTOMER, User.Role.CUSTOMER, User.Role.PHARMACIST)
        )

        def post(path, data, token=owner, **kw):
            return http("POST", path, token, json=data, **kw)

        line = {"medicine_id": pack, "quantity": 1}
        post("cart/items/", line, expected=(400, 409))
        buffer = BytesIO()
        Image.new("RGB", (160, 90), "white").save(buffer, "PNG")
        blob = buffer.getvalue()
        doc = {"document": ("qa-only.png", blob, "image/png")}
        rx = http(
            "POST",
            "prescriptions/",
            owner,
            files=doc,
            data={"customer_note": "Emulator verification"},
        ).json()["id"]
        file = f"prescriptions/{rx}/file/"
        original = http("GET", file, owner)
        assert (
            original.content == blob and "no-store" in original.headers["Cache-Control"]
        )
        http("GET", file, other, expected=(404,))
        line["prescription_id"] = rx
        post("cart/items/", line, expected=(400, 409))
        prefix = f"staff/prescriptions/{rx}/"
        post(prefix + "start-review/", {}, reviewer)
        grant = {
            "expires_at": (timezone.now() + timedelta(days=1)).isoformat(),
            "authorized_items": [{"medicine_id": pack, "max_quantity": 1}],
        }
        post(prefix + "approve/", grant, reviewer)
        post("cart/items/", line)
        address = post(
            "addresses/",
            {
                "label": "Home",
                "recipient_name": "Test customer",
                "recipient_phone": "+93700000001",
                "country_code": "AF",
                "province": "Kabul",
                "city": "Kabul",
                "street_address": "Emulator fixture street",
                "is_default": True,
            },
        ).json()
        quote = post("orders/quote/", {"address_id": address["id"]}).json()
        payload = {
            "address_id": address["id"],
            "pricing_version": quote["pricing_version"],
            "checkout_version": quote["checkout_version"],
            "replay": True,
        }
        order = post("orders/", payload).json()
        assert post("orders/", payload).json()["id"] == order["id"]
        http("GET", f"orders/{order['id']}/", other, expected=(404,))
        post("cart/items/", line, expected=(400, 409))
        print(
            "PASS: pending grant blocked, file ownership checked, staff approved one exact pack, checkout replay returned the same order, spent grant rejected."
        )
        thread_path = "support/conversations/"
        thread = http(
            "POST",
            thread_path,
            owner,
            files=doc,
            data={
                "client_id": str(uuid4()),
                "topic": "prescription",
                "body": "Test attachment",
            },
        ).json()["id"]
        thread_path += thread + "/"
        messages = http("GET", thread_path + "messages/", owner).json()["results"]
        attachment = thread_path + "attachments/" + messages[0]["id"] + "/"
        response = http("GET", attachment, owner)
        assert (
            response.content == blob and "no-store" in response.headers["Cache-Control"]
        )
        http("GET", attachment, other, expected=(404,))
        reply = {"body": "Test staff response", "client_id": str(uuid4())}
        for _ in range(2):
            post("staff/" + thread_path + "messages/", reply, reviewer)
        assert http("GET", thread_path + "messages/", owner).json()["count"] == 2
        notifications = http("GET", "notifications/?topic=support", owner).json()[
            "results"
        ]
        assert sum(n["support_id"] == thread for n in notifications) == 1
        print(
            "PASS: owner-only support attachment, persisted staff reply, retry deduplication, inbox link."
        )
    finally:
        User.objects.filter(pk__in=[u.pk for u in accounts]).update(is_active=False)
        client.close()


if __name__ == "__main__":
    main()
