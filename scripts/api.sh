#!/usr/bin/env bash
# curl against the local API with the admin token from .env (works with APP_AUTH_ENABLED on or off).
#   scripts/api.sh GET /api/v1/records
#   scripts/api.sh POST /api/v1/matches/drafts '{"matchDate":"2026-12-10"}'
#   scripts/api.sh GET /api/v1/admin/audit?limit=5
# Reads APP_ADMIN_TOKEN (falls back to APP_SERVICE_TOKEN) from the git-ignored .env; BASE_URL defaults to http://localhost:8080.
set -eu
cd "$(dirname "$0")/.."
if [ -f .env ]; then set -a; . ./.env; set +a; fi
TOKEN="${APP_ADMIN_TOKEN:-${APP_SERVICE_TOKEN:-}}"
METHOD="${1:?usage: api.sh METHOD /path [json body]}"; PATH_="${2:?path}"; BODY="${3:-}"
ARGS=(-sS -X "$METHOD" -H "X-Actor: ${API_ACTOR:-script:${USER:-$(id -un)}}")
[ -n "$TOKEN" ] && ARGS+=(-H "Authorization: Bearer $TOKEN")
[ -n "$BODY" ] && ARGS+=(-H "Content-Type: application/json" -d "$BODY")
curl "${ARGS[@]}" "${BASE_URL:-http://localhost:8080}$PATH_"
echo
