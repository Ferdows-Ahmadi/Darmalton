#!/usr/bin/env bash
set -Eeuo pipefail
# Suitable for cron or a systemd timer. Its nonzero exit must reach an external operator.
: "${BACKUP_OFFSITE_DIR:?set the dedicated off-server mountpoint}"
: "${HEALTH_API_URL:?set HTTPS API health URL}"
: "${HEALTH_WEB_URL:?set HTTPS website URL}"
for url in "$HEALTH_API_URL" "$HEALTH_WEB_URL"; do
  status="$(curl --proto '=https' --max-time "${HEALTH_RESPONSE_SECONDS:-8}" --silent \
    --output /dev/null --write-out '%{http_code}' "$url")"
  [[ "$status" == 200 ]] || { echo "HTTP availability check failed" >&2; exit 1; }
done
mountpoint -q "$BACKUP_OFFSITE_DIR" || { echo "Backup mount unavailable" >&2; exit 1; }
fresh="$(find "$BACKUP_OFFSITE_DIR" -mindepth 2 -maxdepth 2 -type f -path '*/darmalton-*/sha256' \
  -mmin "-${BACKUP_MAX_AGE_MINUTES:-1560}" -print -quit)"
[[ -n "$fresh" && -s "${fresh%/*}/backup.gpg" ]] || { echo "Backup stale" >&2; exit 1; }
disk="$(df -P "${DATA_FILESYSTEM:-/}" | awk 'END {sub(/%/, "", $5); print $5}')"
(( disk < ${MAX_DISK_PERCENT:-85} )) || { echo "Disk threshold reached" >&2; exit 1; }
awk -v minimum="${MIN_AVAILABLE_MEMORY_PERCENT:-8}" \
  '/^MemTotal:/ {t=$2} /^MemAvailable:/ {a=$2} END {exit !(t>0 && 100*a/t>=minimum)}' \
  /proc/meminfo || { echo "Available memory below threshold" >&2; exit 1; }
echo "HTTP, backup freshness, disk and memory checks passed"
