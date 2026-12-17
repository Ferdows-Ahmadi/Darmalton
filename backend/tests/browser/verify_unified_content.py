"""Exercise the five content tools with a local, non-staff CONTENT account.
Run like verify_unified_products.py, with local QA servers on ports 3186/8186.
"""

import os
import struct
import zlib
from pathlib import Path

import verify_unified_products as qa
from playwright.sync_api import expect, sync_playwright

SITE = "http://127.0.0.1:3186"
LOCAL = "Content " + qa.run_id
FIXTURE = """
import os,base64
from django.conf import settings
from django.db import connection
from accounts.models import User
from accounts.private_keys import private_cipher
from accounts.security_models import StaffFactor
from catalog.models import Medicine, DosageForm
if (settings.PRODUCTION or connection.settings_dict['HOST']!='127.0.0.1'
        or connection.settings_dict['NAME']!='unify18'):
    raise RuntimeError("This script requires the disposable local QA database")
user=User.objects.create_user(
    os.environ['TEST_EMAIL'],password=os.environ['TEST_PASSWORD'],role='CONTENT',is_staff=False
)
StaffFactor.objects.create(
    user=user,confirmed=True,
    secret=private_cipher('darmalton-staff-totp-v1').encrypt(base64.b64decode(os.environ['TEST_FACTOR']))
)
form,_ = DosageForm.objects.get_or_create(code="CMS-DEMO",defaults={"name":"CMS demo"})
Medicine.objects.get_or_create(
    sku="CMS-QA-ONLY",defaults={"brand_name":"Clinic test pack","dosage_form":form}
)
"""


def picture(color):
    def chunk(kind, data):
        return (
            struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
        )

    rgb = b"\x00" + bytes(color) * 320
    return {
        "name": "fixture.png",
        "mimeType": "image/png",
        "buffer": b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", struct.pack(">IIBBBBB", 320, 160, 8, 2, 0, 0, 0))
        + chunk(b"IDAT", zlib.compress(rgb * 160))
        + chunk(b"IEND", b""),
    }


def run(browser, out):
    page = browser.new_page(viewport={"width": 1440, "height": 980})
    public = browser.new_page(viewport={"width": 390, "height": 820})
    for p in [page, public]:
        p.context.add_cookies([{"name": "darmalton_locale", "value": "en", "url": SITE}])
        p.set_default_timeout(24000)
        p.on(
            "response",
            lambda r: print(r.status, r.url.split("?")[0], flush=True) if r.status >= 400 else None,
        )
    expect.set_options(timeout=22000)
    failures = []
    page.on("pageerror", lambda error: failures.append(str(error)[:130]))
    dialog = page.get_by_role("dialog")

    def snap(key, which=page):
        if out:
            which.screenshot(path=str(out / ("cms-" + key + ".png")))

    def field(key):
        return page.locator('[name="' + key + '"]')

    def button(key, scope=page):
        return scope.get_by_role("button", name=key, exact=True)

    def enter(resource):
        page.goto(SITE + "/staff/cms/" + resource, timeout=70000)
        expect(button("Add new")).to_be_visible(timeout=50000)

    def row(key):
        return page.get_by_role("article").filter(has_text=key).first

    def submit():
        dialog.locator('button[type="submit"]').click()
        expect(dialog).not_to_be_visible()

    def save(key):
        submit()
        expect(row(key)).to_be_visible()

    def create(banner, key):
        button("Add new").click()
        field("title_dari").fill(key)
        field("body_dari").fill("Temporary fixture")
        if banner:
            field("image").set_input_files(picture((32, 140, 132)))
            field("alt_text_dari").fill(key)
            field("audience").select_option("WEB")
        else:
            field("placement").select_option("HOME")
        button("Preview", dialog).click()
        expect(dialog.get_by_role("heading", name=key, exact=True)).to_be_visible()
        if banner:
            snap("preview")
            button("Mobile", dialog).click()
            expect(dialog.locator("img:visible").first).to_be_visible()
        button("Edit", dialog).click()
        save(key)
        button("Publish", row(key)).click()
        submit()
        expect(button("Unpublish", row(key))).to_be_visible()
        print(key, "published", flush=True)

    def update(key, banner=False):
        button("Edit", row(key)).click()
        field("title_dari").fill("Updated " + key)
        if banner:
            field("image").set_input_files(picture((134, 91, 114)))
            field("alt_text_dari").fill("Updated " + key)
        save("Updated " + key)

    def withdraw(key, action):
        button(action, row(key)).click()
        submit()
        expect(button("Publish", row(key))).to_be_visible()

    try:
        page.goto(SITE + "/staff/login?returnTo=%2Fstaff%2Fcms%2Fbanners", timeout=75000)
        field("email").fill(qa.identity)
        field("password").fill(qa.password)
        field("mfa_code").fill(qa.code())
        field("mfa_code").press("Enter")
        expect(button("Add new")).to_be_visible(timeout=46000)
        expect(page.get_by_role("link", name="Inventory & Expiry Dates")).to_have_count(0)
        banner, notice = LOCAL + " banner", LOCAL + " notice"
        create(True, banner)
        expect(row(banner).locator("img")).to_have_js_property("naturalWidth", 320)
        snap("banners")
        enter("announcements")
        create(False, notice)
        public.goto(SITE + "/", timeout=79000)
        expect(public.get_by_text(notice, exact=True)).to_be_visible()
        expect(public.get_by_text(banner, exact=True)).to_be_visible()
        logo = public.get_by_alt_text(banner, exact=True)
        logo.scroll_into_view_if_needed()
        expect(logo).to_have_js_property("complete", True)
        assert logo.evaluate("e=>e.naturalWidth") > 0
        initial_source = logo.get_attribute("src")
        snap("mobile-banner", public)
        print("Public mobile banner image and notice visible", flush=True)
        update(notice)
        enter("banners")
        update(banner, True)
        public.set_viewport_size({"width": 1380, "height": 950})
        public.reload(timeout=62000)
        for key in [banner, notice]:
            expect(public.get_by_text("Updated " + key, exact=True)).to_be_visible()
            expect(public.get_by_text(key, exact=True)).to_have_count(0)
        updated_logo = public.get_by_alt_text("Updated " + banner, exact=True)
        expect(updated_logo).to_have_js_property("complete", True)
        assert updated_logo.evaluate("e=>e.naturalWidth") > 0
        assert updated_logo.get_attribute("src") != initial_source
        updated_logo.scroll_into_view_if_needed()
        snap("updated-desktop", public)
        print("Updated banner and notice visible", flush=True)
        withdraw("Updated " + banner, "Unpublish")
        enter("announcements")
        withdraw("Updated " + notice, "Archive")
        public.reload(timeout=62000)
        expect(public.get_by_text(LOCAL)).to_have_count(0)
        print("Unpublished banner and archived notice absent", flush=True)
        for resource in ["pages", "health-articles", "featured-medicines"]:
            enter(resource)
            button("Add new").click()
            expect(dialog).to_be_visible()
            if resource == "health-articles":
                field("slug").fill("article-" + qa.run_id)
                field("title_dari").fill(LOCAL)
                field("body_dari").fill("Temporary article")
                field("author_source").fill("Training")
                save(LOCAL)
                expect(button("Publish", row(LOCAL))).to_have_count(0)
                expect(button("Review & publish", row(LOCAL))).to_have_count(0)
            elif resource == "pages":
                field("slug").fill("page-" + qa.run_id)
                field("title_dari").fill(LOCAL)
                field("body_dari").fill("Temporary page")
                save(LOCAL)
            else:
                field("product_search").fill("Clinic")
                expect(dialog.get_by_role("button").filter(has_text="Clinic").first).to_be_visible()
                dialog.get_by_role("button").filter(has_text="Clinic").first.click()
                button("Preview", dialog).click()
                snap("feature")
            print(resource, "OK", flush=True)
        assert not failures, failures
    except Exception:
        snap("failed")
        snap("failed-public", public)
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
        public.close()


if __name__ == "__main__":
    qa.identity = "content-" + qa.run_id + "@example.test"
    qa.fixture = FIXTURE
    qa.setup()
    with sync_playwright() as client:
        b = client.chromium.launch(channel="msedge", headless=True)
        out = Path(os.environ["QA_CAPTURES"]) if os.getenv("QA_CAPTURES") else None
        if out:
            out.mkdir(exist_ok=True, parents=True)
        run(b, out)
        b.close()
