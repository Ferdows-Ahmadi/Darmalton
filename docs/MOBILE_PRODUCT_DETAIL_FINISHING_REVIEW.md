# Product Detail — visually approved and frozen

Review evidence: 2026-10-01. Approval recorded: 2026-10-03. **Product Detail and Home are visually approved and frozen.** Further visual changes require an explicitly identified bug.

Repository: `C:\Users\AFerd\Documents\Darmalton`, branch `mobile-app-ui-rebuild`, HEAD `f28af7619c7a75e996c31b464c728d44585f658e`. Existing uncommitted work preserved. This pass changes only the two Product Detail presentation sources and adds focused tests/review evidence. No commits, push, deployment, backend changes, Cart V2, checkout or physical-device work.

## Finishing changes

- Hero extends under the status bar, behind the existing floating controls. The exact SKU image is decoded once and shared by a blurred, enlarged ambient layer and an unmodified foreground image with contain fit. A light teal veil affects only the ambient composition. No packaging edits, mirroring or generated imagery.
- The gallery retains its state across SKU selection. It keeps the previous photo until the requested photo is decoded, then crossfades both layers together over 240 ms. Stale decode completions are ignored; platform reduced motion disables the transition. Gallery height uses actual layout width plus the status inset, retaining the purchase sheet's previous physical overlap/position.
- The detail scroll viewport uses `SafeArea(top: false)` with its default bottom protection and zero automatic list padding. Dynamic system padding determines the excluded navigation region; no device-specific bottom constant. The list clips its content above this region throughout scrolling.
- Missing Dari Description/Storage displays `محتوای دری برای این بخش موجود نیست.` The optional `نمایش متن اصلی` action reveals the original backend English without translation or rewriting. Revealed content resets on tab/SKU changes. A supplied Dari description is used when present. The current API model has no localized storage field.
- Final Back correction: the floating control stays physically left and its icon explicitly uses LTR, so the arrow points left in every locale. Only the icon direction was changed; the rest of Detail retains the ambient locale direction. Emulator evidence: `tmp/product-detail-back-review/dari-left-back.png`; the 16 focused Detail tests and debug APK build passed after this correction.

Approved name/manufacturer hierarchy, quantity, selectors, price, availability, purchase action, tabs, Back/Favorite and sizing are retained. Family/SKU repository, prices, stock, Rx/cart behavior, models and backend were not edited. SHA-256 verification of all 22 frozen Home/shared files found no changes.

## Catalogue boundary

- MED-0058: `0a87485f-0ccd-471c-bc4e-1f268ac4f794`, 5 mg, 20 tablets; live observed price 60 AFN.
- MED-0059: `9a8e99ad-4499-4743-a9e5-a0787eaab993`, 10 mg, 20 tablets; live observed price 100 AFN.
- SAMI Pharma on the supplied photographs and Getz pharma in backend manufacturer data remain unchanged for a separate catalogue/media audit.

## Verification

- `flutter analyze --no-pub`: no issues.
- `flutter test --no-pub`: all 222 tests passed. Added checks exercise dynamic top/bottom insets, hidden untranslated clinical text, explicit original reveal, reset after tab/SKU changes and supplied Dari/English content. Existing tests retain exact-SKU purchase and Rx/no-cart coverage, pack selection, offline behavior and narrow/large-text layouts.
- Debug APK built and installed on `emulator-5554` only. Flutter emits an existing plugin Kotlin migration warning; build succeeds.
- Actual emulator checks: both 5 mg locales, English 10 mg, lower content, Dari original reveal and Storage fallback. Variant-only recording uses 5 → 10 → 5 → 10 mg; no purchase, quantity, favorite, checkout or order interactions in this pass.
- Scoped tracked-source whitespace check passed. Untouched backend/website suites were not rerun for these presentation changes.

## Evidence

Files in `tmp/product-detail-finishing-review/`:

- `english-5mg.png`, `dari-5mg.png`, `english-10mg.png` — settled top views.
- `dari-lower.png` — neutral clinical fallback, original-reveal action and lower product metadata clear of the gesture region.
- `variant-change.mp4` — approximately 16 seconds, 720×1558, original emulator recording; sampled frames inspected. Emulator cadence is variable, so this is visual evidence rather than a physical-device performance measurement.
- `original-reveal.png`, `storage-fallback.png` — supplemental clinical-content checks.
- `detail-tests.log`, `flutter-tests.log`, `analyze.log`, `build.log` — verification logs.
- `medicine_detail_screen.before.dart`, `product_detail_components.before.dart` — approved baseline snapshots from the start of this pass.

Product Detail and Home are now visually approved and frozen. Cart V2 remains paused pending selective milestone staging and commit approval. No commit, push or deployment is authorized by this review record. The catalogue/media mismatch, prescription-status queue and catalogue content cleanup remain separate audit work.
