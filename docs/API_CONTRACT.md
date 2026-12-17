# API Contract

The integrated candidate adds [pharmacy workflows](operational/PHARMACY.md),
[delivery custody, location and personal transaction history](operational/COURIER.md),
and [payment verification, finance and tracking visibility](operational/PAYMENTS.md).
Use the validated OpenAPI schema in the private candidate package for request fields.
These additions require the matching backend release. Personal deliveries and live
location responses are private and must never be cached. Cash settlement requires
an outstanding submission from the assigned courier for the full reconciled amount
and confirmation by a separate administrator with branch finance authority.
A missing acceptance or trip event on an older delivery grants no exception.

Base path: `/api/v1/`. JSON uses UUID strings, ISO-8601 timestamps, ISO dates, and
money serialized as two-decimal strings. List endpoints return
`{"count": n, "next": url|null, "previous": url|null, "results": [...]}`.

Errors use:

```json
{
  "error": {
    "code": "stable_machine_code",
    "message": "Human-readable summary",
    "fields": {"field": ["Specific validation message"]}
  }
}
```

## Authentication

| Method | Path | Request | Response |
|---|---|---|---|
| POST | `/auth/register/` | `email`, `password`, optional `first_name`, `last_name`, `phone`, `preferred_language` | Production verification returns a neutral 201 with only `verification_required: true`, including on identifier conflict. Sign in after confirmation. |
| POST | `/auth/staff/enroll/` | `email`, `password`, attended `ticket`, then repeat with six-digit `code` | First `secret`, then one-time display of `recovery_codes`. Never cache or log either response. |
| POST | `/auth/login/` | `email`, `password`, workforce `mfa_code` | `user`, `access`, `refresh` |
| POST | `/auth/google/challenge/` | Empty body | `id`, `nonce`, `expires_at` |
| POST | `/auth/google/` | Google ID `id_token`, native `challenge_id` | `user`, `access`, `refresh`, `account_created` |
| POST | `/auth/refresh/` | `refresh` | `access` and rotated `refresh` |
| GET | `/auth/me/` | bearer access token | `User` |
| GET/POST/DELETE | `/auth/me/avatar/` | Bearer access token. POST accepts multipart `image`. | GET returns a private JPEG. POST and DELETE return the updated `User`. |
| GET/PATCH/PUT | `/auth/me/medical-profile/` | `allergies[]`, `blood_group`, `chronic_conditions[]`, `emergency_phone`, `medical_notes` | Owner's optional health profile |

The optional health profile accepts an empty blood group, `unknown`, or one of
the eight ABO/Rh combinations. The emergency phone accepts an Afghan mobile
number and returns it in E.164 format. Existing profiles default to empty
values for the additional fields. A partial update preserves omitted fields.

`User`: `id`, `email`, `phone`, `first_name`, `last_name`, `role`, `preferred_language`, nullable `email_verified_at`, nullable `avatar_revision`, server-computed `can_review_prescriptions`. Language values are `fa`, `ps` and `en`. A contact number does not demonstrate possession. Profile PATCH/PUT permits names, phone and language only. A conflicting authority change requires a fresh authenticated request.

Portal roles include `COURIER`. Staff identity, invitations, revocation and supervised reset are covered in [security operations](remediation/SECURITY_WORK.md). Administrative privileges alone cannot grant clinical authority or reset protected accounts. `POST /auth/staff/retention/` takes `kind` (prescription or message), `resource_id` and `action` (hold, release, approve or remove). Access, elapsed policy, legal holds and review are checked server-side.

The avatar belongs to the authenticated user. Uploads accept a still JPEG,
PNG or WebP up to 8 MB and 32 megapixels. The server removes image metadata,
resizes the photo to fit within 512 × 512 pixels, and changes `avatar_revision`
when a photo is replaced. Retrieving an absent photo returns HTTP 404.

`/auth/google/` verifies the Google signature, configured audience, issuer,
expiry, stable `sub`, and verified email server-side. A stored social identity
is keyed by provider and subject. A new verified identity creates a customer
with an unusable local password. Only active customer accounts are eligible.
Matching an existing email never links accounts automatically: an unlinked
identity returns HTTP 409 `google_link_required`, requiring the existing sign-in
method. Returning linked identities do not overwrite customer-edited profiles.

Android requests obtain a five-minute challenge and pass its nonce to Google's
native identity flow. The verified token's signed nonce must match the stored
nonce hash; successful exchange consumes the challenge atomically. A nonce-bound
token cannot omit `challenge_id`. Existing website exchanges with verified,
nonce-free Google ID tokens remain compatible. `GOOGLE_CLIENT_ID` configures the
expected Web/server audience; FCM credentials and Firebase ID tokens are not part
of this authentication contract.

Sign-in supports email/password and verified Google identity. Phone is an optional contact field.
New password accounts require email confirmation. Registration returns no session until the user
subsequently signs in. Existing password accounts can still sign in. An eligible account may
request a recovery or verification link at `POST /auth/email/request/`; `POST /auth/email/confirm/`
consumes it. Mail configuration is required, with HTTP 503 on delivery failure. Password rotation
invalidates access and refresh sessions. See the [account action contract](qa/stitch-terracotta/IDENTITY.md)
for password resets, email changes, deletion requests, logout, domain association, and deployment settings.

## Catalogue

| Method | Path | Notes |
|---|---|---|
| GET | `/categories/` | Active categories |
| GET | `/categories/{id}/image/` | Public category image or safe fallback |
| GET | `/dosage-forms/` | Public read-only dosage-form lookup |
| GET | `/medicines/?search=&category=&page=&page_size=` | Active medicines, 12 per page by default. A client may request up to 60 per page. |
| GET | `/medicines/{id}/` | Medicine detail |
| GET/POST | `/staff/medicines/` | Operational medicine list/create |
| GET/PATCH/PUT | `/staff/medicines/{id}/` | Operational medicine detail/update |
| GET/POST | `/staff/categories/` | Operational category list/create |
| GET/PATCH/PUT/DELETE | `/staff/categories/{id}/` | Category update; delete only when unused |
| GET | `/staff/categories/{id}/image/` | Authenticated media for inactive records |
| GET/POST | `/staff/manufacturers/` | Operational manufacturer list/create with optional logo |
| GET/PATCH/PUT/DELETE | `/staff/manufacturers/{id}/` | Manufacturer update; delete only when unused |
| GET | `/staff/manufacturers/{id}/logo/` | Authenticated logo for inactive records |
| GET | `/staff/medicine-imports/template/` | Administrator-only two-sheet XLSX template |
| POST | `/staff/medicine-imports/preview/` | Administrator-only XLSX/CSV validation; no catalogue mutation |
| POST | `/staff/medicine-imports/{id}/confirm/` | Atomically confirm the caller's error-free preview |

Storefront listings use `family_listing=true&include_variants=false`. Each
record is the exact matching SKU with the lexically lowest SKU code in its
family. Blank family codes identify standalone SKUs. Filters apply before
selection, so an offer shows an eligible pack. Sorting orders the displayed
representatives by their own values. Counts and pagination apply to families.
Each representative retains its own strength, package, image, stock,
prescription flag and branch/channel price.

The optional `retail` object contains concise `name`, `strength` and `pack`
maps keyed by `en`, `fa` and `ps`. Its nullable `image_url` identifies the
reviewed retail visual for that pack. On detail responses,
`retail.source_detail.ingredients` preserves the original declared ingredients
when the pack has a source receipt. The source gallery remains available on
details. `dispensing_status` distinguishes `unverified`, `prescription` and
`non_prescription`. Unverified imports are ineligible for ordinary checkout
and non-prescription collections. The legacy `demo_purchase_mode` response is always null.
Simulation grants no ordering or dispensing exception.

### Account favorites

Authenticated `GET /accounts/favorites/` returns the user's exact saved pack
UUIDs in `medicine_ids`. `PATCH` at the same URL accepts disjoint `add` and
`remove` UUID lists, up to 500 entries in each. Clients send deltas on guest
merge and reconnection. Repeating a committed delta is idempotent. The reply
includes the complete current list and optionally `unavailable_ids` for
submitted additions that are no longer public. An optional `X-Favorites-Owner`
header binds an in-flight device request to its intended user. A mismatch
returns HTTP 409 before any mutation.

The optional `ids` filter accepts 1–60 comma-separated exact medicine UUIDs.
Grouped results select only among the requested active IDs. For details,
`GET /medicines/{id}/?include_variants=true` returns the requested pack and its
complete active family together, including a one-item array for a singleton.
Alternatively, filter by `family_code` alone to page through all active member
SKUs, or add `family_listing=true&include_variants=true` to return the members
in `family_variants`. Grouped requests include members by default except when
filtering by offers. Without family grouping, `offers=true` returns every
eligible SKU. Featured CMS placements expose the original `medicine_id`
and its read-only `family_code` for the storefront.

Public category, manufacturer and dosage-form responses fill blank Dari and
Pashto labels for recognized legacy catalog names. The same labels appear in
nested medicine details. Supplied translations take precedence. Staff endpoints
return the stored fields for editing.

Medicine listings accept `collection=daily-supplements`, `iron-supplements`, or
`everyday-care`. Membership uses the recorded category or shopper department.
The everyday care collection also requires a non-prescription classification.
Other filters, sorting, family grouping and pagination still apply.
Unknown collection identifiers return HTTP 400.

`Medicine`: `id`, `sku`, `brand_name`, optional `brand_name_dari`,
`generic_name`, `manufacturer{name}`, `category{id,name,name_dari,slug}`,
`dosage_form{code,name,name_dari}`, `strength`, `pack_size`, `description`,
optional `description_dari`, `prescription_required`, `image_url`, `price`,
`available_quantity`, `in_stock`. English/Latin fields remain the fallback;
clients prefer populated Dari display fields.

Public medicine responses can also include `pharmacy_in_stock`, a boolean
for owner-reported availability at the pharmacy. Treat a missing field as
false. Display it only on live reads. Never use it for online allocation,
price, checkout or clinical eligibility. The regular `in_stock` field stays
bound to eligible batches. For public browse, `in_stock=true&include_pharmacy=true`
also matches the current report for an exact, active pack without any batch
history. Any batch supersedes that report. See the [stock and photo checkpoint](remediation/PHARMACY_AVAILABILITY.md).

Bulk import accepts XLSX up to 10 MiB with exact `Medicines` and
`Stock - Batches` sheets, or UTF-8 CSV for medicines only. Formulas and files
over 5,000 data rows per sheet are rejected. Preview resolves dosage forms,
categories, active suppliers, and active storage locations; validates SKU,
barcode, dates, quantities, prices, and Yes/No fields; and persists only a
normalized preview/report, not the source file. The operator must explicitly
select `CREATE_NEW`, `UPDATE_EXISTING`, or `SKIP_EXISTING`. Confirmation is
atomic, never overwrites batch quantities, skips duplicate batches, creates new
batches pending quality inspection, and records their quantities through the
immutable purchase inventory ledger.

### Medicine images

| Method | Path | Notes |
|---|---|---|
| GET | `/medicine-images/?medicine_id={uuid}` | Staff/admin image metadata |
| POST | `/medicine-images/` | Staff/admin multipart upload |
| GET/PATCH/DELETE | `/medicine-images/{id}/` | Staff/admin management |
| GET | `/medicine-images/{id}/content/` | Anonymous cacheable image bytes |

Uploads accept actual JPEG, PNG, or WebP images up to 5 MiB and dimensions from
128 through 6000 pixels. Django inspects image content rather than trusting the
filename or MIME header. Exactly one image can be primary per medicine; deleting
it promotes the next image. Medicine responses contain ordered `images[]` and a
primary `image_url`; clients use the neutral fallback when none exists.

Category writes use the same validated JPEG/PNG/WebP limits. Category responses
include `image_url`, `display_order`, bilingual names and parent linkage.
Operational medicine/category routes require staff authentication and never
duplicate catalogue models or storage.

### Staff user administration

| Method | Path | Notes |
|---|---|---|
| GET/POST | `/auth/staff/users/` | ADMIN-only account list and staff creation |
| GET/PATCH/PUT | `/auth/staff/users/{id}/` | ADMIN-only role, password and activation maintenance |

Account deletion is intentionally unavailable. New staff accounts require a
Django-validated temporary password; password hashes are never serialized.
Administrators cannot deactivate themselves or remove their own administrator
role. Customers, ordinary staff and pharmacists receive HTTP 403.

## Content management

CMS list and detail reads are anonymous. Anonymous users and customers see only
records whose state is `PUBLISHED`, whose `is_active` flag is true, whose
`publish_from` is empty or in the past, and whose `publish_until` is empty or in
the future. Draft, archived, inactive, scheduled, expired, and featured inactive
medicines return no public metadata or image bytes. Public responses omit staff
actor email addresses and internal publication state.

Authenticated `STAFF`, `PHARMACIST`, and `ADMIN` users can list all states and
create, update, delete, publish, or archive content. `status`, publication/audit
timestamps, and creator/updater/publisher identities are server-controlled.
Customers and anonymous users cannot perform writes.

| Method | Path | Notes |
|---|---|---|
| GET/POST | `/cms/banners/` | Public visible banners; staff multipart creation and management |
| GET/PATCH/DELETE | `/cms/banners/{id}/` | UUID detail; staff writes only |
| GET | `/cms/banners/{id}/image/` | Cacheable bytes only while publicly visible or requested by staff |
| GET/POST | `/cms/announcements/` | Public visible announcements; staff management |
| GET/PATCH/DELETE | `/cms/announcements/{id}/` | UUID detail; staff writes only |
| GET/POST | `/cms/pages/` | Public visible informational pages; staff management |
| GET/PATCH/DELETE | `/cms/pages/{id}/` | UUID detail; staff writes only |
| GET | `/cms/pages/{id}/image/` | Optional page image with the same visibility guard |
| GET/POST | `/cms/health-articles/` | Public eligible articles; staff bilingual management |
| GET/PATCH/DELETE | `/cms/health-articles/{id}/` | UUID detail; staff writes only |
| GET | `/cms/health-articles/{id}/image/` | Article image with the same visibility guard |
| GET/POST | `/cms/featured-medicines/` | Scheduled placements; inactive medicines are excluded publicly |
| GET/PATCH/DELETE | `/cms/featured-medicines/{id}/` | UUID detail; staff writes only |
| POST | `/cms/{resource}/{id}/publish/` | Staff transition with optional `publish_from` and `publish_until` |
| POST | `/cms/{resource}/{id}/archive/` | Staff transition that immediately removes public visibility |

Banner placements are `HOME_HERO`, `HOME_SECONDARY`, or `CATALOGUE`;
announcement placements are `GLOBAL`, `HOME`, or `CHECKOUT`; featured-medicine
placements are `HOME_FEATURED`, `HOME_RECOMMENDED`, or `CATALOGUE_FEATURED`.
Content uses English/Latin base fields with explicit `_dari` fields. List
endpoints support search, allowlisted ordering, resource-specific placement,
level, slug, or medicine filters, and normal page-number pagination. Staff may
additionally filter by `status` and `is_active`.

CMS action links accept only an internal path beginning with one `/` or an
absolute HTTP(S) URL. Banner and page uploads accept verified JPEG, PNG, or WebP
content up to 5 MiB, between 128 and 6000 pixels per side. CMS images use private
storage and are returned only through the visibility-checked image actions.

The public website consumes these anonymous collections server-side. Eligible
Home content appears on `/`, Health Articles are listed at `/health-articles`
with details at `/health-articles/{slug}`, and published informational pages are
available at `/pages/{slug}`. The established `/about`, `/contact`, `/privacy`,
and `/terms` routes use matching CMS slugs when published and retain curated
fallback copy otherwise. Browser media is served through the website's
same-origin `/api/assets/api/v1/cms/...` proxy; backend container origins and
private storage names are never emitted as public page dependencies.

## Cart

| Method | Path | Request |
|---|---|---|
| GET | `/cart/` | none |
| POST | `/cart/items/` | `medicine_id`, `quantity` |
| PATCH | `/cart/items/{id}/` | `quantity` |
| DELETE | `/cart/items/{id}/` | none |

`Cart`: `id`, `items[]`, `item_count`, `subtotal`. Each item includes `id`,
`medicine`, `quantity`, `unit_price`, `line_total`, and `available_quantity`.
Prices are informational until checkout and always computed by Django.
Each cart line keeps its exact SKU. Add a different strength or pack as a new
item. For a prescription-only pack, include the approved `prescription_id`
on creation. A quantity-only edit reuses that authorization and enforces the
approved quantity and available stock.

## Addresses

| Method | Path | Request |
|---|---|---|
| GET/POST | `/addresses/` | address fields on POST |
| PATCH | `/addresses/{id}/` | changed owned fields |
| DELETE | `/addresses/{id}/` | allowed unless protected by policy |

Address fields: `label`, `recipient_name`, `recipient_phone`, `country_code`,
`province`, `city`, optional `district`, `street_address`, optional `landmark`,
optional `delivery_instructions`, optional decimal `latitude`/`longitude`, and
`is_default`. Phone numbers are normalized to Afghan compact E.164. At most one
address per customer is default; the first becomes default automatically, and
deleting a default promotes a safe replacement when one exists.

## Corrected Phase 2 customer preferences and catalogue filters

- `/auth/me/` reads and updates `preferred_language` (`fa`, `en` or `ps`). New users
  default to Dari. Customer phone input accepts common Afghan local/`0093`/`+93`
  forms and Persian/Arabic digits, then stores compact E.164.
- `GET /manufacturers/` is anonymous and read-only, returns active records in
  configured display order, and exposes `name`, optional `name_dari`, country,
  website, and a public guarded `logo_url`. `GET /manufacturers/{id}/logo/`
  serves an uploaded logo or the neutral catalogue fallback with cache headers.
- Operations staff manage manufacturers through `/staff/manufacturers/` and
  the authenticated `/staff/manufacturers/{id}/logo/` route. A manufacturer
  referenced by medicine history cannot be deleted; it can be deactivated.
- `GET /medicines/` supports `search`, `category`, `manufacturer`,
  `prescription_required`, `in_stock`, `min_price`, `max_price`, and `ordering`.
  Supported ordering values are the allowlisted catalogue name and current-price
  directions exposed by the client. Invalid booleans, numbers, ranges, IDs, or
  ordering values return HTTP 400.
- Stock and current price filters are calculated from active, unexpired,
  quality-eligible inventory; client query values never override inventory or
  pricing authority.

## Orders

| Method | Path | Request/notes |
|---|---|---|
| POST | `/orders/quote/` | Customer-owned `address_id` and optional channel. Reviews the active cart against the selected address, stock and prescription. |
| POST | `/orders/` | Submit `address_id`, `pricing_version` and `checkout_version` from the reviewed quote. The default is cash on delivery. See the native checkout contract below. |
| GET | `/orders/?page=` | current customer's orders |
| GET | `/orders/{id}/` | current customer's order |
| GET | `/orders/{id}/status-history/` | append-only transitions |
| POST | `/orders/{id}/cancel/` | Customer cancels their pending order. Releases its exact reserved batches once and retains its history. |

Each successful order placement and staff status transition creates an
owner-scoped persistent in-app notification. Notification copy never claims a
courier, live location, or delivery estimate that the order model does not
actually provide.

`Order`: `id`, `order_number`, `status`, `payment_method`, `payment_status`,
`currency_code`, `subtotal`, `delivery_fee`, `discount_total`, `grand_total`,
`delivery_address`, `items[]`, `status_history[]`, `placed_at`.

Order items snapshot `medicine_id`, `medicine_name`, `strength`, `dosage_form`,
`quantity`, `unit_price`, and `line_total`. Clients never submit any monetary,
inventory, ownership, payment-status, or order-status field.

## Prescriptions and in-app notifications

| Method | Path | Notes |
|---|---|---|
| GET/POST | `/prescriptions/` | Owner-scoped history and validated private upload |
| GET | `/prescriptions/{id}/` | Owner-scoped prescription detail and authorization state |
| POST | `/prescriptions/{id}/respond/` | Submit required clarification |
| POST | `/prescriptions/{id}/cancel/` | Cancel only from customer-cancellable states |
| POST | `/prescriptions/{id}/add-selected-to-cart/` | Add one unit of a specific authorized SKU to the active cart |
| POST | `/prescriptions/{id}/add-authorized-to-cart/` | Add the approved bundle to the active cart |
| GET | `/notifications/?unread=true` | Owner-scoped persistent event list; optional unread filter |
| POST | `/notifications/{id}/read/` | Mark one owner-scoped notification read |
| POST | `/notifications/read-all/` | Mark the caller's visible notifications read |

An add from a medicine page sends `{"medicine_id": "<selected SKU UUID>"}`
to `add-selected-to-cart/`. The SKU must be authorized by that prescription.
General prescription history sends `{}` to `add-authorized-to-cart/` to add one
unit of each authorized medicine. Repeating either request preserves existing
quantities.

The approved bundle action is idempotent: a matching prescription item already
in the cart is left unchanged. It preserves unrelated non-prescription cart
items and rejects a
medicine already linked to a different prescription instead of overwriting it.
It does not create an order, reserve stock, accept prices, select an address, or
confirm payment. Existing server-side cart and checkout validation remains the
authority for medicine state, stock, current price, authorization quantity,
prescription ownership/expiry/one-order use, address ownership, and COD.

`Notification`: `id`, `kind`, Dari `title`/`message`, English
`title_en`/`message_en`, optional `prescription_id`, optional `order_id`,
`read_at`, and `created_at`. Operating-system push delivery is not part of this
contract.

## Pharmacy operations

Workforce operations require active staff authority for the specific task. Delivery uses explicit branch duties including restricted courier access. A clinical decision requires the pharmacist role or a recorded pharmaceutical grant to an eligible staff identity. Branch-scoped clinical routes also check assignment. A technical superuser alone has no clinical authority. Django determines amounts, stock, workflow state and actor.

Counts require `physical_quantity`, `expected_available_quantity` and `expected_reserved_quantity`. Refresh and recount after any conflict. See [operations](remediation/OPERATIONS.md) for adjustment and custody rules.

### Suppliers and procurement

| Method | Path | Notes |
|---|---|---|
| GET/POST | `/operations/suppliers/` | Search/filter suppliers; create normalized supplier records |
| GET/PATCH | `/operations/suppliers/{id}/` | Supplier detail and maintenance; deactivate instead of deleting |
| GET/POST | `/operations/purchase-orders/` | Search/filter or create a purchase order with nested items |
| GET/PATCH | `/operations/purchase-orders/{id}/` | Detail; core terms/items become immutable after submission |
| POST | `/operations/purchase-orders/{id}/submit/` | Draft to submitted |
| POST | `/operations/purchase-orders/{id}/approve/` | Submitted to approved, recording approver and time |
| POST | `/operations/purchase-orders/{id}/cancel/` | Cancel a permitted unreceived order |
| POST | `/operations/purchase-orders/{id}/receive/` | Receive batch quantities into an active location |

Purchase-order numbers, subtotals, line totals, net totals, ordered/approved/
received actors, receipt status, and delivery timestamps are server-generated.
Receipt items require the purchase-order item, quantity, batch number, expiry,
selling price, storage location, quality decision, and optional inspection note.
Partial receipts are supported and cannot exceed the outstanding ordered
quantity.

### Warehouses and inventory

| Method | Path | Notes |
|---|---|---|
| GET/POST | `/operations/warehouses/` | Branch warehouse CRUD |
| GET/PATCH | `/operations/warehouses/{id}/` | Warehouse detail; deactivate instead of deleting |
| GET/POST | `/operations/storage-locations/` | Rack/shelf location CRUD |
| GET/PATCH | `/operations/storage-locations/{id}/` | Storage-location detail; deactivate instead of deleting |
| GET | `/operations/inventory-batches/` | Operational batch list |
| GET | `/operations/inventory-batches/{id}/` | Batch inspection, location, and verification detail |
| POST | `/operations/inventory-batches/{id}/inspect/` | Approve, quarantine, reject, or mark pending |
| POST | `/operations/inventory-batches/{id}/verify/` | Record physical count and any resulting adjustment |
| POST | `/operations/inventory-batches/{id}/adjust/` | Audited expiry, damage, or manual adjustment |
| GET | `/operations/inventory-transactions/` | Immutable stock-movement ledger |
| GET | `/operations/inventory-transactions/{id}/` | Ledger entry detail |

Every purchase receipt, checkout sale, eligible customer return, expiry,
damage, manual adjustment, and physical verification records the batch,
direction, quantity, before/after stock, actor, reference, and timestamp. Ledger
entries cannot be changed or deleted through the model or admin. Customer stock
and FEFO checkout include only active, unexpired, quality-approved batches.

### Customer returns and refunds

| Method | Path | Notes |
|---|---|---|
| GET/POST | `/returns/` | Current customer's return requests; delivered orders only |
| GET | `/returns/{id}/` | Owner-scoped detail and customer-safe history |
| POST | `/returns/{id}/cancel/` | Cancel while still requested |
| GET | `/operations/returns/` | Staff search/filter queue |
| GET | `/operations/returns/{id}/` | Staff detail, history, and stock movements |
| POST | `/operations/returns/{id}/approve/` | Approve per-item quantities |
| POST | `/operations/returns/{id}/reject/` | Reject with reason |
| POST | `/operations/returns/{id}/schedule-pickup/` | Record pickup schedule |
| POST | `/operations/returns/{id}/mark-picked-up/` | Advance pickup status |
| POST | `/operations/returns/{id}/receive/` | Record received quantities |
| POST | `/operations/returns/{id}/verify/` | Record condition and eligible restocking |
| POST | `/operations/returns/{id}/complete-refund/` | Record completed manual refund reference |

Requested and approved refund amounts are derived from immutable order-item
prices. Return quantities are capped across active requests. Only authorized clinical review with evidence may return inspected unopened items from a single identifiable, active, approved, unexpired source lot to stock. Segregate other returns. Refund completion records an internal/manual reference and does not
call a payment gateway.

## Delivery by map pin

An authenticated `POST /addresses/` can use just `recipient_name`,
`latitude` and `longitude`. Decimal coordinates are validated as a pair.
The API can use the account phone, and blank street and administrative fields
are valid with a pin. A partial edit cannot leave half a pair. Manual delivery
addresses retain text validation. Never substitute a map center for a selection.

Saving a location does not grant delivery coverage. A pinned checkout must match
an explicitly configured `DELIVERY_PIN_ZONES` rectangle. Specify the bounds
in south, west, north, east order, separated by commas. Separate rectangles
with a semicolon. Unconfirmed coverage blocks quotes. A covered pin currently
uses standard delivery only. No service boundaries can be inferred from the
map viewport or an optional city name.

## Automatic exact-SKU promotions

`GET /staff/promotions/` returns the finance operator's branches, offers
and active, pharmacist-confirmed non-prescription packs. `POST /staff/promotions/`
creates an offer or edits one with the current `id` and `updated_at`.
Supply the medicine, branch, channel, name, start and end times, enabled
flag and exactly one positive reduction. Set the unused `percent_off` or
`fixed_off` to null. A fixed reduction is in AFN per selling unit. A stale
edit is rejected. The offer must leave a positive price and meet the normal
stock, branch and timing checks. Historical order snapshots are preserved.

`GET /medicines/?offers=true` lists only currently
eligible exact SKUs. Medicine `price` is the backend effective selling price;
the `pricing` object supplies legitimate FEFO regular price, selling price,
AFN/2-decimal precision, promotion ID, version, percentage, branch/channel,
start/end, quote expiry, server time and eligibility. Channel defaults to `web`;
Flutter uses `X-Darmalton-Channel: mobile`. An optional active branch header/query
must agree with the authenticated customer's Cart before any mutation.

Cart includes line quotes, aggregate `pricing_version`, `review_required`,
`quote_expires_at`, `server_time` and `discount_total`. `POST /orders/` accepts
the reviewed `pricing_version`; stale or missing required promotion acceptance
returns error code `pricing_changed` and current Cart under `error.fields.cart`.
The customer must review and confirm again. New OrderItem `pricing_snapshot`
records applied unit/reference price and promotion information; existing
historical rows are not backfilled. See `MOBILE_AUTOMATIC_PROMOTIONS.md` for
rounding, administration, scope and guarded development seeding details.

The checkout quote reports distinct exact SKU lines as `product_count` and total
ordered units as `pack_count`. Monetary strings have two decimal places.
`gross_subtotal - discount_total = subtotal` and `subtotal + delivery_fee = total`.
The existing local delivery policy charges 0.00 AFN. The version covers the
delivery address contents and the authoritative cart prices and quantities.
Changes return `checkout_changed` with the refreshed quote at
`error.fields.quote`. Both customer clients show the new amount for explicit confirmation.
Older free-delivery clients retain their existing cart pricing checks. Any nonzero
delivery fee also requires a current checkout version. Quoting never allocates stock.

Customer cart lines with a prescription expose `authorization.status`, `max_quantity`,
`remaining_quantity` and `expires_at`. The remaining quantity counts additional packs
that can be added to the current cart. The owner-scoped prescription list accepts
`medicine_id` to return usable approvals for that exact SKU. Its grant rows include
`pack` and the additional quantity available. A used or expired grant has zero remaining.
New order line `pack` records freeze the exact SKU, localized display labels, size,
form and reviewed thumbnail reference. Older receipts return the labels originally recorded.

Prescription `status` preserves the recorded review outcome. Use `authorization_status`
for the current entitlement, including `EXPIRED` and `USED`. Registration accepts an
optional `preferred_language` (`fa`, `en` or `ps`) and defaults to Dari when omitted.

## Native checkout, receipts and returns

All routes below use the existing `/api/v1` prefix and require authentication. Monetary values and the accepted address belong to Django. Only the order owner can read a receipt, place an order from their cart, start a reorder or view a return.

| Method and path | Contract |
| --- | --- |
| `POST /orders/quote/` | Send the selected `address_id`, `channel`, optional `delivery_method` and `payment_method`. The response includes the selected values, `delivery_options`, `payment_options` and a quote bound to the address, cart, methods and fees. `STANDARD` and `CASH_ON_DELIVERY` are the defaults. |
| `POST /orders/` | Submit the reviewed values with both versions. Native clients set `replay: true`. A repeated matching quote returns the same owner-scoped receipt without reallocating stock or sending another notification. Changed selection, price, amount, stock or authorization requires review. |
| `GET /orders/accepted/?checkout_version=…` | Recover a receipt after a lost submission response. This read cannot place an order. Returns 404 for absent or unowned receipts. |
| `POST /orders/{id}/reorder/` | For a terminal order, bring each exact SKU up to at least its original quantity in the current cart. Validates current availability, pricing and Rx authorization. An unavailable pack rejects the whole operation. No old prescription is reused and no order is placed. |
| `POST /orders/{id}/cancel/` | Customer cancellation is allowed while pending. Repeated cancellation is safe. Allocations are released once for cancellation or rejection. No refund or collection is recorded automatically. |
| `POST /staff/orders/{id}/confirm-transfer/` | Authorized finance operators subject to branch and separation-of-duty checks may attest a received transfer using a unique transaction `reference`. The response sets payment to paid only after this action. |
| `POST /staff/orders/{id}/confirm-cash/` | The same duty checks apply to attesting actual collection against a delivered COD order using a unique collection reference. Repeating the same reference on the same order is safe. |
| `GET /returns/?order={uuid}` | Lists only the signed-in customer's return records for the indicated order. The view omits internal inspection notes, restocking decisions and staff email addresses. |
| `POST /returns/` | Submit a delivered order ID, reason and exact order-line IDs with positive quantities. Concurrent claims serialize and cannot exceed delivered quantity. A return request is never proof of payment or refund. A completed manual refund requires a verified return, a paid order, a positive approved amount and an operator-provided reference. |

`EXPRESS` is offered only for AF addresses whose city matches a configured `EXPRESS_DELIVERY_CITIES` alias and for which `EXPRESS_DELIVERY_FEE_AFN` is set. Without that configuration the server quotes standard delivery using `DELIVERY_FEE_AFN`. Bank transfer appears only when the merchant sets `BANK_TRANSFER_INSTRUCTIONS`; its instructions are frozen on the private order receipt. No online card processor, live courier feed or delivery-time estimate is implied.

## Pharmacist review of one imported workbook pack

`GET /staff/medicines/{id}/dispensing-review/` returns an exact SKU, current identifying information, eligibility and a token bound to that pack and its previous review. An active pharmacist or explicitly authorized clinical staff member can post `classification` (`prescription`, `non_prescription` or `unverified`), a nonempty local authority/evidence reference (or a withdrawal reason) and the returned `review_token` to the same endpoint. Administrative privileges alone do not permit this decision.

Django locks the exact medicine, validates the review, keeps the original imported source fields intact and appends a pharmacist decision. A changed clinical identity, barcode, pack size, manufacturer, dosage form, source record or Rx flag invalidates the old decision. An unverified pack cannot be ordered in the commercial workflow. The separate sourced-catalogue publication gate still applies to its own draft records. Synthetic fixtures are ineligible for review. Customer API responses never include the reviewer, evidence or source workbook. This release does not classify, publish or change any existing medicine automatically.

## Customer support, documents and notifications

These paths are relative to `/api/v1`. The channel discovery endpoint is public. The remaining customer routes require the authenticated owner.

| Operation | Behavior |
| --- | --- |
| `GET /support/channels/` | Returns whether an active pharmacy reviewer account exists and the configured support phone if available. This does not indicate that a staff member is currently online. |
| `GET, POST /support/conversations/` | Lists the owner's paginated conversation history or opens a conversation. Send `topic` (prescription, order, payment or return), a UUID `client_id`, and a nonempty body or validated document. Retrying the same key returns the existing conversation. |
| `GET /support/conversations/{id}/` | Returns topic, open/closed state and timestamps. |
| `GET, POST /support/conversations/{id}/messages/` | Lists messages newest first or appends one to an open conversation. A message carries an author-scoped client UUID and up to 3,000 characters or a validated image/PDF. The server determines authorship. |
| `GET /support/conversations/{id}/attachments/{message_id}/` | Streams the authorized attachment from private storage with no-store and nosniff headers. No public media URL or original filename is published. |
| `/staff/support/conversations/` | Authorized staff can list and view conversations, reply through the messages endpoint, read attachments subject to participation checks and POST to the close endpoint. Replies generate a private in-app notification without including message text. |
| `GET /notifications/?topic=support` | Filters the owner's inbox. The response uses `support_id` to open the associated conversation. Orders and prescriptions have their own topic filters. |

Registration, verification, recovery, verified email changes, deletion requests and refresh-token revocation are described in the [identity integration notes](qa/stitch-terracotta/IDENTITY.md). Optional health information uses the separate authenticated `/auth/me/medical-profile/` endpoint. It is excluded from the public catalogue and customer support channel listing.


## Exact authorization and recalls

Production approval requires a future `expires_at` and distinct `authorized_items`, each with `medicine_id`, `max_quantity`, optional `instructions` and the current `review_token` from the dispensing review endpoint. Reopen the exact pack after any conflict. Eligibility requires a verified source or reviewed manual identity, identifiable manufacturer, strength and pack size. Changes to identity or classification invalidate the binding. Do not infer a match for a legacy authorization with no fingerprint. Require fresh clinical review. Production private uploads require configured encryption and scanning. Never put file bytes or identifiers into public caches.

For assigned clinical staff, GET `/staff/branches/{id}/pack-readiness/` for commercial blockers. Under `/staff/recalls/`, GET `branches/` and `batches/?search=…` to identify the lot. POST the recall to the collection, GET `{id}/followups/`, POST each outcome to `{id}/follow-up/` and POST `{id}/resolve/` after all outcomes are recorded. A closure does not independently authorize resale.

## Dispatch and cash

Under `/operations/deliveries/`, GET `context/`, `ready/` or `couriers/` according to duty. Couriers POST `availability/`. Dispatch POSTs `order_id`, `courier_id` and `reference` to the collection. GET `{id}/history/` for the event record. POST `{id}/event/` with `action`, `reference`, and the amount or reason required by the action. Actions are PICKUP, DELIVER, REFUSE, FAIL, CANCEL_DISPATCH, RECEIVE_RETURN, DISPOSE and ADJUST. Reuse the same reference and payload on uncertain retries.

Finance reads `balances/` and `daily/?date=YYYY-MM-DD` and POSTs actual `amount`, `reference` and any required `reason` to `{id}/settle/`. Reconcile expected, collected, remitted, settlement difference and refunds separately. A collection mismatch must be reconciled before close. Couriers cannot settle their own deliveries. Customers cannot attest their own sale. Keep bank transfer disabled for the COD pilot.

## Staff workspaces and counter transactions

All paths use the existing /api/v1 prefix. Authenticated responses are private.
GET `staff/access/` reports the signed-in user's authorized workspaces and branch
duties. GET `staff/today/` returns Kabul-day order counts and only the stock or
financial information authorized for that user. The `CONTENT` role uses the
existing staff login and MFA, with publishing subject to clinical review.
See [Products and content](operational/PRODUCTS_AND_CONTENT.md).

Under `staff/counter/`, GET `context/` for assigned branches and the separate
walk-in sales switch. GET `products/` or `customers/` to search within scope.
POST `purchase/`, `sale/` and `refund/` with a stable UUID key and branch_id.
Retry uncertain writes with the same key and payload. Query `history/?key=…`
to find a posted receipt. GET `receipt/{id}/` for details. A purchase line
records product, selling unit, quantity, unit cost and available batch data.
Use `complete/` for a held purchase. A sale line specifies the product, unit,
quantity and expected price. The server checks the current price, any offer,
prescription, FEFO allocation, received amount and change. A full walk-in
refund references the original transaction and keeps returned stock on hold.
`DARMALTON_COUNTER_SALES_OPEN` defaults to false independently of online ordering.

GET `staff/orders/` supports customer UUID and scopes today, online, progress,
complete and cancelled. Customer summaries omit spending outside authorized
finance duties. Spending includes verified payments less refunds for covered
branches. GET `staff/finance/` separates purchase spending, recognized revenue,
cash and cost of goods sold. Returned goods reverse cost only on verified
restocking. Inventory value is current physical stock at cost including holds.
Unknown costs leave profit unavailable. Excel adds the Products sheet.
