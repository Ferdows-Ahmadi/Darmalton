# Darmalton Courier

Dedicated Flutter Android client for authorized couriers. The Django API owns every assignment, payment and remittance. See [Courier operations](../docs/operational/COURIER.md) for configuration, signing and acceptance steps.

## Access and connection

Use **Activate or recover access** with a manager-issued one-use invitation.
Return to Courier after setting up your password and authenticator. **Check
connection** sends an anonymous GET to `/api/v1/health/`. It never submits
the sign-in fields. Language and appearance remain on the phone after logout.

## Assignments and interruptions

- Decline an assignment before accepting it and give dispatch a reason.
  The delivery event endpoint accepts `DECLINE` with a unique reference and
  reason. Django returns `DECLINED`, hides the destination and retains the
  original order for reassignment. A customer refusal is a separate event.
- The app refreshes assignments while open. Allow notifications for device
  alerts. The profile lists recent dispatch and finance decisions from
  `GET /api/v1/operations/deliveries/updates/`, limited to the current courier.
- An interrupted update uses an Android Keystore protected record for this
  courier, branch and API. Sign in again after a restart. If the server record
  still matches, verify the delivery and cash before choosing Retry. The app
  reuses the original reference. A newer server state blocks replay. Never
  collect cash again because a receipt was lost.
- Sessions remain in memory. Recovery does not restart location sharing.
  Resume sharing explicitly for an authorized active trip.

Run `flutter analyze` and `flutter test` from this directory. Use the
original courier signing identity and an HTTPS production API for release
APKs and app bundles.
