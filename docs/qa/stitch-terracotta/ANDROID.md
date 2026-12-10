# Android delivery verification

Both Gradle builds completed on 11 December 2026. Each file in `tmp/stitch-delivery/` has the same SHA-256 digest as its final Gradle output. Verification was performed directly on those delivery copies without installing an app or contacting a device.

| Delivery file | Application ID | Version | Bytes | File SHA-256 |
| --- | --- | --- | ---: | --- |
| `Darmalton-emulator.apk` | `com.darmalton.pharmacy.review` | 1.0.0 (1) | 65,345,106 | `db0a87701e893b9b5473f23f2f2704ee7b5adfe08aa0b05e0b7f2eb4ba61e2b0` |
| `Darmalton-release.aab` | `com.darmalton.pharmacy` | 1.0.0 (1) | 63,899,846 | `cc0294c3e0eb6b2235e99a68f3a1aff3991adf0249094d7c66ba5abadd48c33d` |

## Signatures and packages

- Android SDK Build Tools 36.0.0 `apksigner verify` validated the APK v2 signature and reported one signer. The review APK uses the workstation debug signing configuration and an optimized release build. The packaged manifest does not enable debugging. Its public signer certificate SHA-256 fingerprint is `bbad819a837834f18be56ce238438cba7dd7b88722bfa7b3fa5cd5c43ac7042f`.
- JDK 21 `jarsigner -verify` verified the AAB. Its signed JAR manifest contains a SHA-256 digest for every one of the **457** content files. Its public signer certificate SHA-256 fingerprint is `0a3c2dc9018997221a1e22f8659949fa393ddf13747f7e87d4eba0c54cac458b`. The separate review and release signer configurations are intentional. A match to a Google Play upload key or Play App Signing enrollment has not been verified.
- The AAB base manifest confirms the production application ID and version, with debugging disabled and no cleartext opt-in. Both archives include compiled Flutter application libraries for `armeabi-v7a`, `arm64-v8a` and `x86_64`.

## Assets and archive contents

The published verifier found exactly **24 customer assets** under Flutter's application asset directory in each archive. The 20 Stitch WebP images, Google sign-in mark and three Vazirmatn font weights all match their source files byte for byte. The APK's 442 and AAB's 460 ZIP entries passed CRC verification. The archive checks found no development kernel, journey fixture, signing keystore, `key.properties` or SQLite database file of the checked types. See [asset origins and substitutions](ASSETS.md).

## API configuration and publication

**The AAB cannot serve live customers.** The actual bundle build received `API_BASE_URL=https://api-not-configured.invalid/api/v1`. The `.invalid` address is deliberately unusable. Supply the real HTTPS API origin, configure the associated account-link domain and identity services, rebuild, then repeat release verification before any publication. No store upload or backend deployment was performed by this verification.

The review APK is configured for the isolated emulator API at `http://127.0.0.1:8000/api/v1`. Its intended local connectivity setup is described in the [review guide](REVIEW.md).

## Reproduce the recorded checks

From the repository root, run `python scripts/verify_stitch_android.py` with both delivery files present. The script verifies APK and AAB signatures, checks the APK identity, compares the packaged Flutter assets against source and writes the file digests and byte counts to `tmp/stitch-delivery/android-manifest.json`. This review also inspected the AAB protobuf manifest, signer fingerprints, ABI entries, ZIP integrity, signed AAB entry coverage and digests of the original Gradle outputs.
