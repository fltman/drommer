#!/bin/zsh
# The longest Swedish labels fit (PLAN §7 5b; about a minute): the app in Swedish (UI_LANG=sv, this copy only; the
# Mac's own language is never touched), pictured where the long buttons are: the inspector's Media tab, the library
# with its suggestions button, Talk Settings, and the presenter window at its narrowest (900 pt) with
# "Tillåt agentstyrning" and a poll row. Drömmer's own windows only, an invented talk. Under the GUI lock:
#   ~/Projekt/the-apps/tools/with-gui-lock.sh drommer -- scripts/e2e-swedish.sh
set -euo pipefail
cd "$(dirname "$0")/.."
export UI_LANG=sv
OUT="$PWD/build/e2e-swedish"
# The guest copy (com.brattoo.drommer.debug.guest): its own container, so nothing of this run is written into the
# Debug build's settings, autosaves or saved windows (2026-11-26: the GUI scripts keep out of the Debug container).
APP=$(scripts/guest-copy.sh) || { echo "no guest copy" >&2; exit 1; }
source scripts/e2e-common.zsh
idle
magick -size 1600x900 gradient:'#0b1a3a'-'#5b8cff' "$OUT/sky.png"
launch; findport || { echo "no agent API" >&2; exit 1; }
D=$(post /api/v1/documents '{"name": "Påhittat föredrag"}' | j 'd["document"]["id"]')
A=$(curl -s -X POST $H -H 'Content-Type: image/png' --data-binary @"$OUT/sky.png" "$BASE/api/v1/documents/$D/media?name=sky.png" | j 'd["asset"]["id"]')
post /api/v1/documents/$D/steps '{"steps": [
  {"op": "slide_add", "params": {"fields": {"title": "Himlen", "media": {"kind": "image", "asset": "'$A'"}}}},
  {"op": "slide_add", "params": {"fields": {"title": "Vilken först?", "media": {"kind": "poll", "question": "Kaffe eller te?", "options": ["Kaffe", "Te"]}}}}]}' >/dev/null
sleep 1.2
press "Media"; sleep 0.5
shot studio-media.png "Påhittat föredrag"
menu "Arkiv" "Inställningar för föredraget…"; sleep 1.2; shotsheet talk-settings.png; press "Klar"; sleep 0.5
menu "Fönster" "Slidebibliotek"; sleep 1.2; shot library.png "Slidebibliotek"
menu "Arkiv" "Stäng"; sleep 0.5
menu "Spela upp" "Presentera"; sleep 1.5; shotsheet preflight.png; press "preflightPresent"; sleep 2
# On the poll slide (its row under the top bar), the presenter window at its narrowest, where the top bar is fullest.
press "allowAgentControl"; sleep 0.3
curl -s -X POST $H -H 'Content-Type: application/json' -d '{"command": "next", "id": "sv-next"}' "$BASE/api/v1/presentation/commands" >/dev/null || true; sleep 1
"$BIN/axresize" "$PID" "Talare" 900 600
sleep 0.8
shot presenter-900.png "Talare"
menu "Spela upp" "Sluta presentera"; sleep 1
quitapp
echo "e2e-swedish: done"
# The guest's own container goes again.
scripts/guest-clean.sh >/dev/null 2>&1 || echo "guest not cleaned (still running?)"
