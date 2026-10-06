# My Orders / Order History V2 review

Status: visually approved and frozen by the user on 2026-10-06; verified on the Android emulator.
Date: 2026-10-06
Base: db432368f90ab8d51bf9d3a21879f977f4e8b15d (mobile-app-ui-rebuild).

## Scope

- `mobile/lib/src/features/orders/order_history_screen.dart`: nested history hub; physically left, non-mirroring Back; no root navigation; compact All/Active/Completed/Cancelled tabs; active-first grouping; manual/pull refresh and inline recovery; owner-scoped last complete response retained only in screen memory.
- `mobile/lib/src/features/orders/order_history_components.dart`: compact cards with canonical number, actual placed date/time, exact-SKU thumbnails, distinct snapshot-line count, authoritative stored total, and one contextual action.
- `mobile/lib/src/features/orders/order_history_copy.dart`: feature copy and locale-aware counts. App locale selection remains the existing English/Dari system; non-English layout remains RTL. No app-wide locale infrastructure changes.
- `mobile/lib/src/features/orders/order_history_provider.dart`: owner-scoped complete page-number history read, auth-change cancellation, session-expiry handling, pagination consistency validation. No persistent private-history cache.
- `mobile/test/v2_order_history_test.dart`: 21 focused tests covering pagination beyond 12 records, partial failure, ownership changes during reads, filters, totals, counts, layouts, routes, empty/offline/retry/refresh states.
- This review document.

No frozen screen, root navigation, design token, shared provider, backend source, schema, price, prescription rule or stock authority changed. At the visual review checkpoint, no files had been staged or committed.

## Backend contract / integration

- Customer `GET /api/v1/orders/` is owner-scoped DRF PageNumberPagination, 12 records per page, newest placement first.
- No customer status filter exists. Every page loads before client filtering; incomplete/inconsistent responses produce a retry state instead of misleading complete counts. Lazy card rendering keeps the visible list compact. Large histories require a complete paginated read; no realtime claim or new polling.
- `trackingActive`, `trackingRole`, `TrackingCopy.label`, `trackingDate`, `TrackingHeader` and `TrackingThumbnail` are reused unchanged from approved Tracking.
- Completed = DELIVERED; Cancelled includes CANCELLED/REJECTED. Unknown states remain neutral in All and use details, never fabricated active/delivered classification.
- Total = backend `grand_total` with `currency_code`; never recomputed from live product prices or Cart.
- Item count = distinct historical order-item lines; row quantities and financial snapshots remain untouched.
- Active Track and past View details push exact ID `/orders/{id}`. This existing route is the approved Tracking/detail screen; no separate detail route exists. Back restores filter and browsing context. Direct-entry fallback is Profile.
- Thumbnails resolve the actual order line's medicine UUID and verify identity; missing images remain neutral. Images, logos and Back never mirror.

## Review data and evidence

The user authorized providing a delivered demo order. A SQLite backup was made to ignored `tmp/my-orders-v2-review/review.sqlite3`. In that isolated database only, `create_order` allocated actual stock/prices for MED-0058 and MED-0059 and generated OP-20261006-CD881A11, 160.00 AFN. `transition_order_status` performed CONFIRMED → PREPARING → READY_FOR_DELIVERY → OUT_FOR_DELIVERY → DELIVERED, writing real timestamps/history. No raw fabricated order response or direct status assignment was used.

The same owner has existing confirmed OP-20260910-4F0D1198, 120.00 AFN. Both belong to one authenticated backend owner. Exact-order reads match stored totals; another owner's ID returns HTTP 404. No cancelled/rejected order exists for this owner; its empty filter is shown honestly.

The emulator-only ignored entry point uses read-only API access to the isolated server on 8002 and temporary credentials, without changing secure-storage login/settings. Empty history uses an isolated provider override only. Production `lib/main.dart` cannot reach these overrides. No real customer order was placed in the main database.

Actual raw emulator screenshots and recording (1170×2532) in ignored `tmp/my-orders-v2-review/`:

- `populated-en.png`, `populated-fa.png`
- `active-en.png`, `completed-en.png`, `cancelled-empty-en.png`
- `empty-en.png` (isolated empty review state)
- `active-tracking-en.png`, `past-details-en.png`
- `my-orders-flow.mp4`: 70 seconds, Profile → My Orders → filters → exact active Tracking → Back → exact delivered details → Back.

## Verification

- `flutter analyze --no-pub`: no issues.
- Focused history + Tracking + Confirmation + Checkout tests: **69 passed** (21 new history tests).
- Debug APK build: successful; normal `lib/main.dart` APK restored after the review.
- `git diff --check`: passed; new-file whitespace checked separately.
- Baseline file SHA256 comparison: only the authorized existing order-history screen changed; unrelated tracked/untracked baseline file bytes preserved.
- Main backend before/after row comparison: addresses, cart_items, orders, order_items, order_history, prescriptions and notifications unchanged.
- At the visual review checkpoint, the Git index was empty and HEAD unchanged. No stage, commit, push, deploy, physical device or adjacent screen work.

Visual approval received. My Orders / Order History V2 is frozen; no further visual changes are authorized.
