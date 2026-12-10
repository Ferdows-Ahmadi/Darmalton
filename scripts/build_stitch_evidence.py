"""Build the offline frame-by-frame review gallery from the supplied screenshot boards."""

import argparse
from html import escape
from pathlib import Path
import re
from PIL import Image

# Board number, source column, visible upper/lower panel bounds, capture names.
# Each crop comes from the supplied board. All candidate images come from the emulator.
BOARDS = [
    (
        "47bd5ab4",
        [
            (9, 333, 8, 743, "v4_recovery_forgot_inbox", "fa-forgot"),
            (417, 741, 8, 743, "v4_recovery_new_password_states", "fa-new-password"),
            (824, 1149, 8, 879, "v4_authentication_states", "fa-auth-validation"),
            (1232, 1557, 8, 743, "v3_search_filters_sorting", "fa-search"),
        ],
    ),
    (
        "d4c25939",
        [
            (11, 367, 36, 840, "v3_order_confirmation", "fa-order-confirmation"),
            (456, 811, 36, 840, "v3_detailed_receipt", "fa-receipt"),
            (902, 1257, 36, 844, "v3_prescription_history_details", "fa-rx-record"),
            (1390, 1745, 41, 845, "v4_recovery_email_sent", "fa-recovery-sent"),
        ],
    ),
    (
        "3a8e997b",
        [
            (16, 227, 6, 932, "v3_homepage_final", "fa-home"),
            (309, 521, 25, 587, "v3_catalog_final", "fa-catalog"),
            (587, 799, 31, 707, "v3_product_details_final", "fa-product"),
            (880, 1092, 23, 713, "v3_prescription_final", "fa-rx"),
        ],
    ),
    (
        "dd13b07f",
        [
            (8, 326, 14, 870, "v3_cart_final", "fa-cart"),
            (365, 681, 117, 834, "v3_add_edit_address_coverage", "fa-edit-address"),
            (720, 1036, 117, 833, "v4_onboarding_3_delivery", "fa-onboarding-3"),
            (1067, 1384, 117, 833, "v4_recovery_link_expired", "fa-recovery-expired"),
        ],
    ),
    (
        "b4f52002",
        [
            (27, 295, 76, 834, "v3_orders_final", "fa-orders"),
            (363, 631, 76, 795, "v3_order_tracking", "fa-tracking"),
            (691, 959, 76, 683, "v3_favorites_final", "fa-favorites"),
            (1062, 1330, 55, 664, "v3_splash", "fa-splash"),
        ],
    ),
    (
        "ff3e8aa6",
        [
            (16, 271, 16, 679, "v3_account_final", "fa-profile"),
            (342, 597, 18, 595, "v3_edit_profile_final", "fa-profile-edit"),
            (
                663,
                918,
                17,
                905,
                "v3_edit_profile_medical_expanded",
                "fa-medical-expanded",
            ),
            (1000, 1255, 8, 584, "v3_delivery_addresses_final", "fa-addresses"),
        ],
    ),
    (
        "e017d1fe",
        [
            (17, 368, 43, 838, "v4_onboarding_1_discover", "fa-onboarding-1"),
            (452, 803, 43, 838, "v4_password_reset_success", "fa-password-changed"),
            (880, 1231, 76, 873, "v3_checkout_final", "fa-checkout"),
            (1346, 1696, 62, 859, "v4_onboarding_2_prescriptions", "fa-onboarding-2"),
        ],
    ),
    (
        "7dbffcf8",
        [
            (5, 308, 92, 776, "v4_register", "fa-register"),
            (385, 687, 92, 776, "v4_email_verification", "fa-email-check"),
            (819, 1121, 59, 804, "v3_customer_support_final", "fa-support"),
            (1198, 1500, 58, 743, "v3_support_chat", "fa-support-chat"),
        ],
    ),
    (
        "aa6b3c77",
        [
            (16, 350, 24, 783, "v3_empty_loading_system_states", "fa-no-results"),
            (433, 768, 19, 779, "v4_email_verified", "fa-email-verified"),
            (
                852,
                1188,
                23,
                783,
                "v4_verification_link_expired",
                "fa-verification-expired",
            ),
            (1287, 1624, 63, 817, "v4_sign_in", "fa-login"),
        ],
    ),
    (
        "f0061cff",
        [
            (28, 381, 30, 832, "v3_notifications_details", "fa-notifications"),
            (
                471,
                825,
                30,
                829,
                "v3_account_security_email_password_deletion",
                "fa-account-security",
            ),
            (914, 1268, 29, 831, "v3_privacy_policy_support_history", "fa-privacy"),
            (
                1357,
                1711,
                29,
                831,
                "v3_order_cancellation_refund_media_viewer",
                "fa-refund-completed",
            ),
        ],
    ),
    ("cc0bcc67", [(27, 395, 36, 869, "v4_welcome", "fa-welcome")]),
]
ROOT = Path(__file__).resolve().parents[1] / "docs/qa/stitch-terracotta"
RELATED = {
    "v3_homepage_final": ("en-home", "en-home-360", "fa-home-430", "en-home-430"),
    "v3_catalog_final": ("fa-catalog-430", "en-catalog-360"),
    "v3_search_filters_sorting": (
        "fa-search-filters",
        "fa-search-sort",
        "fa-no-results",
    ),
    "v3_order_cancellation_refund_media_viewer": (
        "fa-cancelled-order",
        "fa-delivered-order",
        "fa-cancellation",
    ),
    "v3_empty_loading_system_states": ("fa-favorites-empty", "fa-cart-empty"),
    "v3_privacy_policy_support_history": ("fa-support-chat", "fa-terms"),
    "v3_notifications_details": ("fa-notification-detail",),
    "v3_add_edit_address_coverage": ("fa-new-address",),
    "v3_checkout_final": ("en-checkout", "optimized-checkout"),
    "v3_prescription_history_details": (
        "optimized-prescription-reviewed",
        "optimized-private-attachment",
    ),
    "v3_prescription_final": (
        "optimized-prescription-selected",
        "optimized-prescription-preview",
        "optimized-prescription-submitted",
    ),
    "v3_cart_final": ("optimized-authorized-cart",),
    "v3_order_confirmation": (
        "optimized-order-confirmation",
        "optimized-prescription-order",
    ),
    "v3_detailed_receipt": ("optimized-order-receipt",),
}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument(
        "--source-dir",
        type=Path,
        help="Directory containing the original supplied codex-clipboard PNGs. Omit if reference crops already exist.",
    )
    args = p.parse_args()
    refs = ROOT / "reference"
    refs.mkdir(exist_ok=True)
    text = (ROOT / "FRAMES.md").read_text("utf-8")
    inventory = set(re.findall(r"\| `(v[34]_[a-z0-9_]+)` \|", text))
    seen = set()
    tiles = []
    matched = set()
    for fileid, rows in BOARDS:
        if args.source_dir:
            image = Image.open(
                next(args.source_dir.glob(f"codex-clipboard-{fileid}-*.png"))
            )
        for left, right, top, bottom, frame, shot in rows:
            seen.add(frame)
            if args.source_dir:
                image.crop((left, top, right, bottom)).save(
                    refs / f"{frame}.webp", quality=92, method=4
                )
            if not (refs / f"{frame}.webp").is_file():
                raise RuntimeError("Reference missing: " + frame)
            source = f"reference/{frame}.webp"
            capture = f"emulator/{shot}.png"
            if (ROOT / capture).is_file():
                matched.add(shot)
                compared = f'<figure><a href="{capture}"><img loading="lazy" alt="Emulator screen" src="{capture}"></a><figcaption>Emulator · {escape(shot)}</figcaption></figure>'
            else:
                compared = '<p class="missing">No matching emulator capture in this package.</p>'
            extras = " · ".join(
                f'<a href="emulator/{other}.png">{escape(other)}</a>'
                for other in RELATED.get(frame, ())
                if (ROOT / "emulator" / (other + ".png")).is_file()
            )
            tiles.append(
                f'<article id="{frame}"><h2>{escape(frame)}</h2><div class="pair"><figure><a href="{source}"><img loading="lazy" alt="Approved reference" src="{source}"></a><figcaption>Supplied board</figcaption></figure>{compared}</div><p>{extras}</p></article>'
            )
    if seen != inventory:
        raise ValueError(
            "Frame inventory and board mapping disagree: " + str(seen ^ inventory)
        )
    more = []
    for f in sorted((ROOT / "emulator").glob("*.png")):
        if f.stem not in matched:
            more.append(f'<a href="emulator/{f.name}">{escape(f.stem)}</a>')
    html = (
        """<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>Darmalton · local review</title><style>
    *{box-sizing:border-box}body{max-width:1500px;margin:auto;background:#faf7f2;color:#181715;padding:24px;font:16px/1.45 system-ui}
    h1{margin:0}header p{max-width:82ch}h2{font-size:.9rem;overflow-wrap:anywhere}main{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(380px,100%),1fr));gap:15px}
    article{border:1px solid #e7e2d9;border-radius:13px;padding:12px;background:white}.pair{display:grid;grid-template-columns:1fr 1fr;gap:7px}figure{margin:0;text-align:center}figure img{max-width:100%;height:340px;object-fit:contain;object-position:top}figcaption,.missing{color:#645f57;font-size:.8rem}a{color:#963b22}footer a{display:inline-block;margin:4px 10px 4px 0}
    </style><header><h1>Darmalton · emulator review</h1><p>Each pair shows a supplied Stitch reference and an Android capture. Select an image for full size. A capture shows one viewport and one state. The reference may show an entire scrolling screen or several states together. Product content, stock and order details come from the isolated Django API. See REVIEW.md for acceptance limits.</p></header><main>"""
        + "".join(tiles)
        + "</main><footer><h2>Additional emulator captures</h2>"
        + "".join(more)
        + "</footer></html>"
    )
    (ROOT / "index.html").write_text(html, encoding="utf-8")
    print(
        f"{len(seen)} supplied frames; {len(matched)} primary capture matches; {len(more)} additional captures"
    )


if __name__ == "__main__":
    main()
