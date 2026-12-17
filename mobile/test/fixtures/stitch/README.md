# Stitch visual review fixtures

The screenshot harness substitutes synthetic Dari customer, catalogue, address, order, notification and account records through Riverpod. Requests go to an in-memory fixture client. Review-only photos use the reserved `stitch-fixture.invalid` hostname and a fixture cache. Production catalogue images still come from the exact pack returned by the API.

Replace a review product photo by swapping the matching WebP filename in `photos/`. The synthetic catalogue is in `review_data.dart`. The Flutter asset bundle has no dependency on these files.

Sixteen catalogue images came from a generated 4 × 4 contact sheet. The prompt requested centered, realistic pharmacy ecommerce photography with warm neutral backgrounds and separate compositions for cartons, bottles, toiletries, meters, a cuff, a pouch and oral care products. Each photograph was extracted as an individual tile. The two paracetamol detail compositions came from the separately generated, existing Darmalton review assets. The image-only crop named `prescription-reference.webp` is from the supplied prescription detail board and uses synthetic content shown in the design reference.
