# Android Release

Current identity is `com.darmalton.pharmacy`, version `1.0.0`, versionCode `1`.
Increase versionCode for every Play upload; use semantic versionName changes for
user-visible releases.

## Public API compatibility

The Android bundle targets `https://api.darmalton.com/api/v1`. On December 11,
2026 the host passed its health check and listed 56 catalogue packs. It returned
zero packs with both a price and available stock. The native Google challenge,
profile photo, account action and Android association URLs returned HTTP 404.
Release acceptance requires the updated API and migrations, matching production
OAuth clients, Android association and catalogue stock and pricing for an active
fulfilment branch. Verify add-to-cart, quote and receipt through the signed app
against that endpoint after rollout.

## Signing

Create the production keystore offline with `keytool`, store it outside the
repository, back it up securely, and restrict access. Create the ignored
`mobile/android/key.properties` containing only:

```properties
storeFile=C:\\secure-path\\darmalton-upload.jks
storePassword=REPLACE
keyAlias=upload
keyPassword=REPLACE
```

The Gradle build uses this release configuration only when the file exists.
`key.properties`, `*.jks` and `*.keystore` are Git-ignored. Never reuse debug
signing for production.

Build the Play bundle with the final HTTPS API and optional Google web client:

```powershell
flutter build appbundle --release `
  --dart-define=API_BASE_URL=https://api.example.com/api/v1 `
  --dart-define=GOOGLE_CLIENT_ID=<web-client-id>.apps.googleusercontent.com
```

Before upload, inspect signing certificates with `keytool -list -v`, install a
signed release APK on a non-development device, and repeat the final acceptance
checklist. Configure Play App Signing and retain the upload-key recovery data.

## Google and Play disclosures

Google Cloud requires an Android OAuth client for package
`com.darmalton.pharmacy` with the signing certificate's SHA-1, plus the Web
OAuth client ID used as the backend token audience. For Google Play installs,
register the Play App Signing certificate. Use its SHA-256 for Android App Links.
The current ID-token flow requires no client secret or redirect URI; the web
client needs the final HTTPS website origin for Google Identity Services.

The privacy policy and Play Data Safety form must accurately disclose account
data, orders, delivery addresses, optional location use, prescription/photo/file
uploads, medical allergies/notes, diagnostics, retention/deletion and TLS in
transit. Camera and location are runtime permissions used only for explicit
prescription capture and address selection. Publish a stable HTTPS privacy URL
before Play submission.

Play Console configuration, live OAuth credentials and the public API rollout
remain part of release acceptance.

## December 11 Android build

The [signed Android App Bundle](../tmp/darmalton-live-release/Darmalton-Android.aab)
uses `com.darmalton.pharmacy`, version code 2, and the public Darmalton API.
It includes ARM64, ARMv7 and x86-64 code. The upload-key signature verified
and the SHA-256 is `6dcd2ea8d42e87bdfb6b82d3c823d404b5f67a53ee11eaa636df3b07dc3a838a`.
The [direct-install APK](../tmp/darmalton-live-release/Darmalton-Android.apk)
uses the same certificate and Google Web client audience.

The backend image `darmalton-backend-production:888a5ce` is live. The rollout
retained PostgreSQL and both media volumes. Account, order, medicine, and
inventory batch counts matched across the migrations. [Public API verification](../tmp/darmalton-live-release/public-verification.json)
records successful Google challenge and private photo upload, as well as zero
priced, in-stock packs among the 56 live catalogue records.
The live Android build also uploaded the verification image through the Pixel
photo picker and displayed it after a cold launch. The verification session
was signed out after the check. [Pixel photo evidence](../tmp/darmalton-live-release/Pixel-live-profile-photo.png)

The Pixel completed Google credential selection and reached Django. The staff
account and inactive account were refused by the customer auth policy. A full
customer sign-in and public OAuth audience still need acceptance. Google could
not find an account for the requested business address `hello@naqsh.dev`, so
it cannot appear in the support address choices. The Android OAuth and App Links entries currently use
the direct-install signing certificate. Add the Play distribution certificate
after establishing Play Console access.

Registration keeps the website’s existing password signup behavior while SMTP
is unconfigured. Email verification, recovery and address-change messages
require live SMTP before release acceptance.
