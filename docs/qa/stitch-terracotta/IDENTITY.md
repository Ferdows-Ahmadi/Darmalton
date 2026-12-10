# Account verification and recovery

## API contract

| POST path below `/api/v1/auth/` | Request | Result |
| --- | --- | --- |
| `register/` | Customer email and password, optional name/contact/language | 201 with `verification_required: true` and the new user record. No credentials until the mailbox owner verifies. A service outage rolls back registration. |
| `login/` | Email and password | Existing session response for an active eligible account. Correct credentials for a pending account receive 403 `email_verification_required`. |
| `email/request/` | `mode` of `verify` or `reset` and `email` | 202 for eligible and unregistered addresses. When configured, only eligible users receive mail. |
| `email/confirm/` | Exact `mode`, link `token`, and `new_password` for reset | 204 on success, 400 `invalid_email_link` for expired, consumed, changed-account or wrong-purpose tokens. |
| `me/change-email/` | Current password and new email | 202. Check the new mailbox to complete the change. Social-account users may set their first password through verified mailbox recovery. |
| `me/request-deletion/` | Account email in `confirmation` and current password for password accounts | 202. Deactivates the account and records a reviewable request in Django admin. Orders are retained. Human review of deletion and retention obligations remains necessary. |
| `logout/` | Authenticated access token and the session refresh token | 204. Only the calling account’s refresh token can be revoked. An offline client clears local tokens and private caches. A server-side token that could not be revoked expires normally. |

The API uses random 256-bit single-use secrets. Only a digest is stored. New links invalidate older links for the same purpose. Confirmation locks the account and link and checks expiry, purpose and the account’s current identifier and password state. Mailbox requests and confirmation are rate-limited. Real addresses and secrets are never shown in sample data. The reset endpoint applies Django password validators and revokes old access and refresh sessions.

Migration `accounts/0009_account_email_actions.py` adds email status fields and two tables. Existing accounts and password hashes are preserved. Their existing addresses are not retroactively marked verified. Existing sessions issued before the password-revocation claim was enabled must authenticate again. Tenant inventory, order history and medical attachments are untouched.

## Configuration and capabilities

- Supply a private SMTP host, port, TLS parameters, credentials as needed and approved FROM address through the `DJANGO_EMAIL_*` and `DJANGO_DEFAULT_FROM_EMAIL` environment variables. The backend returns 503 `account_email_unavailable` for unconfigured transport. No user is signed in as a fallback.
- Set `DARMALTON_ACCOUNT_LINK_URL` to the trusted HTTPS API origin with the exact path `/account/action`. The production Compose file builds this value from `DARMALTON_API_HOST`. Local QA can use HTTP on localhost or 127.0.0.1, a file mailbox outside the repository, and `django.core.mail.backends.filebased.EmailBackend`. Never use a console mail backend for account links.
- Set `DARMALTON_ACCOUNT_LOGIN_URL` to the customer website HTTPS login URL to include a direct sign-in link in the browser fallback.
- Configure Android builds with `DARMALTON_ACCOUNT_LINK_HOST` or Gradle property `darmaltonAccountLinkHost`. The API serves `/.well-known/assetlinks.json` from the comma-separated `DARMALTON_ANDROID_LINK_FINGERPRINTS` of the matching signed APK. Production package defaults to `com.darmalton.pharmacy`. Debug verification requires the debug certificate and `DARMALTON_ANDROID_LINK_PACKAGE=com.darmalton.pharmacy.dev` on a dedicated test host.
- Set the Xcode build setting `DARMALTON_ACCOUNT_LINK_HOST`, enable Associated Domains on the Apple App ID and include it in the signing profile. Set `DARMALTON_APPLE_LINK_APP_ID` to the signed application identifier. The API serves `/.well-known/apple-app-site-association`. Association files contain no private keys.
- Missing native association falls back to a localised Django confirmation page with no third-party scripts. A GET or email scanner cannot change account state. The secret stays in the fragment, is cleared from browser history and posted only after customer action. Production mail delivery, native domain associations and live Google identity exchange still require operator provisioning and end-to-end acceptance.
- New mobile screens use Dari RTL and English LTR. These are the two supported locales of the pre-existing mobile client. Web customer notices retain its three languages.

## Verification

`backend/tests/test_email_actions.py` covers signup withholding tokens, account state and role preservation, failure rollback, recovery enumeration, expired/single-use links, email change, deletion request and token revocation. `mobile/test/auth_v2_test.dart`, `guest_first_test.dart`, `auth_session_v2_test.dart` and `auth_navigation_client_v2_test.dart` exercise native forms, contextual login, persisted onboarding, localization, in-flight operation cancellation and Google failure states. `scripts/verify_account_web.py` starts a temporary local database, private file mailbox, Next and Django processes and an isolated browser context for the web signup/confirmation/sign-in journey. No live credentials are used.

Local verification on 11 December 2026 included the following runs. These focused suites overlap.

| Check | Observed result |
| --- | --- |
| Django identity, security and Google contracts | 64 tests passed, including unusable legacy JWTs, owner-scoped logout and revocation after password reset. |
| Local Edge browser through Next and Django | Registration returned 201 without tokens. Explicit email confirmation returned 204, then login returned 200 and set an HTTP-only session cookie. |
| Flutter Home, auth and navigation selection | 117 tests passed, including RTL, large type, guest context and interrupted authentication. |
| Flutter Google, Home and product detail regression selection | 23 tests passed, including safe scrolling under resized system insets and localized Rx badges. |
| Flutter email navigation, recovery, invalid links and RTL | 7 tests passed. Moving directly from recovery to pending verification clears the previous form and mailbox. |
