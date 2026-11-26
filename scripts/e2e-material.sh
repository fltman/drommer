#!/bin/zsh
# Phase 4 round trip against the real app with NO key anywhere (env stripped, the Debug keychain has no item): every AI
# button must say what is missing and make no call. Generate Image…, the chat (the message stays in the field),
# Settings › Material, and the library's suggestions. Under the GUI lock, Anders idle 90 s:
#   ~/Projekt/the-apps/tools/with-gui-lock.sh drommer -- scripts/e2e-material.sh
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="$PWD/build/e2e-material"
# The guest copy (com.brattoo.drommer.debug.guest): its own container, so emptying the library below can never touch
# the Debug build's (2026-11-26: these scripts emptied the Debug build's library).
APP=$(scripts/guest-copy.sh) || { echo "no guest copy" >&2; exit 1; }
source scripts/e2e-common.zsh
idle
security find-generic-password -s com.brattoo.drommer.debug.guest -a openrouter >/dev/null 2>&1 && { echo "The guest's keychain has an OpenRouter key; this test needs none." >&2; exit 1; }   # presence only, never read
LIBRARY="$HOME/Library/Containers/com.brattoo.drommer.debug.guest/Data/Library/Application Support/Library"
[[ "$LIBRARY" == "$HOME/Library/Containers/com.brattoo.drommer.debug.guest/"* ]] && rm -rf "$LIBRARY"   # the guest's only
magick -size 1600x900 gradient:'#0b1a3a'-'#5b8cff' "$OUT/invented.png"

launch; findport || { echo "no agent API" >&2; exit 1; }
echo "app pid $PID at $BASE"
L=$(post /api/v1/documents '{"name": "Invented Source"}' | j 'd["document"]["id"]')
IMG=$(curl -s -X POST $H -H 'Content-Type: image/png' --data-binary @"$OUT/invented.png" "$BASE/api/v1/documents/$L/media?name=sky.png" | j 'd["asset"]["id"]')
S=55555555-5555-5555-5555-555555555555
post /api/v1/documents/$L/steps '{"steps": [{"op": "slide_add", "params": {"id": "'$S'", "fields": {"title": "The sky", "media": {"kind": "image", "asset": "'$IMG'"}}}}]}' >/dev/null
post /api/v1/library '{"document": "'$L'", "slide": "'$S'"}' >/dev/null
B=$(post /api/v1/documents '{"name": "Invented Material Talk"}' | j 'd["document"]["id"]')
LIB=$(curl -s "$BASE/api/v1/library" | j 'd["slides"][0]["id"]')
post /api/v1/documents/$B/library-slides '{"library": "'$LIB'"}' | j '"placed:", d["document"]["slides"]'

# Generate Image… without a key: the sheet, then a message and Settings; no call.
press "Media"; sleep 0.5
press "Generate Image…"; sleep 1
setfield imagePrompt "A calm invented sky"
press "Generate"; sleep 1
shot studio-generate.png "Invented Material Talk"
shot settings.png "Settings"
press "Material"; sleep 0.5; shot settings-material.png "Settings"

# The chat without a key: a message, and what was typed stays in the field.
press "Chat"; sleep 0.5
setfield chatField "Build three slides from the brief"
press "Send"; sleep 1
shot chat.png "Invented Material Talk"

# The library's suggestions without a key: a message.
menu "Window" "Slide Library"; sleep 1
press "Suggest for the Talk in Front"; sleep 1
shot library.png "Slide Library"

quitapp
echo "e2e-material: done"
# The guest's own container goes again.
scripts/guest-clean.sh >/dev/null 2>&1 || echo "guest not cleaned (still running?)"
