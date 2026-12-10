# Flutter verification

On 11 December 2026, the complete customer Flutter test suite ran in the Windows workspace with these commands from the mobile directory. The Android emulator was the only device used during this review.

| Command | Result | Elapsed | Local transcript SHA-256 |
| --- | --- | --- | --- |
| `flutter test --no-pub --reporter expanded --concurrency=2` | 672 passed, no failures | 2 min 21 s | `7da60767888ba2f2ee501fcd59f5ae51a67ae62c931f58c70144f0ca17dec590` |
| `flutter analyze --no-pub` | No issues found | 59.8 s | `88ef7d1f6bdf50f2f7ccbaa45afd9a2a2f47e64f242f2f229cf72111dbef26fc` |

The commands ran sequentially to limit memory use. The tests include form and navigation state, session boundaries, private record ownership, product selection, prescription requirements, checkout, orders, localization and enlarged type. Native release signing, hosted email delivery and external identity-provider provisioning require separate checks.

The live language-switch regression failed before the fix and passed afterward. The [English Home](emulator/en-home-430.png) and [Dari Home](emulator/fa-home-430.png) were captured on the same 430 dp Android emulator after changing the language without navigating away. The translated hero, department names and navigation labels are visible in both captures.
