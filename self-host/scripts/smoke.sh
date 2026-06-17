#!/usr/bin/env bash
# Post-deploy smoke test. Fails (non-zero) if any check fails.
#   GATEWAY_PORT=33580 ERP_PORT=33581 MES_PORT=33582 ANON_KEY=... PG_CONTAINER=carbon-prod-postgres-1 smoke.sh
set -euo pipefail

GATEWAY_PORT="${GATEWAY_PORT:-33580}"
ERP_PORT="${ERP_PORT:-33581}"
MES_PORT="${MES_PORT:-33582}"
PG_CONTAINER="${PG_CONTAINER:-carbon-prod-postgres-1}"
ANON_KEY="${ANON_KEY:?ANON_KEY required}"

fail() { echo "SMOKE FAIL: $1" >&2; exit 1; }
check() { # name url [extra curl args...]
  local name="$1" url="$2"; shift 2
  local code; code="$(curl -s -o /dev/null -w '%{http_code}' "$@" "$url" || true)"
  [ "$code" = "200" ] && echo "  ok  $name -> 200" || fail "$name -> $code"
}

echo "==> Smoke testing"
check "kong/rest"  "http://127.0.0.1:${GATEWAY_PORT}/rest/v1/" -H "apikey: ${ANON_KEY}"
check "erp/health" "http://127.0.0.1:${ERP_PORT}/health"
check "mes/health" "http://127.0.0.1:${MES_PORT}/health"

migs="$(docker exec "$PG_CONTAINER" psql -U postgres -tAc 'select count(*) from supabase_migrations.schema_migrations;' 2>/dev/null | tr -d '[:space:]')"
[ "${migs:-0}" -gt 0 ] || fail "no migrations recorded"
echo "  ok  migrations applied = $migs"
echo "==> Smoke passed"
