"""Package the 41 Stitch source frames and a fresh Flutter capture run."""

import argparse
import csv
import hashlib
import html
import io
import json
import re
import shutil
import subprocess
import zipfile
from pathlib import Path

from PIL import Image, ImageChops, ImageOps, ImageStat


FRAMES = {
    "v3_homepage_final": ("Homepage", "Editorial hero, shop departments, product shelves, service actions and navigation."),
    "v3_catalog_final": ("Catalogue", "18 products, 12 on the initial page, photographed in four rows with a continuation action."),
    "v3_product_details_final": ("Product details", "Paracetamol gallery, four pack choices, selected 500 mg pack, price, quantity and related products."),
    "v3_search_filters_sorting": ("Search", "Vitamin query, six results, four recent terms and two actionable recent searches."),
    "v3_favorites_final": ("Favorites", "Six saved products with category and sort controls, an Rx item and an unavailable item."),
    "v3_cart_final": ("Cart", "Three items at AFN 805 before delivery, saved delivery address and an approved prescription."),
    "v3_checkout_final": ("Checkout", "Three lines, Kabul address, express selected, cash selected, prescription clearance and AFN 885 quote."),
    "v3_order_confirmation": ("Order confirmation", "Placed order DRM-84920 with the selected address, cash and AFN 795 total."),
    "v3_detailed_receipt": ("Receipt", "Three line items, price, fee, discount, total and address in the synthetic receipt."),
    "v3_orders_final": ("Orders", "Five orders with shipping, pending, delivered and cancelled statuses."),
    "v3_order_tracking": ("Order tracking", "Order DRM-8492 on the way with supplied status history and delivery address."),
    "v3_order_cancellation_refund_media_viewer": ("Cancellation and refund", "Cancelled order DRM-84102 with a completed AFN 280 refund."),
    "v3_prescription_final": ("Prescription upload", "Upload form and four synthetic prescription records in different states."),
    "v3_prescription_history_details": ("Prescription details", "RX-20419 under review with customer-visible note and a previous approved record in the fixture."),
    "v3_delivery_addresses_final": ("Delivery addresses", "Three Kabul addresses with a default, distinct delivery instructions and edit actions."),
    "v3_add_edit_address_coverage": ("Address editor", "Kabul home address, recipient, locality, landmark, delivery instructions and default selection."),
    "v3_account_final": ("Account", "Signed-in Dari profile with initials, account shortcuts, settings and support."),
    "v3_edit_profile_final": ("Edit profile", "Signed-in customer fields, avatar control and collapsed medical section."),
    "v3_edit_profile_medical_expanded": ("Medical preferences", "Expanded profile section with O+, penicillin allergy, asthma and an emergency contact."),
    "v3_account_security_email_password_deletion": ("Account security", "Email, password and account actions under the signed-in review profile."),
    "v3_notifications_details": ("Notifications", "Four messages, two unread, covering orders, prescription, support and account."),
    "v3_customer_support_final": ("Support center", "Support hero, open service channel, categories and FAQ."),
    "v3_support_chat": ("Support chat", "Two sides of the conversation, synthetic staff and customer messages, and composer."),
    "v3_privacy_policy_support_history": ("Support history and privacy", "Two conversations in the review account, with the privacy tab captured separately."),
    "v3_empty_loading_system_states": ("Empty and system states", "Empty cart as the primary frame. Other routes render the empty, loading and offline states below."),
    "v3_splash": ("Splash", "Brand screen with initialization held before navigation."),
    "v4_onboarding_1_discover": ("Onboarding · Discover", "First photographic page in Dari.", "onboarding-1"),
    "v4_onboarding_2_prescriptions": ("Onboarding · Prescriptions", "Second photographic page in Dari.", "onboarding-2"),
    "v4_onboarding_3_delivery": ("Onboarding · Delivery", "Third photographic page in Dari.", "onboarding-3"),
    "v4_welcome": ("Welcome", "Dari welcome with account, Google and guest actions.", "welcome"),
    "v4_sign_in": ("Sign in", "Email and masked password filled with review-only values.", "login"),
    "v4_register": ("Register", "Name and email entered with terms unchecked.", "register"),
    "v4_email_verification": ("Verify email", "Pending verification for the review inbox.", "email-check"),
    "v4_email_verified": ("Email verified", "Successful verification state.", "email-verified"),
    "v4_verification_link_expired": ("Expired verification link", "Expired verification flow with resend and sign-in actions.", "verification-expired"),
    "v4_recovery_forgot_inbox": ("Forgot password", "Review email entered before submitting recovery.", "forgot"),
    "v4_recovery_email_sent": ("Recovery email sent", "Masked review inbox with email and back actions.", "recovery-sent"),
    "v4_recovery_new_password_states": ("New password", "Both fields populated with a masked synthetic password.", "new-password"),
    "v4_password_reset_success": ("Password changed", "Password reset success and return to sign-in.", "password-changed"),
    "v4_recovery_link_expired": ("Expired recovery link", "Expired reset flow with a new-link action.", "recovery-expired"),
    "v4_authentication_states": ("Authentication errors", "Invalid credentials as the primary frame. Additional real error views are separate.", "auth-validation"),
}

OBSERVATIONS = {
    "v3_homepage_final": "The home and shortcut composition is close. Shelf packs, product crops and selected catalogue data differ from Stitch.",
    "v3_catalog_final": "The reference shows a compact sort/category toolbar. The app keeps its exact-pack metadata and native tap areas, adding row height.",
    "v3_product_details_final": "The hero crop and pack controls align closely. Additional pack metadata and the purchase dock make different vertical breaks.",
    "v3_search_filters_sorting": "The native history panel occupies more height. The query results use the six reference product types. The reference’s two selected filters do not map unambiguously to the app’s facets.",
    "v3_favorites_final": "Photo treatments and badge styling differ. The selection banner, filters and six-card grid appear in the reference order.",
    "v3_cart_final": "The cart exposes authoritative line totals. The sample coupon control and delivery fee in the reference have no equivalent quote on the cart route.",
    "v3_checkout_final": "The express cards match the basic hierarchy. The app retains separate prescription and total panels and renders the fee from the service.",
    "v3_order_confirmation": "The native status and receipt choices are retained. The upper confirmation and estimate card is spaced differently.",
    "v3_detailed_receipt": "The receipt includes exact pack rows, address and payment details in distinct groups. The app receipt is taller than the reference.",
    "v3_orders_final": "The app separates active and past orders with headings and shows additional exact-pack and status information inside each card.",
    "v3_order_tracking": "The live workflow maps to the status timeline. Courier identity, ETA and contact controls depend on dispatched-order data.",
    "v3_order_cancellation_refund_media_viewer": "The product and owner-scoped attachment open separately. A completed refund displays the recorded reason when present.",
    "v3_prescription_final": "Source buttons, quick actions and optional intake fields remain visible on the app. The fixture captures the unselected attachment state.",
    "v3_prescription_history_details": "The attachment uses the photograph cropped from the source board. The record history below it is chronological for the opened prescription.",
    "v3_delivery_addresses_final": "Address and delivery instruction placement is similar. The app uses saved locality and coverage copy without a fabricated time promise.",
    "v3_add_edit_address_coverage": "The editor has a different vertical order for locations and identity controls, with additional manual address fields and validation.",
    "v3_account_final": "Avatar, shortcuts and account groups are present. The app exposes extra account, privacy and settings routes.",
    "v3_edit_profile_final": "The form uses separate first and last name editors and keeps a disabled save state until there are changes.",
    "v3_edit_profile_medical_expanded": "The expanded form shows saved values. Native chip wraps and the optional information block extend the scroll range.",
    "v3_account_security_email_password_deletion": "The existing security workflow uses separate confirmation inputs and distinct verification actions that make the forms taller.",
    "v3_notifications_details": "The app shows unread markers and four matching notification categories. Native date grouping adds an inbox heading.",
    "v3_customer_support_final": "The editorial photograph and contact/FAQ layout still differ. Contact actions stay connected to the support channel configuration.",
    "v3_support_chat": "Short messages now align near the top. Bubble widths and the toolbar still differ from the reference.",
    "v3_privacy_policy_support_history": "Support lists and privacy are separate views. Available conversation title and date formatting come from the actual support UI.",
    "v3_empty_loading_system_states": "The board combines notifications and states from several routes. Individual states are linked below.",
    "v3_splash": "The two wordmarks appear at the center and foot. Native splash asset scale differs slightly.",
    "v4_onboarding_1_discover": "The photograph uses available Darmalton assets. The original object placement and crop differ.",
    "v4_onboarding_2_prescriptions": "The pharmacist photo differs from the board. Typography and actions use the same layout pattern.",
    "v4_onboarding_3_delivery": "The open parcel photo differs in crop and pack placement. The app keeps a working skip control.",
    "v4_welcome": "The amber-bottle composition and wordmark scale differ. All entry actions render.",
    "v4_sign_in": "The main action uses localized app copy and the existing Google control keeps its border treatment.",
    "v4_register": "Unchecked terms leave submit disabled in the app. The original mock shows a terracotta action in this state.",
    "v4_email_verification": "Resend and email actions are ordered differently and their state remains product-controlled.",
    "v4_email_verified": "Headline and operation match. Success icon fill and button placement differ slightly.",
    "v4_verification_link_expired": "The app shares its expired-link layout with recovery, preserving the separate resend path.",
    "v4_recovery_forgot_inbox": "The recovery form uses the same filled email example. Supporting copy and spacing differ.",
    "v4_recovery_email_sent": "Recovery uses privacy-preserving confirmation and the available resend actions instead of confirming account existence.",
    "v4_recovery_new_password_states": "The form includes the additional lock illustration and real confirmation validation. A mismatched case is linked below.",
    "v4_password_reset_success": "The success state renders the same next action with a different button label and vertical placement.",
    "v4_recovery_link_expired": "The recovery variant uses its own action while sharing the common expired state layout.",
    "v4_authentication_states": "The invalid-credentials case and the additional cases below are captured in their real forms.",
}

SUPPLEMENTAL = {
    "v3_product_details_final": ["states-product-information-expanded"],
    "v3_search_filters_sorting": ["states-search-empty", "states-search-filter-sheet", "states-search-sort-sheet"],
    "v3_checkout_final": ["states-checkout-expanded"],
    "v3_order_cancellation_refund_media_viewer": ["states-order-product-zoom", "states-order-prescription-attachment"],
    "v3_add_edit_address_coverage": ["states-address-new"],
    "v3_privacy_policy_support_history": ["states-privacy-tab"],
    "v3_empty_loading_system_states": [
        "states-empty-favorites", "states-empty-orders", "states-empty-prescriptions",
        "states-empty-notifications", "states-search-loading", "states-search-offline",
        "states-prescription-camera-denied",
    ],
    "v4_recovery_new_password_states": ["auth-password-mismatch"],
    "v4_authentication_states": ["auth-invalid-email", "auth-unverified-login", "auth-google-cancelled"],
}

BOARD_TIMES = [
    "234532", "234611", "234651", "234829", "234921", "234949",
    "235029", "235130", "235208", "235237", "235304",
]
VIEWPORT = (390, 884)


def capture_path(directory, stem):
    path = directory / f"{stem}.png"
    with Image.open(path) as image:
        if image.size != VIEWPORT:
            raise ValueError(f"{path} has viewport {image.size}, expected {VIEWPORT}")
        image.verify()
    return path


def overlays(reference, screenshot):
    with Image.open(reference) as ref, Image.open(screenshot) as actual:
        if ref.size != VIEWPORT:
            raise ValueError(f"Unexpected source viewport {ref.size} in {reference}")
        ref = ref.convert("RGB")
        actual = actual.convert("RGB")
        delta = ImageChops.difference(ref, actual)
        red, green, blue = delta.split()
        max_channel = ImageChops.lighter(ImageChops.lighter(red, green), blue)
        overlay = Image.blend(ref, actual, 0.5)
        heatmap = ImageOps.colorize(
            ImageOps.grayscale(delta), "#141319", "#fff3a0", mid="#b64136", midpoint=95
        )
        metrics = {
            "rgb_mean_absolute_error": round(sum(ImageStat.Stat(delta).mean) / 3, 2),
            "pixels_any_channel_above_32_pct": round(
                100 * sum(max_channel.histogram()[33:])
                / (VIEWPORT[0] * VIEWPORT[1]), 2
            ),
        }
    return overlay, heatmap, metrics


def figure(path, caption):
    return (
        f'<figure><a href="{path}"><img src="{path}" alt="{html.escape(caption)}" '
        f'loading="lazy"></a><figcaption>{html.escape(caption)}</figcaption></figure>'
    )


def report_html(rows):
    nav = "".join(
        f'<a href="#{row["id"]}">{html.escape(row["title"])}</a>' for row in rows
    )
    sections = []
    for i, row in enumerate(rows, 1):
        name, title = row["id"], row["title"]
        original = f"reference/{name}"
        capture = f"flutter/{name}"
        supplements = "".join(figure(p, c) for p, c in row["supplemental"])
        expanded = f'<details><summary>Additional states</summary><div class="panels">{supplements}</div></details>' if supplements else ""
        sections.append(f'''<section id="{name}"><h2>{i}. {html.escape(title)}</h2>
<p>{html.escape(row["fixture"])}</p>
<p>{html.escape(row["observation"])}</p>
<div class="panels">{figure(f"{original}/board.webp", "Original photographic board")}
{figure(f"{capture}/{row['full_file']}", f"Fresh Flutter · {row['flutter_height']} px full content")}</div>
<details><summary>Registered viewport, overlay and heatmap</summary>
<p>Both viewport images are 390 × 884. Mean absolute RGB error {row['rgb_mean_absolute_error']} / 255.
The source viewport uses the supplied HTML geometry. Hosted image availability, changed content, font rasterization and the native controls contribute to this measurement.</p>
<div class="panels">{figure(f"{original}/viewport.png", "Source HTML viewport")}
{figure(f"{capture}/viewport.png", "Flutter viewport")}
{figure(f"comparison/{name}/overlay.png", "50% overlay")}
{figure(f"comparison/{name}/heatmap.png", "Pixel error heatmap")}</div>
<p><a href="{original}/full.png">Full HTML rendering</a> ·
<a href="{original}/original.html">Original HTML</a> ·
<a href="{original}/css.json">Measured HTML boxes and styles</a></p></details>
{expanded}</section>''')
    return f'''<!doctype html><html lang="en"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Darmalton · Stitch visual audit</title>
<style>
*{{box-sizing:border-box}}body{{background:#f8f5ef;color:#181715;margin:0;font:16px/1.5 system-ui,sans-serif}}
main{{max-width:1100px;margin:auto;padding:32px 20px}}a{{color:#963b22}}
nav{{display:flex;flex-wrap:wrap;gap:10px 18px}}section{{background:#fff;border:1px solid #e7ded3;border-radius:16px;margin:20px 0;padding:16px}}
h2{{margin:0}}.panels{{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,300px),1fr));gap:15px}}
figure{{margin:0}}img{{display:block;width:100%;height:auto;max-width:390px;margin:auto;border:1px solid #eee}}
figcaption{{font-size:13px;text-align:center;margin:6px 0 12px}}details{{border-top:1px solid #eee;padding:10px 0}}summary{{cursor:pointer;font-weight:600}}
</style><main><h1>Darmalton · 41 Stitch references</h1>
<p>Open a comparison to inspect the original board and the full fresh Flutter capture. Supplemental images show separate application states represented on composite boards.</p>
<p><a href="AUDIT.md">Change and verification notes</a> · <a href="coverage.csv">Coverage matrix</a> ·
<a href="manifest.json">Capture manifest</a></p><nav>{nav}</nav>
{"".join(sections)}</main></html>'''


def copy_image(archive, source, destination):
    archive.write(source, destination)
    with Image.open(source) as image:
        return image.height


def write_png(archive, name, image):
    buffer = io.BytesIO()
    image.save(buffer, format="PNG")
    archive.writestr(name, buffer.getvalue())


def package(root, references, run, downloads, boards, output):
    source_manifest = json.loads((references / "manifest.json").read_text(encoding="utf-8"))
    if set(FRAMES) != set(source_manifest) or FRAMES.keys() != OBSERVATIONS.keys():
        raise ValueError("The supplied Stitch index and audit catalogue differ")
    revision = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=root, text=True).strip()
    source_licenses = sorted({source["archive"] for source in source_manifest.values()})
    logs = ["final-storefront", "final-auth", "flutter-analysis", "flutter-tests", "android-build", "pixel-install"]
    for log in logs:
        if not (run / f"{log}.log").is_file():
            raise FileNotFoundError(run / f"{log}.log")
    tests = {
        name: re.sub(r"\x1b\[[0-9;]*m", "", (run / f"{name}.log").read_text(encoding="utf-8", errors="replace"))
        for name in logs
    }
    for name in ["final-storefront", "final-auth", "flutter-tests"]:
        if "All tests passed!" not in tests[name]:
            raise ValueError(f"{name} has no successful result")
    if "No issues found" not in tests["flutter-analysis"]:
        raise ValueError("Flutter analysis was not clean")
    if "BUILD SUCCESSFUL" not in tests["android-build"] or "Existing installation preserved: true" not in tests["pixel-install"]:
        raise ValueError("The signed build and in-place installation need verification")
    for name in ["backend-checks", "website-checks", "compose-check", "local-smoke"]:
        path = run / f"{name}.log"
        if path.is_file():
            tests[name] = path.read_text(encoding="utf-8", errors="replace")

    rows = []
    with zipfile.ZipFile(output, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=5) as archive:
        for source in source_licenses:
            archive.write(downloads / source, f"original-exports/{source}")
        for time in BOARD_TIMES:
            name = f"Screenshot 2026-12-10 {time}.png"
            archive.write(boards / name, f"supplied-boards/{name}")
        archive.write(root / "mobile/test/fixtures/stitch/README.md", "fixtures/README.md")
        for photo in sorted((root / "mobile/test/fixtures/stitch/photos").glob("*.webp")):
            archive.write(photo, f"fixtures/photos/{photo.name}")
        for name, (title, fixture, *auth_stem) in FRAMES.items():
            auth = bool(auth_stem)
            directory = run / ("auth-final" if auth else "final")
            stem = auth_stem[0] if auth else name
            screenshot = capture_path(directory, stem)
            metadata = {} if auth else json.loads((directory / f"{stem}.json").read_text(encoding="utf-8"))
            if not auth and tuple(metadata["viewport"]) != VIEWPORT:
                raise ValueError(f"Capture metadata does not match viewport for {name}")
            full = directory / f"{stem}-full.png" if metadata.get("scrollPixels", 0) else screenshot
            full_file = "viewport.png" if full == screenshot else "full.png"
            source = references / name
            for old, new in {
                "board.webp": "board.webp", "original.html": "original.html",
                "browser.png": "viewport.png", "browser-full.png": "full.png", "css.json": "css.json",
            }.items():
                archive.write(source / old, f"reference/{name}/{new}")
            archive.write(screenshot, f"flutter/{name}/viewport.png")
            capture_height = VIEWPORT[1] if full == screenshot else copy_image(archive, full, f"flutter/{name}/full.png")
            if capture_height != VIEWPORT[1] + metadata.get("scrollPixels", 0):
                raise ValueError(f"Full capture height is inconsistent for {name}")
            overlay, heatmap, metrics = overlays(source / "browser.png", screenshot)
            write_png(archive, f"comparison/{name}/overlay.png", overlay)
            write_png(archive, f"comparison/{name}/heatmap.png", heatmap)
            extra = []
            for sub in SUPPLEMENTAL.get(name, []):
                sub_path = capture_path(directory, sub)
                path = f"states/{sub}.png"
                archive.write(sub_path, path)
                if not auth:
                    sub_metadata = json.loads((directory / f"{sub}.json").read_text(encoding="utf-8"))
                    if sub_metadata["scrollPixels"]:
                        path = f"states/{sub}-full.png"
                        archive.write(directory / f"{sub}-full.png", path)
                extra.append((path, sub.removeprefix("states-").removeprefix("auth-").replace("-", " ").capitalize()))
            rows.append({
                "id": name, "title": title, "fixture": fixture, "observation": OBSERVATIONS[name],
                "viewport_width": VIEWPORT[0],
                "viewport_height": VIEWPORT[1], "flutter_height": capture_height,
                "html_document_height": source_manifest[name]["documentHeight"],
                "source_archive": source_manifest[name]["archive"],
                "capture": f"flutter/{name}/{full_file}", "full_file": full_file,
                "viewport_sha256": hashlib.sha256(screenshot.read_bytes()).hexdigest(),
                "scroll_segments": metadata.get("segments", 1),
                "supplemental": extra, **metrics,
            })

        matrix = io.StringIO()
        writer = csv.DictWriter(matrix, fieldnames=rows[0].keys())
        writer.writeheader()
        writer.writerows(rows)
        for name, value in tests.items():
            value = value.replace(str(root), "[workspace]").replace(root.as_posix(), "[workspace]")
            archive.writestr(f"verification/{name}.log", value)
        audit = (root / "docs/qa/stitch-final-visual-audit.md").read_text(encoding="utf-8")
        archive.writestr("AUDIT.md", audit.replace("{{FINAL_COMMIT}}", revision))
        archive.writestr("manifest.json", json.dumps({"commit": revision, "frames": rows}, ensure_ascii=False, indent=2))
        archive.writestr("coverage.csv", matrix.getvalue().encode("utf-8-sig"))
        archive.writestr("index.html", report_html(rows))

    with zipfile.ZipFile(output) as archive:
        bad_file = archive.testzip()
        if bad_file:
            raise ValueError(f"Failed archive verification at {bad_file}")
    print(f"{len(rows)} primary captures, {sum(len(row['supplemental']) for row in rows)} supplemental states")
    print(f"{output} ({output.stat().st_size:,} bytes)")


def main():
    root = Path(__file__).resolve().parents[1]
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--references", type=Path, required=True)
    parser.add_argument("--run", type=Path, required=True)
    parser.add_argument("--downloads", type=Path, default=Path.home() / "Downloads")
    parser.add_argument("--boards", type=Path, default=Path.home() / "Pictures/Screenshots")
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    if shutil.which("git") is None:
        parser.error("Git is required to record the current revision")
    package(root, args.references, args.run, args.downloads, args.boards, args.output)


if __name__ == "__main__":
    main()
