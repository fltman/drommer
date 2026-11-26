#!/bin/zsh
# Phase 2 round trip against the real app (PLAN §3 phase 2: build a talk from three library slides, move a slide with
# its subslides, make a customer variant; other talks and the library unchanged), and pictures of the Studio, Talk
# Settings, the library window, the share sheet and the stage window. Under the GUI lock, Anders idle 90 s:
#
#   ~/Projekt/the-apps/tools/with-gui-lock.sh drommer -- scripts/e2e-studio.sh
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="$PWD/build/e2e-studio"
# The guest copy (com.brattoo.drommer.debug.guest): its own container, so emptying the library below can never touch
# the Debug build's (2026-11-26: these scripts emptied the Debug build's library).
APP=$(scripts/guest-copy.sh) || { echo "no guest copy" >&2; exit 1; }
source scripts/e2e-common.zsh
idle
# Only the Debug build's own library, in its own container, ever: emptied so the test starts from nothing.
LIBRARY="$HOME/Library/Containers/com.brattoo.drommer.debug.guest/Data/Library/Application Support/Library"
[[ "$LIBRARY" == "$HOME/Library/Containers/com.brattoo.drommer.debug.guest/"* ]] && rm -rf "$LIBRARY"   # the guest's only

magick -size 1600x900 gradient:'#0b1a3a'-'#5b8cff' -fill '#ffffff' -draw "circle 1200,300 1300,300" "$OUT/invented.png"

launch; findport || { echo "no agent API" >&2; exit 1; }
echo "app pid $PID at $BASE"

# Talk A: three slides, the second with two subslides and an image; private fields to watch for in the handout.
A=$(post /api/v1/documents '{"name": "Invented Source Talk"}' | j 'd["document"]["id"]')
IMG=$(curl -s -X POST $H -H 'Content-Type: image/png' --data-binary @"$OUT/invented.png" "$BASE/api/v1/documents/$A/media?name=sky.png" | j 'd["asset"]["id"]')
S1=11111111-1111-1111-1111-111111111111; S2=22222222-2222-2222-2222-222222222222; S3=33333333-3333-3333-3333-333333333333
post /api/v1/documents/$A/steps '{"steps": [
  {"op": "talk_set", "params": {"title": "Invented Source Talk", "brief": "SECRET-BRIEF"}},
  {"op": "slide_add", "params": {"id": "'$S1'", "fields": {"title": "Opening", "notes": ["SECRET-NOTE"]}}},
  {"op": "slide_add", "params": {"id": "'$S2'", "fields": {"title": "The sky", "accent": "over Kalmar", "media": {"kind": "image", "asset": "'$IMG'"}}}},
  {"op": "slide_add", "params": {"parent": "'$S2'", "fields": {"title": "Morning"}}},
  {"op": "slide_add", "params": {"parent": "'$S2'", "fields": {"title": "Evening"}}},
  {"op": "slide_add", "params": {"id": "'$S3'", "fields": {"title": "Closing", "qr": {"url": "https://example.com"}}}}
]}' | j 'd["document"]["slides"], d["document"]["subslides"]'

# Save all three to the library; the search forgives a typo.
for s in $S1 $S2 $S3; do post /api/v1/library '{"document": "'$A'", "slide": "'$s'"}' | j '"saved", d["slide"]["title"]'; done
curl -s "$BASE/api/v1/library?q=Kalmr" | j '"search Kalmr:", [s["title"] for s in d["slides"]]'
LIB=($(curl -s "$BASE/api/v1/library" | j '" ".join(s["id"] for s in sorted(d["slides"], key=lambda s: s["title"]))'))

# Talk B from the three library slides, then a slide with its subslides moved first, then a customer change.
B=$(post /api/v1/documents '{"name": "Invented Customer Talk"}' | j 'd["document"]["id"]')
for l in $LIB; do post /api/v1/documents/$B/library-slides '{"library": "'$l'"}' | j '"placed", d["applied"][0]["id"][:8]'; done
SKY=$(curl -s "$BASE/api/v1/documents/$B" | j '[s["id"] for s in d["document"]["talk"]["slides"] if s["content"]["title"] == "The sky"][0]')
FIRST=$(curl -s "$BASE/api/v1/documents/$B" | j 'd["document"]["talk"]["slides"][0]["id"]')
post /api/v1/documents/$B/steps '{"steps": [
  {"op": "slide_move", "params": {"id": "'$SKY'", "before": "'$FIRST'"}},
  {"op": "slide_update", "params": {"id": "'$SKY'", "fields": {"accent": "for an invented customer"}}}
]}' | j '"moved + variant:", d["applied"]'
curl -s "$BASE/api/v1/documents/$B" | j '"B:", [(s["content"]["title"], s["content"]["accent"], len(s["subslides"]), bool(s.get("origin"))) for s in d["document"]["talk"]["slides"]], "assets", len(d["document"]["talk"]["assets"])'
curl -s "$BASE/api/v1/documents/$A" | j '"A unchanged:", [(s["content"]["title"], s["content"]["accent"]) for s in d["document"]["talk"]["slides"]]'
curl -s "$BASE/api/v1/library?q=sky" | j '"library unchanged:", [(s["title"], s["excerpt"]) for s in d["slides"]]'

# The handout never carries private fields.
curl -s -X POST $H "$BASE/api/v1/documents/$A/handout" -o "$OUT/handout.html"
grep -q SECRET "$OUT/handout.html" && echo "handout LEAKS a private field" || echo "handout: no private fields ($(wc -c < "$OUT/handout.html") bytes)"

# Pictures: the Studio with the placed slide selected and the inspector; Talk Settings; the library; sharing.
idle; front; "$TOOLS/safemenu/safemenu" --pid "$PID" --check "Edit" "Undo Changes by Agent" && echo "undo is named for the agent's change"
sleep 1; shot studio.png "Invented Customer Talk"

# The inspector, without synthetic keys: set the title field's value through accessibility and confirm it (Return).
setfield inspectorTitle "The sky, set through accessibility"
sleep 0.5
curl -s "$BASE/api/v1/documents/$B" | j '"title after AXValue:", [s["content"]["title"] for s in d["document"]["talk"]["slides"]][0]'
front; "$TOOLS/safemenu/safemenu" --pid "$PID" --check "Edit" "Undo Change Title" && echo "undo is named Change Title"
sleep 0.5; shot studio-edited.png "Invented Customer Talk"
menu "File" "Talk Settings…"; sleep 1; shot talk-settings.png "Invented Customer Talk"; press "Done"
menu "Window" "Slide Library"; sleep 1; shot library.png "Slide Library"
menu "File" "Share with Audience…"; sleep 1; shot share.png "Invented"; press "Close"

# The stage window in rehearsal mode has a real size now (phase 1's last finding).
menu "Play" "Present"; sleep 1; press "preflightPresent"; sleep 2
shot stage.png "Stage"; shot presenter.png "Presenter"
menu "Play" "Stop Presenting"; sleep 1
curl -s "$BASE/api/v1/presentation" | j '"after stop:", d["presenting"]'

quitapp
echo "e2e-studio: done"
# The guest's own container goes again.
scripts/guest-clean.sh >/dev/null 2>&1 || echo "guest not cleaned (still running?)"
