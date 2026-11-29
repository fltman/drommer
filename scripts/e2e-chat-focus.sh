#!/bin/zsh
# COMFORT 56 and 77 in the window, without a key or a paid call: the editor chat on the Debug-only scripted model
# (-DrommerTestChatStub), in the guest copy. A talk of fourteen invented slides, the first selected:
#   1. the chat adds a slide at the end: it is selected (the canvas shows it); fourteen fit in the list at 1440×860,
#      so the scroll to it is left to Anders's round (PLAN, step 2b, a talk longer than the list);
#   2. the chat again, and a click on another slide while it works: that click's slide stays selected.
#   ~/Projekt/the-apps/tools/with-gui-lock.sh drommer -- scripts/e2e-chat-focus.sh
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="$PWD/build/e2e-chat-focus"
source scripts/e2e-common.zsh
cleanguest() { stopapp; sleep 1; scripts/guest-clean.sh >/dev/null 2>&1 || true; }
trap cleanguest EXIT INT TERM
idle
rm -f "$OUT"/*(N)

launch -DrommerTestChatStub YES -DrommerTestAppearance darkAqua
findport || { echo "no agent API" >&2; exit 1; }
front
D=$(post /api/v1/documents '{"name": "Agents at Work"}' | j 'd["document"]["id"]')
steps=$(python3 -I -c 'import json; t=["Agents at Work","Where the hours go","Email triage","Weekly reports","Meeting notes","Planning","Data entry","From asking to handing over","Write the brief","Check the work","You stay in charge","Your turn","What we learned","Start small this week"]; print(json.dumps({"steps": [{"op": "appearance_set", "params": {"background": "ocean", "intensity": 70}}] + [{"op": "slide_add", "params": {"fields": {"title": x}}} for x in t]}))')
post /api/v1/documents/$D/steps "$steps" >/dev/null
"$BIN/axresize" "$PID" "Agents at Work" 1440 860; sleep 1
dbg() { post /api/v1/debug/$1 '{"document": "'$D'"}'; }
last() { curl -s "$BASE/api/v1/documents/$D" | j 'd["document"]["talk"]["slides"][-1]["id"]'; }
count() { curl -s "$BASE/api/v1/documents/$D" | j 'len(d["document"]["talk"]["slides"])'; }
selected() { dbg selection | j '",".join(d["selected"])'; }
waitcount() { for i in {1..40}; do [[ "$(count)" == "$1" ]] && return 0; sleep 0.25; done; return 1; }
FIRST=$(dbg select-first | j 'd["selected"]'); sleep 0.5
echo "slides: $(count), selected the first: $FIRST"

# 1. The chat's slide is selected and shown.
press "Chat"; sleep 0.8
setfield chatField "Add one example from customer support at the end." --no-confirm; sleep 0.3
press "Send"
waitcount 15 || { echo "the stub's slide didn't come" >&2; exit 1; }
sleep 1.2
NEW=$(last); NOW=$(selected)
[[ "$NOW" == "$NEW" ]] && echo "1: the chat's new slide is selected ($NEW)" || { echo "1: FAIL: selected $NOW, the new slide is $NEW" >&2; exit 1; }
shot chat-focus.png "Agents at Work"

# 2. A click meanwhile (the last slide, while the stub takes its 0.6 s) is kept.
dbg select-first >/dev/null; sleep 0.5
setfield chatField "Add another example at the end." --no-confirm; sleep 0.3
press "Send"; sleep 0.2
CLICKED=$(dbg select-last | j 'd["selected"]')
waitcount 16 || { echo "the stub's second slide didn't come" >&2; exit 1; }
sleep 1.2
NOW=$(selected)
[[ "$NOW" == "$CLICKED" ]] && echo "2: the slide chosen meanwhile stays selected ($CLICKED)" || { echo "2: FAIL: selected $NOW, chosen meanwhile $CLICKED" >&2; exit 1; }
shot chat-kept.png "Agents at Work"

quitapp
echo "e2e-chat-focus: done"
