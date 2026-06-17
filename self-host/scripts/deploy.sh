#!/usr/bin/env bash
# Build + migrate + (re)deploy the self-hosted Carbon stack at an immutable SHA.
# Used by the CI workflows and runnable by hand. Operates on a fixed deploy dir
# so compose bind-mounts and named volumes stay stable across runs.
#
#   deploy.sh <git-sha>
#
# Env (with defaults):
#   CARBON_DEPLOY_DIR  repo working tree on the box   (default: this repo)
#   COMPOSE_PROJECT    docker compose -p name         (default: carbon-prod)
#   ENV_FILE           secrets env-file               (default: <deploy>/self-host/.env)
#   DB_HOST_PORT       host port Postgres is bound to (default: 5432)
set -euo pipefail

SHA="${1:?usage: deploy.sh <git-sha>}"
CARBON_DEPLOY_DIR="${CARBON_DEPLOY_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
COMPOSE_PROJECT="${COMPOSE_PROJECT:-carbon-prod}"
ENV_FILE="${ENV_FILE:-$CARBON_DEPLOY_DIR/self-host/.env}"
DB_HOST_PORT="${DB_HOST_PORT:-5432}"

cd "$CARBON_DEPLOY_DIR"
echo "==> Checking out $SHA in $CARBON_DEPLOY_DIR"
git fetch origin --tags --prune
git checkout --force "$SHA"

export CARBON_IMAGE_TAG="$SHA"
COMPOSE=(docker compose --env-file "$ENV_FILE" -p "$COMPOSE_PROJECT" -f self-host/docker-compose.prod.yml)

echo "==> Building images (sequential, RAM-limited box)"
"${COMPOSE[@]}" build erp
"${COMPOSE[@]}" build mes

echo "==> Bringing up infra (storage creates its schema before migrations)"
"${COMPOSE[@]}" up -d postgres gotrue postgrest realtime storage meta edge-runtime kong redis inngest

echo "==> Waiting for Postgres + storage schema"
for _ in $(seq 1 40); do
  [ "$(docker compose -p "$COMPOSE_PROJECT" exec -T postgres pg_isready -U postgres -h localhost >/dev/null 2>&1; echo $?)" = 0 ] || { sleep 2; continue; }
  ok="$("${COMPOSE[@]}" exec -T postgres psql -U postgres -tAc "select to_regclass('storage.buckets') is not null;" 2>/dev/null | tr -d '[:space:]')"
  [ "$ok" = "t" ] && break
  sleep 2
done

echo "==> Applying migrations"
DB_URL="postgresql://postgres:postgres@127.0.0.1:${DB_HOST_PORT}/postgres" \
  "$CARBON_DEPLOY_DIR/self-host/scripts/migrate.sh"

echo "==> Deploying app containers ($SHA)"
"${COMPOSE[@]}" up -d erp mes

echo "==> Deployed $SHA to project $COMPOSE_PROJECT"
