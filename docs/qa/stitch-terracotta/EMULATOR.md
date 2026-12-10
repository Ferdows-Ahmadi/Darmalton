# Android screen evidence

The [comparison gallery](index.html) pairs the submitted Stitch boards with Android captures. The [frame inventory](FRAMES.md) lists the 41 exports. During this pass the instrumented app produced 62 unique, decodable PNGs in [emulator/](emulator/). The source of these pictures is the Android framebuffer on AVD `emulator-5582`. No physical device was used. Additional captures from the normal optimized application may appear alongside these files.

## How to interpret the pictures

- The debug-only [review entry point](../../../mobile/test_driver/stitch_review.dart) uses the normal Flutter application, router, server session and locale controller. The [host capture tool](../../../mobile/tool/capture_stitch_review.dart) rejects physical device serials. The instrumentation navigated directly to most routes, which provides evidence of their rendered state. A sequence of screenshots alone does not demonstrate that a user tapped through every preceding screen.
- Django served the workstation catalogue and synthetic, owner-scoped customer records from an isolated review database. Stock, cart contents, prices, delivery choices, prescription and order states came from that database. Email went only to the local test outbox.
- Fifty-seven frames use a 390 dp viewport. The initial five 1170 × 2532 images use density 3. The other 52 at 780 × 1688 use density 2. Two 360 dp and three 430 dp frames cover Home and Catalog. English and Dari were both exercised on the same emulator. The width checks apply to those pages only. See the independent [Flutter verification](FLUTTER.md) and [commerce render coverage](COMMERCE.md) for the larger test matrix.
- The image assets, differences from the unavailable source photography, and product-image rules are described in [Image sources](ASSETS.md). Unverified medicines in the screenshots correctly display a generic dosage-form illustration or an unavailable-photo notice. Clinical text, exact photographs, delivery promises and dispensing permission require approved source records.
- Directly entering the owner-notification route opened its associated order. `fa-notification-detail` consequently depicts the order timeline. `fa-cancellation` shows the absence of a return for an active order. Separate records produced the completed refund, cancelled order and delivered order screens.

## Captured workflows

| Area | Evidence and interaction |
| --- | --- |
| Startup and sign-in | [Splash](emulator/fa-splash.png) was selected from a cold-start framebuffer burst. [Onboarding](emulator/fa-onboarding-1.png), [page two](emulator/fa-onboarding-2.png), [page three](emulator/fa-onboarding-3.png), [welcome](emulator/fa-welcome.png), [sign-in](emulator/fa-login.png), [registration](emulator/fa-register.png) and [field validation](emulator/fa-auth-validation.png) were checked separately. |
| Email actions | A new synthetic mailbox received a one-time link, and tapping the confirm control produced [verified](emulator/fa-email-verified.png). Reusing that link produced [expired verification](emulator/fa-verification-expired.png). Submitting the [forgot form](emulator/fa-forgot.png) generated [request accepted](emulator/fa-recovery-sent.png) and a fresh local recovery message. Entering the new password twice and submitting produced [password changed](emulator/fa-password-changed.png). Replaying and submitting the consumed reset link produced [expired recovery](emulator/fa-recovery-expired.png). [Mailbox prompt](emulator/fa-email-check.png) and [new password form](emulator/fa-new-password.png) are independently captured. |
| Shopping | [Home](emulator/fa-home.png), [catalog](emulator/fa-catalog.png), [real search results](emulator/fa-search.png), [filters](emulator/fa-search-filters.png), [sort](emulator/fa-search-sort.png), [no results](emulator/fa-no-results.png), [saved packs](emulator/fa-favorites.png), [empty favorites](emulator/fa-favorites-empty.png) and [product detail](emulator/fa-product.png). [English Home at 430 dp](emulator/en-home-430.png) and [Dari at 430 dp](emulator/fa-home-430.png) record a language switch without leaving the mounted Home screen. Both hero and department labels update. |
| Cart and orders | [Empty cart](emulator/fa-cart-empty.png), [populated cart](emulator/fa-cart.png), [checkout](emulator/fa-checkout.png), [order list](emulator/fa-orders.png), [confirmation](emulator/fa-order-confirmation.png), [tracking](emulator/fa-tracking.png) and [receipt](emulator/fa-receipt.png) use real server data. The confirmation image in this instrumented set renders an existing synthetic order. [Cancelled order](emulator/fa-cancelled-order.png), [completed refund](emulator/fa-refund-completed.png) and [delivered order](emulator/fa-delivered-order.png) show separate recorded states. |
| Prescriptions and support | [Prescription intake](emulator/fa-rx.png), [approved record and history](emulator/fa-rx-record.png), [support](emulator/fa-support.png), [existing conversation](emulator/fa-support-chat.png), [notification list](emulator/fa-notifications.png) and its [resolved destination](emulator/fa-notification-detail.png). This capture pass did not invoke camera hardware, pick a native PDF, or send a support message to a live agent. |
| Account | [Account](emulator/fa-profile.png), [profile editor](emulator/fa-profile-edit.png), [expanded health fields](emulator/fa-medical-expanded.png), [security](emulator/fa-account-security.png), [addresses](emulator/fa-addresses.png), [add](emulator/fa-new-address.png), [edit](emulator/fa-edit-address.png), [privacy](emulator/fa-privacy.png), and [terms](emulator/fa-terms.png). User-facing optional medical fields in this capture were allergies and notes. |

## Remaining visual limits

The shipped boards include several composite galleries of states. This pass captured individual screens and real business outcomes. It does not demonstrate every network failure, camera-permission denial, OAuth cancellation, notification-permission state, transition, scroll position, or accessibility setting on a device. Screenshots are visual review evidence. They do not establish pixel identity to the static boards or authorize clinical use, payment processing, inventory publication, or deployment.

## Reproducing a public screen

Start the isolated emulator API as described in [the review guide](REVIEW.md). From the `mobile` directory, launch this debug target on the explicitly named emulator and leave the session attached.

```powershell
flutter run -d emulator-5582 --debug -t test_driver/stitch_review.dart --dart-define=API_BASE_URL=http://127.0.0.1:8000/api/v1 --vmservice-out-file=tmp/stitch-vm.json
```

In a second terminal in `mobile`, the following request navigates through the real app router and saves `review-search.png` under the evidence directory.

```powershell
'[{"action":"route","value":"/search?query=Am","wait":3000,"shot":"review-search"}]' | dart tool/capture_stitch_review.dart emulator-5582
```

The local VM connection file and synthetic credentials belong only in ignored temporary files. Never share them with the screenshots.

The subsequent [installed-APK verification](REVIEW.md#journeys-on-the-delivered-apk) added 13 customer-UI captures, including Android gallery selection, the protected attachment viewer and both ordinary and prescription checkout.
