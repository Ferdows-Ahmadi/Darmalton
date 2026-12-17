from datetime import timedelta
from io import BytesIO

import pytest
from django.utils import timezone
from openpyxl import load_workbook

from accounts.models import User
from catalog.recall_models import ClinicalBranchAssignment
from operations.models import DeliveryMembership, PharmacyActivity
from operations.pilot import policy
from payments.workbook import statement

pytestmark = pytest.mark.django_db
base = "/api/v1/staff/"


@pytest.fixture
def administrator(api_client):
    user = User.objects.create_user(email="control@example.test", role="ADMIN")
    api_client.force_authenticate(user)
    return user


def test_protected_artifacts_and_roles(api_client, authenticated_client, tmp_path, settings):
    settings.ANDROID_RELEASE_DIR = tmp_path
    (tmp_path / "customer.apk").write_bytes(b"signed-build")
    url = base + "downloads/customer.apk/"
    for page in [url, base + "business/", base + "overview/", base + "lots/"]:
        assert authenticated_client.get(page).status_code == 403
    reviewer = User.objects.create_user(email="dispenser@example.test", role="PHARMACIST")
    api_client.force_authenticate(reviewer)
    assert api_client.get(base + "business/").status_code == 403
    assert api_client.get(base + "downloads/customer.aab/").status_code == 404
    response = api_client.get(url)
    assert b"".join(response.streaming_content) == b"signed-build"
    assert "no-store" in response["Cache-Control"]


def test_site(api_client, administrator, branch, medicine, settings):
    settings.COMMERCIAL_ORDERING_OPEN = False
    settings.PILOT_BRANCH_ID = ""
    pharmacist = User.objects.create_user(email="site@example.test", role="PHARMACIST")
    url = base + "business/"
    page = api_client.get(url).json()
    info = page["branches"][0]
    form = dict(
        branch=str(branch.pk),
        name="Main",
        pharmacy="Community",
        address="Road",
        phone="",
        revision=0,
        low_stock=1000,
        warn_days=90,
        require_photo=True,
    )
    assert info["branch"] == str(branch.pk)
    assert api_client.post(url, form, format="json").status_code == 204
    assert api_client.post(url, form, format="json").status_code == 400
    form.update(
        revision=1,
        policy=dict(
            latitude="34.51",
            longitude="69.12",
            radius_m=500,
            opens="08:00",
            closes="17:00",
            holidays=["2027-01-01"],
            fee="20",
            minimum="100",
            maximum="4000",
            courier_limit=1,
            support_phone="+9300000000",
            escalation_phone="+9300000001",
            support_owner=str(pharmacist.pk),
            messages=True,
            suspended=True,
            packs=[str(medicine.pk)],
        ),
    )
    assert api_client.post(url, form, format="json").status_code == 400
    ClinicalBranchAssignment.objects.create(user=pharmacist, branch=branch)
    response = api_client.post(url, form, format="json")
    assert response.status_code == 204, response.data
    assert policy().suspended and policy().fee == 20
    from types import SimpleNamespace

    from rest_framework.exceptions import ValidationError

    from operations.pilot import check_radius

    check_radius(policy(), SimpleNamespace(latitude=34.51, longitude=69.12))
    with pytest.raises(ValidationError):
        check_radius(policy(), SimpleNamespace(latitude=1, longitude=1))
    assert api_client.get(url).json()["branches"][0]["policy"]["holidays"] == ["2027-01-01"]
    form["revision"] = 2
    form["policy"]["suspended"] = False
    assert api_client.post(url, form, format="json").status_code == 400
    assert policy().suspended
    assert api_client.get(base + "overview/").json()["closed"]


def test_lot_history(api_client, medicine, branch):
    user = User.objects.create_user(email="staffsite@example.test", role="PHARMACIST")
    api_client.force_authenticate(user)
    url = base + "lots/"
    assert not api_client.get(url).json()
    ClinicalBranchAssignment.objects.create(user=user, branch=branch)
    b = api_client.get(url).json()[0]
    path = url + b["id"] + "/"
    correction = dict(
        updated=b["updated"],
        number="LABEL-2",
        manufactured=str(timezone.localdate() - timedelta(days=40)),
        expiry=b["expiry"],
        reason="Check corrected label",
    )
    assert api_client.post(path, correction, format="json").status_code == 204
    assert api_client.post(path, correction, format="json").status_code == 400
    event = PharmacyActivity.objects.get(action="CORRECT_LOT")
    assert event.batch.quality_status == "QUARANTINED"
    assert event.batch.available_quantity == b["quantity"]
    assert event.changes["before"][0] == b["number"]
    assert api_client.get(url).json()[0]["manufactured"] == correction["manufactured"]


def test_financial_workbook(api_client, administrator, branch):
    url = base + "finance/?from=2026-01-01&to=2026-01-31&export=xlsx"
    assert api_client.get(url).status_code == 403
    DeliveryMembership.objects.create(user=administrator, branch=branch, duty="FINANCE")
    x = api_client.get(url)
    assert load_workbook(BytesIO(x.content)).sheetnames == ["Summary", "Transactions", "Products"]
    data = dict(
        as_of=timezone.now(),
        transactions=[
            dict(
                order_number="=1+1",
                method="NOTES",
                status="EXPENSE",
                amount="1.25",
                at=timezone.now(),
            )
        ]
        * 120,
    )
    book = load_workbook(BytesIO(statement(data, "start", "end").content))
    assert book["Transactions"].max_row == 121
    assert book["Transactions"]["B2"].data_type == "s"
