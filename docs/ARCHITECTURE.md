# Architecture and controlled growth

Django owns authentication, authorization, pack eligibility, prices, inventory and transitions. The Next.js site provides public, customer and staff routes. The Flutter client uses the same versioned REST API. PostgreSQL is the supported transactional database. SQLite serves isolated development and omits meaningful row-lock tests.

An order snapshots the customer address, exact pack, server quote and amounts. The cart and order belong to one branch. Checkout locks records inside a transaction, evaluates current stock and authorization, allocates eligible batches in expiry order and writes movements and order history. Availability is reduced at allocation. Picking and dispatch do not constitute a second sale. A later physical return requires disposition; order and ledger records remain historical.

## Extension decisions

| Capability | Existing boundary | Required decision before implementation |
|---|---|---|
| Phone sign-in | Account UUID, normalized contact phone and external identity | Link a separately verified phone identity to the same account. Set expiration, reassignment, collision and recovery rules before activating a provider. |
| Online payments and gateway refunds | Order snapshot and financial event records | Select a provider and define signed webhook processing, idempotency, delayed settlement and reconciliation. |
| Multiple branches, warehouse transfers | Branch-scoped batches and FEFO allocations | Keep each order in one branch. Introduce paired shipment/receipt movements and in-transit custody before adding cross-branch sales. |
| Supplier or external pharmacy integration | Purchasing, receiving and quality inspection | Adopt partner-specific identity mapping and verify source data. Import does not authorize clinical release. |
| External couriers, accounting and analytics | Assigned delivery, financial events, read-only aggregates | Define minimum disclosures, contracts, evidence of settlement and export replay keys. |
| Loyalty, international markets and assisted tools | Existing accounts, language selection and pack rules | Obtain market-specific approvals, currency and privacy policy. Keep clinical decisions under human authority. |
