#!/bin/zsh
# The site's pictures (site/screens/*.webp, 1600 px wide): Drömmer's own windows only, invented material, no key.
# The talk is the series film's "Agents at Work" with its drawn pictures (scripts/film-art/make-art.py: SVG in the
# series' colours, invented data, no people; 2026-12-01, the coordinator: the best-looking material that costs nothing).
# Dark (the Mac's own setting untouched: the app is asked for darkAqua). The Studio (hero), Talk Settings with Try, the
# Agent Access window, the slide library, Settings › AI Services (the paid stub's placeholder key shows as saved, as a
# saved key does; it lives in memory, never in the Keychain), the
# presenter window, the stage, a live insight in the presenter window (insight.webp: Live Analysis on a typed rehearsal
# line, answered by the Debug build's scripted analysis, -DrommerTestInsightStub: nothing leaves the Mac) and a poll;
# each window is moved onto the built-in Retina display first. Not the check before presenting: it names this Mac's
# sound output. The chat's picture (chat.webp) is not taken here: it is the series film's D1 dry run (2026-11-30), a
# real answer on an invented talk. Under the GUI lock, Anders idle 90 s, after build-tools.sh:
#   ~/Projekt/the-apps/tools/with-gui-lock.sh drommer -- scripts/e2e-screens.sh
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="$PWD/build/e2e-screens"
ART="$OUT-art"
SCREENS="$PWD/site/screens"
source scripts/e2e-common.zsh
idle
mkdir -p "$SCREENS" "$OUT"
python3 -I scripts/film-art/make-art.py "$ART" >/dev/null
webp() { magick "$OUT/$1" -resize 1600x "$SCREENS/$2"; echo "screen: site/screens/$2"; }
# here <title prefix> [x y]: the window onto the built-in Retina display (the main one), so it is pictured at 2×.
here() { "$BIN/axmove" "$PID" "$1" "${2:-40}" "${3:-60}" >/dev/null || echo "window \"$1\" not moved"; sleep 0.5; }
# closeif <title prefix>: File › Close only when that window is the focused one (never the talk's own window).
closeif() { "$BIN/axfocused" "$PID" "$1" && menu "File" "Close" >/dev/null 2>&1; sleep 0.5; true; }
cmd() { curl -s -X POST $H -H 'Content-Type: application/json' -d "$1" "$BASE/api/v1/presentation/commands"; }

launch -DrommerTestAppearance darkAqua -DrommerTestPaidStub YES -DrommerTestInsightStub YES -TextNoticeAccepted.openrouter YES
findport || { echo "no agent API" >&2; exit 1; }
front
D=$(post /api/v1/documents '{"name": "Agents at Work"}' | j 'd["document"]["id"]')
up() { curl -s -X POST $H -H 'Content-Type: image/png' --data-binary @"$ART/$1.png" "$BASE/api/v1/documents/$D/media?name=$1.png" | j 'd["asset"]["id"]'; }
HERO=$(up hero); CHART=$(up chart); FLOW=$(up flow); HAND=$(up handover); CLOSE=$(up closing)
post /api/v1/documents/$D/steps '{"steps": [
  {"op": "talk_set", "params": {"title": "Agents at Work", "speaker": "A. Speaker", "duration": 20, "audience": "Team leads who already use AI chat every day"}},
  {"op": "appearance_set", "params": {"background": "ocean", "intensity": 70}},
  {"op": "slide_add", "params": {"fields": {"title": "Agents at Work", "accent": "What changes when AI does the work, not just the answering", "media": {"kind": "image", "asset": "'$HERO'"}, "fullscreenMedia": true, "notes": ["Welcome. A show of hands: who handed a whole task to an AI this week?", "Promise: one thing to try on Monday."], "cue": "Let me start with a question"}}},
  {"op": "slide_add", "params": {"fields": {"title": "Where the hours go", "accent": "Routine work in a week, for a team of twelve", "media": {"kind": "image", "asset": "'$CHART'"}, "notes": ["Email triage alone is six hours a person.", "None of this needs our judgement, only our time."]}}},
  {"op": "slide_add", "params": {"id": "6F9619FF-8B86-D011-B42D-00C04FC964A1", "fields": {"title": "From asking to handing over", "accent": "Four steps, and two of them are yours", "media": {"kind": "image", "asset": "'$FLOW'"}, "notes": ["Asking is one turn. Handing over is a loop with a beginning and an end."]}}},
  {"op": "slide_add", "params": {"parent": "6F9619FF-8B86-D011-B42D-00C04FC964A1", "fields": {"title": "Write the brief", "accent": "What done looks like, in two sentences", "notes": ["The brief is the job description. Vague in, vague out."]}}},
  {"op": "slide_add", "params": {"parent": "6F9619FF-8B86-D011-B42D-00C04FC964A1", "fields": {"title": "Check the work", "accent": "Review the result, not every step", "notes": ["You never watch a colleague type. You read what they hand in."]}}},
  {"op": "slide_add", "params": {"fields": {"title": "You stay in charge", "accent": "The agent does the steps; you decide what ships", "media": {"kind": "image", "asset": "'$HAND'"}, "cue": "So who stays in charge when the agent does the work?", "keywords": ["in charge", "review"], "notes": ["The overlap is where the value is: review."]}}},
  {"op": "slide_add", "params": {"fields": {"title": "Which would you hand over first?", "media": {"kind": "poll", "question": "Which would you hand over first?", "options": ["Email triage", "Weekly reports", "Meeting notes", "Planning"]}}}},
  {"op": "slide_add", "params": {"fields": {"title": "Start small this week", "accent": "One task, one agent, one review", "media": {"kind": "image", "asset": "'$CLOSE'"}, "fullscreenMedia": true, "notes": ["Pick the task you dread most on Monday. Write the brief tonight."], "qr": {"url": "https://example.com/start"}}}}]}' >/dev/null
sleep 1.5
# One size for the talk window, as in the series film.
"$BIN/axresize" "$PID" "Agents at Work" 1440 860 >/dev/null; sleep 1
here "Agents at Work"
shot studio.png "Agents at Work"; webp studio.png hero.webp; cp "$SCREENS/hero.webp" "$SCREENS/studio.webp"

menu "File" "Talk Settings…"; sleep 1.2
post /api/v1/documents/$D/steps '{"steps": [{"op": "appearance_set", "params": {"transition": "prism"}}]}' >/dev/null; sleep 0.4
press "tryTransition"; sleep 0.4; shotsheet settings.png; webp settings.png talk-settings.webp
sleep 1; press "Done"; sleep 0.5

menu "Help" "Agent Access"; sleep 1.2
here "Welcome to Drömmer"
shot splash.png "Welcome to Drömmer"; webp splash.png agent-access.webp
closeif "Welcome to Drömmer"

# Two slides kept in the library (the guest's own, cleaned after), then the library over the talk.
for n in 0 3; do
  S=$(curl -s "$BASE/api/v1/documents/$D" | j "d['document']['talk']['slides'][$n]['id']")
  post /api/v1/library '{"document": "'$D'", "slide": "'$S'"}' >/dev/null
done
menu "Window" "Slide Library"; sleep 1.2
here "Slide Library"
shot library.png "Slide Library"; webp library.png library.webp
closeif "Slide Library"

menu "Drömmer" "Settings…"; sleep 1.2
press "AI Services" >/dev/null || true; sleep 0.8
here "Settings"
shot settings-ai.png "Settings"; webp settings-ai.png settings-ai-services.webp
closeif "Settings"
"$BIN/axfocused" "$PID" "Agents at Work" || { echo "the talk's window isn't in front: stopping"; quitapp; cleanguest; exit 1; }

menu "Play" "Present"; sleep 1.5
press "preflightPresent"; sleep 2
here "Presenter"; here "Stage" 300 200
shot presenter.png "Presenter"; webp presenter.png presenter.webp
shot stage.png "Stage"; webp stage.png stage.webp
press "allowAgentControl"; sleep 0.3
# A live insight: You stay in charge (step 5), Live Analysis on, a line typed as in rehearsal; the scripted analysis
# answers with the line itself as a quote, as aipresenterv5 had it.
cmd '{"command": "goto", "step": 5, "id": "screens-goto-5"}' >/dev/null; sleep 1.5
press "Live Analysis" >/dev/null; sleep 0.8
setfield rehearseLine "Agents can test their own work." >/dev/null; sleep 3
shot insight.png "Presenter"; webp insight.png insight.webp
press "Live Analysis" >/dev/null; sleep 0.5
cmd '{"command": "goto", "step": 6, "id": "screens-goto-6"}' >/dev/null; sleep 1.5
shot presenter-poll.png "Presenter"; webp presenter-poll.png polls.webp
menu "Play" "Stop Presenting"; sleep 1
quitapp
echo "e2e-screens: done"
# The guest's own container goes again.
cleanguest
