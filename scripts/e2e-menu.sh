#!/bin/zsh
# About a minute: the Play menu reads through accessibility as the app validates it, before, while and after
# presenting (safemenu --check presses nothing), and a journal left by a stopped run is answered first. GUI lock:
#   ~/Projekt/the-apps/tools/with-gui-lock.sh drommer -- scripts/e2e-menu.sh
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="$PWD/build/e2e-menu"
source scripts/e2e-common.zsh
idle
launch
findport || { echo "no agent API" >&2; exit 1; }
echo "app pid $PID at $BASE"
D=$(post /api/v1/documents '{"name": "Invented Menu Talk"}' | j 'd["document"]["id"]')
post /api/v1/documents/$D/steps '{"steps": [{"op": "slide_add", "params": {"fields": {"title": "One"}}}, {"op": "slide_add", "params": {"fields": {"title": "Two"}}}]}' >/dev/null
sleep 1
menuis off "Play" "Stop Presenting"
menu "Play" "Present"; sleep 1.5
press "preflightPresent"; sleep 2
curl -s "$BASE/api/v1/presentation" | j '"presenting:", d["presenting"]'
menuis on "Play" "Stop Presenting"; menuis on "Play" "Next Step"; menuis on "Play" "Connect Phone…"
sleep 3
echo "after 3 s more:"; menuis on "Play" "Stop Presenting"
menu "Play" "Stop Presenting"; sleep 1
curl -s "$BASE/api/v1/presentation" | j '"presenting:", d["presenting"]'
menuis off "Play" "Next Step"
sleep 1
quitapp
echo "e2e-menu: done"
# The guest's own container goes again.
scripts/guest-clean.sh >/dev/null 2>&1 || echo "guest not cleaned (still running?)"
