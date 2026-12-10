#!/usr/bin/env bash
# Try the screenshot reader on a few photos and print what it read. Needs the stack up with APP_SCREENSHOT_MODE=READ_AND_STORE,
# APP_SCREENSHOT_READER=CLAUDE_VISION,NONE and ANTHROPIC_API_KEY in .env. Each call costs a little (see the usage lines in
# `scripts/session.sh logs backend`). The drafts it creates are discarded at the end.
#   scripts/ocr_trial.sh legacy/data/screenshots/match_1786685579192_bzcjw.jpg [more.jpg ...]
set -eu
cd "$(dirname "$0")/.."
. scripts/lib/env.sh
load_dotenv .env
[ "$#" -gt 0 ] || { echo "usage: scripts/ocr_trial.sh photo.jpg [photo2.jpg ...]" >&2; exit 2; }
TOKEN="${APP_ADMIN_TOKEN:-${APP_SERVICE_TOKEN:-}}"
BASE="${BASE_URL:-http://localhost:8080}"
RUN="ocr-trial-$(date +%s)"
n=0
for f in "$@"; do
  n=$((n + 1))
  out="$(curl -sS -X POST -H "Authorization: Bearer $TOKEN" -H "X-Actor: script:ocr-trial" \
    -F "file=@$f;type=image/jpeg" "$BASE/api/v1/matches/screenshot?source=SCREENSHOT&externalRef=$RUN-$n")"
  printf '%s' "$out" | python3 -c '
import json, sys
name = sys.argv[1]
d = json.load(sys.stdin)
p = d.get("draft") or {}
print("== %s: %s mode=%s score=%s-%s rows=%d" % (name, d.get("readerStatus"), p.get("mode"), p.get("blueScore"), p.get("orangeScore"), len(p.get("players", []))))
for x in p.get("players", []):
    print("   %s %-16s %5s %2s %2s %2s %2s %s%s" % (x["side"][0], x["playerName"], x.get("points"), x.get("goals"), x.get("assists"), x.get("saves"), x.get("shots"), "MVP " if x.get("mvp") else "", "BOT" if x.get("bot") else ""))
' "$(basename "$f")"
  id="$(printf '%s' "$out" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("draftId",""))')"
  [ -z "$id" ] || curl -sS -o /dev/null -X POST -H "Authorization: Bearer $TOKEN" -H "X-Actor: script:ocr-trial" "$BASE/api/v1/matches/drafts/$id/discard"
done
