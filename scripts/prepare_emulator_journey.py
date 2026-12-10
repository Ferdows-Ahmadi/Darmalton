"""Create optional synthetic review journeys in the isolated emulator database.

The private sign-in and fixture identifiers are written under the ignored tmp directory.
"""

# The Django model imports below require settings to be initialized first.
# ruff: noqa: E402
import os
import sys
import json
import secrets
import uuid
import io
from pathlib import Path
from datetime import timedelta
from decimal import Decimal

root = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(root / "backend"))
os.environ["DJANGO_SETTINGS_MODULE"] = "pharmacy.emulator_settings"
os.environ["DJANGO_USE_SQLITE"] = "true"
import django

django.setup()
from django.conf import settings
from django.utils import timezone
from django.core.files.uploadedfile import SimpleUploadedFile
from django.core.management import call_command
from django.db import transaction
from rest_framework.test import APIClient
from accounts.models import User, Favorite
from catalog.models import (
    Medicine,
    InventoryBatch,
    Category,
    DosageForm,
    PharmacyBranch,
)
from prescriptions.models import Notification
from care.services import start_conversation, record_message
from commerce.models import Order
from commerce.services import transition_order_status
from PIL import Image, ImageDraw


def main():
    config = settings.REVIEW_ROOT / "journey.json"
    if (
        Path(settings.DATABASES["default"]["NAME"]).resolve()
        != (root / "tmp/stitch-review/catalogue-review.sqlite3").resolve()
        or settings.SETTINGS_MODULE != "pharmacy.emulator_settings"
    ):
        raise RuntimeError(
            "Fixtures may only be created in the dedicated emulator review database"
        )
    if (
        not Medicine.objects.exists()
        or not User.objects.filter(email="admin@example.test").exists()
    ):
        raise RuntimeError("Run prepare_emulator_review.py first")
    if config.exists():
        print("Fixture already prepared")
        return
    call_command("migrate", verbosity=0)
    with transaction.atomic():
        pwd = secrets.token_urlsafe(22) + "8!"
        u = User.objects.create_user(
            "journey@example.test",
            password=pwd,
            first_name="آرمان",
            email_verified_at=timezone.now(),
        )
        empty = User.objects.create_user(
            "fresh@example.test", password=pwd, email_verified_at=timezone.now()
        )
        staff = User.objects.get(email="admin@example.test")
        c = APIClient()
        c.force_authenticate(user=u)

        def request(path, method="get", data=None, form="json"):
            f = getattr(c, method)
            res = (
                f("/api/v1/" + path, data, format=form)
                if data is not None
                else f("/api/v1/" + path)
            )
            if res.status_code >= 300:
                raise RuntimeError(
                    f"Isolated fixture endpoint returned HTTP {res.status_code}"
                )
            return res.data

        branch = PharmacyBranch.objects.filter(status="ACTIVE").first()

        def pack(tag, rx):
            item = Medicine.objects.create(
                sku="REVIEW-ONLY-" + tag,
                brand_name="Z " + ("Document review pack" if rx else "Cotton pads"),
                brand_name_dari=("بسته بررسی نسخه" if rx else "پنبه بهداشتی"),
                dosage_form=DosageForm.objects.first(),
                category=Category.objects.first(),
                prescription_required=rx,
                pack_size="1 pack",
            )
            InventoryBatch.objects.create(
                medicine=item,
                branch=branch,
                batch_number="REVIEW-" + tag,
                expiry_date=timezone.localdate() + timedelta(days=200),
                available_quantity=20,
                purchase_price=Decimal(30),
                selling_price=Decimal(45),
            )
            return item

        otc = pack("OTC", False)
        rxsku = pack("RX", True)
        addr = request(
            "addresses/",
            "post",
            dict(
                label="منزل",
                recipient_name="آرمان",
                recipient_phone="+93700000008",
                country_code="AF",
                province="Kabul",
                city="Kabul",
                district="",
                street_address="Review street 12",
                landmark="",
                is_default=True,
            ),
        )

        def cart():
            return request(
                "cart/items/", "post", {"medicine_id": str(otc.pk), "quantity": 1}
            )

        cart()
        q = request("orders/quote/", "post", {"address_id": addr["id"]})
        o = request(
            "orders/",
            "post",
            {
                "address_id": addr["id"],
                "pricing_version": q["pricing_version"],
                "checkout_version": q["checkout_version"],
            },
        )
        transition_order_status(
            order=Order.objects.get(pk=o["id"]),
            new_status="CONFIRMED",
            actor=staff,
            note="Reviewed",
        )
        cart()

        def upload():
            im = Image.new("RGB", (720, 540), "#fffdf7")
            d = ImageDraw.Draw(im)
            d.rectangle((30, 30, 690, 510), outline="#a84629", width=3)
            d.text((55, 65), "Document for emulator verification", fill="#181715")
            d.line((55, 115, 635, 115), fill="#ccc2ae", width=3)
            buf = io.BytesIO()
            im.save(buf, format="PNG")
            return request(
                "prescriptions/",
                "post",
                {
                    "document": SimpleUploadedFile(
                        "review-document.png", buf.getvalue(), "image/png"
                    )
                },
                "multipart",
            )

        pending = upload()
        approved = upload()
        c.force_authenticate(user=staff)
        request(f"staff/prescriptions/{approved['id']}/start-review/", "post", {})
        request(
            f"staff/prescriptions/{approved['id']}/approve/",
            "post",
            {
                "expires_at": (timezone.now() + timedelta(days=21)).isoformat(),
                "authorized_items": [{"medicine_id": str(rxsku.pk), "max_quantity": 2}],
            },
        )
        product = (
            Medicine.objects.filter(status="ACTIVE")
            .exclude(pk__in=[otc.pk, rxsku.pk])
            .first()
        )
        if product:
            Favorite.objects.create(user=u, medicine=product)
        conv = start_conversation(
            customer=u,
            topic="order",
            client_id=uuid.uuid4(),
            body="زمان تحویل سفارش را از کجا ببینم؟",
        )
        record_message(
            conversation=conv,
            actor=staff,
            client_id=uuid.uuid4(),
            staff=True,
            body="جزئیات ثبت‌شده در بخش سفارش‌ها نمایش داده می‌شود.",
        )
        n = Notification.objects.filter(user=u).last()
        n.read_at = timezone.now()
        n.save(update_fields=["read_at"])
        values = {
            "email": u.email,
            "emptyEmail": empty.email,
            "password": pwd,
            "orderId": o["id"],
            "addressId": addr["id"],
            "pendingRxId": pending["id"],
            "approvedRxId": approved["id"],
            "supportId": str(conv.pk),
            "notificationId": str(n.pk),
            "productId": str(product.pk if product else otc.pk),
            "otcId": str(otc.pk),
            "rxSkuId": str(rxsku.pk),
        }
    config.write_text(json.dumps(values, default=str))
    print("Prepared isolated customer journeys")


if __name__ == "__main__":
    main()
