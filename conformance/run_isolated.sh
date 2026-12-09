#!/usr/bin/env bash
# Runs the conformance suite against a throwaway database and backend (docker-compose.test.yml).
# Nothing is written to the real local database; the test stack is removed afterwards.
#   conformance/run_isolated.sh                 all scenarios
#   conformance/run_isolated.sh --tags=@BR-DRAFTS
# Needs docker and behave on the PATH (pip install -r conformance/requirements.txt), or set BEHAVE=/path/to/behave.
set -u
cd "$(dirname "$0")/.."
PORT="${TEST_API_PORT:-18080}"
BEHAVE="${BEHAVE:-behave}"
export TEST_API_PORT="$PORT"
# AUTH_ON=1 runs the same stack with authentication on and one token per role (checks the role rules too)
if [ "${AUTH_ON:-}" = 1 ]; then
  export TEST_AUTH=true TEST_SERVICE_TOKEN=tok-editor TEST_CAPTURE_TOKEN=tok-capturer TEST_READONLY_TOKEN=tok-viewer TEST_ADMIN_TOKEN=tok-admin
  export API_TOKEN=tok-admin TOKEN_VIEWER=tok-viewer TOKEN_CAPTURER=tok-capturer TOKEN_EDITOR=tok-editor TOKEN_ADMIN=tok-admin
fi
trap 'docker compose -f docker-compose.test.yml down -v >/dev/null 2>&1' EXIT
docker compose -f docker-compose.test.yml up -d --build || exit 2
for _ in $(seq 1 60); do
  curl -sf ${API_TOKEN:+-H "Authorization: Bearer $API_TOKEN"} "http://localhost:$PORT/api/v1/records" >/dev/null 2>&1 && break
  sleep 3
done
curl -sf ${API_TOKEN:+-H "Authorization: Bearer $API_TOKEN"} "http://localhost:$PORT/api/v1/records" >/dev/null 2>&1 || { echo "backend did not start"; docker compose -f docker-compose.test.yml logs backend | tail -30; exit 2; }
BASE_URL="http://localhost:$PORT" "$BEHAVE" conformance/features "$@"
