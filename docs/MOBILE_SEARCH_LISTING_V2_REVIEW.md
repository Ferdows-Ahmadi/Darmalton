# Mobile V2 Search + Product Listing review

27 September 2026. Search + Listing is **uncommitted, pending visual approval**. Categories has not been redesigned. No push, deployment, production credentials, backend implementation or release-signing changes.

## Approved Home checkpoint

`bd9af660d18e06c189c9c24ce2ad617eafbee8ea` — `Approve mobile V2 Home and shared customer shell`.

The exact 45 staged/committed paths are in [MOBILE_V2_HOME_REVIEW.md](MOBILE_V2_HOME_REVIEW.md#selective-checkpoint-review). Manifest independently compared with the index; staged diff reviewed. An isolated archive of the staged mobile source passed analysis and **109 tests**, without excluded working-tree files. This caught and removed one unused legacy export before commit.

Excluded and preserved: earlier rejected Home widgets/assets/tests/review, legacy design-system/carousel changes, website status files, audit and audit-copy files. The old asset registration is preserved as an unstaged local change so those excluded legacy tests can still run; it is absent from the approved checkpoint. No blanket staging or history rewriting.

## Search and listing changes

- Entire legacy row results presentation replaced with V2 compact product grid, real wordmark, persistent search, Filter/Sort sheets, removable active filters, localized result count and backend pagination.
- A 300ms debounce schedules one request after a typing pause. A generation token changes immediately on typing/filter changes, before the timer fires. Late first-page and pagination responses cannot replace the newest query. In-flight transport may complete; its obsolete result is ignored. Enter cancels the timer and searches immediately; the field/focus identity persists and the keyboard stays open.
- Every page request retains search, category, manufacturer, availability, Rx/OTC, price bounds and sort. Continuations use only a validated forward page number on the app's own API; never arbitrary next URLs. Concurrent pagination is guarded, IDs deduplicated, end respected, and failed continuation can retry the same page.
- Only backend-supported name/price sorts are exposed. No fabricated ratings, review counts, favourites, stock, prices or records. The existing shared V2 card owns real cart/detail actions; Rx cards route to detail rather than bypassing prescription checks.
- Dari RTL and English LTR, directional grid order, mixed-script price/strength/pack isolation, backend monetary strings preserved. Cards grow with measured text; large OS text uses one column. Normal 320dp/390dp uses two columns.
- Restrained skeleton grid, genuine no-result, service-error and offline states. No raw exceptions shown. Offline results do not invent query matches; current-query products must be fetched online. Failed pagination retains already fetched identities with unavailable live price/stock while offline. Retry preserves current filters/query.
- Existing recent-search history and clearing remain available; Enter remembers searches under the existing preference. Detail/Back retains the screen query/filter/scroll state.
- Price controls accept Latin, Persian and Arabic digits, reject invalid/negative/nonfinite amounts, and validate maximum >= minimum. Backend remains authoritative.

## Corrections found during real-device QA

1. Changing language while Search stayed mounted updated body direction but left some persistent labels in the old language. Search/filter text now depends on Flutter's inherited locale. Added in-place locale regression coverage.
2. English `Prescriptions` broke across lines at 320dp. The existing navigation uses `Rx` below 360dp and retains the full `Prescriptions` tooltip. Other widths and Dari remain unchanged; destinations/active states are unchanged.
3. An offstage Home shell could consume the offline notification and own its Retry callback. Only the current route may consume the notice now. Search supplies a retry for its active query; Home retains its existing retry behavior. A stacked Home/Search test covers this.

## Google Sign-In / Sign-Out audit

**Implemented, but unconfigured in this local Android development build/environment. A real Google sign-in/sign-out session is not verified.**

- Flutter uses `google_sign_in` 7.2.0; locked Android implementation is 7.2.15. `PlatformGoogleIdentityService` initializes with the compile-time `GOOGLE_CLIENT_ID` as `serverClientId`, uses the actual platform authentication flow and obtains an ID token. Missing configuration is rejected before launching native authentication; Login/Register hide the Google option when unconfigured.
- `AuthController.loginWithGoogle` posts the ID token to Django `/api/v1/auth/google/`, saves the returned application JWTs and consumes the server-owned user identity/language. No synthetic Google user or fake successful UI was introduced.
- Backend uses Google's verifier with the configured audience and checks issuer, subject, verified email and active-account/linking rules. Google-auth backend tests pass with mocked provider boundaries; they do not establish that Cloud credentials work.
- Local shell and root `.env` have no nonempty Google client ID. Android `google-services.json` and iOS `GoogleService-Info.plist` are absent. A harmless invalid-token request to the **local** endpoint returned `503 google_sign_in_unavailable`, confirming the running local server is unconfigured. No token contents/credentials are included here.
- Logout clears current-user private address/selection cache and local access/refresh JWT storage, invokes the identity service sign-out and clears Riverpod auth state. A contract test verifies that pipeline using test doubles. Profile then returns to Home.
- Existing limitation: platform sign-out returns early if the SDK was not initialized in the current process. Thus after a cold restart, clearing Darmalton's session does not establish that Google's platform selection session was cleared. There is also no logout endpoint call to revoke server JWTs; local token deletion is not global session revocation. No claim of real Google logout verification is made. These are documented existing behaviors, not credential changes.

### Configuration required before real-device Google verification

1. Google Cloud OAuth Android client for **`com.darmalton.pharmacy.dev`**, using the actual debug signing certificate SHA-1. Production package `com.darmalton.pharmacy` needs its own correct signing registration; a Play-installed build uses the Play App Signing certificate. Record SHA-256 where the Firebase/Cloud workflow requests it. Do not substitute debug credentials into production.
2. OAuth Web client ID from the same intended project, provided as Flutter `--dart-define=GOOGLE_CLIENT_ID=...` and matching Django `GOOGLE_CLIENT_ID`. This app passes the Web client ID explicitly, so Firebase/`google-services.json` is not inherently required. If Firebase is used for configuration, register the exact package/certificate and follow its provider setup; this backend consumes Google ID tokens, not Firebase ID tokens. [Flutter Android plugin configuration](https://pub.dev/packages/google_sign_in_android), [Google Credential Manager setup](https://developer.android.com/identity/sign-in/credential-manager-siwg-implementation).
3. Configure OAuth consent/audience and test users as applicable. Native Android ID-token exchange has no app-managed HTTP redirect callback here. Browser-origin/redirect settings for the website are a separate configuration and were not changed. ID-token verification uses the public client ID; no client secret belongs in the APK. The declared backend `GOOGLE_CLIENT_SECRET` is unused in this existing ID-token path. [Google backend token verification](https://developers.google.com/identity/sign-in/android/backend-auth).
4. iOS is not verified on this Windows workstation; its client ID/reversed URL scheme configuration is absent from Runner's plist. Do not describe iOS Google login as ready.
5. Authorized follow-up must verify consent, cancel/error, returning user, new user, return destination, logout and cold-restart behavior against the intended nonproduction Cloud registration. No production OAuth settings were inspected or edited.

## Intentional uncommitted files

- `mobile/lib/src/features/catalog/search_results_screen.dart`
- `mobile/lib/src/features/catalog/listing_controller.dart`
- `mobile/lib/src/features/catalog/listing_filters.dart`
- `mobile/lib/src/core/widgets.dart` (active-route outage notice and retry hook)
- `mobile/lib/src/presentation/v2/navigation.dart` (320dp English label)
- `mobile/test/v2_listing_test.dart`
- `mobile/test/google_auth_contract_test.dart`
- `mobile/test/language_settings_test.dart` (updated Search control/title expectations)
- `docs/MOBILE_SEARCH_LISTING_V2_REVIEW.md`

All other dirty paths are preserved residual work, not part of this milestone. Home checkpoint is committed; these changes remain unstaged.

## Verification and evidence

- Flutter analyze: **PASS**, no issues.
- Full working-tree Flutter suite: **139 tests passed**, including preserved legacy tests. Focused V2 listing coverage: 20 tests (debounce, stale success/pagination, concurrent loads/retry/end, disposal, keyboard, RTL/LTR at 320/390 with 1.0/1.6 OS text, price validation, locale changes, offstage shell Retry, state surfaces). Google contract tests: 2.
- Android debug APK: **PASS**; final dev APK installed with `adb install -r` on Pixel 10 and emulator, followed by cold launch. Existing Java native-access and Flutter Kotlin-plugin migration notices remain; no new compile failure. Release APKs were not rebuilt.
- Relevant backend Google-auth audit suite: **9 passed** using isolated SQLite test database. Backend implementation unchanged; no full backend suite or website checks needed for this mobile-only milestone.
- `git diff --check`: **PASS**. Index empty after Home commit; no Search changes staged.
- Physical Pixel 10: real keyboard typing `amlo` returned 2 products automatically, focus/keyboard retained. Repeated on the final cold build. Delayed older `a` response never replaced `amlo`. Filter and sort interactions generated the matching API parameters. Query `a` + OTC + in-stock + price ordering paginated to all **38** matching records and `nextPage == null`.
- Phone detail/Back loads and restores listing. No cart/account/address/order/prescription records were created or mutated in this milestone. Existing guest cart remains unchanged.
- Real loading, no-result, service-error, connection-loss and recovery captured. Active-route Snackbar Retry recovered Search after the offstage-shell correction. Failed query values and filters are retained for retry.
- Native emulator captures: 320dp (960 × 2142 at density 480) and 390dp (1170 × 2532 at density 480), Dari and English. Physical Pixel 10 is 1080 × 2424 using its existing density/system text settings. Image/card/control inspection found no horizontal overflow or RenderFlex stripes; native cold-run log scan found **0 Flutter exception/overflow lines on each device**.
- Home 320dp English checked after the narrow navigation-label correction. No route layout redesign outside Search/Listing.
- Hash verification: `key.properties`, release keystore and both existing signed release APKs unchanged. No production data, OAuth credentials, website, admin or VPS modifications.

### Screenshots

[Open the local review gallery](../tmp/mobile-search-v2/visual-review.html). Captures are ignored QA artifacts, not committed source assets.


- [Pixel 10 · Dari · final cold build](../tmp/mobile-search-v2/phone-dari-final.png)
- [Pixel 10 · English](../tmp/mobile-search-v2/phone-english.png)
- [Pixel 10 · live search without Enter](../tmp/mobile-search-v2/phone-live-final.png)
- [Pixel 10 · keyboard stays open](../tmp/mobile-search-v2/phone-live-keyboard.png)
- [Pixel 10 · OTC / stock / price sort](../tmp/mobile-search-v2/phone-active-filters.png)
- [Pixel 10 · filter sheet](../tmp/mobile-search-v2/phone-filters-final.png)
- [Pixel 10 · newer query survives delayed response](../tmp/mobile-search-v2/phone-stale-guard-keyboard.png)
- [Pixel 10 · loading skeleton](../tmp/mobile-search-v2/phone-loading.png)
- [Pixel 10 · genuine no results](../tmp/mobile-search-v2/phone-empty.png)
- [Pixel 10 · service error](../tmp/mobile-search-v2/phone-error.png)
- [Pixel 10 · offline](../tmp/mobile-search-v2/phone-offline.png)
- [Pixel 10 · active Search Snackbar Retry recovery](../tmp/mobile-search-v2/phone-snackbar-recovered.png)
- [390dp · Dari](../tmp/mobile-search-v2/emulator-dari-390.png)
- [390dp · English](../tmp/mobile-search-v2/emulator-english-390.png)
- [320dp · Dari · final cold build](../tmp/mobile-search-v2/emulator-dari-320-final.png)
- [320dp · English · compact Rx label](../tmp/mobile-search-v2/emulator-english-320.png)
- [320dp · filter sheet](../tmp/mobile-search-v2/emulator-filters-320.png)
- [320dp · Home navigation regression](../tmp/mobile-search-v2/home-english-320-regression.png)

## Remaining limitations and stop boundary

Real Google authentication remains blocked by missing local/Cloud configuration, and cold-restart platform sign-out/global JWT revocation are documented existing limitations. iOS is unverified. Search needs an online query response and does not claim an offline complete catalogue. Backend data may legitimately contain English medicine/manufacturer/pack values. No invented reviews/ratings.

Search + Listing is approved subject to the completed final polish below. The user explicitly authorized its selective checkpoint commit, followed immediately by Categories V2. No push or deploy.

## Historical pre-approval workspace state

Branch: `mobile-app-ui-rebuild`. HEAD remains `bd9af660d18e06c189c9c24ce2ad617eafbee8ea`. Index empty. Devices restored to the direct local API on port 8000; local QA proxy stopped and debugger sessions detached. Dev package remains installed. No further milestone started.

```text
 M mobile/lib/src/core/design_system.dart
 M mobile/lib/src/core/strings.dart
 M mobile/lib/src/core/widgets.dart
 M mobile/lib/src/features/catalog/promotion_carousel.dart
 M mobile/lib/src/features/catalog/search_results_screen.dart
 M mobile/lib/src/presentation/v2/navigation.dart
 M mobile/pubspec.yaml
 M mobile/test/language_settings_test.dart
 M mobile/test/promotion_carousel_test.dart
 M website/next-env.d.ts
 M website/tsconfig.json
?? "docs/DARI_CUSTOMER_SITE_AUDIT - Copy.md"
?? docs/DARI_CUSTOMER_SITE_AUDIT.md
?? docs/MOBILE_HOME_IMPLEMENTATION_REVIEW.md
?? docs/MOBILE_SEARCH_LISTING_V2_REVIEW.md
?? mobile/assets/home/prescription-support.webp
?? mobile/lib/src/features/catalog/home_components.dart
?? mobile/lib/src/features/catalog/home_discovery.dart
?? mobile/lib/src/features/catalog/home_header.dart
?? mobile/lib/src/features/catalog/listing_controller.dart
?? mobile/lib/src/features/catalog/listing_filters.dart
?? mobile/test/google_auth_contract_test.dart
?? mobile/test/mobile_home_test.dart
?? mobile/test/v2_listing_test.dart
```


## Approved final polish and checkpoint (2026-09-27)

- Script-aware editing follows the first letter; neutral input inherits document direction. TextEditingValue, selection and IME composition are untouched. Native Dari, Latin and mixed-script regression coverage added.
- `formatV2Afn` formats exact decimal strings without floating point: `100 AFN`, `۱۰۰ افغانی`, fractional `۱۰۰٫۵ افغانی`. A nonbreaking space joins the amount/currency. Home and Listing reuse the same card/height measurement; long prices use a full row without shrinking text or changing source values.
- Required checks: `flutter analyze --no-pub` passed; `flutter test --no-pub` **142 passed**; `flutter build apk --debug --no-pub` passed; `git diff --check` passed. Existing Java native-access and plugin Kotlin migration notices remain. No backend behavior changes in polish; the earlier 9 Google account contract tests remain the relevant backend result.
- Fresh physical Pixel 10 checks: Latin `amlo` and native `املو` typed using the existing Gboard keyboards; both returned two genuine medicines without Enter, retaining keyboard. English also checked. No system font change.
- Fresh 320/390dp emulator checks in Dari/English: formatted whole prices fit; Filter, stock + OTC, price sort, and pagination preserve `search=a&prescription_required=false&in_stock=true&ordering=price` through pages 1–4. Detail → Back retains `amlo`. Delayed `a` response does not replace the newer `amlo` results. Loading, genuine no-results, service error, offline and recovery revisited through a local-only proxy.
- Evidence: `tmp/mobile-search-v2/polish-phone-latin.png`, `polish-phone-native.png`, `polish-phone-english.png`, `polish-stale-keyboard.png`, `polish-dari-320.png`, `polish-english-320.png`, `polish-dari-390.png`, `polish-english-390.png`, `polish-loading.png`, `polish-error.png`, `polish-offline.png`, `polish-empty.png`, `polish-detail-back.png`, `polish-active-filters.png`, `polish-pagination-end.png`.
- QA tooling limitation: debugger expression evaluation caused native Dart JIT crashes; normal interaction did not reproduce this. Remaining automation uses an ignored local debug-only entrypoint registering a small route/language service extension around the unchanged application. It changes only dev-app locale/navigation and is not included in the checkpoint or final standard APK. No fabricated API records. An accidental local guest cart addition during coordinate QA was removed; no order was created.
- Release keystore, key.properties and both existing signed APK hashes remain unchanged.

### Selective checkpoint file manifest

Only these files are staged. Website/status files, rejected legacy Home files/assets/tests, pubspec legacy registration, and audit copies remain outside the checkpoint.

- `docs/MOBILE_SEARCH_LISTING_V2_REVIEW.md`
- `mobile/lib/src/core/widgets.dart`
- `mobile/lib/src/features/catalog/search_results_screen.dart`
- `mobile/lib/src/features/catalog/listing_controller.dart`
- `mobile/lib/src/features/catalog/listing_filters.dart`
- `mobile/lib/src/presentation/v2/bidi.dart`
- `mobile/lib/src/presentation/v2/money.dart`
- `mobile/lib/src/presentation/v2/navigation.dart`
- `mobile/lib/src/presentation/v2/product_card.dart`
- `mobile/test/google_auth_contract_test.dart`
- `mobile/test/language_settings_test.dart`
- `mobile/test/v2_listing_test.dart`
