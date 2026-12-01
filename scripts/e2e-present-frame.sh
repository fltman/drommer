#!/bin/zsh
# The first frame at Present (PERFORMANCE-NOTES, Open): the 250-slide invented talk (scripts/perf.sh) in the guest copy,
# presented and stopped six times. Before each Present the Debug build's frame gaps and step timings start again
# (POST /api/v1/debug/timings-reset), so each line is that Present's own: the worst frame gap in the 3 s after Present
# is pressed, and the named steps (present.windows, the windows' first appearance). An A/B over what the first frame
# draws: Presents 1–2 as they are, 3–4 without the presenter's next-step preview (…/next-preview-off), 5–6 without the
# presenter window at all (…/presenter-off). Drömmer's own windows only, nothing pictured. Under the GUI lock, Anders idle 90 s, after
# scripts/perf.sh and scripts/build-tools.sh:
#   ~/Projekt/the-apps/tools/with-gui-lock.sh drommer -- scripts/e2e-present-frame.sh
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
SRC="$ROOT/build/perf/Big Invented Talk.drommer"
[[ -d "$SRC" ]] || { echo "Run scripts/perf.sh first (no talk)." >&2; exit 1; }
OUT="$ROOT/build/e2e-present-frame"; mkdir -p "$OUT"
APP=$(scripts/guest-copy.sh) || { echo "no guest copy" >&2; exit 1; }
source scripts/e2e-common.zsh
cleanguest2() { stopapp; sleep 1; scripts/guest-clean.sh >/dev/null 2>&1 || true; }
trap cleanguest2 EXIT INT TERM
idle
# Another Drömmer Debug app would take the talk (Launch Services opens it in the running one): not now.
if pgrep -f 'Drommer.app/Contents/MacOS/Drommer' >/dev/null; then echo "another Drömmer is running; not now" >&2; exit 75; fi
TALKDIR="$ROOT/build/e2e-present-frame-talk"; rm -rf "$TALKDIR"; mkdir -p "$TALKDIR"
TALK="$TALKDIR/Big Invented Talk.drommer"; cp -R "$SRC" "$TALK"
REPORT="$OUT/report.txt"; : > "$REPORT"
say() { echo "$*" | tee -a "$REPORT"; }
dbg() { post /api/v1/debug/$1 '{}' >/dev/null; }

launch -DrommerTestHitchMeter YES; findport || { echo "no agent API" >&2; exit 1; }
front
idle; front
"$BIN/axwait" --pid "$PID" "Big Invented Talk" 60 -- /usr/bin/open -a "$APP" "$TALK" >/dev/null || { say "the talk's window didn't open within 60 s"; quitapp; exit 1; }
for i in {1..200}; do
  [[ -n "$(curl -s "$BASE/api/v1/documents" | j 'next((x["id"] for x in d["documents"] if x.get("slides") == 250), "")' 2>/dev/null || true)" ]] && break; sleep 0.05
done
sleep 3   # the talk settled
say "$(git log --oneline -1)"
# AB=1: ten Presents with the presenter window, alternating where it is built: in the same turn as the stage (A, as
# before 2026-12-01) and just after the stage's first commit (B, as now), so the Mac's state is shared by both.
RUNS=(1 2 3 4 5 6); [[ -n "${AB:-}" ]] && RUNS=(1 2 3 4 5 6 7 8 9 10)
for run in "${RUNS[@]}"; do
  if [[ -n "${AB:-}" ]]; then
    if (( run % 2 )); then dbg presenter-same-turn; what=" A (same turn)"; else dbg presenter-after-commit; what=" B (after commit)"; fi
  else
  case $run in 3) dbg next-preview-off; what=" (no next preview)" ;; 5) dbg next-preview-on; dbg presenter-off; what=" (no presenter)" ;; 1) what="" ;; esac
  fi
  idle; front
  menu "Play" "Present" >/dev/null; sleep 1.5
  dbg timings-reset
  # The sheet can take a moment after a Stop: the press is tried for up to 5 s (the toolbar's Present chip has a
  # different identifier, so only the sheet's button is pressed).
  pressed=""; for i in {1..10}; do "$BIN/axpress" --pid "$PID" preflightPresent >/dev/null 2>&1 && { pressed=1; break; }; sleep 0.5; done
  [[ -n "$pressed" ]] || { say "present $run: the check before presenting didn't open"; break; }
  sleep 0.8   # the first frame, before the check sheet closes (a second after Present)
  early=$(curl -s "$BASE/api/v1/status" | j 'd.get("debug", {}).get("hitches", {}).get("worstMs", -1)')
  sleep 2.2
  curl -s "$BASE/api/v1/status" | python3 -I -c '
import json, sys
d = json.load(sys.stdin).get("debug", {}); h = d.get("hitches", {}); s = d.get("steps", {})
keep = ["present.sheetClose", "present.start", "present.windows", "present.firstCommit", "present.stageAppeared", "present.presenterAppeared", "present.nextAppeared", "present.presenterWindow"]
steps = "  ".join("%s %.0f" % (k.split(".")[1], s[k]["worstMs"]) for k in keep if k in s)
other = "  ".join("%s %d× %.0f" % (k, v["count"], v["totalMs"]) for k, v in sorted(s.items(), key=lambda kv: -kv[1]["totalMs"]) if k not in keep and v["totalMs"] >= 5)
if other: steps += "\n    other steps (count × total ms): " + other
print("present %s%s: worst gap %4.0f ms in the first 0.8 s, %4.0f ms in 3 s  >100 ms: %d  >250 ms: %d   %s" % (sys.argv[1], sys.argv[2], float(sys.argv[3]), h.get("worstMs", -1), h.get("over100ms", -1), h.get("over250ms", -1), steps))
' $run "$what" "$early" | tee -a "$REPORT"
  menu "Play" "Stop Presenting" >/dev/null; sleep 2
done
dbg presenter-on; dbg presenter-after-commit
quitapp
say "e2e-present-frame: done"
