#!/bin/zsh
# What presenting costs while nothing happens, and during one entrance (PERFORMANCE-NOTES, "Layout on every frame"):
# an invented four-slide talk (the series film's art) in the guest copy, presented in a window. For each variant, a
# still slide for 5 s, then one Next (Glide): SwiftUI layout passes per second per window (layout.<View>, the Debug
# build's step timings, reset before each measure), the app's CPU (ps cputime) and the frame gaps (the Debug hitch
# meter). Variants: as it is; the talk's background held still (appearance_set moving false); no next-step preview in
# the presenter (POST /api/v1/debug/next-preview-off). Drömmer's own windows only, nothing pictured. Under the GUI
# lock, Anders idle 90 s, after scripts/build-tools.sh:
#   ~/Projekt/the-apps/tools/with-gui-lock.sh drommer -- scripts/e2e-present-idle.sh
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
OUT="$ROOT/build/e2e-present-idle"; mkdir -p "$OUT"
ART="$ROOT/build/e2e-series-film-art"
[[ -f "$ART/hero.png" ]] || python3 -I scripts/film-art/make-art.py "$ART" >/dev/null
source scripts/e2e-common.zsh
cleanguest2() { stopapp; sleep 1; scripts/guest-clean.sh >/dev/null 2>&1 || true; }
trap cleanguest2 EXIT INT TERM
idle
if pgrep -f 'Drommer.app/Contents/MacOS/Drommer' >/dev/null; then echo "another Drömmer is running; not now" >&2; exit 75; fi
REPORT="$OUT/report.txt"; : > "$REPORT"
say() { echo "$*" | tee -a "$REPORT"; }
dbg() { post /api/v1/debug/$1 '{}' >/dev/null; }
cpu() { ps -o time= -p "$PID" | python3 -I -c 'import sys; p=sys.stdin.read().strip().split(":"); print(sum(float(x) * 60 ** i for i, x in enumerate(reversed(p))))'; }
cmd() { curl -s -X POST $H -H 'Content-Type: application/json' -d "$1" "$BASE/api/v1/presentation/commands" >/dev/null; }
# measure <label> <seconds> [next]: layouts per second per window, CPU % and frame gaps over that time.
measure() {
  dbg timings-reset
  local c0 c1; c0=$(cpu)
  [[ -n "${3:-}" ]] && cmd "{\"command\": \"next\", \"id\": \"idle-$RANDOM-$RANDOM\"}"
  sleep $2
  c1=$(cpu)
  curl -s "$BASE/api/v1/status" | python3 -I -c '
import json, sys
label, secs, c0, c1 = sys.argv[1], float(sys.argv[2]), float(sys.argv[3]), float(sys.argv[4])
d = json.load(sys.stdin).get("debug", {}); h = d.get("hitches", {}); s = d.get("steps", {})
lay = "  ".join("%s %.0f/s (%.2f ms each)" % (k.split(".", 1)[1], v["count"] / secs, v["totalMs"] / max(1, v["count"])) for k, v in sorted(s.items()) if k.startswith("layout."))
print("%-40s CPU %4.1f %%   frames >50 ms: %d, worst %.0f ms   %s" % (label, 100 * (c1 - c0) / secs, h.get("over50ms", -1), h.get("worstMs", -1), lay))
' "$1" "$2" "$c0" "$c1" | tee -a "$REPORT"
}

launch -DrommerTestHitchMeter YES -DrommerTestAppearance darkAqua; findport || { echo "no agent API" >&2; exit 1; }
front
D=$(post /api/v1/documents '{"name": "Agents at Work"}' | j 'd["document"]["id"]')
up() { curl -s -X POST $H -H 'Content-Type: image/png' --data-binary @"$ART/$1.png" "$BASE/api/v1/documents/$D/media?name=$1.png" | j 'd["asset"]["id"]'; }
HERO=$(up hero); CHART=$(up chart); FLOW=$(up flow); HAND=$(up handover)
post /api/v1/documents/$D/steps '{"steps": [{"op": "appearance_set", "params": {"background": "ocean", "intensity": 70, "moving": true}},
  {"op": "slide_add", "params": {"fields": {"title": "Agents at Work", "media": {"kind": "image", "asset": "'$HERO'"}, "notes": ["Open with the question"]}}},
  {"op": "slide_add", "params": {"fields": {"title": "Where the hours go", "media": {"kind": "image", "asset": "'$CHART'"}, "transition": "glide"}}},
  {"op": "slide_add", "params": {"fields": {"title": "From asking to handing over", "media": {"kind": "image", "asset": "'$FLOW'"}, "transition": "glide"}}},
  {"op": "slide_add", "params": {"fields": {"title": "You stay in charge", "media": {"kind": "image", "asset": "'$HAND'"}, "transition": "glide"}}}]}' >/dev/null
sleep 1.5
say "$(git log --oneline -1)"
present() {
  idle; front
  menu "Play" "Present" >/dev/null; sleep 1.5
  local i; for i in {1..10}; do "$BIN/axpress" --pid "$PID" preflightPresent >/dev/null 2>&1 && break; sleep 0.5; done
  sleep 2.5
  press "allowAgentControl" >/dev/null; sleep 2   # past the sheet's close a second after Present
}
stoppresenting() { idle; front; menu "Play" "Stop Presenting" >/dev/null; sleep 2; }

measure "the talk window, not presenting" 5
present
measure "as it is: a still slide" 5
measure "as it is: one entrance (Glide)" 1.5 next
stoppresenting
post /api/v1/documents/$D/steps '{"steps": [{"op": "appearance_set", "params": {"moving": false}}]}' >/dev/null
present
measure "background still: a still slide" 5
measure "background still: one entrance" 1.5 next
stoppresenting
post /api/v1/documents/$D/steps '{"steps": [{"op": "appearance_set", "params": {"moving": true}}]}' >/dev/null
dbg next-preview-off
present
measure "no next preview: a still slide" 5
measure "no next preview: one entrance" 1.5 next
stoppresenting
dbg next-preview-on
quitapp
say "e2e-present-idle: done"
