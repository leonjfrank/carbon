#!/usr/bin/env bash
# Apply Carbon's DB migrations (packages/database/supabase/migrations) to a target Postgres.
# Fresh DB -> applies all migrations; existing -> only pending ones (tracked by supabase).
#
#   DB_URL=postgresql://postgres:<pw>@127.0.0.1:5432/postgres ./migrate.sh
#
# Requires the Supabase CLI on PATH.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
DB_URL="${DB_URL:-postgresql://postgres:postgres@127.0.0.1:5432/postgres}"
# Local PG serves no TLS; the CLI otherwise insists on it.
export PGSSLMODE="${PGSSLMODE:-disable}"
# NOTE: run AFTER the storage-api service is up — it creates the storage schema
# that some Carbon migrations (…_buckets.sql) depend on.

if ! command -v supabase >/dev/null 2>&1; then
  echo "supabase CLI not found on PATH. Install: https://github.com/supabase/cli" >&2
  exit 1
fi

cd "$REPO_ROOT/packages/database"
echo "Pushing migrations to $DB_URL ..."
supabase db push --db-url "$DB_URL" --include-all
echo "Migrations applied."
