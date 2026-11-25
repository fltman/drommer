#!/bin/zsh
# Performance with a big invented talk, part 2 (windows, ≤6 min): the 250-slide talk scripts/perf.sh made
# (build/perf/Big Invented Talk.drommer, invented text and generated pictures), opened in a run copy of today's build.
# Measures how long the talk takes to open, memory (physical footprint) at each stage, scrolling the slide list, the
# stage's transitions (Next ×20), and a save after one small edit. Frame hitches come from Instruments' Animation
# Hitches trace when xctrace may attach (it needs developer mode or Anders's yes); the main thread's answers to
# GET /api/v1/status every 20 ms (scripts/perf-poll.py) are measured either way. Drömmer's own windows only; nothing
# is pictured. Under the GUI lock, Anders idle 90 s, after scripts/perf.sh (not under the GUI lock):
#   ~/Projekt/the-apps/tools/with-gui-lock.sh drommer -- scripts/e2e-perf.sh
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
BIN="$ROOT/build/perf/bin"
SRC="$ROOT/build/perf/Big Invented Talk.drommer"
for h in axwait axscroll footprint; do [[ -x "$BIN/$h" ]] || { echo "Run scripts/perf.sh first (no $BIN/$h)." >&2; exit 1; }; done
[[ -d "$SRC" ]] || { echo "Run scripts/perf.sh first (no talk)." >&2; exit 1; }
avail=$(df -k /System/Volumes/Data | awk 'NR==2{print int($4/1048576)}')
(( avail >= 5 )) || { echo "The startup disk has under 5 GB free; not now." >&2; exit 75; }
OUT="$ROOT/build/e2e-perf"
source scripts/e2e-common.zsh
idle
# Another Drömmer Debug app running would take the talk instead of the run copy (Launch Services opens it in the
# running one with the same bundle id): not now.
if pgrep -f 'com.brattoo.drommer.debug|Drommer.app/Contents/MacOS/Drommer' >/dev/null; then echo "another Drömmer is running; not now" >&2; exit 75; fi
# The talk is a copy (the save changes it), next to the run's output, on disk.
TALKDIR="$ROOT/build/e2e-perf-talk"; rm -rf "$TALKDIR"; mkdir -p "$TALKDIR"
TALK="$TALKDIR/Big Invented Talk.drommer"; cp -R "$SRC" "$TALK"
REPORT="$OUT/report.txt"; : > "$REPORT"
say() { echo "$*" | tee -a "$REPORT"; }
mem() { say "memory ${(r:22:)1} $("$BIN/footprint" "$PID")"; }
poll() { python3 -I scripts/perf-poll.py "$BASE" "$1" "$2" "$OUT/poll-$2.txt" | tee -a "$REPORT"; }
# trace <name> <seconds>: Animation Hitches attached to the app, in the background; TRACE_PID is its pid, or empty
# when xctrace can't attach (then said once and not tried again). A watchdog stops it 40 s after its limit.
XCTRACE_OK=1; TRACE_PID=""
trace() {
  TRACE_PID=""
  (( XCTRACE_OK )) || return 0
  xcrun xctrace record --template "Animation Hitches" --attach "$PID" --time-limit "${2}s" --no-prompt \
    --output "$OUT/$1.trace" >"$OUT/$1.xctrace.log" 2>&1 &
  TRACE_PID=$!
  local t=$TRACE_PID lim=$(( $2 + 40 ))
  ( sleep $lim; kill -0 $t 2>/dev/null && kill -INT $t ) &!
  sleep 4   # xctrace takes a few seconds to start recording
  if ! kill -0 $TRACE_PID 2>/dev/null; then
    XCTRACE_OK=0; TRACE_PID=""
    say "xctrace couldn't attach ($(tail -1 "$OUT/$1.xctrace.log")); the main thread's answers are measured instead"
  fi
}
endtrace() {
  [[ -n "$TRACE_PID" ]] || return 0
  wait $TRACE_PID 2>/dev/null || true
  [[ -d "$OUT/$1.trace" ]] && say "trace: $OUT/$1.trace" || say "trace $1: none written ($(tail -1 "$OUT/$1.xctrace.log"))"
}

launch; findport || { echo "no agent API" >&2; exit 1; }
mem "at launch"
idle; front
# Opening: from Launch Services' open (as a double-click in the Finder) until the talk's window is there, then until
# the agent API lists its 250 slides.
ms=$("$BIN/axwait" --pid "$PID" "Big Invented Talk" 60 -- /usr/bin/open -a "$APP" "$TALK") || { say "the talk's window didn't open within 60 s"; quitapp; exit 1; }
say "open: window after ${ms} ms"
D=""
for i in {1..200}; do
  D=$(curl -s "$BASE/api/v1/documents" | j 'next((x["id"] for x in d["documents"] if x.get("slides") == 250), "")' 2>/dev/null || true)
  [[ -n "$D" ]] && break; sleep 0.05
done
[[ -n "$D" ]] || { say "the agent API doesn't list the 250-slide talk"; quitapp; exit 1; }
say "open: the API lists 250 slides $(( i * 50 )) ms or less after the window"
poll 5 "settling after open"
mem "after open"

# Scrolling the slide list, top to bottom and back, 4 s each way.
idle; front
trace scroll 14
python3 -I scripts/perf-poll.py "$BASE" 10 "scrolling (main thread)" "$OUT/poll-scroll.txt" >"$OUT/poll-scroll.line" &
POLL=$!
"$BIN/axscroll" --pid "$PID" "Big Invented Talk" 160 8 | tee -a "$REPORT" || say "the slide list couldn't be scrolled"
wait $POLL; cat "$OUT/poll-scroll.line" | tee -a "$REPORT"
endtrace scroll
mem "after scrolling"

# Presenting: the stage in a window on the main screen, Next ×20 through slides with a photo each.
menu "Play" "Present"; sleep 1.5
press "preflightPresent"; sleep 2.5
press "allowAgentControl"; sleep 0.5
cmd() { curl -s -X POST $H -H 'Content-Type: application/json' -d "$1" "$BASE/api/v1/presentation/commands"; }
trace present 22
python3 -I scripts/perf-poll.py "$BASE" 16 "transitions (main thread)" "$OUT/poll-present.txt" >"$OUT/poll-present.line" &
POLL=$!
for n in {1..20}; do
  s=$(python3 -I -c 'import time; print(time.time_ns())')
  cmd '{"command": "next"}' >/dev/null
  e=$(python3 -I -c 'import time; print(time.time_ns())')
  echo "next $n: $(( (e - s) / 1000000 )) ms" >> "$OUT/next.txt"
  sleep 0.7
done
wait $POLL; cat "$OUT/poll-present.line" | tee -a "$REPORT"
say "next: worst $(sort -t: -k2 -n "$OUT/next.txt" | tail -1)"
endtrace present
mem "while presenting"
menu "Play" "Stop Presenting"; sleep 1.5
mem "after presenting"

# A save after one small edit (the agent API's slide_update, then File › Save), with the main thread polled through
# the edit, any autosave it starts, and the save.
FIRST=$(curl -s "$BASE/api/v1/documents/$D" | j 'd["document"]["talk"]["slides"][0]["id"]' 2>/dev/null || true)
python3 -I scripts/perf-poll.py "$BASE" 14 "edit + save (main thread)" "$OUT/poll-save.txt" >"$OUT/poll-save.line" &
POLL=$!
sleep 1
if [[ -n "$FIRST" ]]; then
  post "/api/v1/documents/$D/steps" '{"steps": [{"op": "slide_update", "params": {"id": "'$FIRST'", "fields": {"title": "Invented slide 1, edited"}}}]}' >/dev/null
else say "no first slide id; the edit is the talk settings' title"; fi
sleep 2
menu "File" "Save"
wait $POLL; cat "$OUT/poll-save.line" | tee -a "$REPORT"
mem "after saving"
python3 -I - "$TALK" <<'PY' | tee -a "$REPORT"
import json, os, sys
m = json.load(open(os.path.join(sys.argv[1], "manifest.json")))
s = m["talk"]["slides"][0]
print("saved title:", s.get("content", s).get("title"))
PY

quitapp
say "report: $REPORT"
echo "e2e-perf: done"
