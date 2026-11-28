#!/bin/zsh
# Drömmer's shots for the series film (the-apps film/PLAN.md 1b77d3a, sections 5, 6 and 8), about two minutes, an
# invented talk ("Agents at Work"), no key and no request out: the guest copy runs with -DrommerTestPaidStub (Debug
# only), so the price question can be pictured and nothing leaves the Mac. Drömmer's own windows only. The phone and
# the poll come from scripts/e2e-phone.sh (its local relay), the captions from scripts/e2e-jammer.sh (Jämmer's guest).
#   ~/Projekt/the-apps/tools/with-gui-lock.sh drommer -- scripts/e2e-series-film.sh
# Writes the pictures to build/e2e-series-film/; scripts/series-film-shots.sh gathers them for the film.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="$PWD/build/e2e-series-film"
source scripts/e2e-common.zsh
cleanguest() { stopapp; sleep 1; scripts/guest-clean.sh >/dev/null 2>&1 || true; }
trap cleanguest EXIT INT TERM
idle
rm -f "$OUT"/*(N)
# The talk's pictures, designed for it in the series' colours (scripts/film-art/make-art.py; invented data, no people).
python3 -I scripts/film-art/make-art.py "${OUT}-art" >/dev/null

# Dark throughout (the presenter and the sheets follow the app's appearance, never the Mac's setting), and the paid stub.
launch -DrommerTestPaidStub YES -DrommerTestAppearance darkAqua
findport || { echo "no agent API" >&2; exit 1; }
front
D=$(post /api/v1/documents '{"name": "Agents at Work"}' | j 'd["document"]["id"]')
up() { curl -s -X POST $H -H 'Content-Type: image/png' --data-binary @"${OUT}-art/$1.png" "$BASE/api/v1/documents/$D/media?name=$1.png" | j 'd["asset"]["id"]'; }
HERO=$(up hero); CHART=$(up chart); FLOW=$(up flow); HAND=$(up handover); CLOSE=$(up closing)
post /api/v1/documents/$D/steps '{"steps": [
  {"op": "talk_set", "params": {"title": "Agents at Work", "duration": 20, "audience": "Team leads who already use AI chat every day"}},
  {"op": "appearance_set", "params": {"background": "ocean", "intensity": 70}},
  {"op": "slide_add", "params": {"fields": {"title": "Agents at Work", "accent": "What changes when AI does the work, not just the answering", "media": {"kind": "image", "asset": "'$HERO'"}, "fullscreenMedia": true, "notes": ["Welcome. A show of hands: who handed a whole task to an AI this week?", "Promise: one thing to try on Monday."]}}},
  {"op": "slide_add", "params": {"fields": {"title": "Where the hours go", "accent": "Routine work in a week, for a team of twelve", "media": {"kind": "image", "asset": "'$CHART'"}, "notes": ["Email triage alone is six hours a person.", "None of this needs our judgement, only our time."]}}},
  {"op": "slide_add", "params": {"id": "6F9619FF-8B86-D011-B42D-00C04FC964A1", "fields": {"title": "From asking to handing over", "accent": "Four steps, and two of them are yours", "media": {"kind": "image", "asset": "'$FLOW'"}, "notes": ["Asking is one turn. Handing over is a loop with a beginning and an end."]}}},
  {"op": "slide_add", "params": {"parent": "6F9619FF-8B86-D011-B42D-00C04FC964A1", "fields": {"title": "Write the brief", "accent": "What done looks like, in two sentences", "notes": ["The brief is the job description. Vague in, vague out."]}}},
  {"op": "slide_add", "params": {"parent": "6F9619FF-8B86-D011-B42D-00C04FC964A1", "fields": {"title": "Check the work", "accent": "Review the result, not every step", "notes": ["You never watch a colleague type. You read what they hand in."]}}},
  {"op": "slide_add", "params": {"fields": {"title": "You stay in charge", "accent": "The agent does the steps; you decide what ships", "media": {"kind": "image", "asset": "'$HAND'"}, "cue": "So who stays in charge when the agent does the work?", "keywords": ["in charge", "review"], "notes": ["The overlap is where the value is: review."]}}},
  {"op": "slide_add", "params": {"fields": {"title": "Which would you hand over first?", "media": {"kind": "poll", "question": "Which would you hand over first?", "options": ["Email triage", "Weekly reports", "Meeting notes", "Planning"]}}}}
]}' >/dev/null
sleep 1.5
# One size for the talk window in every shot (it remembers its frame between launches).
"$BIN/axresize" "$PID" "Agents at Work" 1440 860; sleep 1
shot studio.png "Agents at Work"

# Section 8's card: one agent request and Drömmer's real answer, and the window after.
REQ='{"steps": [{"op": "slide_add", "params": {"fields": {"title": "Start small this week", "accent": "One task, one agent, one review", "media": {"kind": "image", "asset": "'$CLOSE'"}, "fullscreenMedia": true, "notes": ["Pick the task you dread most on Monday. Write the brief tonight."]}}}]}'
ANS=$(curl -s -w '\n%{http_code}' -X POST $H -H 'Content-Type: application/json' -d "$REQ" "$BASE/api/v1/documents/$D/steps")
python3 -I - "$D" "$BASE" "$REQ" "$ANS" > "$OUT/agent-card.json" <<'PY'
import json, sys
doc, base, req, ans = sys.argv[1:5]
body, status = ans.rsplit("\n", 1)
print(json.dumps({"request": {"method": "POST", "url": f"{base}/api/v1/documents/{doc}/steps",
                              "headers": {"X-Drommer-Agent": "1", "Content-Type": "application/json"}, "body": json.loads(req)},
                  "response": {"status": int(status), "body": json.loads(body)}}, indent=2, ensure_ascii=False))
PY
curl -s -X POST $H -H 'Content-Type: application/json' -d '{"document": "'$D'"}' "$BASE/api/v1/debug/select-last" >/dev/null   # as the person would click it
sleep 1.5
shot agent-window-after.png "Agents at Work"

# The chat, a request typed and not sent (a real answer needs Anders's key and his yes: listed for him).
press "Chat"; sleep 0.8
setfield chatField "Add a subslide under Where the hours go with one example from customer support, and keep it short." --no-confirm; sleep 0.6
shot chat-request.png "Agents at Work"
press "Chat"; sleep 0.6

# ⌘K with a command that can't run now, and why (Stop Presenting: nothing is being presented).
menu "View" "Command Palette…"; sleep 1
setfield paletteField "stop presenting" --no-confirm; sleep 0.8
shot palette-disabled.png "Command Palette" | tee "$OUT/palette.said"
grep -q "^picture:" "$OUT/palette.said" && { menu "View" "Command Palette…"; sleep 0.5; }

# The price question, shown and never answered (Cancel; the stub would refuse anyway).
press "Media"; sleep 0.4
press "Generate Image…"; sleep 0.8
setfield imagePrompt "A calm illustration of a desk at dawn with a glowing task list, no text"
press "paidGenerate" || true; sleep 1
# The question is its own window (an alert), not the talk window.
shotsheet price-question.png
press "paidCancel"; sleep 0.8

# Presenting: the stage and the presenter's window at one size each, then a rehearsal line and the next step suggested.
menu "Play" "Present"; sleep 1.5
press "preflightPresent"; sleep 2
"$BIN/axresize" "$PID" "Stage" 1440 838; "$BIN/axresize" "$PID" "Presenter" 1440 860; sleep 1.5
shot stage.png "Stage"
# The presenter's own Next (the top bar would otherwise say "Requested by an agent").
press "Next"; sleep 2.5
shot stage-chart.png "Stage"
shot presenter.png "Presenter"
press "Next"; sleep 1.2; press "Next"; sleep 1.2; press "Next"; sleep 2
setfield rehearseLine "So who stays in charge when the agent does the work?"; sleep 1.8
shot presenter-rehearsal.png "Presenter"
curl -s "$BASE/api/v1/presentation" | j '"still on step", d["step"], "(the suggestion waits for the speaker)"'
menu "Play" "Stop Presenting"; sleep 1

quitapp
echo "e2e-series-film: done"
