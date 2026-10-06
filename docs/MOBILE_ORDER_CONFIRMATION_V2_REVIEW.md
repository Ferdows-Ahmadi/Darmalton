# Order Confirmation V2 — visually approved and frozen

Date: 2026-10-05. Repository: `C:\Users\AFerd\Documents\Darmalton`.
Visual approval and selective milestone commit authorized: 2026-10-06.
Baseline: `mobile-app-ui-rebuild` at
`8dc3eb1ee84c9b0d2b6b2d0601fab5f59b4cc9ff`.

## Scope

Compact nested confirmation based on the supplied English/Dari reference.
Shallow order-number block, read-only address/payment, compact exact-order
lines, final totals, optional prescription snapshot, and two actions. There is
no root navigation on confirmation. Success motion is a short fade/scale and
respects reduced motion. Safe-area padding and lazy order rows support longer
orders. The approved Home, Product Detail, Cart, Address and Checkout visuals
remain unchanged. Existing tracking was not redesigned.

## Authoritative data and navigation

- Only a successfully parsed `POST /orders/` response enters confirmation.
  Checkout still performs its existing stock/Rx preflight and submission guard.
- The receipt must be a typed `Order` with an ID matching the route. Opening or
  restoring the confirmation URL without that receipt redirects to existing
  owner-scoped order detail; it does not replay a success message.
- `id` is the exact order UUID used for tracking. `order_number` is displayed
  and copied without an added prefix or invented formatting, in LTR direction.
- `delivery_address` is the created-order snapshot. No saved address lookup,
  Change control, or Default badge is used.
- Names, strengths, forms, quantities and `line_total` come from `items`.
  `medicine_id` is used solely to look up optional media for that exact SKU.
  Live catalogue names, packs, prices, stock and prescription flags do not
  overwrite order snapshots. Medicine packaging is not mirrored or modified.
- Final amounts are `subtotal`, `delivery_fee`, `grand_total` and
  `currency_code`. A stored zero delivery fee is displayed as zero. No
  illustrative fee, discount or tax is added.
- `payment_method=CASH_ON_DELIVERY`, `payment_status=UNPAID` displays payment
  due on delivery. Only `PAID` displays paid; other supplied states remain
  separately represented.
- `prescription_id` and `prescription_status_snapshot` expose the status at
  placement, explicitly labelled as such. Approved is green, attention/expiry
  amber, cancellation/rejection coral and review neutral. No Rx status is
  inferred from names or fabricated for a non-Rx order.
- Track uses `context.go('/orders/<exact id>')`, the existing detail route.
  Continue uses `/catalogue`. Both screen and Android Back go safely to
  `/orders`, never back to a resubmittable Checkout. The Back glyph and physical
  position remain left in either locale.

## Backend limitations retained

The current OrderItem serializer does not store historical pack size, localized
medicine names or historical images. This pass does not change the schema or
invent those snapshots. Stored names remain exactly as supplied (including
English names in a Dari order); numeric strength and form use established UI
aliases. A current image may be read through the retained exact medicine ID;
missing images do not create placeholder medicine art or infer another SKU.

## Emulator review evidence

Actual app captures on `emulator-5554`, 1170 × 2532, English/Dari. These are
**synthetic test receipts**, not newly created or historical real orders.
The visible number `UI-TEST-RECEIPT-001` makes that distinction explicit.

The ignored `.dart_tool/order_confirmation_preview.dart` uses the real app
router and actual confirmation/existing tracking widgets, with isolated
provider overrides. All API get/post/patch/delete/upload methods throw.
Only previously read public images for exact SKU IDs load over HTTP. It does
not use saved-address or customer-state writes. The normal `lib/main.dart`
build has no fixture entry point.

- `tmp/order-confirmation-v2-review/confirmation-en.png`
- `tmp/order-confirmation-v2-review/confirmation-fa.png`
- `tmp/order-confirmation-v2-review/confirmation-en-lower.png`
- `tmp/order-confirmation-v2-review/confirmation-fa-lower.png`
- `tmp/order-confirmation-v2-review/confirmation-rx-en.png`
- `tmp/order-confirmation-v2-review/confirmation-to-tracking.mp4`

The non-Rx fixture uses MED-0058/MED-0059. The Rx fixture uses the real
prescription-required MED-0015 (Azithromycin 500 mg) with a test-only approved
snapshot. No backend prescription status or medicine flag was changed. No
existing local order has an Rx snapshot, so no real Rx order is claimed.
The recording shows confirmation into unchanged existing tracking for the
exact fixture ID. A real order submission was not performed for QA.

## Validation

- `flutter analyze --no-pub`: no issues.
- Focused confirmation/Checkout/Address tests: 49 passed.
- `flutter build apk --debug --no-pub`: normal production-entry debug build
  succeeded. Existing plugin Kotlin migration advisories are nonfatal.
- `git diff --check`: passed.
- Byte hashes of unrelated existing tracked/untracked files match the starting
  baseline. Only four intended existing files changed.
- Complete before/after address, cart-item, order, order-item and prescription
  values match. Local order count remains five; no order was created.
- At the visual review checkpoint, the index was empty and HEAD remained at
  the baseline. No push, deployment, production or physical-device work.

## Exact changed files

Implementation/integration:

- `mobile/lib/src/app.dart` — guarded ephemeral confirmation route.
- `mobile/lib/src/core/models.dart` — optional retained medicine and Rx fields.
- `mobile/lib/src/features/checkout/checkout_screen.dart` — one successful
  response destination line only.
- `mobile/lib/src/features/orders/order_confirmation_screen.dart`
- `mobile/lib/src/features/orders/order_confirmation_components.dart`
- `mobile/lib/src/features/orders/order_confirmation_copy.dart`

Tests/evidence:

- `mobile/test/v2_checkout_test.dart` — success receipt-route assertion only.
- `mobile/test/v2_order_confirmation_test.dart`
- `mobile/test/support/order_confirmation_fixture.dart`
- `docs/MOBILE_ORDER_CONFIRMATION_V2_REVIEW.md`

Visually approved and frozen. No Tracking redesign or subsequent milestone started.
