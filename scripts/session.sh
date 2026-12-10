#!/usr/bin/env bash
# One command for Thursday night: starts Docker (Colima) if needed, then database, API and Discord bot.
#   scripts/session.sh [start]  start everything (default); rebuilds images, so new code is picked up
#   scripts/session.sh stop     stop everything (data is kept in Docker volumes)
#   scripts/session.sh restart  stop, then start
#   scripts/session.sh status   what is running + bot connection line
#   scripts/session.sh logs     follow the bot log (Ctrl-C to leave; the bot keeps running)
# Flag style works too: --start, --stop, --restart, --status, --logs, -h/--help.
# Needs a git-ignored .env with DISCORD_TOKEN, DISCORD_CHANNEL_ID, DISCORD_ALLOWED_USERS and the APP_*_TOKEN values
# (see docs/CONTRIBUTING-SETUP.md). Nothing secret is printed.
set -eu
cd "$(dirname "$0")/.."
DC="docker compose --profile bot"
URL="${BASE_URL:-http://localhost:8080}"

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

check_env() {
  [ -f .env ] || { echo "Missing .env. Copy .env.example and fill it (docs/CONTRIBUTING-SETUP.md)." >&2; exit 1; }
  set -a; . ./.env; set +a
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
  echo; echo "API did not answer in 2 minutes. Look: $DC logs backend" >&2; exit 1
}

wait_bot() {
  printf "Waiting for the bot"
  for _ in $(seq 1 30); do
    if docker logs rl_bot 2>&1 | grep -q "connected as"; then echo " ok"; docker logs rl_bot 2>&1 | grep "connected as" | tail -1; return; fi
    printf "."; sleep 2
  done
  echo; echo "Bot did not connect. Look: scripts/session.sh logs" >&2; exit 1
}

cmd="${1:-start}"; cmd="${cmd#--}"
case "$cmd" in
  start)
    need_docker; check_env
    $DC up -d --build
    wait_api; wait_bot
    echo "Ready. Discord channel is live; API at $URL (docs: $URL/swagger-ui.html)."
    ;;
  status)
    need_docker
    $DC ps
    docker logs rl_bot 2>&1 | grep "connected as" | tail -1 || true
    ;;
  logs)
    need_docker; docker logs -f --tail 50 rl_bot
    ;;
  stop)
    need_docker; $DC stop
    echo "Stopped. Data is kept. Start again with scripts/session.sh"
    ;;
  restart)
    "$0" stop && "$0" start
    ;;
  -h|help)
    sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'
    ;;
  *)
    echo "usage: scripts/session.sh [start|stop|restart|status|logs|help]" >&2; exit 2
    ;;
esac
