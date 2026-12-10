"""Create two isolated emulator orders with actual cancellation and refund histories."""

import json
import os
import secrets
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "backend"))
os.environ["DJANGO_SETTINGS_MODULE"] = "pharmacy.emulator_settings"
os.environ["DJANGO_USE_SQLITE"] = "true"

import django  # noqa: E402

django.setup()


def main():
    from django.conf import settings
    from django.contrib.auth.models import Permission
    from django.db import connection, transaction
    from django.utils import timezone
    from rest_framework.test import APIClient

    from accounts.models import User
    from catalog.models import InventoryBatch, Medicine
    from commerce.models import Order
    from commerce.services import transition_order_status

    expected = ROOT / "tmp/stitch-review/catalogue-review.sqlite3"
    if (
        settings.PRODUCTION
        or connection.vendor != "sqlite"
        or Path(connection.settings_dict["NAME"]).resolve() != expected.resolve()
        or settings.SETTINGS_MODULE != "pharmacy.emulator_settings"
    ):
        raise RuntimeError("Requires the isolated emulator review database")
    fixture = expected.parent / "returns-journey.json"
    if fixture.exists():
        print("Isolated returns fixture already prepared")
        return
    if not (expected.parent / "journey.json").is_file():
        raise RuntimeError("Prepare the main emulator journey first")
    with transaction.atomic():
        staff = User.objects.create_user(
            email="refund-review-cashier@example.test",
            role=User.Role.STAFF,
            password=None,
        )
        staff.user_permissions.add(
            Permission.objects.get(
                content_type__app_label="commerce", codename="change_order"
            )
        )
        otc = Medicine.objects.get(sku="REVIEW-ONLY-OTC", prescription_required=False)
        stock = list(
            InventoryBatch.objects.filter(medicine=otc)
            .order_by("pk")
            .values_list("available_quantity", flat=True)
        )
        pwd = secrets.token_urlsafe(25) + "9!"
        customer = User.objects.create_user(
            "returns-journey@example.test",
            first_name="مریم",
            password=pwd,
            email_verified_at=timezone.now(),
        )
        customer_api, staff_api = APIClient(), APIClient()
        customer_api.force_authenticate(user=customer)
        staff_api.force_authenticate(user=staff)

        def post(client, path, payload):
            response = client.post("/api/v1/" + path, payload, format="json")
            if response.status_code not in {200, 201, 204}:
                raise RuntimeError(
                    f"Isolated fixture {path.split('/')[0]} operation returned {response.status_code}"
                )
            return response.data

        address = post(
            customer_api,
            "addresses/",
            dict(
                label="منزل",
                recipient_name="مریم",
                recipient_phone="+93700000009",
                province="Kabul",
                city="Kabul",
                street_address="Review street 15",
                country_code="AF",
                is_default=True,
            ),
        )

        def place():
            post(
                customer_api, "cart/items/", {"medicine_id": str(otc.id), "quantity": 1}
            )
            info = {
                "address_id": address["id"],
                "channel": "mobile",
                "payment_method": "CASH_ON_DELIVERY",
                "delivery_method": "STANDARD",
            }
            quote = post(customer_api, "orders/quote/", info)
            result = post(
                customer_api,
                "orders/",
                {
                    **info,
                    "replay": True,
                    "checkout_version": quote["checkout_version"],
                    "pricing_version": quote["pricing_version"],
                },
            )
            return Order.objects.get(pk=result["id"], customer=customer)

        cancelled = place()
        cancel_result = post(customer_api, f"orders/{cancelled.pk}/cancel/", {})
        if cancel_result["status"] != "CANCELLED":
            raise RuntimeError("Local cancellation failed")
        delivered = place()
        for stage in (
            "CONFIRMED",
            "PREPARING",
            "READY_FOR_DELIVERY",
            "OUT_FOR_DELIVERY",
            "DELIVERED",
        ):
            delivered = transition_order_status(
                order=delivered,
                new_status=stage,
                actor=staff,
                note="Isolated emulator fixture",
            )
        collection = post(
            staff_api,
            f"staff/orders/{delivered.pk}/confirm-cash/",
            {"reference": "EMULATOR-CASH-" + str(delivered.pk)},
        )
        if collection["payment_status"] != "PAID":
            raise RuntimeError("Local manual collection failed")
        new = post(
            customer_api,
            "returns/",
            {
                "order_id": str(delivered.id),
                "reason": "دیگر به این بسته نیاز ندارم.",
                "items": [
                    {"order_item_id": str(delivered.items.get().pk), "quantity": 1}
                ],
            },
        )
        base = f"operations/returns/{new['id']}/"
        item_id = new["items"][0]["id"]
        post(
            staff_api,
            base + "approve/",
            {"items": [{"return_item_id": item_id, "quantity_approved": 1}]},
        )
        post(
            staff_api,
            base + "receive/",
            {"items": [{"return_item_id": item_id, "quantity_received": 1}]},
        )
        post(
            staff_api,
            base + "verify/",
            {
                "items": [
                    {
                        "return_item_id": item_id,
                        "condition": "UNOPENED",
                        "restock_eligible": True,
                    }
                ]
            },
        )
        refund = post(
            staff_api,
            base + "complete-refund/",
            {
                "reference": "EMULATOR-REFUND-" + str(delivered.pk),
                "note": "Synthetic local reconciliation only",
            },
        )
        assert refund["status"] == "REFUNDED" and refund["refund_status"] == "COMPLETED"
        cancelled.refresh_from_db()
        assert (
            cancelled.payment_status == "UNPAID"
            and not cancelled.return_requests.exists()
        )
        assert stock == list(
            InventoryBatch.objects.filter(medicine=otc)
            .order_by("pk")
            .values_list("available_quantity", flat=True)
        )
        values = dict(
            email=customer.email,
            password=pwd,
            cancelledOrderId=str(cancelled.id),
            refundedOrderId=str(delivered.id),
            returnId=str(new["id"]),
            cancelledRoute=f"/orders/{cancelled.id}",
            refundRoute=f"/orders/{delivered.id}/returns",
        )
        transaction.on_commit(
            lambda: fixture.write_text(json.dumps(values), encoding="utf8")
        )
    print("Created isolated cancelled and manually refunded orders")


if __name__ == "__main__":
    main()
