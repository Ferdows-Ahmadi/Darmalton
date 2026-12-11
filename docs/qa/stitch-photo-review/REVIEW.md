# Darmalton photography review

The local checkpoint `backup/before-stitch-photo-review` points to `2c43f76`. The supplied Signature Terracotta V3 homepage board remains the photographic reference. The hosted originals were unavailable because the exported URLs required Google sign-in. The earlier reconstruction preserved the supplied wordmark and the eight available category crops. This pass retained those assets and the three-slide carousel, and created new family-care and pharmacy photography where a closer composition was possible.

## Catalogue coverage

| Scope | Count | Result |
| --- | ---: | --- |
| Review inventory | 183 | Unique temporary WebP files, 978,622 bytes in total |
| Active records | 76 | 56 public listings and 20 existing hidden demo records |
| Draft or inactive records | 107 | 100 drafts and 7 inactive records stayed outside the customer catalogue |
| Customer-facing coverage | 56 | All 56 listing, exact-SKU search, and detail results delivered their assigned photo. Each asset returned HTTP 200 and matched its manifest checksum. |
| Category coverage | 16 | The catalogue category queries returned 54 distinct entries, all with photos. |
| Existing photo references | 7 | The inactive rows pointed at legacy files absent from the isolated review storage. No verified file was replaced. |

The 183 images are optimized 308 × 308 pixels. The [SKU manifest](../../../design/stitch-review-product-photos/manifest.json) binds each image to stored pack identity and records its origin. [ImageGen prompts](generation-prompts.md) record the photographic directions and source sheets. The attached [samples](../../../tmp/stitch-photo-review/product-photography-samples.webp) include device, first-aid, hygiene and baby-care examples that had no corresponding sellable SKU in the review database.

Only the isolated review API projects these photos. A verified manufacturer or supplier image, or a photo uploaded through the existing staff management flow in the review environment, takes precedence. The public production URL configuration exposes no route for the temporary images. Existing inventory visibility, dispensing status, curated-photo eligibility, prices and stock were preserved. The Pixel launcher identifies the installation as **Darmalton Review**. There are no per-product badges.

## Visual verification

- [Supplied Stitch homepage](../stitch-terracotta/reference/v3_homepage_final.webp), [previous Pixel homepage](../../../tmp/stitch-photo-review/pixel-before-full/full-home.png), [updated Pixel homepage](../../../tmp/stitch-photo-review/pixel-final-home/full-home.png), and [side-by-side comparison](../../../tmp/stitch-photo-review/stitch-photo-comparison.webp).
- The updated full-home image uses three overlapping Pixel screenshots plus an end-of-scroll check. The 1,179 px and 621 px joins had mean luminance error of 0.126 and 0.065 on a 0–255 scale. [Capture script](../../../scripts/capture_stitch_home_scroll.py) · [Alignment data](../../../tmp/stitch-photo-review/pixel-final-home/alignment.json).
- The updated photographs replaced generic dosage-form drawings across the live catalogue. The family crop keeps the carton and pumps prominent in the existing narrow tile. The live app uses actual review assortment and conditional sections. The original board uses sample products and the previous Pixel capture starts on a different carousel slide.
- The 390 × 884 Flutter fixture golden is a pixel-identical match to the checkpoint. In the 390 × 1800 fixture, all changed pixels fall within the family photograph’s 151 × 112 rectangle. The matched geometry check uses the same fixture content before and after.
- The Pixel review exercised Home, categories, exact-SKU search and the selected product detail. The detail continued to block purchase for the unverified pack. [Device evidence](../../../tmp/stitch-photo-review/pixel-catalogue-proof.webp) · [API audit](../../../tmp/stitch-photo-review/api-coverage.json).

## Build and validation

- Flutter analysis passed. All 674 Flutter tests passed, including both homepage goldens.
- Django checks and migration consistency passed. The SQLite backend suite passed 362 tests, including the three review photo tests. Four PostgreSQL row-lock tests were skipped. [Test log](../../../tmp/stitch-photo-review/backend-final-suite.log).
- The [Android APK](../../../tmp/stitch-photo-review/Darmalton-Stitch-photography-review.apk) installed in place on the Pixel 10. Android retained the package, signing certificate, app ID, first-install time and app data directories. [Installation evidence](../../../tmp/stitch-photo-review/install-final.log).
- The app still uses `127.0.0.1:8000/api/v1` on the phone. USB forwards to the updated workstation review API at port 8152, serving the existing isolated SQLite catalogue. No records were edited to attach the images.
