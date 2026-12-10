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
t() { for f in scripts/*.sh scripts/lib/*.sh conformance/run_isolated.sh; do bash -n "$f" || return 1; done; }; check t

. scripts/lib/env.sh
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
rm -f /tmp/pwned_marker
printf '%s\r\n' '# comment' '' 'A=hello world' 'export B="x & y # not comment $HOME"' "C='it is \$HOME & more'" 'D=plain # trailing comment' 'E=$(touch /tmp/pwned_marker)' 'F=`touch /tmp/pwned_marker`' > "$TMP/.env"
printf 'LAST=nonl' >> "$TMP/.env"
printf 'Q=bad\nBAD LINE\nQ=again\nDISCORD_ALLOWED_USERS=12,ab\nU="open\n' > "$TMP/lint.env"
DESC="dotenv reads values literally, no command runs (CRLF, quotes, \$, &, #)"
t() { ( unset A B C D E F LAST; HOME=/h; load_dotenv "$TMP/.env"
  [ "$A" = "hello world" ] && [ "$B" = 'x & y # not comment $HOME' ] && [ "$C" = 'it is $HOME & more' ] \
  && [ "$D" = plain ] && [ "$E" = '$(touch /tmp/pwned_marker)' ] && [ "$F" = '`touch /tmp/pwned_marker`' ] \
  && [ "$LAST" = nonl ] && [ ! -e /tmp/pwned_marker ] ); }; check t
DESC="dotenv keeps variables already in the environment"
t() { ( A=keep; export A; load_dotenv "$TMP/.env"; [ "$A" = keep ] ); }; check t
DESC="dotenv_lint reports line numbers, duplicates, quotes, bad user list, no values"
t() { out="$(dotenv_lint "$TMP/lint.env")"; echo "$out" | grep -q 'line 2 is not' && echo "$out" | grep -q 'duplicate key' \
  && echo "$out" | grep -q 'unbalanced' && echo "$out" | grep -q 'shape: 9,a' && ! echo "$out" | grep -q 'again'; }; check t

exit $fail
