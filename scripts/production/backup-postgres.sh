#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
: "${BACKUP_DIR:?set absolute local backup directory}"
: "${BACKUP_OFFSITE_DIR:?set independently mounted off-server backup directory}"
: "${BACKUP_RECIPIENT_FILE:?set the pinned public recovery key file}"
: "${RELEASE_COMMIT:?set commit used to build the running service}"
retention="${BACKUP_RETENTION_DAYS:-14}"
[[ "$retention" =~ ^[1-9][0-9]*$ && "$BACKUP_DIR" == /* && "$BACKUP_OFFSITE_DIR" == /* ]]
[[ -d "$BACKUP_DIR" && -f "$BACKUP_RECIPIENT_FILE" ]]
mountpoint -q "$BACKUP_OFFSITE_DIR" || { echo "Off-server mount unavailable" >&2; exit 1; }
exec 9>"$BACKUP_DIR/.backup.lock"
flock -n 9 || { echo "A backup is already running" >&2; exit 1; }
compose=(docker compose --env-file "${ENV_FILE:-$repo_dir/.env.production}"
  -f "${COMPOSE_FILE:-$repo_dir/docker-compose.production.yml}" -f "$repo_dir/docker-compose.recovery.yml")
"${compose[@]}" run --rm --no-deps -T recovery create /backup --release "$RELEASE_COMMIT" \
  --recipient-file /recipient.pgp --mirror /mirror
# Only completed bundles in this format are eligible. Unknown and legacy files stay untouched.
while IFS= read -r -d '' bundle; do
  [[ "$(basename "$bundle")" =~ ^darmalton-[0-9]{8}T[0-9]{6}Z-[0-9a-f]{8}$ ]] || continue
  [[ -f "$bundle/backup.gpg" && -f "$bundle/sha256" ]] || continue
  rm -- "$bundle/backup.gpg" "$bundle/sha256"
  rmdir -- "$bundle"
done < <(find "$BACKUP_DIR" -mindepth 1 -maxdepth 1 -type d -mtime "+$retention" -print0)
