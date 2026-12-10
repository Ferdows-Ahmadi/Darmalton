# Backend verification

December 11, 2026. Tests used an isolated workstation PostgreSQL instance and the local emulator API. No production service or physical phone was used.

| Check | Verified result |
| --- | --- |
| Django test suite on PostgreSQL 17.6 | 363 passed, no skips, in 280.64 seconds. The test database was created from migrations through catalogue 0013. The suite includes concurrent checkout replay, return claims, prescription use and pharmacist decisions. |
| Ruff | Formatting passed for all 149 checked backend files. Lint passed. |
| Django | System check reported zero issues. Migration consistency reported no changes. |
| OpenAPI | Strict schema validation passed with warnings treated as errors. OpenAPI 3.0.3 contains 150 paths and 219 operations. |
| Compose | Both the development definition and the production definition with the example environment passed configuration validation. Four synthetic test values reached the rendered production backend environment for the standard fee, express fee, express cities and manual bank-transfer instructions. No containers were deployed. |

## Local public API latency

After the database tests finished, a single HTTP client on the Windows host measured the SQLite-backed emulator API on loopback port 8147. Each endpoint had one warm-up request followed by 20 measured requests interleaved across the five routes. All 100 measured responses returned HTTP 200. Timing used a monotonic clock from request start through the final response byte, with a fresh TCP connection for each request and no HTTP content encoding. The median is the midpoint of the ordered samples and the 95th percentile is sample 19 of 20. No authentication, medicine identifiers or response bodies were stored in the report.

| Public GET | Median | 95th percentile | Median JSON bytes |
| --- | ---: | ---: | ---: |
| Health, including database check | 8.4 ms | 28.6 ms | 41 |
| Categories | 24.6 ms | 32.7 ms | 3,702 |
| Catalogue, first 12 products | 54.4 ms | 89.5 ms | 37,694 |
| Catalogue search for “tablet”, first 12 results | 65.3 ms | 84.5 ms | 37,517 |
| One catalogue product detail | 43.6 ms | 63.2 ms | 3,381 |

The catalogue page and search each returned 12 records. The timings cover one sequential client and exclude product images, network distance and app rendering. They do not establish Afghan mobile-network latency, production PostgreSQL performance or concurrent capacity.
