# Products, stock and public content

## Product desk

Open `/staff/medicines` to search by product name, SKU, barcode, manufacturer, strength or category. A new entry only needs a name. Save it once, then reopen it to add details, translations, a photograph and a price per selling unit. A private draft cannot be dispensed. An administrator who lacks a pharmacy assignment can enter details for later review.

The **Supplier review** filter shows unarchived proposals from supplier files which are pending, unlinked or linked to a draft. Open the product to compare the original supplier statement, discrepancy flags and photographs. For a new or ambiguous pack, record how you resolved its identity. A pharmacist with authority for the affected branches can confirm the actual product, its prescription classification and the evidence for that decision. When a different editor has changed the listed pack, compare both versions before using **Use current listing**. That option replaces proposed details and photos with the latest listed ones and keeps the decision history.

The same list in `/staff/inventory` shows quantities and expiry dates for the selected branch. Expand a row to inspect batch availability, reservations, purchase cost, expiry and holds. **Awaiting verification** refers to stock. Use the receipt link to complete missing purchase details. A held receipt is included in the physical count once and excluded from availability. Use the stock adjustment form for an actual count or a documented batch decision. Archived products remain in history. Restoring one reopens it for review. Product approval, stock eligibility and a sale are separate decisions.

Use **Export Excel** to download the current selection. Edit the Products sheet and leave the code and revision blank on new rows. The Inventory sheet is informational. Upload the workbook, inspect the proposed count, then submit the same file. Workbook updates stay private until reviewed. Do not manually change existing codes or revisions. After a connection failure, check the list or purchase history before repeating a request.

### API

- `GET /api/v1/staff/products/` returns `count` and `results`. Query fields include `search`, `category`, `branch`, `page`, `limit` (up to 100), `expiry` and `filter`. Filters are `available`, `out`, `low`, `expiring`, `expired`, `pending`, `quarantine`, `review`, `incomplete` and `inactive`. Use `choices=1` for permitted branches and reference fields, `export=xlsx` for a workbook and `photo=<reference>` for an authenticated picture.
- `GET /api/v1/staff/products/<uuid>/` includes editable fields, a signature, source evidence when available, decisions and authorized stock history. The identifier is the proposal UUID before linking and the medicine UUID thereafter. The previous proposal UUID also resolves to the linked row.
- `POST` to the collection creates an entry. Send a fresh UUID `key` per new entry, keeping that key for a retry. Send `fields` including `brand_name`. An initial receipt additionally needs a complete pack, unit, purchase cost, quantity and an unambiguous assigned branch. Use `batch_number` and `expiry_date` when known. An explicit clinical verification uses `verify`, `classification` and `evidence`. For pictures, send multipart `payload` containing the JSON and repeated `photo` fields.
- `POST` to a detail endpoint requires the latest `signature`. Actions include `save`, `archive`, `restore`, `refresh` and `stock`. Stock adjustments require the authorized batch, operation and notes. A count also needs the physical quantity and current reserved quantity.
- Workbook upload uses multipart `action=excel` and `file`. Preview rolls back all changes. Applying the same file requires the returned `digest`, and existing row revisions are checked again.

## Content management

Open `/staff/cms`. A Content manager signs in with staff MFA and can work in the five content tools without stock, medical record or finance access. A pharmacist or holder of a recorded clinical grant must review health articles before publication.

1. **Banners & Images** supports a primary image and an optional mobile crop. Upload a JPEG, PNG or WebP of 128–6000 pixels per side and up to 5 MB. Choose the website, app or both for the main home banner. The second home banner and shop banner are website placements. Preview both sizes. To replace a photograph, open Edit and select the new file.
2. **Announcements** can appear globally, on Home or at checkout. Enter a destination and matching link label together, or omit both.
3. **Pages** uses the website addresses `about`, `contact`, `privacy`, `terms` and `delivery-policy`. Other addresses appear under `/pages/<slug>`. Existing static policy pages are the fallback when a managed version is unavailable.
4. **Health Articles** supports translated text, cover photos and a source. Editing the content of a published article returns it to draft. A clinician must check the latest translations, source and article before publishing it again.
5. **Featured Medicines** selects an exact public product. Its existing prescription, stock, pricing and sale rules continue to apply. The storefront can omit ineligible products and repeated families. The first selected pack in a family takes precedence.

Save a new draft first. Preview it and select Publish to choose a start and optional end in the displayed time zone. A lower display order appears first. Disable temporarily hides an item and keeps its publication schedule. Unpublish returns it to draft. Archive removes it from display and keeps its record.

### API

- The five collections live under `/api/v1/cms/` with names `banners`, `announcements`, `pages`, `health-articles` and `featured-medicines`. Use anonymous requests for public rendering. Staff can also see private drafts. Public images use guarded endpoints with a revision parameter.
- Banners accept `audience` values `WEB`, `APP` or `BOTH`. Public lists accept `channel=web` or `channel=app`. Older callers that omit the channel receive all visible banners. Existing records default to both channels. Pashto translations use the suffix `_pashto`.
- Save with POST or PATCH. POST to the detail actions `publish/`, `unpublish/` or `archive/`. Publish accepts `publish_from` and `publish_until`. For a health article, send `reviewed_version` equal to the reviewed record's `updated_at`. The server locks the record and rejects a changed version. PATCH `is_active` for temporary visibility changes.

## Local verification

Use the existing backend environment to run `pytest tests/test_unified_products.py tests/test_working_catalogue.py tests/test_cms.py` from `backend`. The browser checks require an isolated local PostgreSQL database named `unify18`, migrated QA servers at loopback ports 8186 and 3186, and a Playwright interpreter with Edge. Set `QA_DJANGO_PYTHON` to the backend interpreter, and use the same isolated database, media and private key settings for the browser fixtures and server. Optionally set `QA_CAPTURES` to a private output directory. Run `backend/tests/browser/verify_unified_products.py` and `backend/tests/browser/verify_unified_content.py`. These checks create synthetic users and records. Never run them against a production instance.
