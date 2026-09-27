# Mobile V2 Home — refinement review

27 September 2026. **Home V2 is visually approved by the user. Selective checkpoint authorized. Categories has not been started.**

## Checkpoint and boundaries

- Branch: `mobile-app-ui-rebuild`.
- Starting/current HEAD: `c088291079af88437535a1123bd4c851142c12cf`.
- Entire refinement brief read before editing. Existing tracked/untracked changes preserved. Initial diff saved in ignored `tmp/mobile-v2-refinement/starting.patch`; earlier review preserved in `previous-review.md` there.
- No staging, commit, push, deployment, VPS work, release build, signing change, backend change, orders or prescription uploads.
- Existing website changes, audit copies and earlier mobile screen changes were not discarded or included in this refinement.

## Exact refinements

### Direction and mixed-script content

Home follows its inherited locale direction: Dari RTL, English LTR. The shared direction policy continues to treat non-English as RTL; Pashto remains hidden because its mobile translations are incomplete.

- Campaign copy uses `AlignmentDirectional.centerStart`, including titles, supporting text and CTA. The complete existing photo is reframed, never mirrored, with a directional readability gradient. The right-origin Dari and left-origin English compositions use the same original artwork and live text.
- The header explicitly uses start alignment. The supplied 112dp wordmark remains enlarged and unmirrored; address context and notification action follow locale order.
- Product strength/pack and price/currency runs use Unicode FSI/PDI isolation. The surrounding card remains RTL/LTR and metadata uses `TextAlign.start`, replacing the old forced-LTR text block. Backend strings and monetary values are not translated or rewritten.
- Existing section headings and horizontal rails already followed direction; verified first logical category at the right in Dari and left in English. Partial-next visibility is intentional. Fully visible category labels fit their two-line slots.

### Card, CTA and recent-item proportions

- Product image dimensions remain meaningful and unchanged. Vertical padding is reduced; title/variant/price/stock form one compact group, with price and stock together alongside the action.
- Quick-add has a 30dp light teal visual footprint, an 8dp radius and a 48dp touch target. Existing success/error feedback and real cart behavior remain.
- Campaign CTA has restrained horizontal padding and a 44dp minimum interaction area within the tappable campaign. It no longer competes with the headline/photo.
- One recent product keeps the normal rail card width (174dp on a 390dp screen) at the locale start edge. No stretched one-item card or invented products.
- Height measurement now includes inherited font metrics/letter spacing. This fixes a cached-English wrapping overflow found on the physical phone. OS scaling is preserved; defensive overflow tests remain engineering checks, not a separate product design or approval target.

### Loading, offline and text preferences

- Per-card loading spinners replaced by subtle image/title/metadata/price/action skeleton blocks using the product rail geometry. Pagination may still show a small end-of-feed indicator.
- Removed the yellow offline banner and its page padding changes. Each detected outage shows one floating Material 3 Snackbar above navigation, with localized text, Retry, close and an eight-second timeout (`persist: false`). A provider flag consumes the notice once across navigation; repeated failures in the same outage do not queue repeated notices.
- Retry rediscoveries/refetches existing authoritative providers and Home. Cached cards still hide live price/stock and replace unsafe add actions with View product. Detection remains based on the existing request/endpoint flow; this pass does not introduce an OS connectivity monitor or realtime transport.
- An extra automatic Snackbar-close handler caused a native race after the action had already dismissed it. That handler was removed; normal Material dismissal owns its lifecycle.
- Removed the in-app larger-text setting, stored preference field and multiplier. Legacy stored `larger_text` is ignored. Android's system scaler passes through unchanged. All approval screenshots use normal system text; the old gallery now links to the new gallery and does not display 1.6-scale images.

## Physical phone and safe installation

- One physical device identified separately from the emulator: **Google Pixel 10, Android 17**.
- Existing system font scale: **1.0**, unchanged. Screen size: 1080 × 2424; density is the device's own setting.
- APK manifest verified debuggable and exactly **`com.darmalton.pharmacy.dev`**. Installed/updated using `adb install -r`; no uninstall and no data clearing.
- Only the isolated development package was updated/launched. No production package/data operation occurred. The initial package inventory contained the dev package only.
- Release application ID and signing configuration unchanged. Hash verification passed for `key.properties`, release keystore and both existing signed release APKs.
- Device serial intentionally omitted from this report and gallery.
- Language QA used the debug VM to save the device-local app preference through the existing settings controller. No login, account-language update or other saved business record mutation was needed.

## Verified interaction and visual evidence

| Check | Evidence/result |
|---|---|
| Phone Dari Home | Header, Search, hero, category rail, compact cards, prescription artwork, brands/editorial and lower discovery captured on the real Pixel 10 |
| Phone English Home | Actual local language switch, left-origin copy/rails, unmirrored logo and artwork captured |
| Phone quick-add | Added one actual OTC Amlo 5mg; immediate feedback, quantity badge and real cart entry; removed only that item and verified originally empty guest cart restored |
| Phone detail/Back | Home offset 529.4dp before and after, within 1dp; no order/upload/account mutation |
| Phone offline/Retry | Actual local API failure via workstation proxy; cached data and floating notice; Retry restored live price and stock. Final cold-build recheck recorded below |
| Emulator 390dp | Dari/English top, lower modules, skeleton, floating offline notice and restored live values captured |
| Emulator outage lifecycle | Retry restored authoritative values; notice timed out; repeat failed refresh during same outage did not redisplay it; cached add unavailable |
| 320dp | Normal-text Dari sanity screenshot; no visible overflow or clipped full-item labels |
| Discovery | Actual paginated continuation and genuine end reached; no repeated/fabricated feed |
| Recent item | Widget geometry assertion: normal width, correct RTL/LTR start; no stretching |

Final physical-phone recheck after the user unlocked it: **PASS**. The final debug APK showed the compact floating notice on actual request failures; Retry restored live price/stock; expiration and repeated failed refreshes produced no repeated Snackbar. A subsequent online refresh restored values again. Phone returned to Dari Home; dev package remains installed. No lock-screen or private notification screenshot was captured. The final phone run produced no fresh Flutter exception/overflow output. QA proxy and debugger sessions were stopped; both devices point back to the local API on port 8000. Screenshot file dimensions were verified after resize settled: 960 × 2142 at density 480 for 320dp, and 1170 × 2532 for 390dp.

## Checks

| Command from `mobile/` | Result |
|---|---|
| `flutter analyze --no-pub` | PASS — no issues |
| `flutter test --no-pub` | PASS — **113 tests** |
| `flutter build apk --debug --no-pub` | PASS — debug APK built |
| `git diff --check` from repository | PASS — no whitespace errors; existing LF/CRLF notices only |

Focused additions cover single-card RTL/LTR anchoring, campaign start edge, bidi metadata alignment, skeleton geometry/no spinners, legacy zoom removal/OS scale preservation, nonpersistent offline notices and live/cached layouts at 320/390/427. Larger OS-scale cases are defensive automated checks only, excluded from visual approval.

Build still emits existing Java native-access and Kotlin plugin migration warnings (`file_picker`, `flutter_image_compress_common`, `package_info_plus`). No dependency upgrade was made in this Home refinement. An initial analyzer invocation from the repository root also scanned ignored Dart backups; the required final analysis above was rerun from the actual `mobile/` package and passed.

Backend/website suites were not rerun: this refinement changes mobile presentation/settings/feedback only and no backend/business contract. No claim of new backend, payment, concurrency, iOS or push-notification certification.

## Files changed by this refinement

- `mobile/lib/src/presentation/v2/bidi.dart` — new display-only bidi helpers.
- `mobile/lib/src/presentation/v2/campaign.dart` — directional composition and lighter CTA.
- `mobile/lib/src/presentation/v2/product_card.dart` — compact group, lighter action, exact text metrics.
- `mobile/lib/src/presentation/v2/section.dart` — product skeletons.
- `mobile/lib/src/presentation/v2/top_bar.dart` — explicit start-aligned header.
- `mobile/lib/src/core/widgets.dart` — floating offline feedback/Retry, no banner layout.
- `mobile/lib/src/core/app_settings.dart`, `mobile/lib/src/app.dart`, `mobile/lib/src/features/settings/settings_screen.dart` — remove app zoom preference/multiplier/toggle; preserve OS sizing.
- `mobile/test/v2_home_layout_test.dart`, `mobile/test/navigation_and_offline_test.dart`, `mobile/test/language_settings_test.dart`, `mobile/test/local_cache_contract_test.dart`, `mobile/test/mobile_home_test.dart` — focused behavior/layout coverage and obsolete preference expectations removed.
- `docs/MOBILE_V2_HOME_REVIEW.md` — this report.
- Ignored `tmp/mobile-v2-refinement/` — actual screenshots, review HTML, local-only QA helpers and check logs. Original artwork assets were not edited.

## Review gallery

[Open the current normal-text Android screenshot gallery](../tmp/mobile-v2-refinement/visual-review.html).

- [Pixel 10 Dari top](../tmp/mobile-v2-refinement/phone-dari-top.png)
- [Pixel 10 Dari middle/Rx](../tmp/mobile-v2-refinement/phone-dari-lower-1.png)
- [Pixel 10 Dari lower/editorial](../tmp/mobile-v2-refinement/phone-dari-lower-2.png)
- [Pixel 10 English top](../tmp/mobile-v2-refinement/phone-english-top.png)
- [Emulator Dari top](../tmp/mobile-v2-refinement/emulator-dari-top.png)
- [Emulator Dari lower](../tmp/mobile-v2-refinement/emulator-dari-lower-3.png)
- [Emulator English top](../tmp/mobile-v2-refinement/emulator-english-top.png)
- [Actual loading skeleton](../tmp/mobile-v2-refinement/emulator-loading.png)
- [Offline floating Snackbar](../tmp/mobile-v2-refinement/emulator-offline-snackbar.png)
- [Recovered online](../tmp/mobile-v2-refinement/emulator-recovered.png)
- [320dp normal text](../tmp/mobile-v2-refinement/emulator-dari-320.png)

## Preserved limitations and scope

Home uses genuine local catalogue/manufacturer/category data. No published local Home CMS banners or health articles were fabricated; empty source sections remain absent. Reviews/ratings and realtime/push delivery are still separate capability gaps. Existing account, cart, product and Categories screen bodies are outside this refinement; their later redesign/localization work is not claimed complete. Django remains sole authority for identity, price, stock, Rx and orders.

The Home composition, pagination, scroll restoration and auth/cart contracts are retained. **Home is approved for a selective checkpoint. Next authorized milestone is Search + Product Listing, held uncommitted for review. Do not start Categories, push, deploy or create release artifacts.**

## Selective checkpoint review

The checkpoint includes only V2 Home, its shared V2 presentation and destination wiring, debug-package isolation, retained offline/cache/accessibility fixes and focused tests/assets. Changes to existing screen wrappers are required navigation integration, not a Categories or account redesign.

Excluded and preserved locally: rejected earlier Home components/assets/review, legacy design-system and carousel tweaks/tests, website status files, audit documents/copies, and status-only localization changes. The useful shared-navigation/auth tests were extracted into `customer_navigation_test.dart`; the earlier mixed legacy Home test remains outside the checkpoint.

Historical verification above precedes approval. The selective staged snapshot is rechecked before committing; exact selected paths follow.

Exact staged-source snapshot verification: Flutter analyze passed with no issues; all **109 tests passed**, without excluded legacy working-tree files. Removed one obsolete unused legacy export exposed by that independent check. Staged diff/check and the explicit 45-path manifest reviewed before commit. Existing final debug APK and device verification are documented above.

```text
.gitignore
docs/MOBILE_V2_HOME_REVIEW.md
mobile/android/app/build.gradle.kts
mobile/android/app/src/debug/AndroidManifest.xml
mobile/android/app/src/debug/res/drawable-nodpi/darmalton_dev_icon.png
mobile/assets/home/v2/catalogue.webp
mobile/assets/home/v2/prescription.webp
mobile/assets/home/v2/wellness.webp
mobile/lib/src/app.dart
mobile/lib/src/core/app_settings.dart
mobile/lib/src/core/auth_gate.dart
mobile/lib/src/core/customer_navigation.dart
mobile/lib/src/core/widgets.dart
mobile/lib/src/features/cart/cart_screen.dart
mobile/lib/src/features/catalog/catalogue_screen.dart
mobile/lib/src/features/catalog/categories_screen.dart
mobile/lib/src/features/catalog/home_category_presentation.dart
mobile/lib/src/features/catalog/medicine_detail_screen.dart
mobile/lib/src/features/catalog/search_results_screen.dart
mobile/lib/src/features/home/home_discovery.dart
mobile/lib/src/features/home/home_feed.dart
mobile/lib/src/features/home/home_screen.dart
mobile/lib/src/features/notifications/notifications_screen.dart
mobile/lib/src/features/orders/order_detail_screen.dart
mobile/lib/src/features/orders/order_history_screen.dart
mobile/lib/src/features/prescription/prescription_screen.dart
mobile/lib/src/features/profile/profile_screen.dart
mobile/lib/src/features/settings/settings_screen.dart
mobile/lib/src/presentation/v2/bidi.dart
mobile/lib/src/presentation/v2/campaign.dart
mobile/lib/src/presentation/v2/navigation.dart
mobile/lib/src/presentation/v2/product_card.dart
mobile/lib/src/presentation/v2/section.dart
mobile/lib/src/presentation/v2/theme.dart
mobile/lib/src/presentation/v2/tokens.dart
mobile/lib/src/presentation/v2/top_bar.dart
mobile/pubspec.yaml
mobile/test/customer_navigation_test.dart
mobile/test/home_header_test.dart
mobile/test/language_settings_test.dart
mobile/test/local_cache_contract_test.dart
mobile/test/navigation_and_offline_test.dart
mobile/test/v2_home_feed_test.dart
mobile/test/v2_home_layout_test.dart
mobile/test/v2_home_screen_test.dart
```
