# Storefront sources and attribution

## Persian Shop

The customer storefront adapts [Hesam Peyvandi’s Persian Shop](https://github.com/HesamPeyvandi/Persian-Shop/tree/a87d76ba91dbe4a9571fdc48ca9d47e385d98aa3) at `a87d76ba91dbe4a9571fdc48ca9d47e385d98aa3`. Copyright (c) 2026 Hesam Peyvandi. The [original MIT notice](https://github.com/HesamPeyvandi/Persian-Shop/blob/a87d76ba91dbe4a9571fdc48ca9d47e385d98aa3/LICENSE) is included in [public/licenses/persian-shop.txt](public/licenses/persian-shop.txt) and served in the runtime image at `/licenses/persian-shop.txt`.

| Upstream | Darmalton adaptation |
| --- | --- |
| `components/layout`, `app/page.tsx`, `features/home` | Header, drawer, account menu, AppChrome footer, RTL hero, category tiles, product shelves and information sections |
| `app/products` and `components/product` | Catalogue, sorting, filters, responsive grids, MedicineCard, MedicineQuantity, product details and favorites |
| Login, register, account, cart and checkout pages | Customer forms, order cards, address and summary layouts integrated with Django sessions, exact packs, server totals and prescription safeguards |

Darmalton supplies the App Router, typed data, customer services, translations, brand, Estedad typography and Signature Terracotta theme. No Persian Shop account simulator, Iranian addresses, sample merchandise, ratings or currency calculations are used. The anonymous retail catalogue remains under Django control. The hero is newly created decorative art. It does not identify a stock item.

## NextMerce

The overlapping phone composition was reviewed against the [demo](https://demo.nextmerce.com/) and [NextMerce repository](https://github.com/NextMerce/nextjs-ecommerce-template/tree/7d3a33aaca1f39b9b921871cccd68e04fe97ec04). The inspected revision had no root license file granting reuse of that particular demo section and assets. The [download page](https://nextmerce.com/download) and [license page](https://nextmerce.com/license) did not establish permission for those specific files. No NextMerce code, device images, badges, promotional text or other assets are distributed.

`components/home/AppPromotion.tsx` and the phone frames in `app/ps-home.css` are independent implementations. The two WebP previews derive from Darmalton's own Flutter captures `v3_homepage_final.png` and `v3_prescription_final.png`. The wordmark is the approved mobile asset. These are previews only. No store destinations, customer reviews, binary downloads or fabricated usage numbers are supplied.
