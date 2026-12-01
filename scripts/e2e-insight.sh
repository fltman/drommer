#!/bin/zsh
# The live insight on the stage, as presenter-2 drew it: the words gather from the middle, one after another, and the
# emphasized ones (live analysis's **…**) show in the lifted accent, never as asterisks. An invented line through live
# analysis's own path (POST /api/v1/debug/insight-en|insight-sv, Debug only, no call); pictures of the stage window
# while the words come in, on a slide with a picture (the line below it) and on one without (the line large, centred).
# Then live insights as aipresenterv5 had them (2026-12-01): a verbatim line shown as a quote, a "quote" whose words
# weren't said shown as a statement, the same insight again dropped as a repeat, and Insight Now lifting a new insight
# over the step's last lines. The text service answers through the paid stub's scripted analysis
# (-DrommerTestInsightStub, Debug only): the whole path runs and nothing leaves the Mac; no key.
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

launch -DrommerTestAppearance darkAqua -DrommerTestPaidStub YES -DrommerTestInsightStub YES -TextNoticeAccepted.openrouter YES; findport || { echo "no agent API" >&2; exit 1; }
front
D=$(post /api/v1/documents '{"name": "Agents at Work"}' | j 'd["document"]["id"]')
HAND=$(curl -s -X POST $H -H 'Content-Type: image/png' --data-binary @"$ART/handover.png" "$BASE/api/v1/documents/$D/media?name=handover.png" | j 'd["asset"]["id"]')
post /api/v1/documents/$D/steps '{"steps": [{"op": "appearance_set", "params": {"background": "ocean", "intensity": 70}},
  {"op": "slide_add", "params": {"fields": {"title": "You stay in charge", "media": {"kind": "image", "asset": "'$HAND'"}}}},
  {"op": "slide_add", "params": {"fields": {"title": "Where the hours go", "showTitle": false}}},
  {"op": "slide_add", "params": {"fields": {"title": "Agents and people", "showTitle": false}}}]}' >/dev/null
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

# Live insights: the kinds, a repeat dropped, Insight Now (the third slide, nothing said on it yet).
fails=0
ok() { echo "✔ $1"; }
bad() { echo "✘ $1"; fails=$((fails + 1)); }
insight() { post /api/v1/debug/insight '{}' | j "d['$1']"; }
said() { post /api/v1/debug/announced '{}' | j 'd["text"]'; }
cmd '{"command": "next", "id": "insight-next-'$RANDOM'"}'; sleep 1.5
press "Live Analysis" >/dev/null; sleep 0.8
[[ "$(insight now)" == "Nothing has been said on this step yet." ]] && ok "Insight Now is off before anything is said: $(insight now)" || bad "Insight Now before anything was said: “$(insight now)”"
setfield rehearseLine "Agents can test their own work." >/dev/null; sleep 2
[[ "$(insight text)" == "Agents can test **their own** work." && "$(insight kind)" == quote ]] && ok "a verbatim line is shown as a quote" || bad "after the first line: “$(insight text)” as $(insight kind)"
sleep 1; shot quote.png "Stage"
press "Remove" >/dev/null; sleep 0.6
press "Insight Now" >/dev/null; sleep 2
[[ -z "$(insight text)" && "$(said)" == "Nothing new to lift from what was said." ]] && ok "Insight Now: the same insight again is dropped as a repeat, and said so" || bad "Insight Now over the first line: “$(insight text)”, said “$(said)”"
setfield rehearseLine "And a person still has to look at the result before it ships." >/dev/null; sleep 2
[[ "$(insight text)" == "A **person** looks before it ships." && "$(insight kind)" == statement ]] && ok "a “quote” whose words weren't said is shown as a statement" || bad "after the second line: “$(insight text)” as $(insight kind)"
sleep 1; shot statement.png "Stage"
press "Insight Now" >/dev/null; sleep 2
[[ "$(insight text)" == "Agents test, and a **person** checks." && "$(insight kind)" == insight ]] && ok "Insight Now lifts a new insight over the step's last lines" || bad "Insight Now over both lines: “$(insight text)” as $(insight kind)"
[[ "$(insight shown)" == *"Agents can test"*"A **person** looks"*"Agents test, and"* ]] && ok "the step's history holds all three" || bad "the history: $(insight shown)"
sleep 1; shot insight.png "Stage"
menu "Play" "Stop Presenting" >/dev/null; sleep 1
quitapp
if (( fails == 0 )); then echo "e2e-insight: all passed"; else echo "e2e-insight: $fails check(s) failed"; exit 1; fi
