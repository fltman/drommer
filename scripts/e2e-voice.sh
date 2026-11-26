#!/bin/zsh
# Phase 3 round trip against the real app, without a microphone: a typed rehearsal line gives a suggestion, Show Next
# Step moves, an explicit request shows a library slide on the stage (found without AI), Back to the Talk returns; also
# the stage window's size (phase 1's last finding) and the share sheet (not seen in phase 2). Under the GUI lock,
# Anders idle 90 s:   ~/Projekt/the-apps/tools/with-gui-lock.sh drommer -- scripts/e2e-voice.sh
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="$PWD/build/e2e-voice"
# The guest copy (com.brattoo.drommer.debug.guest): its own container, so emptying the library below can never touch
# the Debug build's (2026-11-26: these scripts emptied the Debug build's library).
APP=$(scripts/guest-copy.sh) || { echo "no guest copy" >&2; exit 1; }
source scripts/e2e-common.zsh
idle
LIBRARY="$HOME/Library/Containers/com.brattoo.drommer.debug.guest/Data/Library/Application Support/Library"
[[ "$LIBRARY" == "$HOME/Library/Containers/com.brattoo.drommer.debug.guest/"* ]] && rm -rf "$LIBRARY"   # the guest's only
magick -size 1600x900 gradient:'#0b1a3a'-'#5b8cff' -fill '#ffffff' -draw "circle 1200,300 1300,300" "$OUT/invented.png"

launch; findport || { echo "no agent API" >&2; exit 1; }
echo "app pid $PID at $BASE"

# A slide for the library, then the talk to rehearse: the second slide's cue is what will be typed.
L=$(post /api/v1/documents '{"name": "Invented Library Source"}' | j 'd["document"]["id"]')
IMG=$(curl -s -X POST $H -H 'Content-Type: image/png' --data-binary @"$OUT/invented.png" "$BASE/api/v1/documents/$L/media?name=team.png" | j 'd["asset"]["id"]')
T1=44444444-4444-4444-4444-444444444444
post /api/v1/documents/$L/steps '{"steps": [{"op": "slide_add", "params": {"id": "'$T1'", "fields": {"title": "Barnskyddsteamet", "accent": "an invented team", "media": {"kind": "image", "asset": "'$IMG'"}}}}]}' >/dev/null
post /api/v1/library '{"document": "'$L'", "slide": "'$T1'"}' | j '"library:", d["slide"]["title"]'

D=$(post /api/v1/documents '{"name": "Invented Rehearsal Talk"}' | j 'd["document"]["id"]')
post /api/v1/documents/$D/steps '{"steps": [
  {"op": "talk_set", "params": {"title": "Invented Rehearsal Talk", "language": "sv", "spokenLanguage": "sv", "insightLanguage": "sv"}},
  {"op": "slide_add", "params": {"fields": {"title": "Vi har lärt oss", "accent": "att fråga.", "notes": ["Beskriv det bekanta."], "question": "Vad använde ni först?"}}},
  {"op": "slide_add", "params": {"fields": {"title": "Men tänk om AI också", "accent": "kunde göra jobbet.", "cue": "Men tänk om AI också kan göra jobbet åt oss.", "keywords": ["agent", "göra jobbet"]}}},
  {"op": "slide_add", "params": {"fields": {"title": "Nästa steg", "accent": "börjar med er."}}}
]}' | j '"talk:", d["document"]["slides"], "slides"'

menu "Play" "Present"; sleep 1; press "preflightPresent"; sleep 2
curl -s "$BASE/api/v1/presentation" | j '"presenting:", d["presenting"], "step", d["step"], d["current"]'
shot stage.png "Stage"

# A typed line: the next slide's cue gives a suggestion (rehearsal engine, no AI); nothing moves by itself.
setfield rehearseLine "Men tänk om AI också kan göra jobbet åt oss."
sleep 1
curl -s "$BASE/api/v1/presentation" | j '"after the line, still step", d["step"]'
shot presenter-suggestion.png "Presenter"
press "Show Next Step"; sleep 1
curl -s "$BASE/api/v1/presentation" | j '"after Show Next Step:", d["step"], d["current"]'

# An explicit request shows the library slide on top of the talk.
setfield rehearseLine "Visa sliden om barnskydsteamet."
sleep 2
curl -s "$BASE/api/v1/presentation" | j '"on the stage:", d["current"], "talk step", d["step"]'
shot stage-library.png "Stage"
press "Back to the Talk"; sleep 1
curl -s "$BASE/api/v1/presentation" | j '"back:", d["current"]'

menu "Play" "Stop Presenting"; sleep 1
curl -s "$BASE/api/v1/presentation" | j '"after stop:", d["presenting"]'

# The share sheet on the talk's own window.
menu "File" "Share with Audience…"; sleep 1; shot share.png "Invented Rehearsal Talk"; press "Close"
quitapp
echo "e2e-voice: done"
# The guest's own container goes again.
scripts/guest-clean.sh >/dev/null 2>&1 || echo "guest not cleaned (still running?)"
