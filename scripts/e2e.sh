#!/bin/zsh
# The phase 0 round trip against the real app: an agent makes a talk with three slides by curl, and it is shown in a
# window. Run it under the series' GUI lock, when Anders has been idle for 90 s:
#
#   ~/Projekt/the-apps/tools/with-gui-lock.sh drommer -- scripts/e2e.sh
#
# Starts the Debug build (its own container) in the background without keys or restored windows, talks only to the
# pid it started, takes a picture of the app's own window only (build/e2e/window.png), and stops the app by its pid.
# The picture on the slide is generated here: invented material.
set -euo pipefail
cd "$(dirname "$0")/.."
# The guest copy (com.brattoo.drommer.debug.guest): its own container, never the Debug build's (2026-11-26).
APP=$(scripts/guest-copy.sh) || { echo "no guest copy" >&2; exit 1; }
FIRST="$PWD/build/guest/first-runs/e2e"
[[ -e "$FIRST" ]] || { echo "first run of e2e.sh in the guest copy (com.brattoo.drommer.debug.guest)"; mkdir -p "${FIRST:h}"; : > "$FIRST"; }
OUT="$PWD/build/e2e"
# The helper tools, built beforehand by scripts/build-tools.sh under the build lock: a GUI run compiles nothing.
BIN="$PWD/build/perf/bin"
for t in windowid; do
  [[ -x "$BIN/$t" ]] || { echo "Build the helper tools first: scripts/build-tools.sh (no $BIN/$t)" >&2; exit 1; }
done
TOOLS="$HOME/Projekt/the-apps/tools"
[[ -d "$APP" ]] || { echo "Build first: scripts/build.sh" >&2; exit 1; }
[[ -d /tmp/gui-test.lock ]] || { echo "Take the GUI lock first (tools/with-gui-lock.sh)." >&2; exit 1; }
"$TOOLS/user-idle.sh" --atleast 90 >/dev/null || { echo "Anders is using the Mac; try later." >&2; exit 75; }
mkdir -p "$OUT"; rm -f "$OUT"/*(N)

magick -size 1600x900 gradient:'#0b1a3a'-'#5b8cff' -fill '#ffffff' -draw "circle 1200,300 1300,300" \
  -fill '#0b1a3a' -draw "polygon 0,900 500,420 900,900" -draw "polygon 600,900 1100,500 1600,900" "$OUT/invented.png"

env -u OPENROUTER_API_KEY -u OPENAI_API_KEY "$APP/Contents/MacOS/Drommer" -ApplePersistenceIgnoreState YES >"$OUT/app.log" 2>&1 &
PID=$!
trap 'kill $PID 2>/dev/null || true' EXIT

# Find the port that answers with this pid (SIBLINGS §1: talk to the copy you started).
BASE=""
for i in {1..60}; do
  for p in 9004 {9401..9419}; do
    s=$(curl -s -m 0.3 "http://127.0.0.1:$p/api/v1/status" || true)
    if [[ "$s" == *"\"pid\" : $PID"* ]]; then BASE="http://127.0.0.1:$p"; break 2; fi
  done
  sleep 0.5
done
[[ -n "$BASE" ]] || { echo "The app's agent API didn't answer." >&2; exit 1; }
echo "agent API at $BASE (pid $PID)"
H=(-H 'X-Drommer-Agent: 1')
j() { python3 -I -c "import json,sys; d=json.load(sys.stdin); print($1)"; }

curl -s "$BASE/api/v1/status" | j 'd["app"]["name"], d["app"]["bundleID"], d["port"]'
ID=$(curl -s -X POST $H -H 'Content-Type: application/json' -d '{"name": "Invented Kickoff"}' "$BASE/api/v1/documents" | j 'd["document"]["id"]')
echo "talk $ID"
ASSET=$(curl -s -X POST $H -H 'Content-Type: image/png' --data-binary @"$OUT/invented.png" "$BASE/api/v1/documents/$ID/media?name=invented.png" | j 'd["asset"]["id"]')
echo "asset $ASSET"
PARENT=6F9619FF-8B86-D011-B42D-00C04FC964FF
curl -s -X POST $H -H 'Content-Type: application/json' -d '{"steps": [
  {"op": "talk_set", "params": {"title": "Invented Kickoff", "duration": 20, "rationale": "phase 0 round trip"}},
  {"op": "slide_add", "params": {"fields": {"title": "Welcome", "accent": "to an invented kickoff", "notes": ["Say hello.", "Ask who has travelled furthest."]}}},
  {"op": "slide_add", "params": {"id": "'$PARENT'", "fields": {"title": "Where we are", "media": {"kind": "image", "asset": "'$ASSET'"}, "showTitle": false, "notes": ["Point at the two peaks."]}}},
  {"op": "slide_add", "params": {"parent": "'$PARENT'", "fields": {"title": "The detail", "qr": {"url": "https://example.com"}}}},
  {"op": "slide_add", "params": {"fields": {"title": "Next steps", "media": {"kind": "poll", "question": "Which first?", "options": ["Plan", "Build"]}}}}
]}' "$BASE/api/v1/documents/$ID/steps" | j '[a["op"] for a in d["applied"]], d["document"]["slides"], d["document"]["subslides"]'

# A wrong call changes nothing and says why.
curl -s -X POST $H -H 'Content-Type: application/json' -d '{"steps": [{"op": "slide_add", "params": {"fields": {"titel": "x"}}}]}' \
  "$BASE/api/v1/documents/$ID/steps" | j 'd["error"]["message"]'
curl -s -o /dev/null -w "without the header: %{http_code}\n" -X POST "$BASE/api/v1/documents"
curl -s -o /dev/null -w "with an Origin: %{http_code}\n" -H 'Origin: https://example.com' "$BASE/api/v1/status"

curl -s "$BASE/api/v1/documents/$ID" | j '[(s["content"]["title"], [u["content"]["title"] for u in s["subslides"]]) for s in d["document"]["talk"]["slides"]]'
curl -s "$BASE/api/v1/operations" | j 'len(d["operations"])'
curl -s "$BASE/drommer" | head -1

# Undo the build and redo it by hand would need a click; undo once and check the slides went, then build again.
curl -s -X POST $H "$BASE/api/v1/documents/$ID/undo" | j 'd["undone"], d["document"]["slides"]'
curl -s -X POST $H -H 'Content-Type: application/json' -d '{"steps": [
  {"op": "slide_add", "params": {"fields": {"title": "Welcome", "accent": "to an invented kickoff", "notes": ["Say hello."]}}},
  {"op": "slide_add", "params": {"id": "'$PARENT'", "fields": {"title": "Where we are", "media": {"kind": "image", "asset": "'$ASSET'"}, "showTitle": false}}},
  {"op": "slide_add", "params": {"parent": "'$PARENT'", "fields": {"title": "The detail", "qr": {"url": "https://example.com"}}}},
  {"op": "slide_add", "params": {"fields": {"title": "Next steps"}}}
]}' "$BASE/api/v1/documents/$ID/steps" | j 'd["document"]["slides"], d["document"]["subslides"]'

# The app's own window only (site/CONTRACT: never the desktop).
sleep 1
WID=$("$BIN/windowid" "$PID" --largest 2>/dev/null)
if [[ "$WID" != 0 ]]; then screencapture -x -o -l "$WID" "$OUT/window.png" && echo "window picture: $OUT/window.png"; else echo "no window found to picture"; fi
echo "e2e: done"
# The guest stopped (its pid only), then its own container goes again.
kill $PID 2>/dev/null || true; for i in {1..20}; do kill -0 $PID 2>/dev/null || break; sleep 0.25; done
scripts/guest-clean.sh >/dev/null 2>&1 || echo "guest not cleaned (still running?)"
