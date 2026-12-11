# Darmalton Stitch visual correction

Checkpoint `12dfbc9` preserves the starting checkout. The visual correction commit is `{{FINAL_COMMIT}}` in the delivered archive.

Open `index.html` for the comparisons and `coverage.csv` for a row per Stitch reference. The comparison page contains the photographic board, full Flutter capture, matched 390 × 884 viewports, overlays, and supplementary app states. The three original Stitch exports and 11 overall boards are included.

## Corrections

- The homepage keeps its editorial composition, section order, and storefront routes. The wordmark keeps its intended width during decoding and the express delivery shortcut uses the reference wording. The review home uses distinct photographs and prices on product shelves so the surrounding layout can be compared with populated content.
- The catalogue and favorites align their image stage corners, photo insets, add controls and price emphasis. The favorites banner has the reference selection control, and the catalogue explicitly presents more products beyond the initial page. Pack metadata remains visible.
- Search presents a bordered search field, white recent-search rows, horizontal chips and separately captured sorting and filter sheets. Recent history follows the account preference. Catalogue navigation remains visible in the directory.
- The product detail uses the reference title scale and availability chips, with matched gallery controls and the quantity and purchase dock. Its image appears without a placeholder cross-fade. The prescription action remains connected to the existing upload workflow.
- The cart aligns the summary spacing and the full-width pill button. In checkout the delivery options render as equal-width cards and show the current fee from the accepted quote. A fixture exercises the actual approved-Rx branch at the AFN 885 total. Additional controls for editing the cart and viewing Rx status remain available.
- Profile editing uses the reference heading, smaller field icons, a paired name row and concentric avatar borders. Delivery addresses use leading locality details, smaller type and a default badge. The edit and delete buttons group at the top on wider viewports and stack at narrow widths.
- Notification timestamps appear under their messages, with an independent unread marker. The authentication header uses the reference wordmark and back-control sizes. Filled forms and authentication errors were captured with isolated credentials.
- Short support conversations align at the top with narrower bubbles, timestamps and the privacy note. The refund screen previews the ordered product and opens the existing owner-scoped prescription viewer when the order has an attachment. Both viewer states have separate captures.

## Verification method

The Flutter harness renders the actual screens in Dari at 390 × 884 logical pixels and a device pixel ratio of 1. All primary Flutter captures were generated in the current run. Each scrollable frame includes its complete scroll range, with fixed headers and action docks shown once on the stitched image. The separate empty, loading, offline, sheet, expanded and error captures use the same viewport. Side-by-side views keep each full image at its original aspect ratio.

Pixel differences use the registered source HTML viewport and Flutter viewport. The metrics count color differences across the first viewport, including the effects of native text rasterization, photograph substitution and element placement. The photographic board remains the visual authority where HTML images are unavailable. There is no pixel-error threshold for approval.

## Remaining visual differences

- Catalogue and related product photos are temporary substitutes, and editorial framing in onboarding, support and the prescription flow uses the available Darmalton photography. Some Stitch export HTML renders with missing hosted images. View the photographic boards for those areas.
- Real catalogue cards expose exact-pack metadata, home content follows the storefront feed, and checkout exposes server-backed delivery and availability information. Native focus, accessible hit areas, supported payment options, safe areas and text scaling can change wraps and spacing.
- The order timeline, receipt format, account groups, prescription intake and support screens retain workflow controls for actual app states. In particular the live cart calculates its delivery fee in checkout, so the cart does not present the example fee as a current quote. The completed refund shows the reason returned by the service. The prescription history screen lists events for the opened item.
- The system and authentication boards combine independent outcomes on one canvas. The app renders individual empty, loading, offline, camera-denied, invalid-credential, invalid-email, unverified-email, Google cancellation and password mismatch views. The coverage matrix lists the extracted application states included here. The reference maintenance and some account-transition examples have no standalone capture in the archive.
- These differences remain visible in the comparisons. Pixel-for-pixel equivalence is open.

## Regression and device evidence

See the `verification/` logs for Flutter analysis, the regression suite, the two capture runs, the signed Android build and the in-place Pixel update. Data used for the screenshot runs stayed isolated. Google sign-in and photo upload code and configuration were preserved. This run did not repeat external sign-in, avatar changes, live checkouts, or other writes to production.

The Pixel package check records the signed APK digest, installation version and preserved package identity. The Flutter images are deterministic widget captures from the same Dart source as the signed build. Device font rasterization and Android system insets are outside the paired viewport evidence.
