#!/usr/bin/env bash
# Tiny regression checks for the helper scripts. No Docker, no network, no database. Run: bash scripts/tests/run.sh
cd "$(dirname "$0")/../.." || exit 1
fail=0
check() { if "$@"; then echo "ok   $DESC"; else echo "FAIL $DESC"; fail=1; fi; }

DESC="session.sh --help prints only the comment header (no set -eu / cd lines)"
t() { ! bash scripts/session.sh --help | grep -qE '^(set -eu|cd )'; }; check t

DESC="session.sh help still shows the usage lines"
t() { bash scripts/session.sh help | grep -q 'scripts/session.sh doctor'; }; check t

DESC="api.sh works when USER is unset (set -u)"
t() { ! env -u USER BASE_URL=http://127.0.0.1:9 bash scripts/api.sh GET /x 2>&1 | grep -q 'unbound variable'; }; check t

DESC="openapi.py rejects an unknown command without touching the network"
t() { ! python3 spec/tools/openapi.py bogus http://127.0.0.1:9 >/dev/null 2>&1; }; check t

DESC="scripts parse (bash -n)"
t() { for f in scripts/*.sh conformance/run_isolated.sh; do bash -n "$f" || return 1; done; }; check t

exit $fail
