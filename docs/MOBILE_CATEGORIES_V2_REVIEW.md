# Mobile Categories V2 review

Status: Categories and shared-system corrections verified for the authorized selective checkpoint. Continue to Product Detail after committing.

The latest shared-product-system instruction supersedes the earlier stop boundary below. See `MOBILE_V2_SHARED_SYSTEM_REVIEW.md` for current checks, corrections and exact checkpoint manifest; older evidence below is historical.

## Checkpoint

Branch: `mobile-app-ui-rebuild`.
Starting Search checkpoint: `9731e1f7f355e5904bba8fa070031ab3839b7781`.
Message: `Approve mobile V2 Search and Product Listing`.
Search was selectively staged, reviewed and committed after its final checks. No push.

Exact Search checkpoint file list (verified against `git show --name-only`):

```text
docs/MOBILE_SEARCH_LISTING_V2_REVIEW.md
mobile/lib/src/core/widgets.dart
mobile/lib/src/features/catalog/listing_controller.dart
mobile/lib/src/features/catalog/listing_filters.dart
mobile/lib/src/features/catalog/search_results_screen.dart
mobile/lib/src/presentation/v2/bidi.dart
mobile/lib/src/presentation/v2/money.dart
mobile/lib/src/presentation/v2/navigation.dart
mobile/lib/src/presentation/v2/product_card.dart
mobile/test/google_auth_contract_test.dart
mobile/test/language_settings_test.dart
mobile/test/v2_listing_test.dart
```

Search checks: analyze passed; 142 Flutter tests passed; standard debug APK built; diff check passed. Google implementation/configuration audit and evidence remain in `MOBILE_SEARCH_LISTING_V2_REVIEW.md`. Google sign-in is implemented but locally unconfigured; real sign-in/sign-out remains unverified. No OAuth credentials changed.

## Intentional Categories changes

- `mobile/lib/src/features/catalog/categories_screen.dart`: replaces legacy product-rail categories with compact discovery tiles and simple additional-category rows; immediate local search; real imagery support with icon fallback; loading/empty/error/offline/retry.
- `mobile/lib/src/features/catalog/categories_repository.dart`: complete public taxonomy request, retained in provider state; explicit Retry instead of automatic retries; distinguish service errors from transport loss.
- `mobile/lib/src/features/catalog/search_results_screen.dart`: category-context heading only; reuses the existing Listing implementation/controller.
- `mobile/lib/src/app.dart`: remove redundant Search fallback PopScope so system Back returns to Categories instead of skipping to Home. MainScaffold retains root fallback behavior.
- `mobile/test/v2_categories_test.dart`: 14 focused tests covering local filtering, script direction, 320/390dp in both languages at 1.0/1.6 text scale, states/recovery, and production-router system Back with exact scroll restoration.
- `docs/MOBILE_CATEGORIES_V2_REVIEW.md`: this review and exact workspace status.

## Reused system and real data

Reuses V2 theme/tokens, 112dp supplied wordmark, five-destination navigation, MainScaffold floating connectivity Snackbar, script-aware search direction, category aliases/icon mapping, existing API client, V2 Listing controller/filter/sort/cards and centralized AFN formatter.

The local `/api/v1/categories/` endpoint returns 15 genuine categories. Preserve backend order and identities; first six use compact tiles, remaining nine use rows. No synthetic categories, counts, products, campaigns, ratings or claims. No per-category medicine requests on discovery. Typing filters the complete loaded list by raw names, slug and existing localized labels. Native network log verified **zero extra category requests while typing**.

The backend currently supplies no category image URLs. Existing mapped icons and restrained additional icons are used. No random product photos or fabricated artwork. Both distinct iron-category records remain visible; they share an existing Dari display alias. Several backend names have missing Dari translations and source spelling errors; these legitimate backend values are retained. They wrap without ellipsis rather than being silently rewritten. Dedicated imagery and editorial content are therefore not demonstrated.

## Functional and navigation QA

- Real category `calcium-channel-blockers-ccbs` opened V2 Listing with the same slug, its title/chip and two genuine local medicines. Network log verifies category query; Django filters unknown slugs to no matches rather than unfiltered results.
- Category context survives Sort; existing Listing controller tests cover pagination retaining all active filters. No duplicate Listing implementation.
- Native system Back originally exposed two nested PopScopes dispatching competing navigation. The regression test failed against the old production route and passes after removing only the redundant Search wrapper.
- Pixel 10 system Back returns to the identical Categories position: **476.66666666666663dp before and after**. Cold standard APK also checked through category → Listing → Back. Search root still falls back to Home via MainScaffold.
- Clear search, immediate filtering, genuine no-result search, loading, empty taxonomy, service error, offline and Retry recovery verified. Empty taxonomy/503/connection loss/delay were supplied by an ignored local proxy; no backend records created, changed or deleted.
- Offline feedback uses the existing floating closable Material 3 Snackbar and active route Retry; no legacy yellow offline bar.

## Responsive, physical and safety checks

- Physical Google Pixel 10 / Android 17: Dari top/lower, English, category → filtered Listing, system Back, loading/empty/service/offline and recovery. Only `com.darmalton.pharmacy.dev` was updated.
- Android emulator: 320dp (960×2142 at density 480) and 390dp (1170×2532 at density 480), Dari and English. Long category names wrap. Keyboard search stays script-aware. RTL start alignment, mirrored arrows, navigation selection and English LTR inspected.
- Normal OS font scale 1.0 retained; automated matrix additionally tests 1.6. No font shrinking or system setting change on the phone. No clipped category names or RenderFlex warnings found in final checks.
- An ignored QA entrypoint registered only local route/language/refresh inspection commands around the real app because debugger expression evaluation crashed the native JIT. No fake production flows. The final **standard** debug APK was separately built and verified not to contain this extension, then installed on both targets for cold QA. Old debugger crashes are a tooling limitation, not omitted from the audit.
- No private accounts, prescriptions or OAuth sessions used. No orders or backend data writes. Release keystore, key.properties and both existing signed APK hashes unchanged. No website/admin/VPS/deployment work.

## Final checks

| Check | Result |
|---|---|
| `flutter analyze --no-pub` | PASS, no issues |
| `flutter test --no-pub` | PASS, 156 tests |
| `flutter build apk --debug --no-pub` | PASS, standard `lib/main.dart` entrypoint |
| `git diff --check` | PASS |
| Native cold-run Flutter logs | PASS, zero exception/overflow lines on each device |
| Backend/website tests | Not rerun: no backend/website code or contracts changed |

Existing build notices concern Java native access and plugin migration to built-in Kotlin; they do not prevent the build. No release APK generated. Native iOS remains unverified on this Windows workstation. Pashto remains hidden.

## Fresh visual evidence

[Open the complete local screenshot gallery](../tmp/mobile-categories-v2/visual-review.html).

- [Pixel 10 · Dari top](../tmp/mobile-categories-v2/phone-cold-dari-top.png)
- [Pixel 10 · lower categories](../tmp/mobile-categories-v2/phone-dari-lower.png)
- [Pixel 10 · English](../tmp/mobile-categories-v2/phone-english-top.png)
- [390dp · Dari](../tmp/mobile-categories-v2/dari-390.png)
- [320dp · Dari](../tmp/mobile-categories-v2/dari-320.png)
- [390dp · English](../tmp/mobile-categories-v2/english-390.png)
- [320dp · English](../tmp/mobile-categories-v2/english-320.png)
- [Loading](../tmp/mobile-categories-v2/phone-loading.png)
- [Empty taxonomy (local response test)](../tmp/mobile-categories-v2/phone-empty.png)
- [Service error](../tmp/mobile-categories-v2/phone-service-error.png)
- [Offline and floating Snackbar](../tmp/mobile-categories-v2/phone-offline.png)
- [Retry recovered](../tmp/mobile-categories-v2/phone-recovered.png)
- [Category → Listing](../tmp/mobile-categories-v2/phone-cold-filtered-listing.png)
- [System Back → Categories](../tmp/mobile-categories-v2/phone-cold-back-restored.png)
- [Local category search](../tmp/mobile-categories-v2/local-search-keyboard.png)
- [No search results](../tmp/mobile-categories-v2/local-no-results.png)

Screenshots are ignored local evidence, not staged assets. Automated logs are under `tmp/mobile-categories-v2/`. The exact Search file manifest is above; no Categories files are staged or committed.

Devices now run the final standard `.dev` APK in Dari; emulator restored to 390dp. Both use the direct local API on port 8000. Debugger sessions detached and temporary proxy listeners stopped. Index is empty.

## Exact git status at handoff

```text
 M mobile/lib/src/app.dart
 M mobile/lib/src/core/design_system.dart
 M mobile/lib/src/core/strings.dart
 M mobile/lib/src/features/catalog/categories_screen.dart
 M mobile/lib/src/features/catalog/promotion_carousel.dart
 M mobile/lib/src/features/catalog/search_results_screen.dart
 M mobile/pubspec.yaml
 M mobile/test/promotion_carousel_test.dart
 M website/next-env.d.ts
 M website/tsconfig.json
?? "docs/DARI_CUSTOMER_SITE_AUDIT - Copy.md"
?? docs/DARI_CUSTOMER_SITE_AUDIT.md
?? docs/MOBILE_CATEGORIES_V2_REVIEW.md
?? docs/MOBILE_HOME_IMPLEMENTATION_REVIEW.md
?? mobile/assets/home/prescription-support.webp
?? mobile/lib/src/features/catalog/categories_repository.dart
?? mobile/lib/src/features/catalog/home_components.dart
?? mobile/lib/src/features/catalog/home_discovery.dart
?? mobile/lib/src/features/catalog/home_header.dart
?? mobile/test/mobile_home_test.dart
?? mobile/test/v2_categories_test.dart
```
