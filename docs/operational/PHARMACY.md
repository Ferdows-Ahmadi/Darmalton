# Pharmacy workspace

An active professional signs in with an individual MFA-protected staff account. The
account must have the pharmacist role or an explicit pharmaceutical grant and an
active clinical branch assignment. Technical administration alone confers no
dispensing authority. The catalogue is shared. A product edit affecting multiple
branches requires authority for all branches with existing lots. The workspace
lists only assigned locations and lots. Customer and courier accounts cannot use
these endpoints.

## Daily work

1. In Medicines or Other products, choose **Add**. Enter the exact brand,
   manufacturer, category, form, pack size, selling unit, AFN selling price and
   dispensing decision with local evidence. Enter strength for medicine. Supply
   generic name, origin, verified description, storage instructions and actual
   pack photograph when known. A missing photo or description remains visible
   in the completion queue. Leave undetermined dispensing status unverified
   and record why. Unverified stock cannot be approved in this workflow.
2. Enter genuine receipt details with creation or subsequently with **Add Stock**.
   The supplier needs a verified current licence. Select an existing supplier and
   storage location or provide them inline. Include lot, future expiry, unit
   purchase cost, price, quantity, physical inspection notes and quality decision.
   Enter the real invoice number when available. Never infer these from a stock
   report. A receipt records an unpaid purchase and a traceable inventory movement.
   Pending and quarantined lots stay off sale.
3. Use **Edit** for description, storage, clinical review, a confirmed replacement
   photograph or catalogue price. A product-wide price change updates eligible
   current lots. A specific lot price edit preserves original invoices and records
   the previous and revised prices. Customer quotes use the eligible earliest
   expiry lot and applicable promotion. Cost and audit details are private.
4. Record damage or expiry with affected units and notes. A recall needs a distinct
   reference and reason. It quarantines the batch and creates follow-up records
   for affected orders. Complete follow-up and disposition through the existing
   recall workflow. Resolution does not automatically release a lot. Rejected,
   expired or actively recalled stock cannot be released.
5. Mark a listing inactive to remove it from sale. Previous transactions remain.
   A changed selling unit or different stocked pack requires its own SKU. Never
   edit old expiry dates or substitute a different package on an existing SKU.

## Staff API

All routes use the prefix `/api/v1/staff/pharmacy/`. The default JSON representation
is used except where a photograph needs multipart. Errors use the existing
`error.code`, `error.message`, `error.fields` envelope. Every update supplies the
latest product `version`. Reload and review on a stale version instead of retrying
a blind write.

| Route | Behavior |
| --- | --- |
| GET `references/` | Active manufacturers, categories, dosage forms, verified suppliers, assigned branches and locations. |
| GET `products/` | Paginated staff rows with `kind=medicine` or `other`, `search` and `completion=true`. |
| GET `products/{id}/` | Product, completion flags, review state, photograph, confirmed unit, list price and assigned batch details. |
| POST `products/` | Create once, including optional nested `stock`. SKU can be generated. |
| PATCH `products/{id}/` | Apply only changed fields. Exact identity amendments require fresh review. |
| POST `products/{id}/stock/` | New lot on current product. Confirm `selling_unit` if missing. |
| POST `products/{id}/prices/` | Supply `batch_id`, `purchase_price`, `selling_price` and `notes`. |
| POST `products/{id}/safety/` | Supply `batch_id`, `notes`, `action` and applicable `quantity` or recall `reference`. |

Reference selection uses one of `manufacturer_id` and `manufacturer_name`, similarly
for `category` and `dosage_form`. Stock uses `supplier_id` or inline `supplier`,
and `storage_location_id` or inline `location`. See the generated OpenAPI schema
for nested fields. A photograph uses multipart `payload` containing the product
JSON with `photo_confirmed: true` plus one `photo`. Acceptable static images are
JPEG, PNG and WebP, 128–6000 pixels per side and at most 5 MiB. The service
normalizes orientation, excludes embedded location metadata, retains previous
images and binds the current image to its exact pack and storage path.

The `pharmacy_in_stock` field reflects a separate existing owner attestation.
`available_quantity` totals approved active unexpired assigned lots. Price alone
creates no inventory. Customer checkout separately enforces branch, FEFO,
prescription and exact-pack rules. A classification withdrawal blocks ordering.

## Safety and verification

Migration `operations.0009` adds the product profile and staff-only activity history.
It does not modify legacy medicines or lots. The receiving service uses the
existing purchase, receipt, inspection and inventory ledgers in a single transaction.
The product and assigned lots are locked during edits. Stored file cleanup runs on
transaction failure. Legacy upload and inventory routes refuse conflicting writes
to managed products. Stock counting retains its separate reservation safeguards.

Run `pytest tests/test_pharmacy_workflow.py` against an isolated PostgreSQL test
database. The tests cover synthetic single-save registration, existing catalogue
completion, parallel submissions, rollback, role checks, quality decisions,
recall, archival, immutable historical quantities, cost privacy and both public
API channels. A synthetic API result does not establish actual pharmacy stock,
licence validity, unreviewed dispensing classifications, source photography or
production publication. No genuine quantities or classification decisions are
generated by this migration.
