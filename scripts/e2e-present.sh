#!/bin/zsh
# Phase 1 round trip against the real app, under the GUI lock when Anders has been idle 90 s:
#
#   ~/Projekt/the-apps/tools/with-gui-lock.sh drommer -- scripts/e2e-present.sh
#
# An invented talk (made by curl) is presented from the menu, moved by an agent only after Allow Agent Control is
# switched on, the app is killed mid-talk, started again, the talk continued on the same step, and stopped.
# Starts the Debug build in English, without keys or restored windows; talks only to the pid it started; pictures
# only of its own windows (build/e2e-present/); menu presses through safemenu, button presses through axpress.
set -euo pipefail
cd "$(dirname "$0")/.."
# The guest copy (com.brattoo.drommer.debug.guest): the journal removed below is the guest's, never the Debug build's
# (2026-11-26: this removed the Debug build's own session journal, Continue the Talk's file).
APP=$(scripts/guest-copy.sh) || { echo "no guest copy" >&2; exit 1; }
OUT="$PWD/build/e2e-present"
# The helper tools, built beforehand by scripts/build-tools.sh under the build lock: a GUI run compiles nothing.
BIN="$PWD/build/perf/bin"
for t in axpress axfront windowid; do
  [[ -x "$BIN/$t" ]] || { echo "Build the helper tools first: scripts/build-tools.sh (no $BIN/$t)" >&2; exit 1; }
done
TOOLS="$HOME/Projekt/the-apps/tools"
JOURNAL="$HOME/Library/Containers/com.brattoo.drommer.debug.guest/Data/Library/Application Support/Presenting/session-journal.json"
[[ -d "$APP" ]] || { echo "Build first: scripts/build.sh" >&2; exit 1; }
[[ -d /tmp/gui-test.lock ]] || { echo "Take the GUI lock first (tools/with-gui-lock.sh)." >&2; exit 1; }
"$TOOLS/user-idle.sh" --atleast 90 >/dev/null || { echo "Anders is using the Mac; try later." >&2; exit 75; }
mkdir -p "$OUT"; rm -f "$OUT"/*(N)
[[ "$JOURNAL" == "$HOME/Library/Containers/com.brattoo.drommer.debug.guest/"* ]] && rm -f "$JOURNAL"   # the guest's only

magick -size 1600x900 gradient:'#0b1a3a'-'#5b8cff' -fill '#ffffff' -draw "circle 1200,300 1300,300" \
  -fill '#0b1a3a' -draw "polygon 0,900 500,420 900,900" -draw "polygon 600,900 1100,500 1600,900" "$OUT/invented.png"
# A silent test pattern: no sound in a test.
ffmpeg -loglevel error -f lavfi -i testsrc2=size=1280x720:rate=30 -t 6 -pix_fmt yuv420p -an "$OUT/invented.mp4"

PIDFILE="$PWD/build/e2e-present.pids"
# A test app a failed earlier run left behind is stopped first: only a pid this script recorded, and only while its
# command line is still this build's app (2026-11-25: an error inside a function skipped the exit trap).
if [[ -f "$PIDFILE" ]]; then
  for old in $(cat "$PIDFILE"); do
    ps -o command= -p "$old" 2>/dev/null | grep -q "$APP/Contents/MacOS/Drommer" && { kill -TERM "$old"; echo "stopped test app $old left by an earlier run"; }
  done
  rm -f "$PIDFILE"
fi
PID=""
launch() {
  env -u OPENROUTER_API_KEY -u OPENAI_API_KEY "$APP/Contents/MacOS/Drommer" -AppleLanguages '(en)' -ApplePersistenceIgnoreState YES -DrommerStageInWindow YES >>"$OUT/app.log" 2>&1 &
  PID=$!
  echo "$PID" >> "$PIDFILE"
}
front() { "$BIN/axfront" "$PID" >/dev/null; sleep 1; }
findport() {
  BASE=""
  for i in {1..80}; do
    for p in 9004 {9401..9419}; do
      s=$(curl -s -m 0.3 "http://127.0.0.1:$p/api/v1/status" || true)
      if [[ "$s" == *"\"pid\" : $PID"* ]]; then BASE="http://127.0.0.1:$p"; return 0; fi
    done
    sleep 0.5
  done
  return 1
}
shot() {  # shot <file> <window title prefix>: the largest on-screen window of this pid with that title
  local wid
  wid=$("$BIN/windowid" "$PID" "$2")
  if [[ "$wid" != 0 ]]; then
    screencapture -x -o -l "$wid" "$OUT/$1" 2>/dev/null && echo "picture: $OUT/$1" || echo "window $wid (\"$2\") couldn't be pictured"
  else echo "no window \"$2\" to picture"; fi
}
H=(-H 'X-Drommer-Agent: 1')
j() { python3 -I -c "import json,sys; d=json.load(sys.stdin); print($1)"; }
cmd() { curl -s -X POST $H -H 'Content-Type: application/json' -d "$1" "$BASE/api/v1/presentation/commands"; }
trap 'kill $PID 2>/dev/null || true' EXIT
# zsh skips the EXIT trap when errexit ends the script inside a function; stop the app on the error itself too.
TRAPZERR() { kill $PID 2>/dev/null || true; }

launch; findport || { echo "no agent API" >&2; exit 1; }
echo "app pid $PID at $BASE"
ID=$(curl -s -X POST $H -H 'Content-Type: application/json' -d '{"name": "Invented Rehearsal"}' "$BASE/api/v1/documents" | j 'd["document"]["id"]')
IMG=$(curl -s -X POST $H -H 'Content-Type: image/png' --data-binary @"$OUT/invented.png" "$BASE/api/v1/documents/$ID/media?name=peaks.png" | j 'd["asset"]["id"]')
VID=$(curl -s -X POST $H -H 'Content-Type: video/mp4' --data-binary @"$OUT/invented.mp4" "$BASE/api/v1/documents/$ID/media?name=pattern.mp4" | j 'd["asset"]["id"]')
P=6F9619FF-8B86-D011-B42D-00C04FC964FF
# A web slide's page points at a closed port on this Mac (2026-12-02): nothing leaves it.
NOWHERE="http://127.0.0.1:$(python3 -I -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1]); s.close()')"
curl -s -X POST $H -H 'Content-Type: application/json' -d '{"steps": [
  {"op": "talk_set", "params": {"title": "Invented Rehearsal", "duration": 10}},
  {"op": "appearance_set", "params": {"background": "aurora", "intensity": 45}},
  {"op": "slide_add", "params": {"fields": {"title": "What if your next idea", "accent": "could take shape at once?", "notes": ["Open with an idea that never happened."]}}},
  {"op": "slide_add", "params": {"id": "'$P'", "fields": {"title": "Two peaks", "media": {"kind": "image", "asset": "'$IMG'"}, "notes": ["Point at the peaks."]}}},
  {"op": "slide_add", "params": {"parent": "'$P'", "fields": {"title": "The far one", "media": {"kind": "image", "asset": "'$IMG'"}, "showTitle": false}}},
  {"op": "slide_add", "params": {"fields": {"title": "A film", "showTitle": false, "media": {"kind": "video", "asset": "'$VID'", "autoplay": false}, "nextWhenFilmEnds": true}}},
  {"op": "slide_add", "params": {"fields": {"title": "Next steps", "accent": "start with you.", "qr": {"url": "https://example.com"}}}},
  {"op": "slide_add", "params": {"fields": {"title": "A page", "media": {"kind": "web", "url": "'$NOWHERE'/page"}}}}
]}' "$BASE/api/v1/documents/$ID/steps" | j 'd["document"]["slides"], d["document"]["subslides"]'

idle() { "$TOOLS/user-idle.sh" --atleast 90 >/dev/null || { echo "Anders came back; stopping here." >&2; exit 75; }; }
idle; front
"$TOOLS/safemenu/safemenu" --pid "$PID" "Play" "Present"
sleep 1
"$BIN/axpress" --pid "$PID" "preflightPresent"   # by identifier: "Present" is also the toolbar chip's name
sleep 2
curl -s "$BASE/api/v1/presentation" | j 'd["presenting"], d["step"], d["count"], d["current"], d["allowAgentControl"]'
cmd '{"command": "next"}' | j 'd["error"]["reason"]'
"$BIN/axpress" --pid "$PID" "allowAgentControl"
sleep 0.5
cmd '{"command": "next", "id": "e2e-0001"}' | j 'd["step"], d["current"], d["applied"]'
cmd '{"command": "next", "id": "e2e-0001"}' | j '"retry applied:", d["applied"], "step", d["step"]'
sleep 1; shot stage-image.png "Stage"
cmd '{"command": "next"}' | j 'd["step"], d["current"]'
cmd '{"command": "next"}' | j 'd["step"], d["current"], "waits:", d["videoWaiting"]'
cmd '{"command": "next"}' | j '"after next:", d["step"], "playing:", d["videoPlaying"]'
# The stage's film player, once a second (2026-12-02: once in five runs a film told to play stayed at 0:00).
for i in 1 2 3; do sleep 0.65; curl -s -X POST $H -H 'Content-Type: application/json' -d '{}' "$BASE/api/v1/debug/film-state" | j '"film-state:", {k: v for k, v in d.items() if k != "trail"}'; done
# What the paced stage did around Start Film, when the film didn't start.
curl -s -X POST $H -H 'Content-Type: application/json' -d '{}' "$BASE/api/v1/debug/film-state" | j '"\n".join("  pacer " + t for t in d["trail"]) if not d["cue"] or not d["cue"]["playing"] else "film cue playing"'
sleep 0.05; shot stage-film.png "Stage"; shot presenter.png "Presenter"
sleep 3; shot presenter-film-later.png "Presenter"   # the film's place and time left, moving on (2026-12-02)
# Next When the Film Ends (2026-12-02, presenter-2's intro film): the 6 s film ends and the talk moves on by itself.
sleep 3
[[ "$(curl -s "$BASE/api/v1/presentation" | j 'd["step"]')" == 4 ]] && echo "✔ the film moved on to the next step when it ended" || { echo "✘ the film ended and the talk stayed"; MENU_FAILED=1; }
# The step menu (2026-12-01, presenter-2's story list): "Step 4 of 5" opens a menu of every step; choosing one goes
# there, and back again.
front
"$BIN/axpress" --pid "$PID" "gotoStep" || true; sleep 0.8
"$BIN/axpress" --pid "$PID" --in-menu "2  Two peaks" || true; sleep 1.2
[[ "$(curl -s "$BASE/api/v1/presentation" | j 'd["step"]')" == 1 ]] && echo "✔ the step menu went to step 2" || { echo "✘ the step menu didn't go to step 2"; MENU_FAILED=1; }
"$BIN/axpress" --pid "$PID" "gotoStep" || true; sleep 0.8
"$BIN/axpress" --pid "$PID" --in-menu "4  A film" || true; sleep 1.2
[[ "$(curl -s "$BASE/api/v1/presentation" | j 'd["step"]')" == 3 ]] && echo "✔ and back to step 4" || { echo "✘ the step menu didn't go back to step 4"; MENU_FAILED=1; }
pmset -g assertions 2>/dev/null | grep -E "pid $PID\(" | grep -q "PreventUserIdleDisplaySleep" && echo "✔ the display is held awake while presenting" || { echo "✘ no display-awake assertion while presenting"; MENU_FAILED=1; }
# The timer starts with the talk, and Timer on Stage shows it to the audience (2026-12-02, presenter-2 parity).
T=$(curl -s "$BASE/api/v1/presentation" | j 'd["timer"]')
python3 -I -c "import sys; sys.exit(0 if float('$T') > 2 else 1)" && echo "✔ the timer runs from the start ($T s)" || { echo "✘ the timer didn't start with the talk ($T s)"; MENU_FAILED=1; }
front
"$BIN/axpress" --pid "$PID" "timerOnStage" || MENU_FAILED=1
sleep 1.5; shot stage-timer.png "Stage"
front
"$BIN/axpress" --pid "$PID" "timerOnStage" || MENU_FAILED=1
# Calm Motion (2026-12-02): on, a step on the calm stage, and the presenter pictured with both choices; then off.
"$BIN/axpress" --pid "$PID" "calmMotion" || MENU_FAILED=1
cmd '{"command": "prev"}' | j '"calm, back to:", d["step"]'
sleep 1.2; shot presenter-calm.png "Presenter"
cmd '{"command": "next"}' | j '"calm, next to:", d["step"]'
front
"$BIN/axpress" --pid "$PID" "calmMotion" || MENU_FAILED=1
# The microphone menu beside Listen (2026-12-02): opened, and System Microphone chosen; Listen itself is never pressed.
front
"$BIN/axpress" --pid "$PID" "microphone" || MENU_FAILED=1; sleep 0.8
"$BIN/axpress" --pid "$PID" --in-menu "System Microphone" && echo "✔ the microphone menu offers System Microphone" || { echo "✘ the microphone menu"; MENU_FAILED=1; }
sleep 0.5
# Start Over (2026-12-02, presenter-2's reset): asked first, then the first step and the timer from 0:00.
"$BIN/axpress" --pid "$PID" "startOver" || MENU_FAILED=1; sleep 1
"$BIN/axpress" --pid "$PID" "startOverConfirm" || MENU_FAILED=1; sleep 1.2
curl -s "$BASE/api/v1/presentation" | python3 -I -c "import json,sys; d=json.load(sys.stdin); ok = d['step'] == 0 and d['timer'] < 4; print(('✔ Start Over went to step 1 with the timer at %s s' if ok else '✘ Start Over left step %s, timer %%s s' % d['step']) % d['timer']); sys.exit(0 if ok else 1)" || MENU_FAILED=1
sleep 1; shot presenter-start-over.png "Presenter"
# The web slide: its page to open in the browser, under the notes (2026-12-02, presenter-2's "Öppna webbinnehållet").
cmd '{"command": "goto", "step": 5}' | j '"web slide:", d["step"], d["current"]'
sleep 1.2; shot presenter-web.png "Presenter"
# A film started while the stage window lies wholly under the presenter's (2026-12-02: rehearsing in a window behind
# it). The film must still start: the player follows the session's paced frames, not the window's drawing.
dpost() { curl -s -X POST $H -H 'Content-Type: application/json' -d '{}' "$BASE/api/v1/debug/$1"; }
cmd '{"command": "goto", "step": 3}' >/dev/null; sleep 1.5
dpost stage-tuck | j '"stage tucked:", d["tucked"]'; front; sleep 1.5
cmd '{"command": "next"}' | j '"film under the presenter, playing:", d["videoPlaying"]'; sleep 1.5
dpost film-state | j '"film-state (tucked):", {k: v for k, v in d.items() if k != "trail"}'
[[ "$(dpost film-state | j 'bool(d["cue"] and d["cue"]["playing"] and d["rate"] > 0)')" == True ]] && echo "✔ the film starts with the stage window under the presenter's" || { echo "✘ the film didn't start with the stage window under the presenter's"; dpost film-state | j '"\n".join("  pacer " + t for t in d["trail"])'; MENU_FAILED=1; }
if [[ -z "${SKIP_CRASH:-}" ]]; then  # SKIP_CRASH=1: the crash and Continue part, once it is shown
STEP=$(curl -s "$BASE/api/v1/presentation" | j 'd["step"]')

echo "killing the app mid-talk (step $STEP)"
kill -9 $PID; sleep 1
python3 -I -c "import json; d=json.load(open('$JOURNAL')); print('journal step', d['state']['step'], 'talk', d['documentName'])"

launch; sleep 3; front
"$BIN/axpress" --pid "$PID" "Continue the Talk"
findport || { echo "no agent API after restart" >&2; exit 1; }
curl -s "$BASE/api/v1/presentation" | j '"continued:", d["presenting"], "step", d["step"], "playing:", d["videoPlaying"], "agents:", d["allowAgentControl"]'
sleep 1; shot presenter-continued.png "Presenter"
fi
front
"$TOOLS/safemenu/safemenu" --pid "$PID" "Play" "Stop Presenting"
sleep 1
curl -s "$BASE/api/v1/presentation" | j '"after stop:", d["presenting"]'
[[ -f "$JOURNAL" ]] && echo "journal still there (wrong)" || echo "journal cleared"
# The display stays awake while presenting, and no longer after Stop (2026-12-02); pmset only reads the assertions.
awake() { pmset -g assertions 2>/dev/null | grep -E "pid $PID\(" | grep -c "PreventUserIdleDisplaySleep"; }
[[ "$(awake)" == 0 ]] && echo "✔ no display-awake assertion after Stop" || { echo "✘ the display is still held awake after Stop"; MENU_FAILED=1; }
# Close through the menu; the trap stops exactly this pid only if it is still running.
front
"$TOOLS/safemenu/safemenu" --pid "$PID" "Drömmer" "Quit Drömmer" || true
for i in {1..20}; do kill -0 $PID 2>/dev/null || break; sleep 0.5; done
kill -0 $PID 2>/dev/null && echo "the app didn't quit from the menu" || echo "quit from the menu"
rm -f "$PIDFILE"
echo "e2e-present: done"
[[ -z "${MENU_FAILED:-}" ]] || { scripts/guest-clean.sh >/dev/null 2>&1; exit 1; }
# The guest's own container goes again.
scripts/guest-clean.sh >/dev/null 2>&1 || echo "guest not cleaned (still running?)"
