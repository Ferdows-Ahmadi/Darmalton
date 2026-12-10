# Darmalton mobile review

This is the local Android review for the Signature Terracotta V3 customer workflows and V4 identity screens. The release uses the native Flutter entry point and the Django REST API. The Next.js site retains its layout and uses the updated email verification and recovery contracts.

Open [the visual comparison](index.html) to compare individual supplied boards with Android captures. The [41-frame inventory](FRAMES.md) identifies the corresponding route or state. The [asset manifest](ASSETS.md) covers the wordmarks, category photographs and editorial assets. The [commerce report](COMMERCE.md) and [identity report](IDENTITY.md) describe service behavior and credential requirements. The [backend verification](BACKEND_QA.md) covers PostgreSQL, schema, lint and local performance.

The [signed artifact report](ANDROID.md) gives file sizes, signatures and SHA-256 checksums. The [independent visual audit](VISUAL.md) explains the differences visible in each workflow. The [emulator capture notes](EMULATOR.md) distinguish the instrumented capture run from the installed APK check below.

## Install and use the review APK

The emulator build has package ID `com.darmalton.pharmacy.review`. Its optimized release binary uses a development signing certificate and accepts HTTP only on device loopback. It contains no review logins, order numbers, API tokens or screenshot driver. Android Studio's Pixel 10 Pro **virtual** device was used on this workstation.

1. Start the Android virtual device. On this workstation its assigned serial is `emulator-5582`. The following commands run from the repository root in PowerShell.
2. If the review server is stopped, start the command below and leave it running. The script refuses physical devices, copies the workstation catalogue using read-only access, applies migrations to an isolated SQLite database and forwards the emulator's loopback ports. The optional fixture creates synthetic accounts, two clearly identifiable review SKUs and example transactions solely in that database.

   ```powershell
   .\scripts\stitch-emulator.ps1 -Device emulator-5582 -PrepareJourney
   ```

3. Install and launch the reviewed APK from a second terminal.

   ```powershell
   adb -s emulator-5582 install -r .\tmp\stitch-delivery\Darmalton-emulator.apk
   adb -s emulator-5582 shell am start -W -n com.darmalton.pharmacy.review/com.darmalton.pharmacy.MainActivity
   ```

4. Choose Dari or English during onboarding. Guest entry opens the catalogue. For private workflows, use the synthetic login stored locally in `tmp/stitch-review/journey.json`. The file is excluded from Git and the evidence ZIP. New account emails go to `tmp/stitch-review/mail/` on the workstation. If an AVD restarts while the server stays running, repeat `adb -s emulator-5582 reverse tcp:8000 tcp:8147` and `adb -s emulator-5582 reverse tcp:8147 tcp:8147`.

## Inventory and clinical information

The source workstation database contained **181 SKUs**. Its customer API exposed **54 in-stock packs**, all awaiting local pharmacist clearance. They remain visible for discovery and blocked for ordering. The local fixture adds one ordinary and one prescription-required test pack. Neither exists in the source inventory. On the fresh review copy the public endpoint therefore returned 56 packs, including those two fixtures. No production data was reviewed, reclassified or changed.

Imported medicine artwork is displayed only when it satisfies the backend's verified-photo policy. A missing pack photograph produces a neutral fallback. Seven editorial replacement photographs, the original wordmarks and cropped category images are used for discovery and onboarding. Product names, prices or ingredients were never inferred from these decorative images. Optional health fields currently cover allergies and a private note. Additional sensitive fields depicted in the reference are omitted.

## Functional and visual verification

### Journeys on the delivered APK

The exact 65,345,106-byte APK was installed on Android emulator `emulator-5582`. All interactions below used the customer controls in that binary. The verification used synthetic products and accounts on the local Django server.

1. The app opened in Dari. The tester switched onboarding to English, skipped to Welcome and signed in with email. The authenticated customer's saved Dari preference loaded. Opening the [cart and checkout](emulator/optimized-checkout.png) produced a 45 AFN COD quote. Confirming it showed the [accepted order](emulator/optimized-order-confirmation.png) and the [receipt](emulator/optimized-order-receipt.png). Django recorded one exact line and 45.00 AFN unpaid.
2. The tester selected a synthetic document in the [Android photo picker](emulator/optimized-prescription-selected.png), opened its [preview](emulator/optimized-attachment-viewer.png), added a note and [submitted it for review](emulator/optimized-prescription-submitted.png). The server returned 201. A separate test pharmacist used the staff API to review this document and authorize one exact local review pack. The app was force-stopped and relaunched. The customer session survived and displayed the [pharmacist's response](emulator/optimized-prescription-reviewed.png), status timeline and [protected original attachment](emulator/optimized-private-attachment.png).
3. From that approved record, the customer added the authorized pack to the [cart](emulator/optimized-authorized-cart.png) and placed a [second synthetic COD order](emulator/optimized-prescription-order.png). The order in Django contained exactly the two review SKUs and the new prescription, totaled 90.00 AFN unpaid, and consumed the grant. No payment was collected or real inventory allocated.

The 62 instrumented screenshots cover the references. An additional 13 screenshots document these installed-APK journeys. Android reported a 9,188 ms cold activity start immediately after installation while Gradle was also building. A later force-stopped launch with the session retained took 914 ms after the build finished. These are individual emulator measurements, not production performance guarantees.

### Regression checks

- [Full Flutter analysis](FLUTTER.md) found no issues. Flutter ran **672 tests**. Commerce widget renders cover 360, 390 and 430 logical pixels. The 27 Dari [widget renders](../stitch-commerce/widget-renders/) are separate from Android screenshots. Tests also exercised English layouts, enlarged text, small targets, offline/error responses and session changes.
- PostgreSQL ran **363 tests**. The SQLite fallback ran **359**, with four row-lock tests deliberately restricted to PostgreSQL. The website passed all **127 tests**, ESLint, TypeScript and its production build.
- A real HTTP journey registered a synthetic customer, confirmed the email through a local mailbox, signed in, fetched the catalogue, changed the cart, saved an address, submitted an order, recorded a staff transition and saw that transition as the customer. A separate local browser session verified Next.js registration, confirmation and sign-in.
- The [prescription and support HTTP check](../../../scripts/verify_emulator_prescription.py) rejected a prescription pack before clearance, uploaded a generated document, verified owner-only access, recorded a pharmacist decision, accepted precisely one pack, returned the original order on replay and rejected the spent grant. It also verified an owner-only chat attachment, a single persisted staff reply after retry and the matching inbox entry. Only synthetic records in the isolated local database were used. Run with `.venv\Scripts\python scripts\verify_emulator_prescription.py` while the review API is running.
- Visual inspection found and corrected stale email form state, undersized prescription controls, price overflow and captures taken during navigation or loading. Product cards intentionally show the data available from Django. Order receipts, delivery choices and support availability differ from the supplied mock data. The reference gallery normalizes display size for comparison. It does not establish pixel-perfect matching or cover every point in a scrolling page.

## Privacy, database changes and release dependencies

Customer support conversations, notifications, addresses, prescriptions and receipts are owner-scoped. Private document fetches use authenticated endpoints with no-store headers. The app does not publish document URLs or send medical text in a support-reply notification. Document type and size are checked both before upload and on the server. Private files and login material are excluded from the review package and Android backup. Real customer or staff records were not copied into the emulator database.

Django migrations are `accounts.0009`, `care.0001`, `catalog.0012–0013`, `commerce.0005–0006` and `prescriptions.0005`. They add email actions, deletion requests, conversations, notifications, exact-pack review, checkout replay and staff reconciliation. Historical orders and original catalogue provenance are retained. See the [API contract](../../API_CONTRACT.md). Before any separately approved rollout, back up PostgreSQL and private media, rehearse the migrations in staging and configure an actual deployment origin.

- Google sign-in, transactional SMTP, verified Android/iOS link association and remote push require the operator's credentials and domains. The isolated emulator sends no external emails, push or payments.
- Cash-on-delivery and staff-recorded payment status are supported. Bank-transfer instructions and express methods are configuration-dependent. There is no live card processor, bank settlement, courier location or guaranteed delivery ETA. A support account being available to receive messages does not establish a live agent is online.
- iOS project configuration, link entitlements, launch resources and Flutter source were updated. Compilation, signing, iOS share sheets and device behavior require macOS/Xcode and have not been verified.
- Android signing validation uses a deliberately non-routable HTTPS API origin. Do not distribute that AAB. The APK linked above uses the working emulator origin. This review was kept local. No public push, pull request, store upload or production deployment was made.

## Rebuild Android artifacts

With the pinned dependencies, Android SDK and JDK 21 installed, use `.\scripts\build-stitch-review.ps1` to reproduce the emulator configuration. Use `-ProductionBundle -ApiUrl https://YOUR-API-HOST/api/v1` for the normal release package only after the actual API host and link configuration have been provided. Existing signing credentials are read from the workstation and are never included in the review archive.

The source before the rebuild is preserved on local branch `backup/before-stitch-terracotta-20261211` at `7913d83`. The current review is on local branch `codex/stitch-terracotta-emulator`. Unrelated earlier workspace changes are left in place.
