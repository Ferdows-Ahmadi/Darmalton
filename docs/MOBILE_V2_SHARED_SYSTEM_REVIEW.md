# Mobile V2 shared product system

Scope: Categories completion and controlled shared corrections to Home/Search,
followed by an independently reviewed Product Detail milestone. No deployment,
production OAuth/signing changes, release APK, customer records or orders.

## Contracts inspected

- `backend/catalog/views.py`: `family_listing=true` groups by actual `family_code`
  before pagination, returning exact `family_variants`. Filters apply before
  grouping, so counts are matching variants, not a claim about all family members.
  `family_code` retrieves the complete active family for Detail. Unrelated blank
  families remain individual SKUs. Mobile opts in for Home and listing queries.
- Prices and available stock are returned per exact SKU. Multi-variant cards ask
  for selection; no invented minimum/range. Cache strips nested price/stock too.
- Favorites already existed as local secure-storage SKU IDs. No backend favorites
  model/API was found. Family controls preserve these IDs, collapse known members,
  persist descriptive metadata only, and explicitly say device-only. No login
  merge or server-sync claim. Follow-up needs owner-scoped model/API, idempotent
  mutations, explicit guest merge policy and conflict/deletion semantics.
- User model/API has no avatar field; root header uses a profile fallback.
  Fixed physical profile-left / logo-center / notifications-right is independent
  of text direction. Account remains a contextual parent but not a primary tab.
- Primary destinations: Home, Categories, Prescriptions, Cart, Favorites.
  Detail Back uses history. Existing category search/filter/Back behavior retained.

## Notifications audit — backend follow-up, not delivered realtime

`backend/prescriptions/models.py` persists owner-associated Notifications with
read timestamps and prescription/order references. Services create records for
prescription submission/review/clarification/approval/rejection/expiry/cancellation
and order placement/status changes. Owner-scoped REST read/read-all exists.
Mobile `notificationsProvider` fetches on load/invalidation; unread badge reflects
only fetched records. No WebSocket/Channels, transactional delivery outbox, FCM
device registration or background push transport was found. No instant claim or
latency measurement is made.

Required separate milestone: transactional notification plus outbox event,
authenticated owner-scoped foreground channel, reconnect/resume cursor, durable
worker retries, event IDs and idempotency/deduplication, Android FCM registration
and token lifecycle, iOS APNs later, read-state reconciliation. Add explicit
admin-to-customer, customer-to-staff, delivery and account/service events. Keep
medical/prescription details out of lock-screen payloads. Measure commit-to-device
latency across foreground/background/offline recovery before claiming realtime.

## Delivery / COD / location follow-up

Canonical Order states are PENDING, CONFIRMED, PREPARING, READY_FOR_DELIVERY,
OUT_FOR_DELIVERY, DELIVERED, CANCELLED, REJECTED. Use server status history/time
and address snapshot. No invented assigned stage, ETA or moving courier map.
Payment states currently UNPAID, PENDING, PAID, FAILED, REFUNDED, with COD method.
Collected/confirmed workflow requires server-authorized courier/staff transitions,
auditable receipts and idempotency; not client-side financial state. Show courier
identity/location only if a permission-scoped real contract exists.

Addresses support coordinates/landmarks. Future location UX must preserve manual
entry, optional GPS, denied/unavailable fallback and explicit address/pin
confirmation; detected location must never silently become a delivery address.

## Content/admin follow-up

- Taxonomy has duplicate iron categories, untranslated names and source spelling
  errors. Preserve real identifiers and approved explicit aliases. Admin cleanup
  needs canonical names/slugs, reviewed duplicate merges, fa/ps/en labels, order,
  featured flag, semantic icon and optional artwork. Current category URLs blank;
  no fabricated artwork.
- Manufacturers already expose `logo_url`; use actual logos or a monogram, never
  fake logos. Admin needs approved uploads and alt/name metadata.
- Carousel uses up to five real active campaigns, manual swipe/indicators and
  six-second auto-advance with gesture/lifecycle/reduced-motion controls. No fake
  campaigns to meet a numeric target. The approved fallback artwork remains when
  campaigns are absent. Critical text remains live.
- Customer reviews/ratings lack a backend contract. Do not fabricate statistics.
  Follow-up: aggregates/distribution, moderated list and verified delivered-purchase
  eligibility enforced by backend for Write Review.
- Google auth remains implemented but locally unconfigured, as documented in
  `MOBILE_SEARCH_LISTING_V2_REVIEW.md`. Separate nonproduction OAuth setup must
  verify dev package/SHA, web client/backend audience, new/returning user,
  cancel/error, exact return path, logout/cold restart and revocation policy.

## Verification

Completed Categories/shared checkpoint verification (2026-09-28):

- Flutter analyze --no-pub: no issues.
- Full Flutter suite: 163 tests passed, including shared navigation, family cache,
  concurrent favorites writes, mixed-script cards and offline deduplication.
- flutter build apk --debug --no-pub: passed. Existing Java native-access,
  plugin KGP migration and SDK XML toolchain warnings remain; no release build.
- Backend family-listing contract: 1 passed, 19 deselected (local SQLite fallback).
- Pixel 10 Android 17 development package: Home/Search/Categories in Dari/English,
  real family grouping, Favorites persistence and exact category Back restoration.
- Emulator 320/390dp Dari/English Home/Search/Categories: no fresh Flutter errors
  in the final matrix. A discovered 8px family-card overflow was fixed by measured
  card height; the original failed captures/logs are retained as historical evidence.
- Offline Categories: a retained AsyncValue briefly allowed duplicate feedback;
  corrected usable-content detection and closing an existing notice are covered by
  a regression test. Fresh Pixel screenshot verifies a single inline state.
- Signing files and existing release APK fingerprints unchanged. Backend source
  unchanged. All device actions target com.darmalton.pharmacy.dev only.

Local evidence (ignored, never staged): `tmp/mobile-shared-v2/` contains
`tests.log`, `analyze.log`, `build.log`, final `emulator-errors.json`,
`back-evidence.txt`, `phone-categories-inline-offline.png`, and
`{phone,emulator}-{home,search,categories}-{fa,en}-{native,320,390}.png`
(the actual phone captures use native; emulator captures use 320/390).
`phone-favorites-en.png` records the real local-only favorites screen.

No fake taxonomy/images/campaigns/reviews were introduced. Category content
quality, server favorites sync, realtime notifications, Google OAuth and real
ratings remain the explicit follow-ups above. This commit does not include
Product Detail; its implementation follows separately and remains uncommitted.

## Selective checkpoint manifest

Only these intentional files are staged. Website status files, audit copies,
rejected legacy Home components/assets/tests, old promotion-carousel changes,
design-system residuals and pubspec residuals remain outside the checkpoint.

```text
docs/MOBILE_CATEGORIES_V2_REVIEW.md
docs/MOBILE_V2_SHARED_SYSTEM_REVIEW.md
mobile/lib/src/app.dart
mobile/lib/src/core/customer_navigation.dart
mobile/lib/src/core/local_cache.dart
mobile/lib/src/core/models.dart
mobile/lib/src/core/providers.dart
mobile/lib/src/core/widgets.dart
mobile/lib/src/features/cart/cart_screen.dart
mobile/lib/src/features/prescription/prescription_screen.dart
mobile/lib/src/features/catalog/categories_screen.dart
mobile/lib/src/features/catalog/categories_repository.dart
mobile/lib/src/features/catalog/favorites_screen.dart
mobile/lib/src/features/catalog/listing_controller.dart
mobile/lib/src/features/catalog/search_results_screen.dart
mobile/lib/src/features/home/home_discovery.dart
mobile/lib/src/features/home/home_feed.dart
mobile/lib/src/features/home/home_screen.dart
mobile/lib/src/presentation/v2/campaign.dart
mobile/lib/src/presentation/v2/category_identity.dart
mobile/lib/src/presentation/v2/hero_carousel.dart
mobile/lib/src/presentation/v2/navigation.dart
mobile/lib/src/presentation/v2/product_card.dart
mobile/lib/src/presentation/v2/product_system.dart
mobile/lib/src/presentation/v2/tokens.dart
mobile/lib/src/presentation/v2/top_bar.dart
mobile/test/customer_navigation_test.dart
mobile/test/home_header_test.dart
mobile/test/language_settings_test.dart
mobile/test/navigation_and_offline_test.dart
mobile/test/v2_home_layout_test.dart
mobile/test/v2_listing_test.dart
mobile/test/v2_categories_test.dart
mobile/test/v2_product_system_test.dart
```
