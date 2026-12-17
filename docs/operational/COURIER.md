# Darmalton Courier for Android

## Daily use

Couriers use individual accounts and enrolled second factors. Use **Activate or recover access** with a one-use invitation from a manager. Return to the app after setting your credentials and authenticator. **Check connection** contacts the public health endpoint without submitting any login fields. Dari opens by default. Pashto and English are selectable at sign-in and in Profile. Android retains language and theme across sign-outs and restarts. Reopening the app or restarting the phone restores the courier session after online verification. If the server is unavailable, use Retry. A revoked or expired session requires fresh sign-in with a second factor. Android Back returns to Deliveries first. From there or from sign-in, press Back again within two seconds of the prompt to close. Closing does not sign out. Use one active branch membership per courier. The phone must be online to authenticate and confirm delivery or payment.

1. In **Profile**, check the branch, availability and Android notifications. Ask dispatch to correct a missing or ambiguous assignment.
2. Open **Deliveries** and select the order. If you cannot take it, decline before accepting and provide a reason. Dispatch can reassign it. Otherwise accept, collect the correct sealed package and confirm pickup. Check the recipient, address, landmarks and instructions. Use Call or Map as needed. Contact dispatch if the address is unclear.
3. Start delivery from the open app. Android requests location and notification permission. Enable phone location services and look for the ongoing notification. If permission is lost, check Android settings and use Share location again on the active delivery. A stale or waiting position is not proof of arrival.
4. Confirm physical handover. For cash on delivery, check the prefilled amount and enter the actual amount received. Explain every difference. A verified prepaid order asks for zero cash. A pending electronic payment blocks completion. Use Unsuccessful or Customer refused with a reason if the handover failed. Return the sealed package separately for pharmacy review. A courier cannot put returned stock back on sale.
5. Under **Finances**, review daily transactions, open cash and history. Submit each reconciled collection once. Only administration can independently confirm a submission. Resolve a rejected handover or collection difference with administration before trying again.
6. If the network fails during a change, check the physical delivery and actual cash with dispatch. Never collect twice. After a restart, wait for online verification. A matching assignment lets you retry the saved request with its original reference. A newer server record blocks replay. The app does not resubmit automatically or resume location sharing on its own.

### راهنمای کوتاه پیک

با حساب شخصی و کود تأیید وارد شوید. در بخش حساب، شعبه و آمادگی خود را ببینید. سفارش را بپذیرید و تنها پس از گرفتن بسته درست، دریافت آن را تأیید کنید. هنگام شروع تحویلی اجازه موقعیت و اعلان را بدهید. اگر نقشه باز نشد، از آدرس، نشانی و تماس با مشتری استفاده کنید. اگر سفارش را گرفته نمی‌توانید، پیش از پذیرش دلیل رد را بنویسید تا مسئول توزیع آن را دوباره واگذار کند.

پس از تحویل بسته، مبلغ واقعی را ثبت کنید. از مشتری که پرداختش تأیید شده پول نگیرید. اگر مبلغ تفاوت دارد، دلیل آن را بنویسید. در صورت قطع اینترنت، پول را دوباره نگیرید. برای بسته برگشتی دلیل را ثبت کنید و بسته را جداگانه به دواخانه برگردانید. در بخش مالی، پول دریافتی را برای تصفیه ثبت کنید و منتظر تأیید جداگانه اداره بمانید. اگر برنامه بسته شد، دوباره وارد شوید و پیش از تکرار همان درخواست، مبلغ و وضعیت تحویلی را با مسئول توزیع بررسی کنید.

## Implementation and boundaries

- Separate Flutter Android target `com.darmalton.courier` version `1.0.4+5`, debug suffix `.dev`, Android 7.0/API 24 minimum, target API 36. The customer app and its signing configuration are independent. Courier reuses the customer's Terracotta palette, Vazirmatn font and license, localization patterns, Riverpod, Dio, Flutter Map and launcher dependencies. The courier package excludes shopping, prescription, batch and purchase-cost interfaces.
- The existing Django API owns authorization, assignments, payments and custody. The release requires an HTTPS API root configured at build time. There is no endpoint picker, local accounting database, simulated tracking or plaintext fallback. The API must support the integrated migration and delivery contract before any device rollout.
- Sign-in uses `auth/login/` with the password and staff factor. After role and duty checks the app reads `operations/deliveries/context/`, the paginated active list, `finances/`, recent dispatch and finance notices at `updates/`, and personal `transactions/?date=YYYY-MM-DD` in Kabul time. The unfiltered paginated list supplies personal history. Delivery details retain only necessary contact fields in active states.
- Courier mutations use `{id}/event/` with one random reference per attempt and exact decimal AFN strings. Available actions are ACCEPT, DECLINE, PICKUP, START, DELIVER, FAIL, REFUSE and HANDOVER_CASH. DECLINE requires a reason before acceptance. The resulting DECLINED assignment remains visible to dispatch for reassignment or cancellation. Customer refusal is separate. Settlement and stock disposition remain restricted to authorized staff. Amounts accept Latin, Persian and Arabic digits.
- Android protects one interrupted request per courier, branch and endpoint with AES-GCM and a key held in Android Keystore. It includes the reference, action, financial fields, reason if provided and assignment revision. It excludes credentials, destination fields and GPS. Sign-in and a fresh server comparison precede any retry.
- The password, MFA codes and access token are never saved to disk by the app. An Android Keystore key protects the refresh token with AES-GCM, scoped to the app and API. UI and service share synchronized refresh rotation. Sign-out clears visible information, cancels UI operations, stops the service and invalidates local authorization before attempting server refresh revocation. Remote logout cannot be guaranteed offline. Existing access tokens remain subject to server expiry and account checks. On a cold start the app refreshes, verifies identity and requests the courier context before displaying the board. It clears rejected credentials and keeps interrupted work separate. Screen capture is blocked on Android.
- The open app polls assignments, financial changes and the existing unread notification count every 36 seconds and refreshes on resume. Generic in-app banners and optional private Android alerts avoid order, address and medical details. There is no always-on alert worker or certified Firebase registration for this new package. An active location notification continues under the Android foreground service.
- The non-exported Android location service starts only from a visible authorized trip. It requires an ongoing notification and foreground location permission. It obtains the assigned delivery detail before listening and sends only a fresh current fix to `{id}/location/`. The default sampling interval is 12 seconds. `COURIER_INTERVAL_SECONDS` is bounded to 10–15 seconds. GPS and network providers may report less frequently. Coordinates use six decimal places, accuracy one decimal and UTC observation time. No GPS trail, replay queue or location logging is implemented on the phone.
- Stale, mocked and non-increasing fixes are discarded. Offline requests suspend collection and retry authorization with backoff up to one minute, ending after twelve consecutive failures. A stalled authorization lease expires in 45 seconds. Reconnect or reopen the route to resume. Delivery completion, refusal, failure, access loss, cancellation detection, sign-out or task removal stop sharing. Django independently checks every request. Its current marker becomes stale at 45 seconds and is hidden after five minutes. Ended deliveries clear the marker and the scheduled pharmacy job prunes expired rows.
- Android service requirements follow [Android foreground location documentation](https://developer.android.com/develop/background-work/services/fgs/service-types). The app does not request all-time background location, direct phone-call permission, contacts or storage access. Call and Navigate launch external handlers using [Android intents](https://developer.android.com/guide/components/intents-common). Navigation shares the destination with the selected handler.
- Map loading is optional and discloses the destination area to the tile provider. The on-demand map shows the assigned destination only, uses HTTPS, package-specific identification, Flutter Map's native HTTP tile cache, no prefetch buffer and visible [OpenStreetMap attribution](https://www.openstreetmap.org/copyright). The [OSMF tile policy](https://operations.osmfoundation.org/policies/tiles/) offers best-effort access without guaranteed capacity. Keep usage modest and arrange a supported provider before higher-volume rollout. [Afghanistan map data exists](https://download.geofabrik.de/asia/afghanistan.html). Address precision and routing suitability require local field checks. The in-session written address, landmark and phone remain usable without map connectivity.

## Verification and release

Run from `courier/` with Flutter 3.44.7, Dart 3.12 and JDK 21.

```powershell
flutter pub get
flutter analyze --no-pub
flutter test --no-pub -r expanded
Push-Location android
./gradlew.bat app:testDebugUnitTest
Pop-Location
flutter build apk --release --no-pub --dart-define=API_BASE_URL=https://api.darmalton.com/api/v1
flutter build appbundle --release --no-pub --dart-define=API_BASE_URL=https://api.darmalton.com/api/v1
```

Release signing requires a dedicated PKCS12 keystore selected through `COURIER_KEYSTORE` and a protected process secret in `COURIER_KEY_PASSWORD`, with alias `courier-internal`. Neither secret belongs in Git, QA evidence, logs or source control. On this workstation the private artifacts are in the current user's restricted LocalAppData folder DarmaltonCourierSigning. The password is Windows user-protected. Preserve the key and arrange secure owner-controlled recovery before any managed distribution. The internal certificate SHA-256 is `988f042ed6a916c8d0bcb24dc267ea14b15b2f61eeb09619241a72456174104d`.

For the optional PostgreSQL acceptance run, start from the repository root in a disposable QA environment with the backend test requirements installed, Flutter on PATH and an isolated loopback PostgreSQL role permitted to create a test database. Set `DATABASE_URL` to that role's loopback URL ending in `/integratedrider`, `DJANGO_PRODUCTION=false`, `DJANGO_USE_SQLITE=false` and `PYTHONPATH` to the absolute backend directory. Use a PostgreSQL password file. The harness reserves the disposable name `test_integratedrider`. Do not point it at existing data.

```powershell
python -m pytest -p no:cacheprovider -q -s --tb=short --liveserver=127.0.0.1:0 -c backend/pyproject.toml courier/integration/backend_contract.py
```

The harness creates synthetic identities and pharmacy fixtures, enrolls staff factors, and signs in via the actual API. A test-only interceptor sends the client requests to the loopback server. A host bridge substitutes for the Android permission dialog and sensor. The test submits synthetic location messages through the real endpoint and checks exactly one committed delivery event on replay. No credentials are printed. Expected rejection responses include missing MFA, an older location, courier self-settlement, GPS after completion and revoked access.

### Evidence from 13 December 2026

The operator QA directory `Darmalton-Integrated-QA-20261213/courier` contains the signed APK, SHA-256 sidecar, package and signature diagnostics, application logs and fixture captures. Set `COURIER_CAPTURE_DIR` to an existing private output directory to regenerate the captures with the widget suite.

- Flutter analysis and 18 rule, transport integration and widget tests, including both text directions and 320 and 390 logical pixel widths.
- Six JVM tests of the production route policy, including signed-out session guards, revoked trips, stale or mocked fixes, retry limits and decimal formatting.
- One complete live-server PostgreSQL and Dart scenario exercising authentication, refresh rotation, GPS, cash, independent administration, history and revocation. The Django test server warned that its staticfiles directory was absent. The run exercised JSON endpoints.
- Thirty synthetic render captures, ten per language. The map capture intentionally shows the optional loading control and written address. No production customer data or device screen capture is involved.

The verified internal artifact from code commit `f07db71` is `Darmalton-Courier-1.0.0-internal.apk` (54,901,715 bytes). SHA-256 `6224502CE8853BE22F864C74BEC5C006D98931B4E5735CBDDA587D538FB7F05A`. Android build-tools 36.0.0 verified one signer via APK Signature Scheme v2, the expected certificate digest and the packaged application ID. The merged service is location-typed, non-exported and stops with the task. The canonical evidence files are `analyze.log`, `all.log`, `native-test.log`, `route-tests.xml`, `postgres-final.log`, `build.log`, `badging.log`, `manifest.log` and `verify.log`. Earlier exploratory logs are superseded.

The release remains internal. Physical GPS reception, background execution during screen lock, battery management on the intended phone, notification delivery, local map quality, real payment providers and supervised staff acceptance remain unverified. Run these checks on an authorized test device with isolated orders and record the results before rollout. No installation, store upload, production change or external communication is implied by the APK.

## Integrated recheck

After `addd5a5`, the real Django PostgreSQL server and Flutter HTTP scenario passed again in 97.34 seconds with no warnings. Every settlement requires a pending, matching courier submission and independent branch finance administrator. This includes deliveries with legacy events. The signed courier APK launched on a disposable emulator. Dari and Pashto sign-in surfaces were checked using accessibility output. Android capture protection remained enabled. The interface archive contains controlled widget captures.

## Session recovery checks for 1.0.5

The previous version kept credentials in memory. After upgrading, sign in
once with the enrolled second factor. To repeat the recovery checks, use a
disposable Android test device, a separate application ID and a local HTTPS
Django test service backed by an isolated PostgreSQL database.

1. Sign in to the test account, open Deliveries, force-stop the app and
   reopen it. Reboot Android and reopen Courier again. Each cold start must
   rotate the refresh token and verify the courier and duty before displaying
   the board. It must never replay an assignment event.
2. Disconnect the test service and relaunch. Verify that the app hides
   assignments. Reconnect and choose Retry. The same board should return.
3. Deactivate the disposable account, then force-stop and reopen Courier.
   Verify a rejected refresh and empty sign-in fields. Reopen once more and
   verify there is no further refresh request.
4. In a fresh authorized session, choose Sign out. Reopen the app and
   confirm it stays signed out. Check that Back goes to Deliveries first
   and that the second press only closes the screen within two seconds.

On 18 December 2026, steps 1–3 passed on an isolated Android API 37 emulator
using a test build with local TLS trust. The test included one MFA sign-in,
three successful refreshes, one rejected refresh and no new delivery events.
Flutter tests covered explicit logout and the Back timeout. This check did
not involve a physical Pixel, production account or real location.
