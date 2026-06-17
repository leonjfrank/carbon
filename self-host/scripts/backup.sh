#!/usr/bin/env bash
# Nightly Postgres backup for the prod stack + retention prune.
# Uses the running postgres container's own pg_dump (version-matched).
#   ./backup.sh            -> writes self-host/backups/carbon-YYYYmmdd-HHMMSS.sql.gz
# Wire via systemd timer / cron. Keeps the last RETAIN backups.
set -euo pipefail

SELF_HOST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BACKUP_DIR="${BACKUP_DIR:-$SELF_HOST_DIR/backups}"
CONTAINER="${PG_CONTAINER:-carbon-prod-postgres-1}"
RETAIN="${RETAIN:-14}"

mkdir -p "$BACKUP_DIR"
OUT="$BACKUP_DIR/carbon-$(date +%Y%m%d-%H%M%S).sql.gz"

echo "Dumping $CONTAINER -> $OUT"
docker exec "$CONTAINER" pg_dump -U postgres --clean --if-exists postgres | gzip > "$OUT"

# Retention: keep newest $RETAIN, delete the rest.
ls -1t "$BACKUP_DIR"/carbon-*.sql.gz 2>/dev/null | tail -n +$((RETAIN + 1)) | xargs -r rm -f
echo "Backup complete. Retained newest $RETAIN."
