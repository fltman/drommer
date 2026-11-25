#!/bin/zsh
# Gap 5's GUI check (about a minute): Generate Image… and Describe with AI ask with the unknown price, and Cancel sends
# nothing and changes nothing. No real key and no request out: -DrommerTestPaidStub (Debug only) makes the guest copy
# believe a key is saved and answers every AI request locally; nothing touches the Keychain. Only Cancel is pressed.
# Plus the agent's side: 402 and 422 before anything goes.
#   ~/Projekt/the-apps/tools/with-gui-lock.sh drommer -- scripts/e2e-paid.sh
set -euo pipefail
cd "$(dirname "$0")/.."
APP=$(scripts/guest-copy.sh)
OUT="$PWD/build/e2e-paid"
source scripts/e2e-common.zsh
cleanguest() { stopapp; sleep 1; scripts/guest-clean.sh >/dev/null 2>&1 || true; }
trap cleanguest EXIT INT TERM
TRAPZERR() { cleanguest; }
idle
magick -size 800x500 gradient:'#0b1a3a'-'#5b8cff' -fill '#ffd75e' -draw "circle 200,150 250,150" "$OUT/sky.png"
launch -DrommerTestPaidStub YES
findport || { echo "no agent API" >&2; exit 1; }
curl -s "$BASE/api/v1/status" | j '"drömmer:", d["app"]["bundleID"], d["pid"]'
D=$(post /api/v1/documents '{"name": "Invented Paid Talk"}' | j 'd["document"]["id"]')
A=$(curl -s -X POST $H -H 'Content-Type: image/png' --data-binary @"$OUT/sky.png" "$BASE/api/v1/documents/$D/media?name=sky.png" | j 'd["asset"]["id"]')
S=$(post /api/v1/documents/$D/steps '{"steps": [{"op": "slide_add", "params": {"fields": {"title": "The sky", "media": {"kind": "image", "asset": "'$A'"}}}}]}' | j 'd["applied"][0]["id"]')
state() { curl -s "$BASE/api/v1/documents/$D" | j 'len(d["document"]["talk"]["assets"]), d["document"]["talk"]["slides"][0]["content"].get("mediaDescription", "")'; }
BEFORE=$(state)

# The agent's side: refused as a whole before anything is sent.
echo "agent without allowPaid: $(curl -s -o /dev/null -w '%{http_code}' -X POST $H -H 'Content-Type: application/json' -d '{"slide": "'$S'", "prompt": "x"}' "$BASE/api/v1/documents/$D/image-generation")"
echo "agent without allowUnknownPrice: $(curl -s -o /dev/null -w '%{http_code}' -X POST $H -H 'Content-Type: application/json' -d '{"slide": "'$S'", "prompt": "x", "allowPaid": true}' "$BASE/api/v1/documents/$D/image-generation")"

# The window: Generate Image… → the prompt → Generate → the price question → Cancel.
press "Media"; sleep 0.4
press "Generate Image…"; sleep 0.8
setfield imagePrompt "A calm invented sky"
# The price question is app-modal (runModal), so the press itself reports an error while it waits; what counts is
# that the question is then up, with Cancel.
press "paidGenerate" || true; sleep 1
shot paid-generate.png "Invented Paid Talk"
front; swift scripts/axbuttons.swift --pid "$PID" | tee "$OUT/generate-buttons.txt"
grep -q '"Cancel"' "$OUT/generate-buttons.txt" && grep -q '"Generate"' "$OUT/generate-buttons.txt" && echo "the price question is up" || { echo "no price question" >&2; exit 1; }
press "paidCancel"; sleep 0.8
# Describe with AI → the price question → Cancel.
press "Describe with AI" || true; sleep 1
shot paid-describe.png "Invented Paid Talk"
press "paidCancel"; sleep 0.8
[[ "$(state)" == "$BEFORE" ]] && echo "Cancel sent nothing and changed nothing ($BEFORE)" || { echo "the talk changed: $(state)" >&2; exit 1; }

quitapp
cleanguest; echo "drömmer guest cleaned"
echo "e2e-paid: done"
