#!/bin/zsh
# Phase 6 round trip against the real app: every entrance tried in Talk Settings between the talk's own (invented)
# pictures, pictured halfway; then presented with the stage in a window: the terminal intro typing and moving on by
# itself, Particle Swirl on the stage, and a film with captions set through the API. No sound (a silent test film),
# no key. Under the GUI lock, Anders idle 90 s:
#   ~/Projekt/the-apps/tools/with-gui-lock.sh drommer -- scripts/e2e-stage.sh
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="$PWD/build/e2e-stage"
source scripts/e2e-common.zsh
idle
magick -size 1600x900 gradient:'#0b1a3a'-'#5b8cff' -fill '#ffffff' -draw "circle 1200,300 1300,300" "$OUT/a.png"
magick -size 1600x900 gradient:'#3a0b1a'-'#ffb35b' -fill '#0b1a3a' -draw "polygon 0,900 600,380 1200,900" "$OUT/b.png"
ffmpeg -loglevel error -f lavfi -i testsrc2=size=1280x720:rate=30 -t 8 -pix_fmt yuv420p -an "$OUT/film.mp4"
live() { curl -s "$BASE/api/v1/presentation" | j "$1"; }
waitfor() { for i in {1..$(( $2 * 4 ))}; do [[ "$(live "$1")" == "True" ]] && return 0; sleep 0.25; done; echo "never true: $1" >&2; return 1; }
cmd() { curl -s -X POST $H -H 'Content-Type: application/json' -d "$1" "$BASE/api/v1/presentation/commands"; }

launch; findport || { echo "no agent API" >&2; exit 1; }
echo "app pid $PID at $BASE"
D=$(post /api/v1/documents '{"name": "Invented Stage Talk"}' | j 'd["document"]["id"]')
A=$(curl -s -X POST $H -H 'Content-Type: image/png' --data-binary @"$OUT/a.png" "$BASE/api/v1/documents/$D/media?name=sky.png" | j 'd["asset"]["id"]')
B=$(curl -s -X POST $H -H 'Content-Type: image/png' --data-binary @"$OUT/b.png" "$BASE/api/v1/documents/$D/media?name=dusk.png" | j 'd["asset"]["id"]')
F=$(curl -s -X POST $H -H 'Content-Type: video/mp4' --data-binary @"$OUT/film.mp4" "$BASE/api/v1/documents/$D/media?name=pattern.mp4" | j 'd["asset"]["id"]')
post /api/v1/documents/$D/steps '{"steps": [
  {"op": "slide_add", "params": {"fields": {"title": "Intro", "media": {"kind": "terminal", "prompt": "What if the <mark>talk</mark> listened?", "showThinking": false, "autoAdvance": true}}}},
  {"op": "slide_add", "params": {"fields": {"title": "The sky", "media": {"kind": "image", "asset": "'$A'"}}}},
  {"op": "slide_add", "params": {"fields": {"title": "Dusk", "media": {"kind": "image", "asset": "'$B'"}}}},
  {"op": "captions_set", "params": {"asset": "'$F'", "language": "en", "cues": [{"start": 0, "end": 4000, "text": "An invented caption over a test film"}, {"start": 4000, "end": 8000, "text": "The second line"}]}},
  {"op": "slide_add", "params": {"fields": {"title": "A film", "showTitle": false, "captionTrack": "original", "media": {"kind": "video", "asset": "'$F'", "autoplay": true}}}}]}' | j '"slides:", d["document"]["slides"]'

# Talk Settings: every entrance, tried between "The sky" and "Dusk", pictured about halfway.
menu "File" "Talk Settings…"; sleep 1.5
for t in glide portal prism cinema particles dissolve morph; do
  post /api/v1/documents/$D/steps '{"steps": [{"op": "appearance_set", "params": {"transition": "'$t'"}}]}' >/dev/null
  sleep 0.4
  press "tryTransition"; sleep 0.35
  shotsheet "try-$t.png"
  sleep 1
done
press "Done"; sleep 0.5
# One slide's own entrance tried in the inspector (2026-12-02): the film slide enters with Prism from "Dusk".
post /api/v1/documents/$D/steps '{"steps": [{"op": "appearance_set", "params": {"transition": "dissolve"}}]}' >/dev/null
FILM=$(curl -s "$BASE/api/v1/documents/$D" | j 'd["document"]["talk"]["slides"][-1]["id"]')
post /api/v1/documents/$D/steps '{"steps": [{"op": "slide_update", "params": {"id": "'$FILM'", "fields": {"transition": "prism"}}}]}' >/dev/null
post /api/v1/debug/select-last '{"document": "'$D'"}' >/dev/null; sleep 0.8
front
# View › Slide Overview (2026-12-02), pictured.
menu "View" "Slide Overview"; sleep 1.5; shotsheet overview.png; press "Done"; sleep 0.5
press "tryTransitionSlide" && { sleep 0.45; shot inspector-try.png "Invented Stage Talk"; sleep 1.2; shot inspector-tried.png "Invented Stage Talk"; } || { echo "✘ no Try in the inspector"; CLICK_FAILED=1; }

# Help › Agent Access: the splash with the line for an agent (Copy is not pressed: the clipboard is Anders's).
menu "Help" "Agent Access"; sleep 1.2
shot splash.png "Welcome to"
front; "$BIN/axbuttons" --pid "$PID"
press "Close"; sleep 0.5
# View › Command Palette… (⌘K): every command in the menus; pictured with a query typed, closed from the menu again.
menu "View" "Command Palette…"; sleep 1
setfield paletteField "slide" --no-confirm; sleep 0.6
shot palette.png "Command Palette" | tee "$OUT/palette.said"
# Closed from the menu only if it is still open (the menu item opens it when it isn't).
grep -q "^picture:" "$OUT/palette.said" && { menu "View" "Command Palette…"; sleep 0.5; }

# Presenting: the terminal types and moves on by itself; then Particle Swirl on the stage; then the captioned film.
post /api/v1/documents/$D/steps '{"steps": [{"op": "appearance_set", "params": {"transition": "particles"}}]}' >/dev/null
menuis off "Play" "Stop Presenting"
menu "Play" "Present"; sleep 1.5
press "preflightPresent"; sleep 1   # the preflight sheet
waitfor 'd["presenting"]' 6   # the film's media is written first
menuis on "Play" "Stop Presenting"; menuis on "Play" "Next Step"; menuis on "Play" "Connect Phone…"
shot stage-terminal.png "Stage"
waitfor 'd["step"] == 1' 8
echo "the terminal intro moved on by itself"
# Its quiet key clicks (2026-12-02, PLAN §2.4): one for each look that added letters, so a dozen or more for its prompt.
CLICKS=$(post /api/v1/debug/terminal-clicks '{}' | python3 -I -c 'import json,sys; print(json.load(sys.stdin).get("clicks", 0))')
(( CLICKS >= 10 )) && echo "✔ the terminal clicked as it typed ($CLICKS clicks)" || { echo "✘ the terminal typed with $CLICKS clicks"; CLICK_FAILED=1; }
press "allowAgentControl"; sleep 0.3
cmd '{"command": "next", "id": "e2e-stage-next-1"}' >/dev/null; sleep 0.4
shot stage-particles.png "Stage"
sleep 1.2; shot stage-dusk.png "Stage"
cmd '{"command": "next", "id": "e2e-stage-next-2"}' >/dev/null; sleep 2.5
shot stage-captions.png "Stage"
waitfor 'd["current"] == "A film"' 3

menu "Play" "Stop Presenting"; sleep 1
menuis off "Play" "Next Step"
# Several pictures dropped on a slide (2026-12-02): the first is its picture, the rest its subslides, one undo step.
post /api/v1/debug/select-last '{"document": "'$D'"}' >/dev/null; sleep 0.3
post /api/v1/debug/drop-on-selected '{"document": "'$D'"}' >/dev/null; sleep 0.5
DROPPED=$(curl -s "$BASE/api/v1/documents/$D" | j 'd["document"]["talk"]["slides"][-1]["content"]["media"]["kind"], [x["content"]["title"] for x in d["document"]["talk"]["slides"][-1]["subslides"]]')
[[ "$DROPPED" == "image ['second', 'third']" ]] && echo "✔ three pictures dropped on a slide: its picture and two subslides" || { echo "✘ the drop on a slide gave $DROPPED"; CLICK_FAILED=1; }
quitapp
echo "e2e-stage: done"
# The guest's own container goes again.
cleanguest
[[ -z "${CLICK_FAILED:-}" ]] || exit 1
