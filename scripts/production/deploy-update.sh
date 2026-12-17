#!/usr/bin/env bash
set -Eeuo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
compose_file="${COMPOSE_FILE:-$repo_dir/docker-compose.production.yml}"
env_file="${ENV_FILE:-$repo_dir/.env.production}"

if [[ "${CONFIRM_DEPLOY:-}" != "DEPLOY_DARMALTON" ]]; then
  echo "Set CONFIRM_DEPLOY=DEPLOY_DARMALTON after reviewing the release and migration plan." >&2
  exit 1
fi
if [[ ! -f "$env_file" ]]; then
  echo "Missing production environment file: $env_file" >&2
  exit 1
fi

# The private overlay is mandatory for a commercial update.
compose=(docker compose --env-file "$env_file" -f "$compose_file" -f "$repo_dir/docker-compose.private.yml"
  -f "$repo_dir/docker-compose.catalogue.yml")
if [[ "${ENABLE_PUSH:-no}" == "yes" ]]; then
  compose+=(-f "$repo_dir/docker-compose.push.yml")
fi
# The protected release environment must identify reviewed, already loaded images.
: "${DARMALTON_BACKEND_IMAGE:?set the reviewed immutable backend image reference}"
: "${DARMALTON_WEBSITE_IMAGE:?set the reviewed immutable website image reference}"
for ref in "$DARMALTON_BACKEND_IMAGE" "$DARMALTON_WEBSITE_IMAGE"; do
  [[ "$ref" =~ @sha256:[a-f0-9]{64}$ ]] || { echo "Use preloaded images pinned by digest." >&2; exit 1; }
  docker image inspect "$ref" >/dev/null
done
"${compose[@]}" config --quiet
# Read as the runtime UID so an unreadable mount cannot silently remove availability.
"${compose[@]}" run --rm --no-deps --user 10001:10001 --entrypoint python backend -c '
import json
from pathlib import Path
rows = json.loads(Path("/app/catalog/pharmacy_report.json").read_text(encoding="utf8"))
if not isinstance(rows, dict) or not rows or not all(
    isinstance(row, dict) and row.get("sku") and row.get("identity") and row.get("updated_at")
    for row in rows.values()
):
    raise SystemExit("Invalid protected pharmacy report")
'
ENV_FILE="$env_file" COMPOSE_FILE="$compose_file" \
  bash "$repo_dir/scripts/production/backup-postgres.sh"
"${compose[@]}" run --no-deps --rm backend python manage.py check --deploy --fail-level WARNING
"${compose[@]}" run --no-deps --rm backend python manage.py migrate --plan

if [[ "${APPLY_MIGRATIONS:-}" != "yes" ]]; then
  echo "Migration plan printed. Re-run with APPLY_MIGRATIONS=yes after review." >&2
  exit 2
fi

"${compose[@]}" run --no-deps --rm backend python manage.py migrate --noinput
"${compose[@]}" up --no-build --pull never -d --wait --wait-timeout 300
"${compose[@]}" ps

echo "Deployment update completed. Verify public HTTPS, staff login, and logs before closing the release window."
