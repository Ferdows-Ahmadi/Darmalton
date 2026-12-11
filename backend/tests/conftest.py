from datetime import timedelta
from decimal import Decimal

import pytest
from django.utils import timezone
from rest_framework.test import APIClient

from accounts.models import User
from catalog.models import (
    Category,
    DosageForm,
    InventoryBatch,
    Manufacturer,
    Medicine,
    Pharmacy,
    PharmacyBranch,
)


@pytest.fixture(autouse=True)
def isolated_account_mail(settings):
    from django.core.cache import cache

    settings.ACCOUNT_LINK_URL = "https://accounts.example.test/account/action"
    settings.EMAIL_BACKEND = "django.core.mail.backends.locmem.EmailBackend"
    cache.clear()


@pytest.fixture
def confirm_account_email(api_client, mailoutbox):
    from urllib.parse import parse_qs, urlsplit

    from django.urls import reverse

    def confirm(password=None):
        link = next(
            line for line in mailoutbox[-1].body.splitlines() if line.startswith("https://")
        )
        data = {k: v[0] for k, v in parse_qs(urlsplit(link).fragment).items()}
        if password:
            data["new_password"] = password
        return api_client.post(reverse("email-confirm"), data, format="json")

    return confirm


@pytest.fixture
def api_client():
    return APIClient()


@pytest.fixture
def user(db):
    return User.objects.create_user(
        email="buyer@example.test", password="Strong-Test-Password-123!"
    )


@pytest.fixture
def other_user(db):
    return User.objects.create_user(
        email="other@example.test", password="Strong-Test-Password-123!"
    )


@pytest.fixture
def branch(db):
    pharmacy = Pharmacy.objects.create(name="Test Pharmacy", license_number="TEST-LICENSE")
    return PharmacyBranch.objects.create(
        pharmacy=pharmacy, name="Test Branch", address_text="Test address"
    )


@pytest.fixture
def medicine(db, branch):
    category = Category.objects.create(name="Pain", slug="pain")
    manufacturer = Manufacturer.objects.create(name="Maker")
    form = DosageForm.objects.create(code="TABLET", name="Tablet")
    item = Medicine.objects.create(
        sku="TEST-001",
        brand_name="TestMed",
        generic_name="Test Ingredient",
        manufacturer=manufacturer,
        category=category,
        dosage_form=form,
        strength="500 mg",
    )
    InventoryBatch.objects.create(
        medicine=item,
        branch=branch,
        batch_number="B-LATE",
        expiry_date=timezone.localdate() + timedelta(days=200),
        available_quantity=5,
        purchase_price=Decimal("6.00"),
        selling_price=Decimal("10.00"),
    )
    return item


@pytest.fixture
def authenticated_client(api_client, user):
    api_client.force_authenticate(user=user)
    return api_client
