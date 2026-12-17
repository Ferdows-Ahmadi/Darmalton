"""Exercise the web UI against local QA servers on ports 8186 (API) and 3186 (web).

Use the isolated PostgreSQL database 'unify18'. Migrate and start both servers locally,
set QA_DJANGO_PYTHON to the backend interpreter, and run with Playwright and Edge installed.
"""

import base64
import hashlib
import hmac
import os
import secrets
import struct
import subprocess
import time
from datetime import date, timedelta
from pathlib import Path

from playwright.sync_api import expect, sync_playwright

ROOT = Path(__file__).resolve().parents[2]
SITE = "http://127.0.0.1:3186"
run_id = secrets.token_hex(4)
name = "Clinic example " + run_id
supplier = "Supplier example " + run_id
unknown = "Incomplete example " + run_id
maker = "Unlisted maker " + run_id
identity = "pharmacist-" + run_id + "@example.test"
secret = secrets.token_bytes(20)
password = secrets.token_urlsafe(24)
fixture = """
from django.conf import settings
from django.db import connection
if (settings.PRODUCTION or connection.settings_dict['HOST']!='127.0.0.1'
        or connection.settings_dict['NAME']!='unify18'):
    raise RuntimeError("This script requires the disposable local QA database")
import os,base64
from accounts.models import User
from accounts.private_keys import private_cipher
from accounts.security_models import StaffFactor
from catalog.models import (
    CatalogueProposal, ClinicalBranchAssignment, Pharmacy, PharmacyBranch, SupplierReview
)
user=User.objects.create_user(os.environ['TEST_EMAIL'],password=os.environ['TEST_PASSWORD'],role='PHARMACIST',is_staff=True)
StaffFactor.objects.create(user=user,confirmed=True,secret=private_cipher('darmalton-staff-totp-v1').encrypt(base64.b64decode(os.environ['TEST_FACTOR'])))
shop,_=Pharmacy.objects.get_or_create(name='Training site',license_number='LOCAL-QA-ONLY')
branch,_=PharmacyBranch.objects.get_or_create(
    name='QA branch',pharmacy=shop,defaults={'address_text':'Local testing'}
)
ClinicalBranchAssignment.objects.create(user=user,branch=branch)
item=os.environ['TEST_SUPPLIER']
source=SupplierReview.objects.create(
    sku='SOURCE-'+item[-8:],name=item,scope='new',
    evidence={'source':{'B':item}},flags=['PRICE CONFLICT']
)
CatalogueProposal.objects.create(source=source,sku=source.sku,fields={'brand_name':item})
"""


def setup():
    subprocess.run(
        [
            os.environ["QA_DJANGO_PYTHON"],
            "manage.py",
            "shell",
            "--verbosity",
            "0",
            "-c",
            "import sys; exec(sys.stdin.read())",
        ],
        input=fixture.encode(),
        cwd=ROOT,
        check=True,
        env={
            **os.environ,
            "TEST_EMAIL": identity,
            "TEST_PASSWORD": password,
            "TEST_FACTOR": base64.b64encode(secret).decode(),
            "TEST_SUPPLIER": supplier,
        },
    )


def code():
    mac = hmac.new(secret, struct.pack(">Q", int(time.time()) // 30), hashlib.sha1).digest()
    offset = mac[-1] & 15
    return f"{(int.from_bytes(mac[offset : offset + 4], 'big') & 0x7FFFFFFF) % 1000000:06d}"


def run(browser, out):
    page = browser.new_page(viewport={"width": 1440, "height": 990})
    page.context.add_cookies([{"name": "darmalton_locale", "value": "en", "url": SITE}])
    page.set_default_timeout(22000)
    expect.set_options(timeout=18000)
    failures = []
    page.on("pageerror", lambda error: failures.append(str(error)[:120]))
    page.on(
        "response",
        lambda r: print(r.status, r.url.split("?")[0], flush=True) if r.status >= 400 else None,
    )

    def snap(key):
        if out:
            page.screenshot(path=str(out / (key + ".png")))

    def field(key):
        return page.locator('[name="' + key + '"]')

    dialog = page.get_by_role("dialog")
    search = page.get_by_role("searchbox", name="Search products")

    def save():
        dialog.locator('button[type="submit"]').click()
        expect(dialog).not_to_be_visible()

    def find(text):
        search.fill(text)
        row = page.get_by_role("row").filter(has_text=text)
        expect(row).to_have_count(1)
        return row

    try:
        page.goto(SITE + "/staff/login?returnTo=%2Fstaff%2Fmedicines", timeout=75000)
        field("email").fill(identity)
        field("password").fill(password)
        field("mfa_code").fill(code())
        field("mfa_code").press("Enter")
        expect(search).to_be_visible(timeout=55000)
        print("Staff login OK", flush=True)
        add = page.get_by_role("button", name="Add medicine / product", exact=True)
        add.click()
        expect(field("brand_name")).to_be_visible()
        snap("add")
        field("brand_name").fill(unknown)
        save()
        incomplete = find(unknown)
        expect(incomplete).to_contain_text("Incomplete information")
        print("Name-only item OK", flush=True)
        page.goto(SITE + "/staff/medicines?filter=review")
        expect(page.get_by_role("button", name="Supplier review", exact=True)).to_have_attribute(
            "aria-pressed", "true"
        )
        find(supplier).get_by_role("button", name="Edit", exact=True).click()
        field("manufacturer").fill(maker)
        save()
        expect(find(supplier)).to_contain_text(maker)
        print("Supplier edit OK", flush=True)
        add.click()
        for key, value in {
            "brand_name": name,
            "manufacturer": maker,
            "category": "Clinical training",
            "dosage_form": "Training tablet",
            "pack_size": "10 tablets",
            "strength": "5 mg",
            "selling_unit": "Box",
            "purchase_cost": "10",
            "selling_price": "15",
        }.items():
            field(key).fill(value)
        field("classification").select_option("non_prescription")
        field("verify").check()
        field("evidence").fill("Training data only")
        save()
        product = find(name)
        expect(product).to_contain_text(maker)
        snap("list")
        print("Confirmed product OK", flush=True)
        product.get_by_role("combobox").select_option("purchase")
        expect(page.locator(".ct-ticket")).to_be_visible(timeout=50000)
        page.get_by_label("Quantity", exact=True).fill("100")
        page.get_by_label("Unit cost (AFN)", exact=True).fill("10")
        page.get_by_label("Batch number", exact=True).fill("LOT-" + run_id)
        page.get_by_label("Expiry date", exact=True).fill(str(date.today() + timedelta(days=30)))
        snap("purchase")
        page.get_by_role("button", name="Save Purchase", exact=True).click()
        expect(page.locator(".ct-receipt")).to_be_visible()
        print("Purchase posted OK", flush=True)
        page.goto(SITE + "/staff/inventory?filter=expiring")
        row = find(name)
        expect(row).to_contain_text("100")
        row.get_by_role("button", name=name, exact=False).first.click()
        expect(page.get_by_text("LOT-" + run_id, exact=True)).to_be_visible()
        snap("inventory")
        page.get_by_role("button", name="Expired", exact=True).click()
        expect(row).to_have_count(0)
        print("Filtered inventory and expansion OK", flush=True)
        for locale, width in (("en", 1440), ("fa-AF", 820), ("ps-AF", 390)):
            page.context.add_cookies([{"name": "darmalton_locale", "value": locale, "url": SITE}])
            page.set_viewport_size({"width": width, "height": 900})
            page.goto(SITE + "/staff/medicines?add=1")
            expect(field("brand_name")).to_be_visible()
            assert page.evaluate("document.documentElement.scrollWidth <= innerWidth")
            assert dialog.evaluate("d=>d.scrollWidth<=d.clientWidth+1")
            snap("add-" + locale)
        assert not failures, failures
        print("Desktop, tablet and mobile OK", flush=True)
    except Exception:
        snap("failed")
        print(
            "Page",
            page.url.split("?")[0],
            "alerts",
            page.get_by_role("alert").all_text_contents()[:3],
            failures[:2],
        )
        raise
    finally:
        page.close()


if __name__ == "__main__":
    setup()
    with sync_playwright() as client:
        b = client.chromium.launch(channel="msedge", headless=True)
        out = Path(os.environ["QA_CAPTURES"]) if os.getenv("QA_CAPTURES") else None
        if out:
            out.mkdir(exist_ok=True, parents=True)
        run(b, out)
        b.close()
