# Account / Profile V2 — visually approved and frozen

Status: implemented, verified locally, and visually approved/frozen by the customer.
Home, Product Detail, Cart, Address, Checkout, Confirmation, Tracking, My Orders,
Favorites and Prescriptions presentation files remain unchanged in this pass.
The selective milestone includes only Account/Profile and required integration.
No push or deployment is included.

## Real account support

- Owner-scoped `GET/PATCH /api/v1/auth/me/` is the existing profile API.
- Editable identity fields: `first_name`, `last_name`, optional Afghan `phone`.
  Names may be blank; each has the backend's 150-character limit. Phone keeps
  the existing normalization and unique constraint. Email is the login identity
  and read-only in this API; role and exposed user ID remain backend-controlled.
- No profile-photo field/upload API exists. The camera and photo-change action
  are omitted. Initials use actual names; an unnamed account uses a neutral icon.
- Account and Edit are nested screens without root navigation. Back pops actual
  browsing history; only direct entries without history use a safe fallback.
  Back and bell have fixed physical positions; Back always points left.
- Commerce, Notifications, Settings and contact rows use existing routes.
  Saved Addresses opens management, without Checkout selection intent.
- Guest Account retains public Language, Settings and Help & support. Sign in
  carries `/profile` as its return location. Guest Edit is also safe and does not
  reveal authenticated form data.
- Bell and Notifications row share the owner-scoped pagination `count` returned
  by `GET /notifications/?unread=true`, rather than counting the first 12 results.
  Count failures hide the badge; no synthetic count or polling is introduced.
- Language reuses the existing Settings chooser, `appSettingsProvider`, secure
  local AppSettings persistence and authenticated `preferred_language` PATCH.
  There is no second language store or duplicated Edit Profile language control.
  The current app supports English and Dari; no new Pashto locale is added here.
- Sign out confirms first, then reuses JWT/Google-session and private-address
  cache cleanup. It does not delete Favorites or Cart. Account becomes guest-safe.
- Existing account deactivation remains in Security. No new deletion workflow,
  verification bypass, backend schema or authentication authority is introduced.
- Version is read through `PackageInfo.fromPlatform()`. Installed emulator APK:
  version name `1.0.0`, version code `1`. These values are not hard-coded in Account.

## Saves and UI safety

Save is disabled until supported fields have valid changes. Phone formatting-only
changes do not trigger a request. Inline client/server field errors are localized.
Pending save prevents duplicate submission and navigation away. Success updates
the real auth user and returns to Account with restrained green feedback.
A late profile response cannot restore a signed-out or different account.
Small-screen/enlarged-text and RTL geometry are covered by focused widget tests.
Animations use the existing reduced-motion mechanism.

## Verification and evidence

- `flutter analyze --no-pub`: no issues.
- Focused Account, language/settings, guest-first and Google-auth tests: 47 passed.
- Normal `flutter build apk --debug --no-pub`: passed. Existing Kotlin migration
  and Android SDK XML toolchain warnings remain; no toolchain upgrade is included.
- `git diff --check`: passed.
- Only `emulator-5554` was used. Normal APK was restored after evidence capture.
  Its compiled kernel contains Account/Edit and excludes the isolated review entry.
- Main backend snapshots of users, addresses, cart items, orders/items/history,
  prescriptions and notifications were compared before/after and are unchanged.
- Unrelated tracked/untracked file hashes are unchanged. The old mixed-scope
  `pubspec.yaml` asset declaration remains intact; only the direct dependency on
  already-installed `package_info_plus: 9.0.1` was added. Lockfile changes only
  classify that same version as a direct dependency.
- Profile editing was demonstrated against a separate local review database
  copied from prior isolated review data. Only its demo profile/preferences were
  updated. Review credentials, database and entry point remain ignored and must
  never be staged. The normal app has no route to that entry point.

Actual emulator captures in ignored `tmp/account-v2-review/`:

- `account-en.png`, `account-fa.png`
- `edit-en.png`, `edit-fa.png`
- `guest-en.png`, `validation-en.png`, `signout-en.png`
- `account-profile-flow.mp4`: approximately 60 seconds, Home profile entry,
  Orders/Back, saved addresses/Back, safe demo edit/save, language/Settings and
  cancelled sign-out confirmation. Existing destination screens are unmodified.

## Files in this implementation

Feature: `mobile/lib/src/features/profile/profile_screen.dart`,
`profile_edit_screen.dart`, `account_components.dart`, `account_copy.dart`,
`account_data.dart`.

Integration: `mobile/lib/src/app.dart`, `mobile/lib/src/core/providers.dart`,
`mobile/lib/src/features/settings/account_settings_screen.dart` (remove superseded
Edit only), `mobile/lib/src/features/settings/settings_screen.dart` (reuse chooser).

Dependency: `mobile/pubspec.yaml`, `mobile/pubspec.lock`.

Tests: `mobile/test/v2_account_test.dart`, `mobile/test/language_settings_test.dart`.

Documentation: this review record. No new assets were required.
