#!/bin/zsh
# The site's pictures (site/screens/*.webp, 1600 px wide): Drömmer's own windows only, invented material, no key.
# Dark (the Mac's own setting untouched: the app is asked for darkAqua). The Studio (hero), Talk Settings with Try, the
# Agent Access window, the slide library, Settings › AI Services (the guest has no keys: every key field is empty), the
# presenter window, the stage and a poll; each window is moved onto the built-in Retina display first. Not the check
# before presenting: it names this Mac's sound output. The chat's picture (chat.webp) is not taken here: it is the
# series film's D1 dry run (2026-11-30), a real answer on an invented talk. Under the GUI lock, Anders idle 90 s:
#   ~/Projekt/the-apps/tools/with-gui-lock.sh drommer -- scripts/e2e-screens.sh
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="$PWD/build/e2e-screens"
SCREENS="$PWD/site/screens"
source scripts/e2e-common.zsh
idle
mkdir -p "$SCREENS"
magick -size 1600x900 gradient:'#0b1a3a'-'#5b8cff' -fill '#ffd75e' -draw "circle 1180,280 1260,280" -fill '#07122a' -draw "polygon 0,900 520,430 960,900" -draw "polygon 640,900 1120,500 1600,900" "$OUT/peaks.png"
magick -size 1600x900 gradient:'#2a0b3a'-'#ff8a5b' -fill '#fff3d6' -draw "circle 400,620 470,620" "$OUT/dusk.png"
webp() { magick "$OUT/$1" -resize 1600x "$SCREENS/$2"; echo "screen: site/screens/$2"; }
# here <title prefix> [x y]: the window onto the built-in Retina display (the main one), so it is pictured at 2×.
here() { "$BIN/axmove" "$PID" "$1" "${2:-40}" "${3:-60}" >/dev/null || echo "window \"$1\" not moved"; sleep 0.5; }
# closeif <title prefix>: File › Close only when that window is the focused one (never the talk's own window).
closeif() { "$BIN/axfocused" "$PID" "$1" && menu "File" "Close" >/dev/null 2>&1; sleep 0.5; true; }
cmd() { curl -s -X POST $H -H 'Content-Type: application/json' -d "$1" "$BASE/api/v1/presentation/commands"; }

launch -DrommerTestAppearance darkAqua; findport || { echo "no agent API" >&2; exit 1; }
D=$(post /api/v1/documents '{"name": "Agents at Work"}' | j 'd["document"]["id"]')
A=$(curl -s -X POST $H -H 'Content-Type: image/png' --data-binary @"$OUT/peaks.png" "$BASE/api/v1/documents/$D/media?name=peaks.png" | j 'd["asset"]["id"]')
B=$(curl -s -X POST $H -H 'Content-Type: image/png' --data-binary @"$OUT/dusk.png" "$BASE/api/v1/documents/$D/media?name=dusk.png" | j 'd["asset"]["id"]')
post /api/v1/documents/$D/steps '{"steps": [
  {"op": "talk_set", "params": {"title": "Agents at Work", "speaker": "A. Speaker", "duration": 20}},
  {"op": "slide_add", "params": {"fields": {"title": "Agents at work", "accent": "what changes on Monday", "media": {"kind": "image", "asset": "'$A'"}, "notes": ["Open with the question from the hallway", "Pause before the first example"], "cue": "Let me start with a question"}}},
  {"op": "slide_add", "params": {"fields": {"title": "From answers to actions", "accent": "the assistant does the work", "notes": ["Plan, use tools, check the result"]}}},
  {"op": "slide_add", "params": {"fields": {"title": "Someone who can say stop", "media": {"kind": "image", "asset": "'$B'"}, "notes": ["Clear goals and a person in charge"]}}},
  {"op": "slide_add", "params": {"fields": {"title": "Which one first?", "media": {"kind": "poll", "question": "Which task would you hand over first?", "options": ["Meeting notes", "Customer follow-up", "Reports"]}}}},
  {"op": "slide_add", "params": {"fields": {"title": "Try it before Friday", "qr": {"url": "https://example.com/start"}}}}]}' >/dev/null
sleep 1.5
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
cmd '{"command": "goto", "step": 3, "id": "screens-goto-3"}' >/dev/null; sleep 1.5
shot presenter-poll.png "Presenter"; webp presenter-poll.png polls.webp
menu "Play" "Stop Presenting"; sleep 1
quitapp
echo "e2e-screens: done"
# The guest's own container goes again.
cleanguest
