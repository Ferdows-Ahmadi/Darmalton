"""Verify staff purchasing, in-store sales, customer checkout, delivery and refunds.

Run with Playwright and Edge, using an isolated migrated PostgreSQL database
named counter18 on loopback. Set QA_DJANGO_PYTHON to the backend interpreter.
Start Django locally with DJANGO_PRODUCTION=false, DARMALTON_COUNTER_SALES_OPEN=true,
DELIVERY_PIN_ZONES=34.49,69.12,34.58,69.22 and DELIVERY_FEE_AFN=5.00. Set
API_INTERNAL_URL=http://127.0.0.1:8183/api/v1 and run a development website on
127.0.0.1:3183 with NEXT_PUBLIC_DARMALTON_ORDERING_OPEN=true. Keep the same
DATABASE_URL and private key configuration for the fixture and local API.

Run verify_counter.py [all|counter|online]. Optional QA_SCREEN_DIR saves PNGs.
The test generates synthetic accounts with ephemeral credentials. Use a fresh
disposable database with no customer records. Never point either service at live data.
"""

import base64
import datetime as dt
import hmac
import json
import os
import secrets
import struct
import subprocess
import sys
import time
from pathlib import Path
from urllib.parse import urlsplit

from playwright.sync_api import expect, sync_playwright

db = urlsplit(os.environ.get("DATABASE_URL", ""))
if not __debug__ or db.hostname != "127.0.0.1" or db.path != "/counter18":
    raise RuntimeError("Requires the disposable local counter18 database.")
if os.environ.get("API_INTERNAL_URL") != "http://127.0.0.1:8183/api/v1":
    raise RuntimeError("Use only the designated local QA servers.")
base = "http://127.0.0.1:3183"
here = Path(__file__).resolve().parent
shots = Path(os.environ["QA_SCREEN_DIR"]) if os.getenv("QA_SCREEN_DIR") else None
if shots:
    shots.mkdir(parents=True, exist_ok=True)
run = str(secrets.randbelow(8999999) + 1000000)
secret, rider_key = secrets.token_bytes(20), secrets.token_bytes(20)
admin_pass, rider_pass, buyer_pass = (secrets.token_urlsafe(24) for _ in range(3))
env = dict(
    os.environ,
    PYTHONPATH=str(here.parents[1]),
    DJANGO_SETTINGS_MODULE="pharmacy.settings",
    PYTHONUTF8="1",
    COUNTER_TEST_ID=run,
    COUNTER_TEST_PASSWORD=admin_pass,
    BUYER_PASSWORD=buyer_pass,
    RIDER_PASSWORD=rider_pass,
    COUNTER_TEST_SECRET=base64.b32encode(secret).decode(),
    RIDER_SECRET=base64.b32encode(rider_key).decode(),
)


def qa(task):
    out = subprocess.check_output(
        [os.environ["QA_DJANGO_PYTHON"], str(here / "counter_lab.py"), task],
        env=env,
        text=True,
        encoding="utf-8",
    )
    if task in ("prepare", "state"):
        return json.loads(out.splitlines()[-1])
    if out:
        print(out.strip())


def state(prepare=False):
    return qa("prepare" if prepare else "state")


def otp(key):
    mac = hmac.digest(key, struct.pack(">Q", int(time.time()) // 30), "sha1")
    n = mac[-1] & 15
    return f"{(int.from_bytes(mac[n : n + 4], 'big') & 0x7FFFFFFF) % 1000000:06d}"


def page_for(browser):
    ctx = browser.new_context(viewport={"width": 1440, "height": 960}, locale="en-US")
    ctx.add_cookies([dict(name="darmalton_locale", value="en", url=base)])
    page = ctx.new_page()
    page.set_default_timeout(15000)
    page.set_default_navigation_timeout(80000)
    page.on("pageerror", lambda e: print("JS error", e.name))
    page.on(
        "response",
        lambda r: print("Local HTTP error", r.status, urlsplit(r.url).path)
        if r.status >= 400
        else None,
    )
    return page


def visit(page, path):
    assert path.startswith("/")
    page.goto(base + path, wait_until="domcontentloaded")


def shot(page, name):
    page.evaluate("()=>document.fonts.ready")
    assert page.evaluate("()=>document.body.scrollWidth <= document.documentElement.clientWidth+1")
    if shots:
        page.screenshot(path=str(shots / (name + ".png")), full_page=True, animations="disabled")


def post(page, button, route):
    with page.expect_response(
        lambda r: r.request.method in ("POST", "PATCH")
        and urlsplit(r.url).path.rstrip("/").endswith(route),
        timeout=45000,
    ) as sent:
        button.click()
    res = sent.value
    assert res.ok, (route, res.status)
    return res


def customer(page, info):
    visit(page, "/login")
    page.wait_for_load_state("networkidle")
    login = page.locator("form.auth-card")
    login.locator("input[name=email]").fill(info["buyer"])
    login.locator("input[name=password]").fill(buyer_pass)
    post(page, login.locator("button.primary"), "/api/auth/login")
    page.wait_for_url(lambda url: urlsplit(url).path != "/login", timeout=40000)
    if info.get("order"):
        return info
    if not info["cart"]:
        visit(page, "/medicines/" + info["pack"])
        # The product button is server-rendered before cart handlers hydrate.
        page.wait_for_load_state("networkidle")
        post(page, page.get_by_role("button", name="Add to cart", exact=True).first, "/cart/items")
        page.wait_for_url(base + "/cart", timeout=45000)
    else:
        visit(page, "/cart")
    page.locator('main a[href="/checkout"]').first.click()
    page.wait_for_url(base + "/checkout", timeout=45000)
    expect(page.locator('input[name="payment"][value="COD"]')).to_be_checked()
    expect(page.locator("button.checkout-button")).to_be_enabled()
    page.once("dialog", lambda d: d.accept())
    order = post(page, page.locator("button.checkout-button"), "/api/backend/orders").json()
    assert order["payment_method"] == "CASH_ON_DELIVERY"
    page.wait_for_url(base + "/account/orders/" + order["id"] + "?placed=1", timeout=45000)
    expect(page.locator("main")).to_contain_text(order["order_number"])
    print("Checkout completed through customer website", order["grand_total"])
    info = state()
    assert info["stock"] == 9 and info["order"] == order["id"]
    return info


def staff(page, address, password, key, target):
    visit(page, "/staff/login?returnTo=/staff/" + target)
    page.wait_for_load_state("networkidle")
    login = page.locator("form").filter(has=page.locator("input[name=mfa_code]")).first
    login.locator("input[name=email]").fill(address)
    login.locator("input[name=password]").fill(password)
    login.locator("input[name=mfa_code]").fill(otp(key))
    login.locator("button").last.click()
    page.wait_for_url(lambda url: urlsplit(url).path != "/staff/login", timeout=35000)
    print("Staff sign-in", target, urlsplit(page.url).path)


def process(admin, rider, info):
    visit(rider, "/staff/deliveries")
    start = rider.get_by_role("button", name="Start shift", exact=True)
    end = rider.get_by_role("button", name="Available · end shift", exact=True)
    start.or_(end).first.wait_for()
    if start.is_visible():
        post(rider, start, "/availability")
        expect(end).to_be_visible()
    if info["events"]:
        return
    visit(admin, "/staff/orders?id=" + info["order"])
    expect(admin.locator("main")).to_contain_text(info["number"])
    steps = ["PENDING", "CONFIRMED", "PREPARING", "READY_FOR_DELIVERY"]
    for target in steps[steps.index(info["status"]) + 1 :]:
        button = admin.locator(f'form button[value="{target}"]')
        expect(button).to_be_visible()
        if target == "CONFIRMED":
            shot(admin, "Customer-Order")
        post(admin, button, "/transition")
        print("Order advanced", target)
    link = admin.get_by_role("link", name="Assign Courier", exact=True)
    link.click()
    admin.wait_for_url(base + "/staff/deliveries?order=" + info["order"])
    form = admin.locator("form:has(select[name=courier])").filter(has_text=info["number"])
    form.locator("select").select_option(info["rider"])
    form.locator("input[name=reference]").fill("QA-" + run + "-ASSIGN")
    post(admin, form.locator("button[type=submit]"), "/operations/deliveries")
    print("Courier assigned")


def delivery(admin, rider, info):
    visit(rider, "/staff/deliveries")
    for action, label in [
        ("ACCEPT", "Accept assignment"),
        ("PICKUP", "Confirm pickup"),
        ("START", "Start delivery"),
        ("DELIVER", "Record delivery"),
        ("HANDOVER_CASH", "Request cash handover"),
        ("SETTLE", "Settle cash"),
    ]:
        if action in info["events"]:
            continue
        page = admin if action == "SETTLE" else rider
        if action == "SETTLE":
            visit(admin, "/staff/deliveries?order=" + info["order"])
        article = page.locator("article").filter(has_text=info["number"])
        button = article.locator(".work-actions").get_by_role("button", name=label, exact=True)
        expect(button).to_be_visible()
        if action == "ACCEPT":
            shot(rider, "Courier-Assigned")
        button.click()
        form = article.locator("form:not(:has(select[name=courier]))")
        form.locator("input[name=reference]").fill("QA-" + run + "-" + action)
        if action == "SETTLE":
            form.locator("input[name=amount]").fill(str(info["total"]))
        if action == "DELIVER":
            assert float(form.locator("input[name=amount]").input_value()) == float(info["total"])
        post(
            page, form.locator("button[type=submit]"), "/settle" if action == "SETTLE" else "/event"
        )
        print("Delivery", action)
    status = state()
    assert status["events"] == [
        "ASSIGN",
        "ACCEPT",
        "PICKUP",
        "START",
        "DELIVER",
        "HANDOVER_CASH",
        "SETTLE",
    ], status["events"]
    assert status["status"] == "DELIVERED" and status["paid"] == "PAID" and status["settled"]
    assert status["total"] == status["remitted"] == status["collected"] == "20.00"
    assert float(status["difference"]) == 0 and status["stock"] == 9
    visit(admin, "/staff/deliveries?order=" + info["order"])
    row = admin.locator("article").filter(has_text=info["number"])
    expect(row).to_contain_text("Cash confirmed")
    expect(row).to_contain_text("Settled")
    shot(admin, "Courier-Reconciled")
    print(
        "Reconciled AFN",
        status["total"],
        "difference",
        status["difference"],
        "entries",
        status["entries"],
    )
    return status


def returns(buyer, admin, info):
    order = "/account/orders/" + info["order"]
    visit(buyer, order)
    panel = buyer.locator('section[aria-labelledby="returns-title"]')
    if not info.get("request"):
        panel.locator("summary").click()
        panel.locator("input[type=number]").fill("1")
        panel.locator("input[name=reason]").fill("Damaged test package")
        res = post(buyer, panel.locator("button.primary"), "/api/backend/returns").json()
        expect(panel).to_contain_text(res["return_number"])
        expect(panel.locator("summary")).to_have_count(0)
        print("Customer requested a return through order details")
        info = state()
    visit(admin, "/staff/orders?id=" + info["order"])
    admin.get_by_role("link", name="Returns & refunds", exact=True).click()
    admin.wait_for_url(lambda url: urlsplit(url).path == "/staff/returns")
    admin.locator(".staff-table-card tr").filter(has_text=info["request"]).locator(
        "button"
    ).first.click()
    steps = [
        ("REQUESTED", "approve"),
        ("APPROVED", "receive"),
        ("RECEIVED", "verify"),
        ("REFUND_PENDING", "complete-refund"),
    ]
    status = info["refund"]
    for step, action in steps:
        if status != step:
            continue
        admin.locator(".staff-modal .staff-row-actions .staff-primary-action").first.click()
        form = admin.locator(".staff-action-modal form")
        if action == "verify":
            form.locator("select").select_option("DAMAGED")
            expect(form.locator("input[type=checkbox]")).not_to_be_checked()
            form.locator("fieldset textarea").fill("Damaged, do not restock")
        if action == "complete-refund":
            form.locator("input").fill("TEST-REFUND-" + run)
        response = post(admin, form.locator("footer button.staff-primary-action"), "/" + action)
        status = response.json()["status"]
        print("Staff return", status)
    assert status == "REFUNDED"
    expect(admin.locator(".staff-action-modal")).to_have_count(0)
    visit(buyer, order)
    expect(panel).to_contain_text("Refunded")
    expect(panel).to_contain_text("15 AFN")
    expect(panel.locator("summary")).to_have_count(0)
    status = state()
    assert status["stock"] == 9 and status["refund"] == "REFUNDED"
    assert status["refund_amount"] == "15.00" and not status["eligible"]
    assert status["settled"] and float(status["difference"]) == 0
    assert sorted(status["entries"]) == sorted(
        [["DELIVER", "20.00"], ["HANDOVER_CASH", "20.00"], ["SETTLE", "20.00"], ["REFUND", "15.00"]]
    )
    print("Verified damaged return, refund and unchanged stock")


def counter(browser):
    qa("counter")
    page = page_for(browser)
    ctx = page.context

    def locale(language):
        ctx.add_cookies([dict(name="darmalton_locale", value=language, url=base)])

    def visit(route):
        page.goto(base + "/staff/" + route, wait_until="domcontentloaded", timeout=85000)
        page.locator(".counter").wait_for(timeout=45000)

    def snap(name):
        page.locator(".ct-picker .ct-pack").first.wait_for()
        page.locator(".ops-heading h1").click()
        shot(page, name)

    def choose(index):
        q = page.locator(".ct-search input")
        q.fill(f"{run}0{index}")
        rows = page.locator(".ct-picker .ct-pack")
        expect(rows).to_have_count(1)
        rows.first.click()
        page.locator(".ct-line").first.wait_for()

    def buy(index, quantity, expiry):
        visit("purchase")
        choose(index)
        fields = page.locator(".ct-line input")
        fields.nth(0).fill(str(quantity))
        fields.nth(1).fill("10")
        fields.nth(2).fill("QA-" + run + "-" + str(index))
        fields.nth(3).fill(expiry)
        if index == 0:
            page.locator("input[name=invoice]").fill("QA-288")
            page.locator("input[name=supplier]").fill("تأمین‌کننده آزمایشی")
            snap("Record-Purchase")
        page.locator(".ct-primary").click()
        page.locator(".ct-receipt").wait_for()

    locale("fa-AF")
    staff(page, "counter@example.test", admin_pass, secret, "purchase")
    page.locator(".ct-picker").wait_for(timeout=35000)
    buy(0, 100, (dt.date.today() + dt.timedelta(days=235)).isoformat())
    expect(page.locator(".ct-sums")).to_contain_text("1,000 AFN")
    print("Purchase posted.")
    visit("sale")
    choose(0)
    page.locator(".ct-line input[type=number]").first.fill("5")
    page.locator(".ct-ticket input[type=number]").last.fill("100")
    expect(page.locator(".ct-sums")).to_contain_text("25 AFN")
    snap("Quick-Sale")

    def interrupt(route):
        response = route.fetch()
        assert response.status == 200
        route.abort()

    page.route("**/api/backend/staff/counter/sale", interrupt, times=1)
    page.locator(".ct-primary").dblclick()
    page.locator(".ct-ticket [role=alert]").wait_for()
    # A failed response can follow a successful commit. Recover after a hard refresh.
    page.reload()
    choose(0)
    page.locator(".ct-line input[type=number]").first.fill("5")
    page.locator(".ct-ticket input[type=number]").last.fill("100")
    page.locator(".ct-primary").click()
    page.locator(".ct-receipt").wait_for()
    expect(page.locator(".ct-receipt")).to_contain_text("75 AFN")
    expect(page.locator(".counter > .ct-warning[role=status]")).to_be_visible()
    qa("sale")
    page.locator(".ct-receipt details summary").click()
    page.locator(".ct-receipt input[name=notes]").fill("Synthetic QA full return")
    page.locator(".ct-receipt input[type=checkbox]").check()
    page.locator(".ct-receipt button[type=submit]").click()
    expect(page.locator(".ct-receipt details")).to_have_count(0)
    print("Full return recorded from sale receipt.")
    buy(2, 11, (dt.date.today() - dt.timedelta(days=2)).isoformat())
    expect(page.locator(".ct-receipt .ct-warning")).to_be_visible()
    visit("sale")
    page.locator(".ct-search input").fill(f"{run}02")
    expect(page.locator(".ct-picker .ct-pack")).to_have_count(1)
    expect(page.locator(".ct-picker .ct-pack")).to_be_disabled()
    print("Expired stock quarantined and cannot be selected.")
    choose(1)
    page.locator(".ct-primary").click()
    expect(page.locator(".ct-ticket [role=alert]")).to_be_visible()
    page.locator(".ct-customer input[type=search]").fill("Nadia")
    page.locator(".ct-search-row button").click()
    page.locator(".ct-customer .ct-pack").first.click()
    page.locator(".ct-customer select").select_option(index=1)
    page.locator(".ct-primary").click()
    page.locator(".ct-receipt").wait_for()
    qa("done")
    for language in ["fa-AF", "en", "ps-AF"]:
        locale(language)
        for mode in ["sale", "purchase"]:
            visit(mode)
            choose(3)
            for width in [1440, 820, 390]:
                page.set_viewport_size({"width": width, "height": 900})
                snap(f"{language}-{mode}-{width}")
            print(language, mode, "desktop / tablet / phone")
            page.set_viewport_size({"width": 1440, "height": 960})
    ctx.close()
    print("Counter acceptance complete")


def main():
    mode = sys.argv[1] if len(sys.argv) > 1 else "all"
    if mode not in {"all", "counter", "online"}:
        raise ValueError(mode)
    expect.set_options(timeout=22000)
    with sync_playwright() as runner:
        browser = runner.chromium.launch(channel="msedge", headless=True)
        try:
            if mode in ("all", "counter"):
                counter(browser)
            if mode in ("all", "online"):
                info = state(True)
                buyer = page_for(browser)
                info = customer(buyer, info)
                admin = page_for(browser)
                staff(admin, "counter@example.test", admin_pass, secret, "orders")
                rider = page_for(browser)
                staff(rider, "rider@example.test", rider_pass, rider_key, "deliveries")
                process(admin, rider, info)
                info = delivery(admin, rider, state())
                returns(buyer, admin, info)
        finally:
            browser.close()


if __name__ == "__main__":
    main()
