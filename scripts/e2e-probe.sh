#!/bin/zsh
# Two short checks with the 250-slide talk (build/perf), in the guest copy (cleaned after), under the GUI lock, Anders
# idle 90 s; Drömmer's own windows only, nothing pictured (≤3 min):
#   1. Present → Next ×5 → Stop, twelve times, memory after each Stop with what is still alive (debug.memory: windows,
#      documents, live objects); then a fresh launch without the hitch meter, three cycles, memory only. Caches fill and
#      level off; a leak goes on growing. The criterion: malloc in use grows under 2 MB per cycle over the last four
#      cycles. (Until 2026-11-28 it was the growth after the second of eight cycles: CoreGraphics' image-data cache
#      fills to 32 picture-sized blocks, ~113 MB, at the eighth Present and then stops, so eight cycles read as a leak.
#      Malloc in use, not the footprint: the footprint jumped by 190 MB in one cycle under swap.)
#   2. Which of the slide list's modifiers gives AppKit's "reentrant operation in its NSTableView delegate" warning at
#      open: the talk opened in fresh launches with none, each one alone, and all (-DrommerTestSlideListMods).
#   ~/Projekt/the-apps/tools/with-gui-lock.sh drommer -- scripts/e2e-probe.sh
#
# DROMMER_PROBE_HEAP=<folder> (coordinator 2026-11-27): instead, the eight cycles twice, with a 10-slide and the
# 250-slide talk, the guest started with MallocStackLogging=lite; after cycles 2 and 8 `heap -s` and `vmmap -summary`
# of the guest's exact pid go into the folder, then what grew between them, by class, and for a class that clearly
# leads its allocation sites (malloc_history). Read-only tools on the guest's own process (it has get-task-allow;
# they carry Apple's task-port read entitlement): no prompt, nothing attached.
# DROMMER_PROBE_STACKS=full: MallocStackLogging=1 instead of lite, which also records the purgeable zone's blocks (lite
# left the 3.7 MB picture-sized blocks without stacks); their stacks go to s<n>-picture-blocks.txt.
# DROMMER_PROBE_SIZES="250": only these talks (default "10 250").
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
    f=$("$BIN/frontmost")
    if [[ "${f%% *}" == "$PID" ]]; then GO_GRACE_UNTIL=$(( $(date +%s) + 5 )); return 0; fi   # a click to get here is not "using the Mac"
    (( tries > 1 )) && { (( k == 0 )) && echo "click the Drömmer window to bring it to the front"; sleep 1; }
  done
  say "the guest can't come to the front: ${f#* } holds the focus"; stopapp; sleep 1; scripts/guest-clean.sh >/dev/null 2>&1; exit 75
}
open_talk() {  # open_talk [talk] [slides]: opens the talk and waits until the API lists its slides (250 by default)
  local talk=${1:-$TALK} n=${2:-250}
  /usr/bin/open -a "$APP" "$talk"
  for i in {1..100}; do
    [[ "$(curl -s "$BASE/api/v1/documents" | j "any(x.get('slides') == $n for x in d['documents'])" 2>/dev/null)" == True ]] && return 0
    sleep 0.1
  done
  say "the talk didn't open"; return 1
}
cmd() { curl -s -X POST $H -H 'Content-Type: application/json' -d "$1" "$BASE/api/v1/presentation/commands"; }
make_small() {  # make_small <path>: the big talk cut to its first 10 slides and the media they use
  cp -R "$SRC" "$1"
  python3 -I - "$1" <<'PY2'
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
}
alive() { curl -s "$BASE/api/v1/status" | j 'json.dumps({k: v for k, v in d.get("debug", {}).get("memory", {}).items() if k != "footprintMB"})'; }
one_cycle() {  # (its own loop variable: a global n relabelled the heap run's files "s5", 2026-11-27)
  local k
  menu "Play" "Present" >/dev/null; sleep 1.5
  press "preflightPresent" >/dev/null; sleep 2
  press "allowAgentControl" >/dev/null; sleep 0.3
  for k in {1..5}; do cmd '{"command": "next"}' >/dev/null; sleep 0.5; done
  menu "Play" "Stop Presenting" >/dev/null; sleep 1.5
}
slope() { python3 -I -c 'import sys; v=[float(x) for x in sys.argv[1:]]; g=(v[-1]-v[1])/(len(v)-2); print("%.1f" % g)' "$@"; }

# DROMMER_PROBE_BISECT=1 (coordinator 2026-11-28): which consumer leaves the 3.7 MB blocks, in one launch with the
# 250-slide talk, fifteen cycles in five segments, one thing off per segment and then all of them (Debug switches over
# the debug API, each seen from the next Present on): 1–3 all on; 4–6 phone, polls, SMS and credits off; 7–9 the next
# preview off; 10–12 the presenter window off (agent control turned on through the debug API, as the presenter's
# button would); 13–15 all three off. After each cycle the purgeable zone's blocks and bytes (vmmap -summary of the
# guest's exact pid) and malloc in use; then the growth per cycle in each segment.
if (( ${DROMMER_PROBE_BISECT:-0} )); then
  dbg() { curl -s -X POST $H "$BASE/api/v1/debug/$1" >/dev/null; }
  zone() { vmmap -summary "$PID" 2>/dev/null | awk '/^DefaultPurgeableMallocZone/ {print $6, $7; exit}'; }
  heapMB() { curl -s "$BASE/api/v1/status" | j 'd.get("debug", {}).get("memory", {}).get("mallocInUseMB", 0)'; }
  launch -DrommerTestHitchMeter YES; findport || exit 1
  in_front
  open_talk "$TALK" 250; sleep 2
  say "bisect: before presenting   zone $(zone)   malloc in use $(heapMB) MB"
  typeset -a blocks heaps
  for c in {1..15}; do
    case $c in
      4) dbg phone-off ;;
      7) dbg phone-on; dbg next-preview-off ;;
      10) dbg next-preview-on; dbg presenter-off ;;
      13) dbg phone-off; dbg next-preview-off ;;
    esac
    menu "Play" "Present" >/dev/null; sleep 1.5
    press "preflightPresent" >/dev/null; sleep 2
    dbg agent-control-on; sleep 0.3
    for k in {1..5}; do cmd '{"command": "next"}' >/dev/null; sleep 0.5; done
    menu "Play" "Stop Presenting" >/dev/null; sleep 1.5
    z=($(zone)); blocks+=("${z[1]:-0}"); heaps+=("$(heapMB)")
    say "bisect: after cycle $c   zone blocks ${z[1]:-?} allocated ${z[2]:-?}   malloc in use ${heaps[-1]} MB"
  done
  dbg phone-on; dbg next-preview-on; dbg presenter-on
  python3 -I - "${blocks[@]}" -- "${heaps[@]}" <<'PYB' | tee -a "$REPORT"
import sys
a = sys.argv[1:]; i = a.index("--"); b = [int(x) for x in a[:i]]; h = [float(x) for x in a[i + 1:]]
names = ["all on", "phone, polls, SMS, credits off", "next preview off", "presenter window off", "all three off"]
for s, name in enumerate(names):
    lo = 3 * s  # the cycle before the segment's first, so each segment has three steps (the first from cycle 0 = none)
    first, last = (lo - 1, lo + 2) if lo > 0 else (0, 2)
    steps = last - first
    print("bisect: cycles %2d-%2d %-32s %+.1f blocks and %+.1f MB malloc per cycle" % (3 * s + 1, 3 * s + 3, name, (b[last] - b[first]) / steps, (h[last] - h[first]) / steps))
PYB
  quitapp >/dev/null
  rm -rf "$TALKDIR"; sleep 1
  cleanguest
  echo "e2e-probe: done"
  exit 0
fi

if [[ -n "${DROMMER_PROBE_HEAP:-}" ]]; then
  HEAPDIR="$DROMMER_PROBE_HEAP"; mkdir -p "$HEAPDIR"
  snap() {  # snap <label>: heap by class (sorted by size) and the VM summary of the guest's exact pid
    heap -s "$PID" > "$HEAPDIR/$1-heap.txt" 2>&1 || say "heap failed at $1 (see $HEAPDIR/$1-heap.txt)"
    vmmap -summary "$PID" > "$HEAPDIR/$1-vmmap.txt" 2>&1 || say "vmmap failed at $1"
  }
  grew() {  # grew <from> <to> <label>: the classes whose bytes grew, largest first; prints the leader if it clearly leads
    python3 -I - "$HEAPDIR/$1-heap.txt" "$HEAPDIR/$2-heap.txt" "$HEAPDIR/$3-growth.txt" <<'PY3'
import re, sys
row = re.compile(r"^\s*(\d+)\s+(\d+)\s+([\d.]+)\s+(.+?)\s*$")
def read(p):
    d = {}
    for line in open(p, errors="replace"):
        m = row.match(line)
        if m: d[m.group(4)] = (int(m.group(1)), int(m.group(2)))
    return d
a, b = read(sys.argv[1]), read(sys.argv[2])
rows = []
for k in set(a) | set(b):
    (c0, b0), (c1, b1) = a.get(k, (0, 0)), b.get(k, (0, 0))
    if b1 - b0 > 0: rows.append((b1 - b0, c1 - c0, k))
rows.sort(reverse=True)
total = sum(r[0] for r in rows)
with open(sys.argv[3], "w") as f:
    f.write("grown bytes  grown count  class (heap -s columns after the numbers)\n")
    for g, c, k in rows[:60]: f.write("%11d  %11d  %s\n" % (g, c, k))
    f.write("total grown: %.1f MB in %d classes\n" % (total / 1e6, len(rows)))
for g, c, k in rows[:12]: print("  %8.2f MB  %+8d  %s" % (g / 1e6, c, k))
print("  total grown: %.1f MB" % (total / 1e6))
lead = rows[0] if rows else None
if lead and total and lead[0] / total >= 0.4:
    print("LEADER " + lead[2].split()[0])
PY3
  }
  # Full logging writes its log to disk: into the guest's own container, the one place its sandbox may write (without a
  # folder it fell back to lite, 2026-11-27: MallocStackLoggingLiteZone in vmmap). Whether it took is said below.
  STACKDIR="$HOME/Library/Containers/com.brattoo.drommer.debug.guest/Data/tmp"
  if [[ "${DROMMER_PROBE_STACKS:-lite}" == full ]]; then
    mkdir -p "$STACKDIR"; LAUNCH_ENV=(MallocStackLogging=1 MallocStackLoggingDirectory="$STACKDIR")
  else LAUNCH_ENV=(MallocStackLogging=lite); fi
  SMALL="$TALKDIR/Ten Invented Slides.drommer"; make_small "$SMALL"
  for n in ${=DROMMER_PROBE_SIZES:-10 250}; do
    if [[ $n == 10 ]]; then talk=$SMALL; else talk=$TALK; fi
    launch -DrommerTestHitchMeter YES; findport || exit 1
    in_front
    open_talk "$talk" "$n"; sleep 2
    say "$n slides: memory before presenting   $("$BIN/footprint" "$PID")   $(alive)"
    foot=()
    for c in {1..8}; do
      one_cycle
      f=$("$BIN/footprint" "$PID"); foot+=("${f% MB}")
      say "$n slides: memory after cycle $c   $f   $(alive)"
      (( c == 2 || c == 8 )) && snap "s$n-cycle$c"
      if (( c == 2 )); then
        if grep -q MallocStackLoggingLiteZone "$HEAPDIR/s$n-cycle2-vmmap.txt" 2>/dev/null; then say "$n slides: stack logging is lite (MallocStackLoggingLiteZone in vmmap)"
        else say "$n slides: stack logging is full (no lite zone in vmmap)"; fi
      fi
    done
    say "$n slides: growth after cycle 2: $(slope "${foot[@]}") MB per cycle"
    out=$(grew "s$n-cycle2" "s$n-cycle8" "s$n"); say "$n slides: grown between cycle 2 and 8, by class:"; say "${out%%LEADER*}"
    if [[ "$out" == *"LEADER "* ]]; then
      leader=${out##*LEADER }
      say "$n slides: $leader leads; its allocation sites: $HEAPDIR/s$n-$leader-callTree.txt"
      # Plain malloc blocks ("non-object") have no class to name: their call tree is all of the heap's.
      pattern=("$leader"); [[ "$leader" == non-object ]] && pattern=()
      malloc_history "$PID" -callTree -invert -consolidateAllBySymbol ${pattern[@]} 2>&1 | head -400 > "$HEAPDIR/s$n-$leader-callTree.txt" || true
      malloc_history "$PID" -allBySize 2>&1 | head -3000 > "$HEAPDIR/s$n-allBySize.txt" || true
    fi
    # The picture-sized blocks (3.5–3.8 MB a call) with their stacks, one frame a line.
    malloc_history "$PID" -allBySize 2>/dev/null | python3 -I -c '
import re, sys
for line in sys.stdin:
    m = re.match(r"(\d+) calls? for (\d+) bytes: (.*)", line)
    if m and 3_500_000 <= int(m.group(2)) / int(m.group(1)) <= 3_800_000:
        print(m.group(1), "x", int(m.group(2)) // int(m.group(1)), "bytes")
        for f in m.group(3).split(" | "): print("   ", f.strip())
        print()' > "$HEAPDIR/s$n-picture-blocks.txt" || true
    say "$n slides: picture-sized blocks with stacks: $(grep -c ' x ' "$HEAPDIR/s$n-picture-blocks.txt" 2>/dev/null || echo 0) groups ($HEAPDIR/s$n-picture-blocks.txt)"
    quitapp >/dev/null
  done
  rm -rf "$TALKDIR"; sleep 1
  cleanguest
  echo "e2e-probe: done"
  exit 0
fi

# 1. Present → Next ×5 → Stop, twelve times.
launch -DrommerTestHitchMeter YES; findport || exit 1
in_front
open_talk; sleep 2
say "memory before presenting   $("$BIN/footprint" "$PID")   $(alive)"
heap=()
for c in {1..12}; do
  one_cycle
  f=$("$BIN/footprint" "$PID")
  heap+=("$(curl -s "$BASE/api/v1/status" | j 'd.get("debug", {}).get("memory", {}).get("mallocInUseMB", 0)')")
  say "memory after cycle $c        $f   $(alive)"
done
quitapp >/dev/null
# Levels off: malloc in use grows under 2 MB per cycle over the last four cycles (cycles 8 to 12).
python3 -I -c 'import sys; v=[float(x) for x in sys.argv[1:]]; g=(v[-1]-v[-5])/4; print("malloc in use over cycles 8-12: %+.1f MB per cycle (%s)" % (g, "levels off" if g < 2 else "LEAK: still growing"))' "${heap[@]}" | tee -a "$REPORT"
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
  SMALL="$TALKDIR/Ten Invented Slides.drommer"; make_small "$SMALL"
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

rm -rf "$TALKDIR"
sleep 1
scripts/guest-clean.sh >/dev/null 2>&1 && say "guest cleaned" || say "guest not cleaned (still running?)"
echo "e2e-probe: done"
