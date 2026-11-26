#!/bin/zsh
# Performance with a big invented talk, part 2 (windows, ≤6 min): the 250-slide talk scripts/perf.sh made
# (build/perf/Big Invented Talk.drommer, invented text and generated pictures), opened in a run copy of today's build.
# Runs in the guest copy (its own container, cleaned afterwards). Measures how long the talk takes to open, memory (physical footprint) at each stage, scrolling the slide list, the
# stage's transitions (Next ×20), a save after one small edit, and a new talk's first write (120 photos, every byte new,
# through the Debug save hook). Hitches are measured as the main thread's answers
# to GET /api/v1/status (scripts/perf-poll.py), each phase twice, polled every 20 ms and every 200 ms, since the polls
# are main-thread work themselves. Instruments (xctrace --attach) needs Developer Mode, which stays off (a security
# setting), so it is tried only with DROMMER_XCTRACE=1 on a Mac where that is already allowed. Drömmer's own windows only; nothing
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
# The guest copy (com.brattoo.drommer.debug.guest): its own container, cleaned afterwards, so nothing of this run
# touches the Debug build's own settings, autosaves or talks.
APP=$(scripts/guest-copy.sh) || { echo "no guest copy" >&2; exit 1; }
CONTAINER="$HOME/Library/Containers/com.brattoo.drommer.debug.guest/Data"
source scripts/e2e-common.zsh
idle
# Another Drömmer Debug app running would take the talk instead of the run copy (Launch Services opens it in the
# running one with the same bundle id): not now.
if pgrep -f 'com.brattoo.drommer.debug|Drommer.app/Contents/MacOS/Drommer' >/dev/null; then echo "another Drömmer is running; not now" >&2; exit 75; fi
# The talk is a copy (the save changes it), next to the run's output, on disk.
TALKDIR="$ROOT/build/e2e-perf-talk"; rm -rf "$TALKDIR"; mkdir -p "$TALKDIR"
TALK="$TALKDIR/Big Invented Talk.drommer"; cp -R "$SRC" "$TALK"
REPORT="$OUT/report.txt"; : > "$REPORT"
[[ -n "${DROMMER_E2E_ANDERS_SAID_GO:-}" ]] && echo "run on Anders's word in the session window (DROMMER_E2E_ANDERS_SAID_GO): no idle wait; stops if he uses the Mac again" | tee -a "$REPORT"
# DROMMER_PERF_SHORT=1: the run that has to fit between Anders leaving and his screen locking: one scrolling round,
# Next with and without decoding ahead, no A/B (settled 2026-11-26: the blur isn't it); the saves, autosave and memory stay.
SHORT=${DROMMER_PERF_SHORT:-0}
say() { echo "$*" | tee -a "$REPORT"; }
mem() { say "memory ${(r:22:)1} $("$BIN/footprint" "$PID")"; }
poll() { python3 -I scripts/perf-poll.py "$BASE" "$1" "$2" "$OUT/poll-$2.txt" | tee -a "$REPORT"; }
# trace <name> <seconds>: Animation Hitches attached to the app, in the background; TRACE_PID is its pid, or empty
# when xctrace can't attach (then said once and not tried again). A watchdog stops it 40 s after its limit.
XCTRACE_OK=${DROMMER_XCTRACE:-0}; TRACE_PID=""
(( XCTRACE_OK )) || say "xctrace: not tried (Developer Mode stays off); hitches from the main thread's answers only"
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

# hitches <label> <since>: the Debug build's frame gaps (-DrommerTestHitchMeter) counted since the snapshot <since>
# (from snap); the worst gap is the worst since launch, as the meter never resets.
snap() { curl -s "$BASE/api/v1/status" | j 'json.dumps(d.get("debug", {}))'; }
hitches() {
  python3 -I - "$BASE" "$1" "$2" <<'PY2' | tee -a "$REPORT"
import json, sys, urllib.request
base, label, before = sys.argv[1], sys.argv[2], json.loads(sys.argv[3] or "{}")
debug = json.load(urllib.request.urlopen(base + "/api/v1/status")).get("debug", {})
a, b = before.get("hitches"), debug.get("hitches")
if not b or not a:
    print("%-34s no hitch meter in this build" % label)
else:
    d = {k: b[k] - a.get(k, 0) for k in ("frames", "over50ms", "over100ms", "over250ms", "pauses")}
    print("%-34s %5d frames  >50 ms: %3d  >100 ms: %3d  >250 ms: %3d  (worst since launch %.0f ms)" % (
        label, d["frames"], d["over50ms"], d["over100ms"], d["over250ms"], b["worstMs"]))
    # The named steps in this phase (StepTimings): how often, their average, and the worst since launch.
    sa, sb = before.get("steps", {}), debug.get("steps", {})
    parts = []
    for name in sorted(sb):
        n = sb[name]["count"] - sa.get(name, {}).get("count", 0)
        if n > 0:
            total = sb[name]["totalMs"] - sa.get(name, {}).get("totalMs", 0)
            parts.append("%s %d× %.1f ms (worst %.0f)" % (name, n, total / n, sb[name]["worstMs"]))
    if parts:
        print("%-34s %s" % ("  steps", "; ".join(parts)))
PY2
}
launch -DrommerTestHitchMeter YES; findport || { echo "no agent API" >&2; exit 1; }
# Everything after this needs the guest frontmost (safemenu, axpress: frontmost pid only). An app that holds the focus
# (Terminal left in front, 2026-11-26) can refuse it: stop now, and say so, rather than after a minute of waiting.
front
frontmost=$(swift - <<'SWIFT'
import AppKit
let a = NSWorkspace.shared.frontmostApplication
print("\(a?.processIdentifier ?? 0) \(a?.localizedName ?? "?")")
SWIFT
)
if [[ "${frontmost%% *}" != "$PID" ]]; then
  if [[ "${frontmost#* }" == loginwindow ]]; then say "the screen is locked: no app can come to the front; run again once it is unlocked."
  else say "the guest can't come to the front: ${frontmost#* } holds the focus. Leave the Finder in front before stepping away, then run again."; fi
  stopapp; sleep 1; scripts/guest-clean.sh >/dev/null 2>&1
  exit 75
fi
mem "at launch"
S_OPEN=$(snap)
# The agent server's idle close, both ways, in the background while the run goes on (about 50 s).
python3 -I scripts/perf-idle.py "${BASE##*:}" > "$OUT/idle.txt" 2>&1 &
IDLE=$!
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
hitches "frames, opening" "$S_OPEN"
mem "after open"

# Scrolling the slide list, top to bottom and back, 4 s each way; twice (polled every 20 ms, then every 200 ms).
idle; front
trace scroll 24
for every in $( (( SHORT )) && echo 20 || echo 20 200 ); do
  python3 -I scripts/perf-poll.py "$BASE" 10 "scrolling, polled every ${every} ms" "$OUT/poll-scroll-$every.txt" $every >"$OUT/poll-scroll.line" &
  POLL=$!
  S0=$(snap)
  "$BIN/axscroll" --pid "$PID" "Big Invented Talk" 160 8 | tee -a "$REPORT" || say "the slide list couldn't be scrolled"
  hitches "frames, scrolling (poll ${every} ms)" "$S0"
  wait $POLL; cat "$OUT/poll-scroll.line" | tee -a "$REPORT"
done
endtrace scroll
mem "after scrolling"

# Presenting: the stage in a window on the main screen, Next ×20 through slides with a photo each.
S_PRESENT=$(snap)
menu "Play" "Present"; sleep 1.5
press "preflightPresent"; sleep 2.5
hitches "frames, starting to present" "$S_PRESENT"
press "allowAgentControl"; sleep 0.5
cmd() { curl -s -X POST $H -H 'Content-Type: application/json' -d "$1" "$BASE/api/v1/presentation/commands"; }
trace present 60
# Three rounds of 20 Nexts, each on new slides (so no round finds the last one's pictures decoded): pictures decoded
# as they come on (the "before"), then decoded ahead, then decoded ahead and polled every 200 ms.
rounds=("off 20" "on 20" "on 200"); (( SHORT )) && rounds=("off 20" "on 20")
for round in "${rounds[@]}"; do
  ahead=${round% *} every=${round#* }
  post /api/v1/debug/prefetch-$ahead '{}' >/dev/null
  python3 -I scripts/perf-poll.py "$BASE" 16 "Next ×20, ahead $ahead, poll $every ms" "$OUT/poll-present-$ahead-$every.txt" $every >"$OUT/poll-present.line" &
  POLL=$!
  S0=$(snap)
  for n in {1..20}; do
    s=$(python3 -I -c 'import time; print(time.time_ns())')
    cmd '{"command": "next"}' >/dev/null
    e=$(python3 -I -c 'import time; print(time.time_ns())')
    echo "next $n: $(( (e - s) / 1000000 )) ms" >> "$OUT/next.txt"
    sleep 0.7
  done
  hitches "frames, Next ×20, ahead $ahead, poll $every" "$S0"
  wait $POLL; cat "$OUT/poll-present.line" | tee -a "$REPORT"
  say "next (ahead $ahead, poll $every ms): worst $(sort -t: -k2 -n "$OUT/next.txt" | tail -1)"; rm -f "$OUT/next.txt"
done
endtrace present
mem "while presenting"

# A/B for the hitches at Next: the same 20 Nexts on new slides with Glide (no blur), then with Dream Light but no next
# preview in the presenter window. A presented talk is a frozen copy, so each variant presents again. The talk is this
# run's copy; its own transition is put back with appearance_set afterwards.
ORIG=$(curl -s "$BASE/api/v1/documents/$D" | j 'd["document"]["talk"]["appearance"]["transition"]')
appearance() { post "/api/v1/documents/$D/steps" '{"steps": [{"op": "appearance_set", "params": {"transition": "'$1'"}}]}' >/dev/null; }
present_again() {  # present_again <step>
  menu "Play" "Stop Presenting"; sleep 1.5
  menu "Play" "Present"; sleep 1.5
  press "preflightPresent"; sleep 2.5
  press "allowAgentControl"; sleep 0.5
  cmd '{"command": "goto", "step": '$1'}' >/dev/null; sleep 1.5
}
ab_round() {  # ab_round <label>
  python3 -I scripts/perf-poll.py "$BASE" 16 "Next ×20, $1" "$OUT/poll-ab.txt" 20 >"$OUT/poll-ab.line" &
  local poll=$! s0=$(snap)
  for n in {1..20}; do cmd '{"command": "next"}' >/dev/null; sleep 0.7; done
  hitches "frames, Next ×20, $1" "$s0"
  wait $poll; cat "$OUT/poll-ab.line" | tee -a "$REPORT"
}
if (( ! SHORT )); then
appearance glide
present_again 120
ab_round "Glide (no blur)"
appearance "$ORIG"
post /api/v1/debug/next-preview-off '{}' >/dev/null
present_again 160
ab_round "Dream Light, no next preview"
post /api/v1/debug/next-preview-on '{}' >/dev/null
say "transition put back: $(curl -s "$BASE/api/v1/documents/$D" | j 'd["document"]["talk"]["appearance"]["transition"]') (was $ORIG)"
fi
mem "while presenting (A/B)"

# Autosave while presenting waits (until Stop or a quiet minute); ⌘S saves at once. The edits are on this run's copy.
title_on_disk() { python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1] + "/manifest.json")); s=m["talk"]["slides"][0]; print(s.get("content", s).get("title"))' "$TALK"; }
held_count() { curl -s "$BASE/api/v1/status" | j 'd.get("debug", {}).get("steps", {}).get("autosave.held", {}).get("count", 0)'; }
SLIDE0=$(curl -s "$BASE/api/v1/documents/$D" | j 'd["document"]["talk"]["slides"][0]["id"]')
retitle() { post "/api/v1/documents/$D/steps" '{"steps": [{"op": "slide_update", "params": {"id": "'$SLIDE0'", "fields": {"title": "'$1'"}}}]}' >/dev/null; }
mem "presenting, before saves"
h0=$(held_count); before=$(title_on_disk)
retitle "Edited while presenting"
post /api/v1/debug/autosave "{\"document\": \"$D\"}" >/dev/null; sleep 2
held=$(( $(held_count) - h0 )); during=$(title_on_disk)
post /api/v1/debug/save "{\"document\": \"$D\"}" >/dev/null; sleep 2   # ⌘S
saved=$(title_on_disk)
mem "after ⌘S, mid-talk"
retitle "Autosaved after Stop"
post /api/v1/debug/autosave "{\"document\": \"$D\"}" >/dev/null; sleep 1
menu "Play" "Stop Presenting"; sleep 1.5
mem "right after Stop"
curl -s "$BASE/api/v1/status" | j '"  " + json.dumps(d.get("debug", {}).get("memory", {}))' | tee -a "$REPORT"
for i in {1..40}; do [[ "$(title_on_disk)" == "Autosaved after Stop" ]] && break; sleep 1; done
after=$(title_on_disk)
mem "after the held autosave"
ok=FAIL; [[ "$held" -ge 1 && "$during" == "$before" && "$saved" == "Edited while presenting" && "$after" == "Autosaved after Stop" ]] && ok=ok
say "autosave while presenting: $ok (held $held×; on disk during the talk \"$during\", after ⌘S \"$saved\", after Stop \"$after\" in ${i} s)"
menu "Play" "Present"; sleep 1.5; press "preflightPresent"; sleep 2   # back to presenting, for the steps below
menu "Play" "Stop Presenting"; sleep 1.5
mem "after presenting"
curl -s "$BASE/api/v1/status" | j '"memory after presenting: " + json.dumps(d.get("debug", {}).get("memory", {}))' | tee -a "$REPORT"
post /api/v1/debug/pressure-relief '{}' | j '"malloc pressure relief: " + json.dumps(d)' | tee -a "$REPORT"

# A save after one small edit (the agent API's slide_update, then File › Save), with the main thread polled through
# the edit, any autosave it starts, and the save.
FIRST=$(curl -s "$BASE/api/v1/documents/$D" | j 'd["document"]["talk"]["slides"][0]["id"]' 2>/dev/null || true)
python3 -I scripts/perf-poll.py "$BASE" 14 "edit + save, polled every 20 ms" "$OUT/poll-save.txt" 20 >"$OUT/poll-save.line" &
POLL=$!
S0=$(snap)
sleep 1
if [[ -n "$FIRST" ]]; then
  post "/api/v1/documents/$D/steps" '{"steps": [{"op": "slide_update", "params": {"id": "'$FIRST'", "fields": {"title": "Invented slide 1, edited"}}}]}' >/dev/null
else say "no first slide id; the edit is the talk settings' title"; fi
sleep 2
menu "File" "Save"
wait $POLL; cat "$OUT/poll-save.line" | tee -a "$REPORT"
hitches "frames, edit + save" "$S0"
mem "after saving"
python3 -I - "$TALK" <<'PY' | tee -a "$REPORT"
import json, os, sys
m = json.load(open(os.path.join(sys.argv[1], "manifest.json")))
s = m["talk"]["slides"][0]
print("saved title:", s.get("content", s).get("title"))
PY

# An edit during a save (the window is let go as soon as the snapshot is taken): the save holds 2 s before its bytes
# (Debug), an edit comes in meanwhile; the save has the old title, the talk stays edited, the next save has the new.
manifest_title() { python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1] + "/manifest.json")); s=m["talk"]["slides"][0]; print(s.get("content", s).get("title"))' "$TALK"; }
edit_first() { post "/api/v1/documents/$D/steps" '{"steps": [{"op": "slide_update", "params": {"id": "'$FIRST'", "fields": {"title": "'$1'"}}}]}' >/dev/null; }
edited() { curl -s "$BASE/api/v1/documents" | j 'next(x["edited"] for x in d["documents"] if x["id"] == "'$D'")'; }
if [[ -n "$FIRST" ]]; then
  post /api/v1/debug/slow-save-on '{}' >/dev/null
  edit_first "Saved title"
  post /api/v1/debug/save "{\"document\": \"$D\"}" >/dev/null
  sleep 0.5
  t0=$(python3 -I -c 'import time; print(time.time())')
  edit_first "Edited during the save"
  t1=$(python3 -I -c 'import time; print(time.time())')
  sleep 3
  in_save=$(manifest_title); still=$(edited)
  post /api/v1/debug/slow-save-off '{}' >/dev/null
  post /api/v1/debug/save "{\"document\": \"$D\"}" >/dev/null
  sleep 2
  next_save=$(manifest_title); after=$(edited)
  ok=FAIL; [[ "$in_save" == "Saved title" && "$still" == True && "$next_save" == "Edited during the save" && "$after" == False ]] && ok=ok
  say "edit during a save: $ok (the edit answered in $(python3 -I -c "print(round(($t1 - $t0) * 1000))") ms; the save had \"$in_save\", edited after it: $still; the next save had \"$next_save\", edited: $after)"
fi

# A new talk's first write (every byte new): 120 of the big talk's photos in a new talk, saved through the Debug hook
# to a fixed file in this app's own container (no panel), the same save path a person's save takes, with the main
# thread's answers and frames measured while it writes.
D2=$(post /api/v1/documents '{"name": "First Write"}' | j 'd["document"]["id"]')
STEPS="" n=0
for f in "$SRC"/media/*.jpg(N[1,120]); do
  A=$(curl -s -X POST $H -H 'Content-Type: image/jpeg' --data-binary @"$f" "$BASE/api/v1/documents/$D2/media?name=photo-$n.jpg" | j 'd["asset"]["id"]')
  STEPS+="${STEPS:+,}{\"op\": \"slide_add\", \"params\": {\"fields\": {\"title\": \"Photo $n\", \"media\": {\"kind\": \"image\", \"asset\": \"$A\"}}}}"
  n=$(( n + 1 ))
done
post "/api/v1/documents/$D2/steps" "{\"steps\": [$STEPS]}" >/dev/null
say "first write: a new talk with $n photos"
WRITTEN="$CONTAINER/tmp/first-write-$D2.drommer"
python3 -I scripts/perf-poll.py "$BASE" 12 "first write, polled every 20 ms" "$OUT/poll-first.txt" 20 >"$OUT/poll-first.line" &
POLL=$!
S0=$(snap)
sleep 1
t0=$(python3 -I -c 'import time; print(time.time())')
post /api/v1/debug/save-to-container "{\"document\": \"$D2\"}" >/dev/null
for i in {1..400}; do [[ -f "$WRITTEN/manifest.json" ]] && break; sleep 0.05; done
t1=$(python3 -I -c 'import time; print(time.time())')
if [[ -f "$WRITTEN/manifest.json" ]]; then
  say "first write: on disk after $(python3 -I -c "print(round(($t1 - $t0) * 1000))") ms, $(du -sm "$WRITTEN" | cut -f1) MB"
else say "first write: no file after 20 s"; fi
wait $POLL; cat "$OUT/poll-first.line" | tee -a "$REPORT"
hitches "frames, first write" "$S0"
# Duplicate (File › Duplicate goes through writeSafely too): a new talk with the same 120 slides.
DUP=$(post /api/v1/debug/duplicate "{\"document\": \"$D2\"}" | j 'd.get("duplicated", "")')
dupslides=$(curl -s "$BASE/api/v1/documents" | j 'next((x["slides"] for x in d["documents"] if x["id"] == "'$DUP'"), 0)' 2>/dev/null || echo 0)
[[ -n "$DUP" && "$dupslides" == "$n" ]] && say "duplicate: ok ($dupslides slides)" || say "duplicate: FAIL (\"$DUP\", $dupslides slides)"
# The test's own file, in the app's own container, goes again.
[[ "$WRITTEN" == "$CONTAINER/tmp/first-write-"*.drommer ]] && rm -rf "$WRITTEN"

wait $IDLE 2>/dev/null; cat "$OUT/idle.txt" | tee -a "$REPORT"
quitapp
# AppKit's warning that a table view was changed during its own update (a future assert): how often this run, and when.
say "NSTableView reentrancy warnings: $(grep -c 'reentrant operation in its NSTableView delegate' "$OUT/app.log" 2>/dev/null || echo 0) ($(grep 'reentrant operation in its NSTableView delegate' "$OUT/app.log" | cut -c12-23 | tr '\n' ' '))"
# Which table warns at open: the talk opened again, once with the slide list hidden and once with the inspector hidden
# (Debug flags), each time counting the warnings in its own launch.
probe() {  # probe <label> <flag>
  local before; before=$(grep -c 'reentrant operation in its NSTableView delegate' "$OUT/app.log" 2>/dev/null) || true
  launch -DrommerTestHitchMeter YES -$2 YES; findport || { say "probe $1: no API"; return; }
  front
  /usr/bin/open -a "$APP" "$TALK"; sleep 6
  quitapp >/dev/null
  local after; after=$(grep -c 'reentrant operation in its NSTableView delegate' "$OUT/app.log" 2>/dev/null) || true
  say "reentrancy at open, $1: $(( ${after:-0} - ${before:-0} ))"
}
probe "slide list hidden" DrommerTestHideSlides
probe "inspector hidden" DrommerTestHideInspector
# The guest's own container goes again (scripts/guest-clean.sh: only com.brattoo.drommer.debug.guest).
sleep 1
scripts/guest-clean.sh >/dev/null 2>&1 && say "guest cleaned" || say "guest not cleaned (still running?)"
say "report: $REPORT"
echo "e2e-perf: done"
