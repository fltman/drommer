#!/bin/zsh
# The live insight on the stage, as presenter-2 drew it: the words gather from the middle, one after another, and the
# emphasized ones (live analysis's **…**) show in the lifted accent, never as asterisks. An invented line through live
# analysis's own path (POST /api/v1/debug/insight-en|insight-sv, Debug only, no call); pictures of the stage window
# while the words come in, on a slide with a picture (the line below it) and on one without (the line large, centred).
# In the guest copy, the stage on the built-in display. Under the GUI lock, Anders idle 90 s, after build-tools.sh:
#   ~/Projekt/the-apps/tools/with-gui-lock.sh drommer -- scripts/e2e-insight.sh
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
OUT="$ROOT/build/e2e-insight"; mkdir -p "$OUT"
ART="$ROOT/build/e2e-series-film-art"
[[ -f "$ART/hero.png" ]] || python3 -I scripts/film-art/make-art.py "$ART" >/dev/null
source scripts/e2e-common.zsh
cleanguest2() { stopapp; sleep 1; scripts/guest-clean.sh >/dev/null 2>&1 || true; }
trap cleanguest2 EXIT INT TERM
idle
dbg() { post /api/v1/debug/$1 '{}' >/dev/null; }
cmd() { curl -s -X POST $H -H 'Content-Type: application/json' -d "$1" "$BASE/api/v1/presentation/commands" >/dev/null; }
at() { local w; w=$(python3 -I -c "import time; print(max(0, $1 - (time.time() - $T0)))"); sleep $w; shot "$2" "Stage"; }

launch -DrommerTestAppearance darkAqua; findport || { echo "no agent API" >&2; exit 1; }
front
D=$(post /api/v1/documents '{"name": "Agents at Work"}' | j 'd["document"]["id"]')
HAND=$(curl -s -X POST $H -H 'Content-Type: image/png' --data-binary @"$ART/handover.png" "$BASE/api/v1/documents/$D/media?name=handover.png" | j 'd["asset"]["id"]')
post /api/v1/documents/$D/steps '{"steps": [{"op": "appearance_set", "params": {"background": "ocean", "intensity": 70}},
  {"op": "slide_add", "params": {"fields": {"title": "You stay in charge", "media": {"kind": "image", "asset": "'$HAND'"}}}},
  {"op": "slide_add", "params": {"fields": {"title": "Where the hours go", "showTitle": false}}}]}' >/dev/null
sleep 1
menu "Play" "Present" >/dev/null; sleep 1.5
for i in {1..10}; do "$BIN/axpress" --pid "$PID" preflightPresent >/dev/null 2>&1 && break; sleep 0.5; done
sleep 2.5
press "allowAgentControl" >/dev/null; sleep 0.5
"$BIN/axresize" "$PID" "Stage" 1440 810 >/dev/null; "$BIN/axmove" "$PID" "Stage" 36 80 >/dev/null; sleep 1

T0=$(python3 -I -c 'import time; print(time.time())'); dbg insight-en
at 0.12 media-1.png; at 0.35 media-2.png; at 0.7 media-3.png; at 1.6 media-4.png
cmd '{"command": "next", "id": "insight-next-'$RANDOM'"}'; sleep 1.5
T0=$(python3 -I -c 'import time; print(time.time())'); dbg insight-sv
at 0.12 none-1.png; at 0.35 none-2.png; at 0.7 none-3.png; at 1.6 none-4.png
menu "Play" "Stop Presenting" >/dev/null; sleep 1
quitapp
echo "e2e-insight: done"
