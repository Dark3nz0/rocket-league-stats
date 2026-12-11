#!/usr/bin/env bash
# One command for Thursday night: Docker (Colima) if needed, then database, API and Discord bot.
#   scripts/session.sh [start]            start everything (default); rebuilds images, so new code is picked up
#   scripts/session.sh stop               stop everything (data is kept in Docker volumes)
#   scripts/session.sh restart            stop, then start
#   scripts/session.sh status             what is running + bot connection line
#   scripts/session.sh logs [svc] [--since 1h]   follow a service log; svc = bot (default) | backend | db | db-backup
#   scripts/session.sh doctor             check Docker, .env, API, tokens and bot; says what is wrong
#   scripts/session.sh update             git pull (main, fast-forward only) and restart
#   scripts/session.sh backup             database dump now to backups/manual/ (git-ignored)
#   scripts/session.sh rebuild            rebuild images without cache, then start
#   scripts/session.sh reset-bot [--yes]  forget the bot's saved state (open draft pointer, attendance), restart the bot
#   scripts/session.sh open               open the API docs in the browser (and the Discord app)
#   scripts/session.sh autostart on|off|status   start everything at login (macOS launchd)
# Flag style works too: --start, --stop, --restart, --status, --logs, --doctor, ..., -h/--help.
# Needs a git-ignored .env with DISCORD_TOKEN, DISCORD_CHANNEL_ID, DISCORD_ALLOWED_USERS and the APP_*_TOKEN values
# (see docs/CONTRIBUTING-SETUP.md). Nothing secret is printed.
set -eu
cd "$(dirname "$0")/.."
ROOT="$(pwd)"
. "$ROOT/scripts/lib/env.sh"
DC="docker compose --profile bot"
URL="${BASE_URL:-http://localhost:8080}"
LABEL="com.thursdayrl.session"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"

need_docker() {
  if docker info >/dev/null 2>&1; then return; fi
  if command -v colima >/dev/null 2>&1; then
    echo "Docker is not running; starting Colima..."
    colima start
  else
    echo "Docker is not running and Colima is not installed. Start Docker Desktop (or install Colima) and run again." >&2
    exit 1
  fi
  docker info >/dev/null 2>&1 || { echo "Docker still not reachable." >&2; exit 1; }
}

load_env() {
  [ -f .env ] || { echo "Missing .env. Copy .env.example and fill it (docs/CONTRIBUTING-SETUP.md)." >&2; exit 1; }
  load_dotenv .env
}

check_env() {
  load_env
  local missing=""
  for v in DISCORD_TOKEN DISCORD_CHANNEL_ID APP_SERVICE_TOKEN APP_READONLY_TOKEN; do
    [ -n "${!v:-}" ] || missing="$missing $v"
  done
  [ -z "$missing" ] || { echo "Missing in .env:$missing" >&2; exit 1; }
  [ "${APP_AUTH_ENABLED:-false}" = "true" ] || echo "Note: APP_AUTH_ENABLED is not true; the API is open to anything on this network."
  [ -n "${DISCORD_ALLOWED_USERS:-}" ] || echo "Note: DISCORD_ALLOWED_USERS is empty; nobody can write from Discord."
}

wait_api() {
  printf "Waiting for the API"
  for _ in $(seq 1 60); do
    if curl -fsS -o /dev/null "$URL/v3/api-docs" 2>/dev/null; then echo " ok"; return; fi
    printf "."; sleep 2
  done
  echo; echo "API did not answer in 2 minutes. Look: scripts/session.sh logs backend" >&2; exit 1
}

wait_bot() {
  local since="${1:-}"   # only look at log lines after this time (a restarted container keeps its old log)
  printf "Waiting for the bot"
  for _ in $(seq 1 30); do
    if docker logs ${since:+--since "$since"} rl_bot 2>&1 | grep -q "connected as"; then echo " ok"; docker logs ${since:+--since "$since"} rl_bot 2>&1 | grep "connected as" | tail -1; return; fi
    printf "."; sleep 2
  done
  echo; echo "Bot did not connect. Look: scripts/session.sh logs bot" >&2; exit 1
}

up() {
  $DC up -d --build
  wait_api; wait_bot
  echo "Ready. Discord channel is live; API at $URL (docs: $URL/swagger-ui.html)."
}

ok()  { printf "  ok    %s\n" "$1"; }
bad() { printf "  FAIL  %s\n" "$1"; FAILS=$((FAILS + 1)); }

doctor() {
  FAILS=0
  echo "Docker"
  if docker info >/dev/null 2>&1; then ok "docker reachable"; else bad "docker not running (scripts/session.sh start will launch Colima)"; echo "$FAILS problem(s)."; return 1; fi
  for c in rl_postgres rl_backend rl_bot rl_pg_backup; do
    st="$(docker inspect -f '{{.State.Status}}' "$c" 2>/dev/null || echo missing)"
    [ "$st" = "running" ] && ok "$c running" || bad "$c is $st"
  done
  echo ".env"
  if [ -f .env ]; then
    ok ".env present"; load_dotenv .env
    problems="$(dotenv_lint .env)"
    if [ -n "$problems" ]; then
      while IFS= read -r pl; do bad ".env $pl"; done <<EOP
$problems
EOP
    else ok ".env format"; fi
    for v in DISCORD_TOKEN DISCORD_CHANNEL_ID DISCORD_ALLOWED_USERS APP_SERVICE_TOKEN APP_READONLY_TOKEN APP_ADMIN_TOKEN; do
      [ -n "${!v:-}" ] && ok "$v set" || bad "$v empty"
    done
    [ "${APP_AUTH_ENABLED:-false}" = "true" ] && ok "auth enabled" || bad "APP_AUTH_ENABLED is not true"
  else
    bad ".env missing"
  fi
  echo "API"
  curl -fsS -o /dev/null "$URL/v3/api-docs" 2>/dev/null && ok "API answers at $URL" || bad "API does not answer at $URL"
  curl -fsS "$URL/actuator/health/readiness" 2>/dev/null | grep -q '"UP"' && ok "readiness UP (database reachable)" || bad "readiness is not UP ($URL/actuator/health/readiness)"
  if [ "${APP_AUTH_ENABLED:-false}" = "true" ]; then
    code="$(curl -s -o /dev/null -w '%{http_code}' "$URL/api/v1/records" || true)"
    [ "$code" = "401" ] && ok "no token is refused (401)" || bad "no token answered $code, expected 401"
    code="$(curl -s -o /dev/null -w '%{http_code}' -H "Authorization: Bearer ${APP_READONLY_TOKEN:-x}" "$URL/api/v1/records" || true)"
    [ "$code" = "200" ] && ok "read-only token reads (200)" || bad "read-only token answered $code, expected 200"
    code="$(curl -s -o /dev/null -w '%{http_code}' -X POST -H "Authorization: Bearer ${APP_READONLY_TOKEN:-x}" -H "Content-Type: application/json" -d '{}' "$URL/api/v1/matches/drafts" || true)"
    [ "$code" = "401" ] && ok "read-only token cannot write (401)" || bad "read-only token write answered $code, expected 401"
  fi
  echo "Bot"
  docker logs rl_bot 2>&1 | grep -q "connected as" && ok "bot connected to Discord" || bad "bot has not connected (scripts/session.sh logs bot)"
  docker logs --tail 200 rl_bot 2>&1 | grep -qi "traceback\|improper token" && bad "errors in the last bot log lines" || ok "no errors in the last bot log lines"
  echo "Git"
  b="$(git rev-parse --abbrev-ref HEAD)"; [ "$b" = "main" ] && ok "on main" || echo "  note  on branch $b, not main"
  [ -z "$(git status --porcelain --untracked-files=no)" ] && ok "no local changes" || echo "  note  local changes present"
  echo
  [ "$FAILS" -eq 0 ] && echo "All good." || { echo "$FAILS problem(s)."; return 1; }
}

autostart() {
  case "${1:-status}" in
    on)
      mkdir -p "$(dirname "$PLIST")"
      # paths go into XML: escape & < > (a folder like "R&D" would make the plist invalid)
      xml() { printf '%s' "$1" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'; }
      XROOT="$(xml "$ROOT")"; XHOME="$(xml "$HOME")"
      cat > "$PLIST" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key><array><string>$XROOT/scripts/session.sh</string><string>start</string></array>
  <key>WorkingDirectory</key><string>$XROOT</string>
  <key>EnvironmentVariables</key><dict><key>PATH</key><string>/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin</string></dict>
  <key>RunAtLoad</key><true/>
  <key>StandardOutPath</key><string>$XHOME/Library/Logs/thursdayrl-session.log</string>
  <key>StandardErrorPath</key><string>$XHOME/Library/Logs/thursdayrl-session.log</string>
</dict></plist>
P
      plutil -lint "$PLIST" >/dev/null
      launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
      launchctl bootstrap "gui/$(id -u)" "$PLIST"
      echo "Autostart on: everything starts at login. Log: ~/Library/Logs/thursdayrl-session.log"
      ;;
    off)
      launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
      rm -f "$PLIST"
      echo "Autostart off."
      ;;
    status)
      if [ -f "$PLIST" ]; then echo "Autostart on ($PLIST)"; else echo "Autostart off"; fi
      ;;
    *) echo "usage: scripts/session.sh autostart on|off|status" >&2; exit 2 ;;
  esac
}

cmd="${1:-start}"; cmd="${cmd#--}"; [ "$#" -gt 0 ] && shift
case "$cmd" in
  start)
    need_docker; check_env; up
    ;;
  stop)
    need_docker; $DC stop
    echo "Stopped. Data is kept. Start again with scripts/session.sh"
    ;;
  restart)
    "$0" stop && "$0" start
    ;;
  status)
    need_docker
    $DC ps
    docker logs rl_bot 2>&1 | grep "connected as" | tail -1 || true
    ;;
  logs)
    need_docker
    svc="bot"; since=""
    while [ "$#" -gt 0 ]; do
      case "$1" in
        --since) [ "$#" -ge 2 ] || { echo "--since needs a value like 1h" >&2; exit 2; }; since="$2"; shift 2 ;;
        bot|backend|db|db-backup) svc="$1"; shift ;;
        *) echo "usage: scripts/session.sh logs [bot|backend|db|db-backup] [--since 1h]" >&2; exit 2 ;;
      esac
    done
    if [ -n "$since" ]; then $DC logs -f --tail 50 --since "$since" "$svc"; else $DC logs -f --tail 50 "$svc"; fi
    ;;
  doctor)
    doctor
    ;;
  update)
    need_docker
    [ "$(git rev-parse --abbrev-ref HEAD)" = "main" ] || { echo "Not on main; switch with: git checkout main" >&2; exit 1; }
    [ -z "$(git status --porcelain --untracked-files=no)" ] || { echo "Local changes present; commit or stash them first." >&2; exit 1; }
    git pull --ff-only
    "$0" restart
    ;;
  backup)
    need_docker; load_env
    mkdir -p backups/manual
    out="backups/manual/${POSTGRES_DB:-rocket_league}-$(date +%Y%m%d-%H%M%S).sql.gz"
    # pipefail: gzip of an empty stream is still ~20 bytes, so a failed pg_dump would otherwise pass the -s check
    if ! ( set -o pipefail; docker exec rl_postgres pg_dump -U "${POSTGRES_USER:-rl_admin}" "${POSTGRES_DB:-rocket_league}" | gzip > "$out" ); then
      rm -f "$out"; echo "pg_dump failed; is rl_postgres running?" >&2; exit 1
    fi
    [ -s "$out" ] || { rm -f "$out"; echo "Backup came out empty; is rl_postgres running?" >&2; exit 1; }
    echo "Backup written: $out ($(du -h "$out" | cut -f1))"
    ;;
  rebuild)
    need_docker; check_env
    $DC build --no-cache
    up
    ;;
  reset-bot)
    need_docker
    if [ "${1:-}" != "--yes" ]; then
      printf "Forget the bot's saved state (open draft pointer, who is here, last saved matches)? Drafts in the API are kept. [y/N] "
      read -r a; [ "$a" = "y" ] || { echo "Cancelled."; exit 0; }
    fi
    vol="$(docker inspect -f '{{range .Mounts}}{{if eq .Destination "/data"}}{{.Name}}{{end}}{{end}}' rl_bot 2>/dev/null || true)"
    [ -n "$vol" ] || { echo "Cannot find the bot's data volume (is the rl_bot container created? run scripts/session.sh start first)." >&2; exit 1; }
    $DC stop bot
    docker run --rm -v "$vol:/data" alpine rm -f /data/state.json
    since="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    $DC start bot
    wait_bot "$since"
    echo "Bot state cleared."
    ;;
  open)
    open "$URL/swagger-ui.html"
    open -a Discord 2>/dev/null || true
    ;;
  autostart)
    autostart "$@"
    ;;
  -h|help)
    sed -n '2,17p' "$0" | sed 's/^# \{0,1\}//'
    ;;
  *)
    echo "usage: scripts/session.sh [start|stop|restart|status|logs|doctor|update|backup|rebuild|reset-bot|open|autostart|help]" >&2; exit 2
    ;;
esac
