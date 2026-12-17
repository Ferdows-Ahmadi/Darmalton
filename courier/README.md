# Darmalton Courier

Dedicated Flutter Android client for authorized couriers. The Django API owns every assignment, payment and remittance. See [Courier operations](../docs/operational/COURIER.md) for configuration, signing and acceptance steps.

## Access and connection

Use **Activate or recover access** with a manager-issued one-use invitation.
Return to Courier after setting up your password and authenticator. **Check
connection** sends an anonymous GET to `/api/v1/health/`. It never submits
the sign-in fields. Language and appearance remain on the phone after logout.

After sign-in, Android Keystore protects a device-specific refresh token.
Passwords, MFA codes and access tokens never go to persistent storage.
Reopening Courier after closing it or restarting the phone verifies the
session and reloads your assignments online. Choose Retry after an outage.
If access expires or is revoked, sign in again with your second factor.
Use Sign out before handing over a phone.

Android Back returns to Deliveries and shows a prompt. Press Back again
within two seconds to close. At Deliveries or sign-in, the first press
shows the same prompt. Closing the screen does not sign out.

## Assignments and interruptions

- Decline an assignment before accepting it and give dispatch a reason.
  The delivery event endpoint accepts `DECLINE` with a unique reference and
  reason. Django returns `DECLINED`, hides the destination and retains the
  original order for reassignment. A customer refusal is a separate event.
- The app refreshes assignments while open. Allow notifications for device
  alerts. The profile lists recent dispatch and finance decisions from
  `GET /api/v1/operations/deliveries/updates/`, limited to the current courier.
- An interrupted update uses an Android Keystore protected record for this
  courier, branch and API. Once the session is verified, if the server record
  still matches, verify the delivery and cash before choosing Retry. The app
  reuses the original reference. A newer server state blocks replay. Never
  collect cash again because a receipt was lost.
- Recovery does not restart location sharing.
  Resume sharing explicitly for an authorized active trip.

Run `flutter analyze` and `flutter test` from this directory. Use the
original courier signing identity and an HTTPS production API for release
APKs and app bundles.
