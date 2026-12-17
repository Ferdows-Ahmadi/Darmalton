# Darmalton Pharmacy Mobile

Flutter client for the Darmalton customer storefront. The application uses
Riverpod for state, Dio for API requests, go_router for navigation, and platform
secure storage for authentication tokens.

On Android, system Back returns to Home and displays a localized prompt.
Press Back again within two seconds to close. From Home the first press
shows the prompt. In-app navigation arrows retain their usual behavior.

The public CMS feeds supply app banners (`channel=app`), announcements
for Home and Checkout, and selected medicine IDs. The catalogue supplies
each pack's current product details, price and prescription requirements.
Pull to refresh Home to fetch updated content.
Profile → About Darmalton lists current informational pages, delivery policy
and published health articles. Privacy and Terms use their own profile links.
Support displays the public contact page alongside the service channels.
The bundled About, Privacy and Terms text remains available offline.

## Android development

Start the local stack and automatic connectivity support with:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\dev-up.ps1
```

Use `-ConfigureFirewall` once from an Administrator PowerShell. The command
starts the Docker services, publishes a development-only UDP discovery service,
updates the current private address in the ignored `.env`, verifies health, and
configures ADB reverse for connected devices.

The same installed debug APK resolves endpoints in a bounded order: USB
localhost, discovered LAN server, last successful LAN server, then an explicit
manual override. The debug diagnostics screen shows the selected endpoint,
method, health, and last success. It is available from Settings and from sign-in
when account/API access is unavailable.

The API client accepts a host URL, `/api`, or `/api/v1` form and normalizes it to
one trailing-slash-free `/api/v1` base. Debug builds permit local cleartext HTTP;
release builds do not opt into cleartext, never run discovery, and must receive
an explicit HTTPS production URL.

## Android release

Use the original signing identity and supply
`--dart-define=API_BASE_URL=https://api.darmalton.com/api/v1` to both
`flutter build apk --release` and `flutter build appbundle --release`.
Keep signing properties and environment-specific identity settings outside
the repository. Supply the registered Google client ID for Google sign-in.
Android push requires a matching production Firebase registration. The
in-app inbox and notification preferences work independently.

The client starts on the configured HTTPS base and ignores debug endpoint
settings. Each confirmed account has separate search and product history.
An offline cart does not unlock that history. The previous device-wide
history has no reliable owner and is discarded on first access after upgrade.
Settings lets the current user clear both lists or disable search retention.

Run `flutter analyze` and `flutter test` from this folder. The endpoint,
session and discovery tests cover the fixed release URL, account changes,
expiry, queued writes and recently viewed products.

## Brand assets and typography

The supplied Darmalton wordmark and launcher artwork live under
`assets/branding/`. The app uses the bundled Vazirmatn 33.003 Regular, Medium,
and Bold fonts for clear Dari text. Vazirmatn is distributed under the SIL Open
Font License 1.1; its license is preserved at `assets/fonts/OFL.txt`.

## iOS

The iOS runner is committed for source compatibility. Compilation, CocoaPods,
signing, and device testing require macOS with current Xcode.
