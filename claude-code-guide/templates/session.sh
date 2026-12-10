#!/usr/bin/env bash
# Skeleton for a team runbook script. Fill the <...> commands, keep the subcommand names so every project feels the same.
#   scripts/session.sh [start|stop|restart|status|logs|doctor|update|backup|help]
set -eu
cd "$(dirname "$0")/.."

case "${1:-start}" in
  start)   <command that starts the system and waits until it answers> ;;
  stop)    <command that stops it, keeping data> ;;
  restart) "$0" stop && "$0" start ;;
  status)  <what is running> ;;
  logs)    <follow the main log> ;;
  doctor)  <checks: tooling, .env values, health endpoint, auth, each prints ok or FAIL; exit 1 on any FAIL> ;;
  update)  git pull --ff-only && "$0" restart ;;
  backup)  <dump the data to a git-ignored folder> ;;
  *)       echo "usage: scripts/session.sh [start|stop|restart|status|logs|doctor|update|backup]" >&2; exit 2 ;;
esac
