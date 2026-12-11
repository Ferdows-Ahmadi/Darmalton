# Darmalton Stitch fidelity audit

All 41 supplied frames are in scope, including the homepage. This review records the changes made and the differences still visible. The checkpoint `stitch-fidelity-checkpoint-20261211` resolves to `6bd474e6da3d95c57c55d87da99c6adee0cb314d`.

The [audit gallery](../../../tmp/stitch-fidelity/index.html) links each supplied photographic board, the original HTML rendered at 390 × 884, its full-page browser capture, and the historical Android capture. The three archives contained 16, 16 and 9 unique exports. Playwright recorded computed CSS and bounding boxes for 2,788 rendered elements, including controls, images, type, whitespace, borders and layout direction. The manifest records the archive and SHA-256 for every frame. Twelve HTML documents extend past the viewport. The original boards remain the source for photographic composition. Archived image URLs are listed in the CSS records. The raw comparison loads local copies of Vazirmatn and Material Symbols Outlined and leaves hosted photo requests disabled. [Original route inventory](../stitch-terracotta/FRAMES.md) · [Browser manifest](../../../tmp/stitch-fidelity/manifest.json)

## Release preparation follow-up

The [41-frame comparison](../../../tmp/stitch-publish-fidelity/index.html) pairs every supplied board with a fresh application capture. It contains 17 Android captures, 23 Flutter viewports and one full homepage scroll. The homepage prescription strip now begins at the reference position of 976 logical pixels. The shared workflow headers use the export heights and separators. The onboarding gradients and typography follow the export values. Profile editing groups personal details and keeps Save visible. Notifications use terracotta filters and neutral cards while preserving the unread filter and device settings.

The Pixel showed two units of `MED-0008` at 160 AFN and an enabled cart action. The same Android flow added the exact two-pack line and displayed 160 AFN in the cart. The previous API required a photo-manifest match for purchases in the isolated catalogue. Eligibility now comes from the isolated API mode independently of imagery. A dedicated order check added two units, increased the cart line to three, received the 240 AFN quote and accepted receipt, verified idempotent replay and cancelled the order. Commercial eligibility stays server-enforced. [Pixel quantity control](../../../tmp/stitch-publish-fidelity/Pixel-quantity-two.png) · [Android cart](../../../tmp/stitch-publish-fidelity/native/fa-cart.png)

The original Stitch project displayed its embedded photographs. The browser rejected exporting those embedded files. The original boards remain the visual comparison, and exact photography parity requires the original image files. Product imagery, case-specific live content and additional composite states remain visible in the comparisons.

The [updated 41-screen comparison](../../../tmp/darmalton-live-release/visual-audit.html)
refreshes the homepage, profile editor, optional health form, and support
history. The homepage uses the Stitch navigation wording, grouped Dari prices,
and the smaller prescription badge. The health form now stores blood group,
conditions and an emergency number through the customer’s authenticated
profile endpoint. Support history and privacy share the reference’s tabbed
layout, with real conversation statuses and access to each thread. The gallery
retains earlier captures for other frames. The separate name fields, native
safe areas, live record content, and missing original photographs still prevent
pixel-level acceptance.

## Earlier homepage measurements

- Recreated the first carousel photograph from the source board, including the inset terracotta tray, amber bottle and jar, white thermometer, and light fabric. The family and prescription photographs retain the color and framing work in the checkpoint. The generated first-slide photograph still differs from the original in lighting and texture.
- Matched the 109 px header and 362 × 40 px search field at 390 px, the 362 × 176 px hero at x=14/y=117, the 16 px hero radius, the stretched badge, the 32 px hero action, the 6 px dot height, the 56 px category circles and the 8–10 px image padding on the regular tiles. The category and shelf viewports clip at the 14 px gutter. Action paint aligns with the reference inside the native touch regions.
- Switched the homepage and shared workflow controls to the source symbol family. Registered the 600-weight Vazirmatn face. The family action now hugs its label. The homepage navigation uses the outlined category, favourites, order and account symbols with a filled active symbol.
- Checkout eligibility, live prices, offers, stock, cart counts and unread state still supply the visible data. The original board contains sample discounts, prices and badge counts. The matched widget run uses the fixed product names and prices with generic image fallbacks. The Pixel run uses the isolated review catalogue and its pack images.
- Residual differences include the substitute editorial and package photographs, font rasterization, native safe areas, localisation and live data. The secondary homepage sections vary with available products and the review account's recently viewed items. The board advertises delivery speed that the app does not promise.
- Alignment at 390 px moved the popular image row from y=672 to y=676, matching the browser. The family tile now starts at y=1258 and measures 362 × 114 px, against y=1258.5 and 362 × 114 px in the reference. The service footer begins at y=1551, within 0.5 px. The prescription strip begins 2 px below its browser position. The control geometry table includes native touch boxes and whole-rail bounds where paint and interaction differ.

[Matched homepage viewport](../../../tmp/stitch-fidelity/home/comparison-390x884.png) · [Full fixture composition](../../../tmp/stitch-fidelity/home/comparison-full.png) · [Measured bounds](../../../tmp/stitch-fidelity/home/geometry.md) · [Viewport overlay](../../../tmp/stitch-fidelity/home/overlay-390x884.png) · [Viewport heatmap](../../../tmp/stitch-fidelity/home/heatmap-390x884.png)

## Earlier coverage matrix

Each row covers one HTML export and the corresponding photo board. The evidence column records the capture source at the earlier checkpoint. The 41-frame comparison linked above supplies the current captures. Several boards combine examples from multiple exclusive states or place content below the fold.

| Stitch frame | Flutter surface | Capture | Remaining visual differences and evidence limits |
| --- | --- | --- | --- |
| `v3_homepage_final` | `/catalogue`, carousel, search shortcut, shelves, bottom bar | Current viewport and full fixture, Pixel | Generated and catalogue photographs differ from the original assets. The fixture and board use different badges and offer availability. |
| `v3_splash` | `/splash`, native launch | Historical Android | Native inset and launch timing change the view. The attribution baseline differs from the board. |
| `v4_onboarding_1_discover` | `/onboarding`, page 1 | Current auth fixture | Replacement photo has a different crop, objects and shadows. Language and skip control treatment and type spacing still differ. |
| `v4_onboarding_2_prescriptions` | `/onboarding`, page 2 | Current auth fixture | Replacement pharmacist, gesture and framing differ. Text wrapping follows the app copy. |
| `v4_onboarding_3_delivery` | `/onboarding`, page 3 | Current auth fixture | The hand, parcel and packs use replacement photography. Gradient, labels and safe-area placement differ. |
| `v4_welcome` | `/welcome` | Current auth fixture | Replacement bottle arrangement, light and crop differ. Secondary and Google border treatment and guest alignment differ. |
| `v4_sign_in` | `/login` | Current auth fixture | Example credentials are absent from the new-session screen. Footer spacing and the Google button differ. |
| `v4_register` | `/register` | Current auth fixture | Initial empty values and consent follow real form state. CTA disabled state, password guidance and footer positions differ from the filled board. |
| `v4_email_verification` | `/account/email/pending` and verification outcomes | Current auth fixture | Restored concentric rings and address pill. Resend, change-address and back actions retain the real app's timing and layout. |
| `v4_email_verified` | `/account/confirm`, verification accepted | Current auth fixture | Restored a centered header and ringed success mark. Button continues to sign-in when the app has no session. |
| `v4_verification_link_expired` | `/account/confirm`, verification rejected | Current auth fixture | Ringed expired-link mark matches the reference family. Copy still covers both expired and invalid links. |
| `v4_recovery_forgot_inbox` | `/account/email/forgot` and recovery response | Current auth fixture | Empty field and persistent bottom back action differ from the filled sample. The inbox outcome is captured separately. |
| `v4_recovery_email_sent` | Accepted password-reset request | Current auth fixture | Ringed mark and masked address are visible. Privacy-preserving conditional delivery wording and resend/edit actions change the layout. |
| `v4_recovery_new_password_states` | `/account/confirm`, reset fields and validation | Current auth fixture | Password strength and mismatch examples in the composite need separate captures. Field labels and the back action differ. |
| `v4_password_reset_success` | `/account/confirm`, reset accepted | Current auth fixture | Restored the ringed success mark and centered header. System insets and explanatory line wrapping differ. |
| `v4_recovery_link_expired` | `/account/confirm`, reset rejected | Current auth fixture | Dedicated shield glyph and recovery route are preserved. Copy still covers invalid and consumed links. |
| `v4_authentication_states` | Sign-in and registration validation, account/session and cart state | Current sign-in validation fixture | The board collects duplicate accounts, Google errors, expired sessions, progress and guest cart merge. The capture demonstrates inline validation only. |
| `v3_catalog_final` | `/categories`, `/search` | Current Pixel catalogue and historical Android | Filter and count placement and grid density differ. Review catalogue packs are separate from the pictured assortment. |
| `v3_search_filters_sorting` | `/search`, suggestions, filters and sort sheets | Historical Android and sheets | Results carry actual counts. The full board's recent and popular searches, populated overlay and all sorting states lack matched captures. |
| `v3_product_details_final` | `/medicines/:id`, gallery, exact variants, lower panels | Pixel review follow-up | The review photo recreates the board composition. Native safe areas, test labels, available recommendations and exact catalogue metadata affect the final rendering. |
| `v3_favorites_final` | `/favorites`, saved packs and filters | Current Pixel entry state and historical Android | The historical capture contains one saved pack. The board's six-card population, photo types and selected-chip arrangement still need an equivalent fixture. |
| `v3_prescription_final` | `/prescription`, attachment picker and review | Historical Android and isolated submission run | Replacement pharmacist composition, upload stage, choice rows and history density differ. Platform picker chrome depends on Android. |
| `v3_prescription_history_details` | Owner history, record, private attachment | Historical Android and isolated review run | The source combines an under-review attachment preview, pharmacist text and another record. The isolated review uses different prescription data and photo. |
| `v3_cart_final` | `/cart`, stock and prescription eligibility | Current commerce fixture | The source has three packs, an approved prescription, voucher and recommendations. Fixture quantities, delivery state, pricing and photos differ. |
| `v3_checkout_final` | `/checkout`, address, methods, quote and summary | Current commerce fixture | Method availability follows the quote. The sample shows express delivery and a richer totals and item state. |
| `v3_order_confirmation` | `/orders/:id/confirmation` | Current commerce fixture | Order identity and fixture data differ. The reference's delivery estimate requires a backend ETA. |
| `v3_detailed_receipt` | `/orders/:id/receipt` | Current commerce fixture | Amounts and line items come from the saved order. Recipient and totals density, native share sheet and empty rows differ. |
| `v3_orders_final` | `/orders`, filters and status | Current commerce fixture | The reference lists more orders and denser cards across several backend states. |
| `v3_order_tracking` | `/orders/:id`, tracking timeline | Current commerce fixture | Courier location, name, arrival time and contact in the board depend on actual server data. The fixture exercises the unavailable-map state. |
| `v3_order_cancellation_refund_media_viewer` | `/orders/:id/returns`, media viewers | Current returns fixture and historical refund capture | The composite includes a cancellation choice, refund and product media. The fixture shows the delivered order without a recorded return. Those states require separate fixtures. |
| `v3_delivery_addresses_final` | `/addresses` and current coverage | Current commerce fixture | Two saved addresses versus three. Coverage notice, address labels and quick-action density differ. |
| `v3_add_edit_address_coverage` | `/addresses/new`, `/addresses/:id/edit`, map | Current commerce fixture and historical edit | Filled edit form and selected map point remain separate from the new-address fixture. Field order and map preview differ. |
| `v3_account_final` | `/profile`, profile actions and settings | Historical Android | Avatar, badge counts, editing treatment and menu grouping differ. Lower account actions are outside the single historical viewport. |
| `v3_edit_profile_final` | `/settings/profile` | Pixel review follow-up | The avatar now supports photo selection and removal. The reference separates profile information in a white section card. Field values and the inset differ. |
| `v3_edit_profile_medical_expanded` | Profile optional medical section | Historical Android | The app supports allergies and pharmacist notes. Reference blood group, chronic condition and emergency contact fields have no matching client fields. |
| `v3_account_security_email_password_deletion` | `/settings/security`, updates and deletion | Historical Android | Account deletion, email change and password controls require separate captures with matching field state. Grouping differs from the combined board. |
| `v3_notifications_details` | `/notifications`, per-notification destination | Historical Android | Counts, filters, accent styling and actual notification links differ. The sampled destination is tracking. |
| `v3_privacy_policy_support_history` | `/settings/privacy`, support history in `/settings/help` | Historical Android | Current privacy and support are separate surfaces. The original board includes tabs and open/resolved conversations. |
| `v3_customer_support_final` | `/settings/help`, topics, FAQ and history | Historical Android | Photo crop, agent card, topic geometry and FAQ expansion differ. The photo board shows a phone action and an expanded answer. |
| `v3_support_chat` | `/settings/help`, opened conversation | Historical Android | Messages come from real thread data. The photo board's attached document, header actions and composer placement differ. |
| `v3_empty_loading_system_states` | Shared messages, loading, empty, retry and permission UI | Historical no-result and empty captures | The composite additionally includes maintenance, permission denial, network, stock and snackbars. The captures show search, empty cart and empty favourites only. |

## Product details and profile photo follow-up

The new Paracetamol sample follows the supplied product board. The gallery uses two generated photographs of the synthetic 500 mg pack. The first prompt specified a cream carton and detached silver blister on warm beige stone, with soft natural shadows, neutral fabric and a sprig at the edge. The second prompt specified a closer pack-and-blister photograph on a clean, bright studio surface. Each variant keeps its own image and price. Variants without a source image display a pack-type illustration.

The isolated API exposes the sample after migrating `pharmacy.emulator_settings` and running `scripts/prepare_stitch_detail_fixture.py`. A review build and `DARMALTON_REVIEW_SIMULATE_PURCHASES=true` enable simulated checkout for the review catalogue. The Pixel added two units of the 250 mg variant at 65 AFN each. A dedicated review account completed the Django quote, receipt, replay and cancellation flow. Production uses the commercial dispensing rules.

The Pixel test selected a synthetic image through the Android photo picker, displayed it in Edit Profile, retrieved the private JPEG through the authenticated endpoint and removed it. Profile photo controls are implemented in Flutter. The API contract documents the authenticated media endpoint.

The review build accepts `-GoogleClientId` or `GOOGLE_CLIENT_ID`. Darmalton Dev uses its existing Web client, **Darmalton Backend Dev**, as the Flutter and Django audience. The added Android client, **Darmalton Pixel Review**, registers package `com.darmalton.pharmacy.review` and signing SHA-1 `BD:4D:CE:E9:B5:D6:3B:FC:20:2B:B1:CF:55:80:01:37:C8:4A:2F:77`. The project uses its existing testing audience. On the Pixel, Django issued a nonce-bound challenge, accepted the real Google token and restored the signed-in session after a cold launch. The installed APK hash matched the local [review APK](../../../tmp/stitch-product-account/Darmalton-Stitch-Google-Review.apk). [Google Sign-In for Flutter on Android](https://pub.dev/packages/google_sign_in_android)

## Asset inventory

- `mobile/assets/stitch/home-care-board.webp` is 1,086 × 527 px, generated with built-in ImageGen using the supplied homepage board. The file is an editorial reconstruction. [Image prompt](#daily-care-photo-prompt)
- The prior editorial images, wordmark and eight category board crops remain in [`mobile/assets/stitch`](../../../mobile/assets/stitch). The included logo has the approved brand shape from the supplied artwork. Its in-app rendering uses the existing cropped WebP.
- Synthetic pack images in the isolated Django review catalogue use the existing [183-image manifest](../../../design/stitch-review-product-photos/manifest.json), with each temporary image bound to its exact review SKU. Production uses its current exact-SKU eligibility and photo sources.
- Material Symbols Outlined was subset to 48 glyphs from Google revision `10ecc14790612ca8fd164e3f4ffe9c16fc50d5b7`, including the fill axis for active icons. Its [license](../../../mobile/assets/fonts/MaterialSymbols-LICENSE.txt) ships with the source. Vazirmatn 600 comes from the same v33.003 family as the bundled regular, medium and bold weights. [Material Symbols upstream](https://github.com/google/material-design-icons/tree/10ecc14790612ca8fd164e3f4ffe9c16fc50d5b7/variablefont)

## Earlier verification boundaries

The audit includes fresh fixture captures for 25 of the 41 frames, including the homepage, 15 authentication frames and nine commerce frames. The historical Android images record earlier functionality and layout. The gallery has 24 same-viewport raw overlays for the auth and commerce fixtures. These reflect different sample data and omitted hosted images as well as layout. The separate normalized homepage comparison uses the earlier substitute hero and category artwork with pack photos hidden. Mean absolute RGB error against this normalization was 8.65 → 10.16 at the top viewport, where the hero photo changed, and 9.56 → 9.20 on the full fixture. The photographic board and measured geometry carry the visual acceptance criteria. Other Flutter scrolling screens still need full-page captures and aligned overlays. Independent visual acceptance remains open for the differences in the matrix.

## Earlier validation and device evidence

| Check | Result |
| --- | --- |
| Flutter | Analysis clean. All 674 regression tests passed. Homepage fixture rendered at 360, 390 and 430 logical pixels. Nine commerce screens rendered in Dari RTL and English LTR at each width. |
| Django | System check, migration consistency and Ruff passed. SQLite suite passed 362 tests with four PostgreSQL row-lock checks skipped. |
| Integrated API journey | A disposable, loopback-only Django instance with file-based email passed registration and verification, catalogue, cart, delivery address, checkout, admin confirmation and customer order-status refresh. The synthetic seeded pack was exposed under a QA SKU only in the disposable database. |
| Website and Compose | Website lint, TypeScript, 127 tests and production build passed. The build logged local API connection warnings during static generation. `docker compose config -q` passed. The website and Django sources were outside the visual changes. |
| Pixel 10 | Signed ARM64 review APK installed over the existing review package. Android retained app ID, data directories and first-install dates. The installed APK SHA-256 was `1acfad3265016bd646692b601890c5b65c8356275e2518ea24028f9e2779605f`, matching the delivered file. All three hero slides, the full homepage scroll, the catalogue and the favourites entry were captured. The app displayed populated review catalogue data and the USB-forwarded Django health endpoint returned `ok`. |

[Pixel install log](../../../tmp/stitch-fidelity/install-pixel.log) · [Pixel full homepage](../../../tmp/stitch-fidelity/pixel/full-home/full-home.png) · [Flutter suite](../../../tmp/stitch-fidelity/flutter-suite-final.log) · [Smoke results](../../../tmp/stitch-fidelity/smoke-result.log) · [Review APK](../../../tmp/stitch-fidelity/Darmalton-Stitch-fidelity-review.apk)

## Reproduce the captures

Run `python scripts/audit_stitch_references.py <three archives>` with Playwright and Edge installed. Pass `--vazirmatn-font` and `--symbols-font` to use local copies of the full variable fonts. The script rejects any archive inventory that differs from the 41 board crops. For the home measurements, use `STITCH_HOME_CAPTURE` on `test/stitch_home_golden_test.dart` as described in the [previous homepage test notes](../stitch-home-fidelity/REVIEW.md#repeat-the-checks), then pass those build labels to `compare_stitch_home.py`. `AUTH_FRAME_OUTPUT` on `test/auth_v2_test.dart` and `COMMERCE_FRAME_OUTPUT` with `RECORD_COMMERCE_FRAMES=true` and `COMMERCE_FRAME_HEIGHT=884` on `test/stitch_commerce_viewports_test.dart` record the current fixtures.

## Daily care photo prompt

> Create a clean text-free replacement editorial photograph for this user-owned pharmacy homepage design. Reference image is a screenshot of the intended crop and object placement; recreate only the photographic layer. Use a wide approximately 2.06:1 composition. In the LEFT 42% of the image, the entire circular warm terracotta tray is visible, inset an inch from the left and bottom, 39% of total canvas width. Three objects only: a small amber glass dropper with ivory bulb at left, squat amber glass jar and dark matte round lid at upper right, slim white digital thermometer across the front of tray pointing diagonally from lower left toward upper right. The tray must be completely visible, occluding none of the right 55% of the canvas. The background is neutral, light warm gray with subtle natural linen texture, gently becoming almost flat pale warm ivory-grey across the entire right half, no yellow or pink cast. Camera looks down around 45 degrees, soft diffused daylight and muted contact shadow towards the bottom-left. Reproduce the photographed composition and restrained contrast. No plants, strong shadows, tube, product labels, text, badge, buttons, dots, logos, border, interface or rounded corners. The whole canvas should be the photograph extending to the edges.
