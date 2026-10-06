# Order Tracking V2 — visual review checkpoint

Status: **visually approved and frozen**; verified locally and included in the selective Tracking V2 milestone.
Date: 2026-10-06. Branch: `mobile-app-ui-rebuild`.
Implementation baseline: `d285f18672a878a86ab634b50dd7550fdbea28e3`.
Emulator only (`emulator-5554`); no push, deployment, or production work.

## Reference and boundary

The supplied three-state Order Tracking reference was opened as pixels before editing.
Tracking uses its compact status banner, directional vertical timeline, read-only address/payment cards,
small collapsed item summary, and restrained support action. The header is physically Back left,
unmirrored logo centered, notifications right. Back is icon-only and always left-pointing.
There is no root navigation on Tracking. Back pops existing history; a direct entry with no history
returns to Orders. The frozen Confirmation Track action already replaces its route, so its Back
returns safely to Orders without reopening checkout or resubmitting an order.

Home, Product Detail, Cart, Address, Checkout, Order Confirmation production code, semantic tokens,
and unrelated dirty work were preserved. The only shared production change registers the Tracking
route observer alongside the existing Home observer. Confirmation's test harness receives the new
Tracking provider override to keep route tests isolated.

## Verified backend contract

`backend/commerce/models.py`, `services.py`, `serializers.py`, and `views.py` were inspected.
The customer-facing sequence follows the actual required server transition graph:

| Backend state | English label | Dari label |
| --- | --- | --- |
| PENDING | Order placed | سفارش ثبت شد |
| CONFIRMED | Order confirmed | سفارش تأیید شد |
| PREPARING | Preparing your order | آماده‌سازی سفارش |
| READY_FOR_DELIVERY | Ready for delivery | آمادهٔ ارسال |
| OUT_FOR_DELIVERY | Out for delivery | در حال ارسال |
| DELIVERED | Delivered | تحویل شد |
| CANCELLED | Order cancelled | سفارش لغو شد |
| REJECTED | Order rejected | سفارش رد شد |

Ready does not mean a courier was assigned. Normal prior steps follow the authoritative current
state and the strictly sequential transition graph; they are never driven by elapsed time.
Cancelled/rejected orders show placement and actual recorded events rather than an invented
fulfilled delivery sequence. Unknown future server states remain explicit, neutral, and do not poll.

The private, owner-scoped `/orders/{exact-internal-id}/` response includes canonical `order_number`,
`placed_at`, current status, `status_history` (`to_status`, `created_at`, `note`), immutable
`delivery_address`, payment method/status, and item/commercial/Rx snapshots. A separate
`/orders/{id}/status-history/` endpoint exists; a second request is unnecessary because the order
response already embeds history. Transition timestamps use only matching recorded history;
placement can use real `placed_at`. No `updated_at`, inferred dates, ETA, or future timestamps
are presented as transition times. Dates are rendered in the device timezone.

Order numbers are displayed/copied unchanged; API calls and routes use the internal UUID.
Address and payment cards reuse the approved read-only snapshot components. Delivered does not
infer PAID. Item names, quantities and optional commercial details remain historical snapshots;
the exact snapshot medicine UUID is used only to retrieve a small existing thumbnail. No product
name matching, altered medicine image, or fabricated placeholder packaging is used.

## Delivery and notifications infrastructure

Inspection found **no courier assignment/model, courier identity, courier GPS coordinates,
location update/read endpoint, route service, WebSocket/Channels transport, or FCM integration**.
Address latitude/longitude are destinations only. Production Tracking therefore contains no map,
courier identity, call/chat control, route line, ETA, marker movement, or GPS traffic.

`notify_order` creates owner-scoped database notifications on status transitions; the existing
Notifications API/screen is used. Copy says “Order updates appear in Notifications.” It does not
promise instant or push alerts. The existing `/settings/contact` route provides contact information,
but no configured telephone/chat service; support opens that existing route without inventing a channel.

Status-only refresh runs at 20 seconds on an active authenticated visible foreground screen.
It pauses while covered/backgrounded, stops for delivered/cancelled/rejected/unknown states,
prevents overlapping refresh-loop requests, and disposes timers with the screen. One already
in-flight HTTP read may finish after visibility changes; no subsequent timer read is scheduled.
Automatic failure stops retry traffic; manual refresh/retry remains available. Riverpod automatic
retry is explicitly disabled for this private provider. A refresh failure explicitly labels retained
last-loaded status; no disk/public order cache is introduced. Authentication changes clear retained
screen data and invalidate the private provider. A late old-user 401 cannot expire a new user's session.
Status surfaces/timeline indicators use restrained 220 ms transitions and respect reduced motion.

### Work required before genuine courier tracking

1. Authoritative courier assignment linked to the order and active delivery, with terminal revocation.
2. Authenticated courier location writes and owner-authorized active-delivery location reads.
3. Real coordinates, recorded update timestamp/accuracy, stale threshold, location retention/privacy policy.
4. A measured location transport/cadence (polling or realtime), lifecycle cancellation and stale UI;
   interpolate markers only between genuine new coordinates.
5. Optional authorized courier identity/contact policy; real routing service before drawing a route.
6. Device registration and reliable push infrastructure if instant push notifications are desired.

No backend/courier architecture was changed in this pass.

## Emulator evidence and fixture isolation

All capture files are actual, unedited emulator screenshots/recording, under ignored
`tmp/order-tracking-v2-review/`. The workstation currently has five CONFIRMED orders, with no
natural PREPARING/OUT_FOR_DELIVERY/DELIVERED example. Required visual states therefore use an
explicit synthetic `UI-TEST-TRACKING-001` receipt through the **production Tracking widgets**.
No order was created or transitioned. Test event times/address/payment are isolated receipt inputs,
not claims about runtime orders. Product imagery uses existing exact-SKU public media.

An ignored alternative entry point `mobile/.dart_tool/order_tracking_preview.dart` overrides private
data and forbids all API reads/writes/uploads through its fixture API client. It uses the actual app
router for Confirmation → Tracking → Back. Public image/map GETs remain permitted.

The future map is separately implemented under `test/support/order_tracking_map_fixture.dart`,
never imported by a production `lib/` file. It uses existing `flutter_map`/OpenStreetMap tiles and
attribution, unmirrored map geometry, fixed test courier/destination markers, and visible
“UI FIXTURE — NOT COURIER DATA” / “Fixed test points. No live updates.” labels. It has no fake
route line, real-time age, moving marker, driver name/photo/phone, or contact buttons. Its route
exists only in the ignored QA entry point. The standard `lib/main.dart` debug APK was rebuilt and
restored to the emulator after evidence collection.

Evidence:

- `preparing-en.png`, `preparing-fa.png`: Preparing/top, fixed Back and directional timeline.
- `preparing-en-lower.png`: compact exact-SKU thumbnails, snapshot summary, Notifications and support.
- `delivered-fa.png`: completed six-stage path, genuine success role, explicit fixture PAID input.
- `out-for-delivery-en.png`: production composition with no courier map/identity/ETA.
- `map-fixture.png`: separate labelled real-map visual preview with static test markers.
- `confirmation-to-tracking-and-back.mp4`: 23.14 seconds, actual Confirmation → Tracking → lower
  content → Back to existing Orders screen. The unchanged Orders screen is outside this checkpoint.

## Verification

- `flutter analyze --no-pub`: no issues found.
- `flutter test --no-pub test/v2_order_tracking_test.dart test/v2_order_confirmation_test.dart
  test/v2_checkout_test.dart`: **48 passed** across Tracking and existing related tests.
- Standard `flutter build apk --debug --no-pub`: passed; normal `lib/main.dart` entry point.
- `git diff --check`: passed. New Dart files formatted; no dependency or asset manifest edits.
- Read-only DRF check on an existing order: owner 200, another customer 404, guest 401; exact ID,
  number, current state and address snapshot preserved. This checks the view authorization/contract,
  not courier infrastructure or physical-device/network performance.
- Full pre/post values unchanged for addresses (6), cart items (2), orders (5), order items (5),
  order history (10), prescriptions (1), notifications (4).
- Initial file-byte hashes confirm unrelated tracked/untracked files preserved; only the three
  intended existing files below changed during implementation. The review checkpoint had an empty
  index and unchanged HEAD; the user subsequently approved the selective milestone commit.
- Existing Gradle/plugin migration notices are emitted, but the debug build succeeds.

Focused coverage includes canonical/sparse/terminal/unknown timelines, exact private order reads,
identity change/logout, 404, cadence/visibility/foreground/terminal/disposal, no overlapping loop
reads, explicit retry, retained failure status, independent payment state, snapshot identity,
clipboard, support context, history/native Back, no production map/root nav, and 390/320 dp
English/Dari/Pashto-direction layouts including 1.4 text scaling. The existing app maps Pashto
Material locale to fa for framework localization; the navigation geometry remains LTR physically.

## Exact scoped files

Existing:

- `mobile/lib/src/app.dart`: Tracking route-observer registration only.
- `mobile/lib/src/features/orders/order_detail_screen.dart`: Tracking V2 screen, lifecycle/private state.
- `mobile/test/v2_order_confirmation_test.dart`: isolated Tracking-provider import/override only.

New:

- `mobile/lib/src/features/orders/order_tracking_components.dart`
- `mobile/lib/src/features/orders/order_tracking_copy.dart`
- `mobile/lib/src/features/orders/order_tracking_refresh.dart`
- `mobile/lib/src/features/orders/order_tracking_state.dart`
- `mobile/test/v2_order_tracking_test.dart`
- `mobile/test/support/order_tracking_fixture.dart`
- `mobile/test/support/order_tracking_map_fixture.dart`
- `docs/MOBILE_ORDER_TRACKING_V2_REVIEW.md`

The user approved the screen and authorized this selective milestone commit. No push, deployment,
physical phone work, adjacent redesign, or production courier-data access. The isolated map fixture
must remain test/review-only until real authorized courier GPS infrastructure exists.
