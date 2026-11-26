#!/bin/zsh
# Two short checks with the 250-slide talk (build/perf), in the guest copy (cleaned after), under the GUI lock, Anders
# idle 90 s; Drömmer's own windows only, nothing pictured (≤3 min):
#   1. Present → Next ×5 → Stop, eight times, memory after each Stop with what is still alive (debug.memory: windows,
#      documents, live objects); then a fresh launch without the hitch meter, three cycles, memory only. One-time caches
#      level off; a leak grows. The criterion: after the second cycle, under 2 MB more per cycle.
#   2. Which of the slide list's modifiers gives AppKit's "reentrant operation in its NSTableView delegate" warning at
#      open: the talk opened in fresh launches with none, each one alone, and all (-DrommerTestSlideListMods).
#   ~/Projekt/the-apps/tools/with-gui-lock.sh drommer -- scripts/e2e-probe.sh
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
BIN="$ROOT/build/perf/bin"
SRC="$ROOT/build/perf/Big Invented Talk.drommer"
[[ -x "$BIN/footprint" && -d "$SRC" ]] || { echo "Run scripts/perf.sh first." >&2; exit 1; }
OUT="$ROOT/build/e2e-probe"
APP=$(scripts/guest-copy.sh) || { echo "no guest copy" >&2; exit 1; }
source scripts/e2e-common.zsh
idle
REPORT="$OUT/report.txt"; : > "$REPORT"
say() { echo "$*" | tee -a "$REPORT"; }
[[ -n "${DROMMER_E2E_ANDERS_SAID_GO:-}" ]] && say "run on Anders's word in the session window (DROMMER_E2E_ANDERS_SAID_GO): no idle wait; stops if he uses the Mac again"
TALKDIR="$ROOT/build/e2e-probe-talk"; rm -rf "$TALKDIR"; mkdir -p "$TALKDIR"
TALK="$TALKDIR/Big Invented Talk.drommer"; cp -R "$SRC" "$TALK"
warnings() { local n; n=$(grep -c 'reentrant operation in its NSTableView delegate' "$OUT/app.log" 2>/dev/null) || true; echo "${n:-0}"; }
in_front() {  # the guest is frontmost, or the run stops (safemenu and axpress need it); with Anders at the Mac (he
  # said go), up to 20 s for him to click the guest's window if macOS keeps another app in front
  front
  local f tries=$(( ${+DROMMER_E2E_ANDERS_SAID_GO} ? 20 : 1 ))
  for (( k = 0; k < tries; k++ )); do
    f=$(swift - <<'SWIFT'
import AppKit
let a = NSWorkspace.shared.frontmostApplication
print("\(a?.processIdentifier ?? 0) \(a?.localizedName ?? "?")")
SWIFT
)
    if [[ "${f%% *}" == "$PID" ]]; then GO_GRACE_UNTIL=$(( $(date +%s) + 5 )); return 0; fi   # a click to get here is not "using the Mac"
    (( tries > 1 )) && { (( k == 0 )) && echo "click the Drömmer window to bring it to the front"; sleep 1; }
  done
  say "the guest can't come to the front: ${f#* } holds the focus"; stopapp; sleep 1; scripts/guest-clean.sh >/dev/null 2>&1; exit 75
}
open_talk() {  # opens the talk and waits until the API lists its 250 slides
  /usr/bin/open -a "$APP" "$TALK"
  for i in {1..100}; do
    [[ "$(curl -s "$BASE/api/v1/documents" | j 'any(x.get("slides") == 250 for x in d["documents"])' 2>/dev/null)" == True ]] && return 0
    sleep 0.1
  done
  say "the talk didn't open"; return 1
}
cmd() { curl -s -X POST $H -H 'Content-Type: application/json' -d "$1" "$BASE/api/v1/presentation/commands"; }

# 1. Present → Next ×5 → Stop, five times.
launch -DrommerTestHitchMeter YES; findport || exit 1
in_front
open_talk; sleep 2
alive() { curl -s "$BASE/api/v1/status" | j 'json.dumps({k: v for k, v in d.get("debug", {}).get("memory", {}).items() if k != "footprintMB"})'; }
say "memory before presenting   $("$BIN/footprint" "$PID")   $(alive)"
foot=()
for c in {1..8}; do
  menu "Play" "Present" >/dev/null; sleep 1.5
  press "preflightPresent" >/dev/null; sleep 2
  press "allowAgentControl" >/dev/null; sleep 0.3
  for n in {1..5}; do cmd '{"command": "next"}' >/dev/null; sleep 0.5; done
  menu "Play" "Stop Presenting" >/dev/null; sleep 1.5
  f=$("$BIN/footprint" "$PID"); foot+=("${f% MB}")
  say "memory after cycle $c        $f   $(alive)"
done
quitapp >/dev/null
# The growth per cycle after the second (the criterion: under 2 MB).
python3 -I -c 'import sys; v=[float(x) for x in sys.argv[1:]]; g=(v[-1]-v[1])/(len(v)-2); print("growth after cycle 2: %.1f MB per cycle (%s)" % (g, "ok" if g < 2 else "LEAK"))' "${foot[@]}" | tee -a "$REPORT"
# The same without the hitch meter (its display link is the one thing on only in these runs).
launch; findport || exit 1
in_front
open_talk; sleep 2
for c in {1..3}; do
  menu "Play" "Present" >/dev/null; sleep 1.5
  press "preflightPresent" >/dev/null; sleep 2
  press "allowAgentControl" >/dev/null; sleep 0.3
  for n in {1..5}; do cmd '{"command": "next"}' >/dev/null; sleep 0.5; done
  menu "Play" "Stop Presenting" >/dev/null; sleep 1.5
  say "no meter: memory after cycle $c   $("$BIN/footprint" "$PID")"
done
quitapp >/dev/null

# 2. Which part of the slide list gives the warning at open (PROBE_LIST=1). 2026-11-26: with the slide list hidden 0,
# and not one of move, menu, drop or overlay; now the List's own parts (selection, plain, commands), and a talk of 10
# slides beside the 250 to see whether the number of rows matters.
if (( ${PROBE_LIST:-0} )); then
  SMALL="$TALKDIR/Ten Invented Slides.drommer"; cp -R "$SRC" "$SMALL"
  python3 -I - "$SMALL" <<'PY2'
import json, os, sys
p = sys.argv[1]
m = json.load(open(os.path.join(p, "manifest.json")))
t = m["talk"]
t["slides"] = t["slides"][:10]
used = set()
for s in t["slides"]:
    for c in [s["content"]] + [x["content"] for x in s.get("subslides", [])]:
        media = c.get("media") or {}
        if isinstance(media, dict) and "asset" in media: used.add(media["asset"])
        if c.get("backgroundFilm"): used.add(c["backgroundFilm"])
t["assets"] = [a for a in t["assets"] if a["id"] in used]
json.dump(m, open(os.path.join(p, "manifest.json"), "w"))
PY2
  probe_open() {  # probe_open <label> <talk> <parts>
    local w0=$(warnings)
    launch -DrommerTestHitchMeter YES -DrommerTestSlideListMods "$3"; findport || { say "$1: no API"; return; }
    in_front
    /usr/bin/open -a "$APP" "$2"; sleep 5
    quitapp >/dev/null
    say "reentrancy at open, $1: $(( $(warnings) - w0 ))"
  }
  all="move,menu,drop,overlay,selection,plain,commands"
  probe_open "250 slides, every part" "$TALK" "$all"
  probe_open "250 slides, no part" "$TALK" ""
  probe_open "250 slides, selection only" "$TALK" "selection"
  probe_open "250 slides, plain only" "$TALK" "plain"
  probe_open "250 slides, commands only" "$TALK" "commands"
  probe_open "10 slides, every part" "$SMALL" "$all"
fi

rm -rf "$TALKDIR"; mkdir -p "$TALKDIR"
TALK="$TALKDIR/Big Invented Talk.drommer"; cp -R "$SRC" "$TALK"
warnings() { local n; n=$(grep -c 'reentrant operation in its NSTableView delegate' "$OUT/app.log" 2>/dev/null) || true; echo "${n:-0}"; }
in_front() {  # the guest is frontmost, or the run stops (safemenu and axpress need it); with Anders at the Mac (he
  # said go), up to 20 s for him to click the guest's window if macOS keeps another app in front
  front
  local f tries=$(( ${+DROMMER_E2E_ANDERS_SAID_GO} ? 20 : 1 ))
  for (( k = 0; k < tries; k++ )); do
    f=$(swift - <<'SWIFT'
import AppKit
let a = NSWorkspace.shared.frontmostApplication
print("\(a?.processIdentifier ?? 0) \(a?.localizedName ?? "?")")
SWIFT
)
    if [[ "${f%% *}" == "$PID" ]]; then GO_GRACE_UNTIL=$(( $(date +%s) + 5 )); return 0; fi   # a click to get here is not "using the Mac"
    (( tries > 1 )) && { (( k == 0 )) && echo "click the Drömmer window to bring it to the front"; sleep 1; }
  done
  say "the guest can't come to the front: ${f#* } holds the focus"; stopapp; sleep 1; scripts/guest-clean.sh >/dev/null 2>&1; exit 75
}
open_talk() {  # opens the talk and waits until the API lists its 250 slides
  /usr/bin/open -a "$APP" "$TALK"
  for i in {1..100}; do
    [[ "$(curl -s "$BASE/api/v1/documents" | j 'any(x.get("slides") == 250 for x in d["documents"])' 2>/dev/null)" == True ]] && return 0
    sleep 0.1
  done
  say "the talk didn't open"; return 1
}
cmd() { curl -s -X POST $H -H 'Content-Type: application/json' -d "$1" "$BASE/api/v1/presentation/commands"; }

# 1. Present → Next ×5 → Stop, five times.
launch -DrommerTestHitchMeter YES; findport || exit 1
in_front
open_talk; sleep 2
alive() { curl -s "$BASE/api/v1/status" | j 'json.dumps({k: v for k, v in d.get("debug", {}).get("memory", {}).items() if k != "footprintMB"})'; }
say "memory before presenting   $("$BIN/footprint" "$PID")   $(alive)"
foot=()
for c in {1..8}; do
  menu "Play" "Present" >/dev/null; sleep 1.5
  press "preflightPresent" >/dev/null; sleep 2
  press "allowAgentControl" >/dev/null; sleep 0.3
  for n in {1..5}; do cmd '{"command": "next"}' >/dev/null; sleep 0.5; done
  menu "Play" "Stop Presenting" >/dev/null; sleep 1.5
  f=$("$BIN/footprint" "$PID"); foot+=("${f% MB}")
  say "memory after cycle $c        $f   $(alive)"
done
quitapp >/dev/null
# The growth per cycle after the second (the criterion: under 2 MB).
python3 -I -c 'import sys; v=[float(x) for x in sys.argv[1:]]; g=(v[-1]-v[1])/(len(v)-2); print("growth after cycle 2: %.1f MB per cycle (%s)" % (g, "ok" if g < 2 else "LEAK"))' "${foot[@]}" | tee -a "$REPORT"
# The same without the hitch meter (its display link is the one thing on only in these runs).
launch; findport || exit 1
in_front
open_talk; sleep 2
for c in {1..3}; do
  menu "Play" "Present" >/dev/null; sleep 1.5
  press "preflightPresent" >/dev/null; sleep 2
  press "allowAgentControl" >/dev/null; sleep 0.3
  for n in {1..5}; do cmd '{"command": "next"}' >/dev/null; sleep 0.5; done
  menu "Play" "Stop Presenting" >/dev/null; sleep 1.5
  say "no meter: memory after cycle $c   $("$BIN/footprint" "$PID")"
done
quitapp >/dev/null

# 2. The slide list's modifiers at open, one launch each (PROBE_LIST=1; 2026-11-26: the List itself, not a modifier).
(( ${PROBE_LIST:-0} )) && for mods in "" move menu drop overlay "move,menu,drop,overlay"; do
  w0=$(warnings)
  launch -DrommerTestHitchMeter YES -DrommerTestSlideListMods "$mods"; findport || { say "modifiers \"$mods\": no API"; continue; }
  in_front
  open_talk; sleep 4
  quitapp >/dev/null
  say "reentrancy at open, modifiers \"${mods:-none}\": $(( $(warnings) - w0 ))"
done

rm -rf "$TALKDIR"
sleep 1
scripts/guest-clean.sh >/dev/null 2>&1 && say "guest cleaned" || say "guest not cleaned (still running?)"
echo "e2e-probe: done"
