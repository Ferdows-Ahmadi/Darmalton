# Contributing

Use a topic branch and synthetic data. Read AGENTS.md and the applicable architecture and API contracts before changing a workflow. Preserve uncommitted work in other checkouts.

Run service tests on PostgreSQL 17 for transaction changes. Run Ruff, Django checks, migration drift and OpenAPI validation for backend changes; lint, typecheck, tests and production build for Next.js; analysis and tests for Flutter. Record platform limitations, migration review and the demonstrated workflow in the change description.

Keep medical files, database dumps, customer records, signing identities and credentials out of Git, CI artifacts and screenshots. Obtain explicit authorization before deploying, granting real clinical permissions or distributing a release.
