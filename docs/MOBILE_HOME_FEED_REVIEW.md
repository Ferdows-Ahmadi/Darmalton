# Home feed — visually approved and frozen

Review evidence: 2026-09-30. Approval recorded: 2026-10-03. **Home and Product Detail are visually approved and frozen.** Further visual changes require an explicitly identified bug. This record covers Home; Product Detail's final record is `MOBILE_PRODUCT_DETAIL_FINISHING_REVIEW.md`.

## Checkout and scope

- Repository: `C:\Users\AFerd\Documents\Darmalton`
- Branch: `mobile-app-ui-rebuild`
- HEAD: `f28af7619c7a75e996c31b464c728d44585f658e`
- Existing dirty/untracked work was inventoried and preserved. No branch switch, reset, stash, commit, push, deployment, catalogue import or production change.
- Root AGENTS.md and the supplied visual rules, motion specification, review gates and asset manifest were read. Lower references 02/03 and all four editorial backgrounds were visually opened before editing. The user's new feed progression resolves the package's earlier placement ambiguity.
- The approved upper Home/Rx widget tree and hero were compared against the pre-task source snapshot (ignoring formatter whitespace): unchanged. Header, carousel, product-card implementation, pricing mappings, actions and bottom navigation were not edited. Category label fitting is the explicitly authorized English cleanup.

## Stable feed order

1. Existing prescription-service banner.
2. Dietary and nutritional supplements: explicit `dietary-supplement` and `nutrition-and-dietary-supplements` backend categories.
3. Daily-care photograph with general health catalogue CTA.
4. More products / محصولات بیشتر: actual backend `prescription_required=false` results with a neutral public heading; existing card actions enforce their existing commerce rules. Prescription-status auditing remains separate.
5. Family-health photograph with general catalogue CTA.
6. Iron supplements: the two existing iron category records combined for this Home preview.
7. Herbal and nutritional supplements: the existing herbal and nutritional tonic categories.
8. Recently viewed, only from existing local history and matching fetched products; no synthetic history was inserted.
9. Continued discovery: lazy three-column compact cards and existing genuine pagination/load-more/retry behavior. Enlarged text uses two columns, matching the compact rail accessibility treatment.

The catalogue has **no skincare/personal-care or mother/child category and no popularity ranking**. Those product groupings and a "Popular" claim were therefore not fabricated. Only two editorial assets were selected. All banner titles, supporting copy and controls are live localized Flutter widgets. Final approved composition places copy/CTA left in English and right in Dari. Only text-free Daily Care/Family Health backgrounds flip; the prescription photo uses unmirrored locale-specific crops. Home metadata uses approved Dari display aliases, English card names allow two lines, and SKU price/image mappings remain presentation-only.

Local API audit: 39 family-listing entries across four pages. The Ciprofloxacin/Mersip family exposes the generic backend fallback image; it is excluded from new Home photo discovery and remains reachable in the full catalogue. Every other audited family representative photo returned HTTP 200. The existing approved SKU/image mapping remains in force. Unmapped multi-variant families retain unavailable family-level price presentation and variant selection; no new default-dose or lowest-price rule was introduced. Long English backend names and unknown pack descriptions retain the approved card's truncation/original metadata behavior.

## Changed in this pass

- `mobile/lib/src/features/home/home_screen.dart`: lower feed composition, compact continued discovery, separate lower-rail scroll storage keys, truthful feed-end catalogue link.
- `mobile/lib/src/features/home/home_sections.dart`: public category previews, genuine-photo eligibility, full-photo editorial component.
- `mobile/lib/src/features/home/home_discovery.dart`: fit whole English label words within the approved category cells.
- `mobile/assets/home/reset/daily_care.png`, `family_health.png`: unmodified supplied backgrounds, hashes match the manifest (`0f455916…`, `dcc94849…`).
- `mobile/test/home_sections_test.dart`: category/image provenance and banner layouts at 320/390dp, both directions, text scales 1/1.6.
- `mobile/test/v2_home_screen_test.dart`: fixture for the new collection provider.
- This review note. Other existing changes were not part of this pass.

## Verification

Commands from `mobile/`:

- `flutter analyze --no-pub`: no issues.
- `flutter test --no-pub`: **212 passed** on the final implementation. The initial two Home test failures were resolved by supplying the new provider fixture; new banner overflow checks also caught and resolved narrow/large-text CTA overflow.
- `flutter build apk --debug --no-pub --dart-define=API_BASE_URL=http://127.0.0.1:8000/api/v1`: passed; installed with `adb -s emulator-5554 install -r`.
- Scoped `git diff --check`: passed. Existing CRLF conversion notices are warnings.

Flutter 3.44.7, Dart 3.12.2; Pixel_10_Pro Android 17 emulator only, debug APK, 390dp viewport (1170×2532 screenshots). Local SQLite workstation API; no migrations, seed/import, price/stock/family modification, orders or prescriptions. Untouched backend/website/Compose gates were not rerun for this Flutter presentation pass.

Actual emulator review verified:

- Matching Dari RTL/English LTR middle/lower compositions, whole category words in English, three complete resting cards in the new rails, physical header placement and persistent navigation.
- Four catalogue pages loaded during long scrolling; no generic medicine icons in the inspected new sections.
- Account/settings round trip restored Home's vertical position. New rail storage keys prevent horizontal lists inheriting that vertical offset.
- Recording inspected at its first frame and multiple later frames: starts at the approved full-search/top state and continuously scrolls through the new sections into continued discovery. Final recording is 21.75s, 720×1558, 485 encoded frames (~22.3 average encoded fps); this is emulator review evidence, not a physical-device performance benchmark. Earlier incomplete recordings are not deliverables.

## Review artifacts

All paths are under `C:\Users\AFerd\Documents\Darmalton\tmp\home-lower-review\`:

- `dari-middle.png`, `dari-lower.png`
- `english-middle.png`, `english-lower.png`
- `home-feed-review.mp4` — final continuous scroll recording
- `all-tests-final.log`, `analyze-final.log`, `build-final.log`

Home and Product Detail are now visually approved and frozen. Cart V2 remains paused pending selective milestone staging and commit approval. No commit, push or deployment is authorized by this review record. Catalogue/media mismatches, prescription-status auditing and catalogue spelling/content cleanup remain separate work.
