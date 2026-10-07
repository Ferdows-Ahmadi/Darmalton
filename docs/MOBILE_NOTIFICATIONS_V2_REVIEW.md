# Notifications V2 - approved and frozen, real development FCM verified

Date: 2026-10-07. Branch: `mobile-app-ui-rebuild`.
Verification baseline HEAD: `f740c153ede59176206b76e8d8cb60a5390d5372`.

Status: approved UI retained; real development background, secure lock-screen,
cold-start tap, foreground, denied/re-enabled permission, and account isolation
verified on emulator-5554. Notifications V2 and real Android FCM push are visually
and functionally approved and frozen. This record accompanies the selective
Notifications milestone. Production, the live VPS and billing remain untouched.

## Implemented behavior

- Existing Django Notification records remain the owner-scoped source of truth.
  Canonical transactional order/prescription workflows enqueue per-installation
  outbox records in the same transaction. No second inbox or notification database.
- Historical order event status is snapshotted rather than inferred from current
  order state. Existing prescription event kinds retain their meaning.
- Worker claims committed rows, sends FCM HTTP v1 outside transactions, retries
  transient failures at most five times, waits at least 60 seconds on rate limits,
  recovers expired leases, expires day-old deliveries, and disables invalid tokens.
  PostgreSQL uses row locks/skip-locked; local SQLite is a documented fallback.
- One notification per event/device, current account binding checks, owner-derived
  registration, opaque installation proof, multi-device support, and logout cleanup.
  Native event-ID deduplication handles repeated provider delivery.
- Native Firebase Android receiver uses data-only messages so binding is checked
  before any OS display. Alerts are generic and contain no medicine, dose,
  prescription image, address, or patient details. Lock-screen public text is only
  Darmalton. Foreground receipt produces a small notice and authoritative refresh.
- No client polling, permanent foreground service, locally scheduled alert, or
  marketing notification. Background reception uses the real FCM SDK service.
- All/Unread lazy pagination; real local-date grouping; distinct loading, failed,
  guest, all-empty, and unread-empty states. Mark-all uses a server timestamp cutoff.
- Inbox, header, and Account share server pagination `count` for unread records,
  rather than counting one page or incrementing from push payloads.
- Tap resolves a canonical notification UUID through owner-scoped API, verifies
  its order/prescription resource, marks only that notification read, and opens
  existing authorized screens. Arbitrary payload routes are ignored. Signed-out
  taps preserve a login return path. Back retains browsing history.
- Permission requests require an explicit action; denial directs to Android
  settings. Unconfigured Firebase remains explicit and does not disable inbox.

## Local verification and evidence

Emulator: `emulator-5554`, Android API 37, Google Play services present.
Test installation: `com.darmalton.pharmacy.dev`. No physical phone used.

The real AuthController, ApiClient and app routes ran against an isolated SQLite
review database at localhost:8003. A private review entrypoint isolated storage
and blocked non-authentication/notification writes from the app. Canonical Django
order transitions committed inbox/outbox rows, and the actual `push_worker`
dispatched real HTTP v1 messages to project `darmalton-dev` using private ADC.
A timing wrapper observed the real sender; it did not replace transport.
No Console-only messages, native fake alerts, or scheduled notifications were used.

Verified:

- SDK initialization, registration, channels and explicit permission enabling.
- Background OS delivery and exact authorized order tap; correct event marked read.
- Cold start: process absent and Android package `stopped=false` before dispatch.
  Same-UID process termination was used after `am kill` did not terminate the
  debug process. No Android force-stop was used for the cold-start test.
- Secure lock-screen alert is generic; no medicine, dose, address or clinical data.
  Temporary test PIN was removed and original lock setting restored.
- Foreground receipt shows one notice, refreshes inbox/counts, creates no duplicate
  OS alert for that event, and does not navigate automatically.
- Denied permission deactivates registration; actual events remain in the inbox.
  Re-enabling through Android settings registers again and real push resumes.
- Real tap recording shows exact order 07 and inbox count 7 to 6; separate Account
  capture and bell both show 6. The recording ends on Account; the helper's final
  redundant Account tap failed because Back had already restored Account. All
  arrival, tap, read and inbox assertions completed before this redundant step.
- Paused worker retained an old-account outbox record. Real UI sign-out revoked
  the binding, second-account sign-in rebound the installation, and the restarted
  worker skipped the old row with `SESSION_CHANGED`. The first inbox event remains
  unread. Second account has no unread badge/inbox, cannot resolve the first
  notification or order (HTTP 404), and receives no OS alert for the skipped row.
- Real expired-token recovery: isolated access lifetime temporarily 8 seconds;
  simultaneous inbox and registration requests received 401, one refresh succeeded,
  and both retried 200 without losing the session. No authentication bypass.

Two local defects found and fixed during real verification:

1. Refresh authoritative unread count on inbox entry when alerts are denied.
2. Single-flight rotating token refresh, serialized credential writes, and
   generation guards so logout/account switching wins over delayed responses.
   Transient refresh transport failure retains credentials; permanent backend
   rejection clears them.

Evidence under `tmp/notifications-fcm-verification/` (ignored):

- `real-background-notification.png`: actual Android OS alert.
- `real-secure-lock-notification.png`: actual secure lock-screen display.
- `cold-tap-destination.png`: real cold-start authorized order 03.
- `real-foreground.png`: one foreground notice and authoritative count.
- `real-permission-denied-corrected.png`: inbox usable with denied alerts/count 5.
- `inbox-seven-before-tap.png`, `recorded-tap-destination.png`,
  `inbox-six-after-tap.png`, `account-six-after-tap.png`: synchronized tap result.
- `second-account-empty-inbox.png`: actual empty second-account inbox.
- `real-arrival-tap-sync.mp4`: continuous real background arrival, authorized tap,
  read/count synchronization and return to Account.

The earlier `tmp/notifications-v2-review/` English/Dari UI captures remain valid
visual-review evidence; its recording demonstrates inbox navigation only.

After verification, the normal configured debug APK was installed without launching.
All 125 original private app files were restored and SHA256 verified. Original
denied permission, lock setting and port mappings were restored; owned review API
and worker stopped. Main database rows and unrelated baseline file hashes match.
Private review databases, credentials and logs remain ignored. At verification
completion, the index was empty.

### Measured real deliveries

All timestamps below are UTC on 2026-10-07. Commit observation is immediately
following the canonical transactional service return. OS observation includes
ADB/polling overhead. FCM acceptance is provider acknowledgement, not receipt.

| Scenario | Commit UTC | Dispatch UTC | FCM accepted UTC | OS observable UTC | Seconds |
|---|---|---|---|---|---:|
| background | 05:42:58.514404 | 05:42:58.737493 | 05:43:01.299935 | 05:43:01.664795 | 3.150 |
| warm-background-2 | 05:45:28.307768 | 05:45:28.514660 | 05:45:28.731438 | 05:45:29.162050 | 0.854 |
| cold-start | 05:46:56.146007 | 05:46:56.274786 | 05:46:56.484451 | 05:46:57.556776 | 1.411 |
| lock-screen | 05:50:40.247086 | 05:50:40.432611 | 05:50:40.690878 | 05:50:41.235956 | 0.989 |
| secure-lock-screen | 05:52:06.439172 | 05:52:06.545945 | 05:52:06.773313 | 05:52:07.196811 | 0.758 |
| permission-reenabled | 06:10:36.241437 | 06:10:36.433899 | 06:10:37.242506 | 06:10:37.742151 | 1.501 |
| recorded-background | 06:33:18.831682 | 06:33:19.005472 | 06:33:20.084271 | 06:33:20.531627 | 1.700 |

### Final checks

- Flutter analyze: no issues.
- Focused Flutter tests: 71 passed, including 5 session race/failure regressions.
- Focused Django tests: 43 passed (outbox, worker/retries, ownership, registration,
  unread counts, prescriptions, account settings and API).
- Native Android JVM policy tests: 5 passed.
- Configured normal debug APK build: passed; existing plugin migration warnings.
- Ruff, Django checks, migration consistency and git diff --check: passed.

Automated sender/native-channel tests use isolated mocks; actual FCM evidence
above uses real transport. PostgreSQL worker concurrency and physical-device
power behavior were not exercised by SQLite/emulator checks.

## Development configuration and worker

No-cost Firebase Cloud Messaging is the selected provider. No billing, plan,
paid hosting, messaging, SMS, or existing billing configuration was changed.

Required configuration, kept private on the workstation:

1. An approved development Firebase project with an Android app registered as
   `com.darmalton.pharmacy.dev`; place its client configuration in
   `mobile/android/app/src/debug/google-services.json` (ignored).
2. Backend environment `FCM_PROJECT_ID`, plus private Application Default
   Credentials authorized to send FCM HTTP v1 messages in that project. For a
   credential file, use `GOOGLE_APPLICATION_CREDENTIALS` pointing outside Git.
   Do not paste credentials into chat. The FCM API must be enabled in that project.
3. Apply additive migration `0004` to the designated development database before
   updated notification API/worker use. It has been applied only to the isolated
   review/test databases, not the main workstation database.
4. Build/install the configured debug app, enable alerts explicitly, authenticate
   the test account, and run `python manage.py push_worker` using that same isolated
   database configuration. `--once` drains one eligible delivery; `--check-config`
   validates configuration availability, not actual delivery.

The actual local `push_worker --check-config` invocation passed with explicit
`FCM_PROJECT_ID=darmalton-dev` and the private ADC path set for each sender process.
Credential contents and SDK registration tokens were never printed or committed.

Worker idle scan is 200 ms. It targets starting dispatch within approximately one
second under healthy idle conditions; observed measurements are listed above.
FCM acceptance timestamps mean provider acceptance only, never device receipt.
Normal-priority events can be delayed by Android Doze; action/delivery exceptions
use high priority. Android force-stop prevents reception until the app is reopened.
Offline logout clears local bindings even if remote unregister cannot complete.

Intended eventual host: the existing Hostinger KVM 2 VPS and existing database.
Checked-in `docker-compose.production.yml` defines PostgreSQL, backend, and website;
it does not identify the reported fourth live container or an existing worker.
The development Compose file also has an optional dev-discovery service, which is
not evidence of a live VPS role. No live VPS connection or separate hosting audit
was performed. The worker reuses the backend runtime and database and requires no
Redis, Firebase Functions, new hosting subscription, or paid cloud service.
An eventual supervised worker process/Compose service and private credential mount
will need deployment configuration when deployment is authorized. No such live
configuration was modified now. No additional hosting cost has been identified;
live resource headroom has not been measured.

Official references:
[FCM pricing](https://firebase.google.com/pricing),
[Android setup](https://firebase.google.com/docs/android/setup),
[Android reception](https://firebase.google.com/docs/cloud-messaging/android/receive-messages),
[message priority](https://firebase.google.com/docs/cloud-messaging/android-message-priority),
[HTTP v1 schema](https://firebase.google.com/docs/reference/fcm/rest/v1/projects.messages).

## Additive API contract

Authenticated owner-scoped `/api/v1/` endpoints:

- `POST push/registration/`: installation UUID, opaque secret, binding UUID, SDK
  token; recipient derived from authenticated user. Response `registered: true`.
- `POST push/unregister/` or `DELETE push/registration/`: installation UUID and
  secret; only the current owner can revoke. Returns 204 without exposing token.
- `GET notifications/unread-count/`: authoritative owner unread count.
- Existing list/retrieve/read/read-all notification routes retained. List includes
  optional `event_status` for new historical order events. Read-all returns updated
  record count and leaves records newer than its request cutoff unread.

## Exact changed files (39)

Backend/outbox/API/tests:

```text
backend/prescriptions/apps.py
backend/prescriptions/models.py
backend/prescriptions/serializers.py
backend/prescriptions/services.py
backend/prescriptions/urls.py
backend/prescriptions/views.py
backend/prescriptions/push_dispatch.py
backend/prescriptions/push_signals.py
backend/prescriptions/push_views.py
backend/prescriptions/management/commands/push_worker.py
backend/prescriptions/migrations/0004_notification_event_status_pushinstallation_and_more.py
backend/tests/test_push_notifications.py
```

Android registration/receiver/permissions/tests:

```text
mobile/android/settings.gradle.kts
mobile/android/app/build.gradle.kts
mobile/android/app/src/main/AndroidManifest.xml
mobile/android/app/src/main/kotlin/com/darmalton/pharmacy/MainActivity.kt
mobile/android/app/src/main/kotlin/com/darmalton/pharmacy/DarmaltonMessagingService.kt
mobile/android/app/src/main/kotlin/com/darmalton/pharmacy/PushEnvelope.kt
mobile/android/app/src/main/res/drawable/ic_notification.xml
mobile/android/app/src/main/res/xml/push_backup_rules.xml
mobile/android/app/src/main/res/xml/push_extraction_rules.xml
mobile/android/app/src/test/kotlin/com/darmalton/pharmacy/PushEnvelopeTest.kt
```

Flutter inbox/runtime and required integration:

```text
mobile/lib/src/app.dart
mobile/lib/src/core/api_client.dart
mobile/lib/src/core/models.dart
mobile/lib/src/core/providers.dart
mobile/lib/src/core/push_session.dart
mobile/lib/src/features/notifications/notifications_screen.dart
mobile/lib/src/features/notifications/notification_copy.dart
mobile/lib/src/features/notifications/notification_data.dart
mobile/lib/src/features/notifications/notification_open_screen.dart
mobile/lib/src/features/notifications/push_runtime.dart
mobile/lib/src/features/profile/account_data.dart
mobile/lib/src/features/settings/settings_screen.dart
mobile/lib/src/presentation/v2/top_bar.dart
mobile/test/v2_notifications_test.dart
mobile/test/notification_session_refresh_test.dart
```

Configuration exclusion/documentation:

```text
.gitignore
docs/MOBILE_NOTIFICATIONS_V2_REVIEW.md
```

Only `top_bar.dart` had pre-existing mixed work among edited files. This pass adds
the shared unread-count import/replacement only; its previous header/search/motion
hunks remain exactly intact. SHA256 comparison confirms every baseline file outside
the 19 edited tracked paths is unchanged. Main database table rows match the
pre-review snapshot. At verification completion, the index was empty and HEAD had not moved.
