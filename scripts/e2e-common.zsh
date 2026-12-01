# Shared by Drömmer's GUI round trips (sourced, not run). Each test sets OUT before sourcing.
# The rules: the series' GUI lock is held; Anders has been idle 90 s before each step; the stage only ever opens in a
# window on the main screen; no sound; invented material; pictures of Drömmer's own windows only; menu presses via
# safemenu, button presses via axpress (AXPress); the app is quit from its menu, and only the pid started here is stopped.
# A build running now: step back at once (75) rather than hold the GUI lock while it runs (series lock order,
# the-apps 435a372: build, release, then GUI).
[[ -d build/.building ]] && { echo "a build is running; build first, then run" >&2; exit 75; }
# GUI tests run only in a guest copy (the series' rule; 2026-11-26): com.brattoo.drommer.debug.guest has a container of
# its own, so a test never writes into, or deletes from, the Debug build's or the real app's. A script that names no
# app gets today's build as the guest copy (a copy, so a rebuild during the run can't change the program under it).
APP="${APP:-$(scripts/guest-copy.sh)}" || { echo "no guest copy" >&2; exit 1; }
[[ "$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$APP/Contents/Info.plist" 2>/dev/null)" == com.brattoo.drommer.debug.guest ]] \
  || { echo "Not the guest copy: $APP. GUI tests run only in scripts/guest-copy.sh's copy." >&2; exit 1; }
# Said once per script, in its log: its first run in the guest copy (the scripts moved on 2026-11-26 are tried then).
FIRST="$PWD/build/guest/first-runs/${ZSH_ARGZERO:t:r}"
[[ -e "$FIRST" ]] || { echo "first run of ${ZSH_ARGZERO:t} in the guest copy (com.brattoo.drommer.debug.guest)"; mkdir -p "${FIRST:h}"; : > "$FIRST"; }
TOOLS="$HOME/Projekt/the-apps/tools"
# The helper tools, built beforehand by scripts/build-tools.sh under the build lock: a GUI run compiles nothing.
BIN="$PWD/build/perf/bin"
for t in axpress axbuttons axset axfocus axfront axvalue axresize axmove axfocused frontmost windowid footprint screenlocked qrread; do
  [[ -x "$BIN/$t" ]] || { echo "Build the helper tools first: scripts/build-tools.sh (no $BIN/$t)" >&2; exit 1; }
done
source "${0:h}/e2e-quit-buttons.zsh" 2>/dev/null || source scripts/e2e-quit-buttons.zsh
H=(-H 'X-Drommer-Agent: 1')
[[ -d "$APP" ]] || { echo "Build first: scripts/build.sh" >&2; exit 1; }
[[ -d /tmp/gui-test.lock ]] || { echo "Take the GUI lock first (tools/with-gui-lock.sh)." >&2; exit 1; }
mkdir -p "$OUT"; rm -f "$OUT"/*(N)

PIDFILE="$OUT.pids"
# A test app a failed earlier run left behind is stopped first: only a pid recorded here, only while its command
# line is still this build's app.
if [[ -f "$PIDFILE" ]]; then
  for old in $(cat "$PIDFILE"); do
    ps -o command= -p "$old" 2>/dev/null | grep -q "$APP/Contents/MacOS/Drommer" && { kill -TERM "$old"; echo "stopped test app $old left by an earlier run"; }
  done
  rm -f "$PIDFILE"
fi

# DROMMER_E2E_ANDERS_SAID_GO=1: Anders, at the Mac, said in this session's window that this run may take the screen
# now. Set only by hand on his word, for that one run (never by default, a loop or a peer), and said in the report.
# The 90 s idle wait is then skipped, but if he starts using the Mac during the run (idle under 5 s, outside the first
# 15 s and 5 s after a front check he may have clicked through), it stops at the next step. Every key still needs the
# guest frontmost (safemenu, axpress).
GO_GRACE_UNTIL=$(( $(date +%s) + 15 ))
idle() {
  # A locked screen (2026-12-01: the dark contrast run started idle, the Mac locked, and every press was refused until
  # the GUI lock's 5400 s ran out): loginwindow is in front and nothing of the app's can be pressed or pictured.
  if ioreg -n Root -d1 | grep -q '"IOConsoleLocked" = Yes'; then echo "The screen is locked; stopping here." >&2; exit 75; fi
  if [[ -n "${DROMMER_E2E_ANDERS_SAID_GO:-}" ]]; then
    local i; i=$("$TOOLS/user-idle.sh" 2>/dev/null) || i=0
    if (( ${i:-0} < 5 && $(date +%s) > GO_GRACE_UNTIL )); then echo "Anders is using the Mac again; stopping here." >&2; exit 75; fi
    return 0
  fi
  "$TOOLS/user-idle.sh" --atleast 90 >/dev/null || { echo "Anders is using the Mac; stopping here." >&2; exit 75; }
}
PID=""
# Extra environment for the app only (e.g. MallocStackLogging=lite for e2e-probe's heap snapshots), never for the
# script's own tools. Empty by default.
LAUNCH_ENV=()
launch() {  # extra arguments go to the app (Debug-only test settings)
  env -u OPENROUTER_API_KEY -u OPENAI_API_KEY ${LAUNCH_ENV[@]} "$APP/Contents/MacOS/Drommer" -AppleLanguages "(${UI_LANG:-en})" -ApplePersistenceIgnoreState YES -DrommerStageInWindow YES -agent.splashAtLaunch NO "$@" >>"$OUT/app.log" 2>&1 &
  PID=$!
  echo "$PID" >> "$PIDFILE"
  # A watcher stops the app when this script's process is gone, however it ended.
  local app=$PID script=$$
  ( while kill -0 $script 2>/dev/null; do sleep 0.5; done
    ps -o command= -p $app 2>/dev/null | grep -q "$APP/Contents/MacOS/Drommer" && kill -TERM $app ) &!
}
stopapp() { [[ -n "$PID" ]] && kill -0 "$PID" 2>/dev/null && ps -o command= -p "$PID" | grep -q "$APP/Contents/MacOS/Drommer" && kill -TERM "$PID"; true; }
# zsh skips an EXIT trap when errexit ends the script inside a function (2026-11-25, proven with a stand-in), so the
# app is also stopped on the error itself (ZERR) and by the watcher above.
trap stopapp EXIT INT TERM
TRAPZERR() { stopapp; }
front() {
  local said
  said=$("$BIN/axfront" "$PID")
  [[ "$said" == activated ]] && sleep 1
  true
}
# A run that was stopped mid-talk leaves the crash journal, so the next launch asks Continue the Talk or Start Over
# (2026-11-25: then still an app-modal alert, and phase 5 run 3 and phase 6 run 1 stopped on "Play › … is disabled"
# behind it; now an ordinary window). The talk is the test's own invented one: Start Over, and say so.
startover() {
  local said
  idle; front
  said=$("$BIN/axbuttons" --pid "$PID" 2>/dev/null || true)
  if [[ "$said" == *'"Start Over"'* ]]; then
    "$BIN/axpress" --pid "$PID" "Start Over" && echo "a stopped run had left a talk in the journal: Start Over"
    sleep 1
  fi
}
findport() {
  BASE=""
  for i in {1..80}; do
    for p in 9004 {9401..9419}; do
      s=$(curl -s -m 0.3 "http://127.0.0.1:$p/api/v1/status" || true)
      if [[ "$s" == *"\"pid\" : $PID"* ]]; then BASE="http://127.0.0.1:$p"; startover; return 0; fi
    done
    sleep 0.5
  done
  return 1
}
menu() { idle; front; "$TOOLS/safemenu/safemenu" --pid "$PID" "$@"; }
# menuis on|off <path…>: the item reads as enabled (or not) through accessibility without its menu being opened,
# which is how a test and VoiceOver's item chooser see it; nothing is pressed (safemenu --check).
menuis() {
  local want=$1; shift
  local r=0 said
  said=$("$TOOLS/safemenu/safemenu" --pid "$PID" --check "$@" 2>&1) || r=$?
  if [[ $want == on && $r -eq 0 ]] || [[ $want == off && $r -eq 3 && $said == *"is disabled"* ]]; then echo "menu ${(j: › :)@}: $want"; return 0; fi
  echo "FAIL: menu ${(j: › :)@} should be $want (safemenu --check exit $r: $said)"; [[ -n "${MENUIS_GO_ON:-}" ]] && return 0; exit 1
}
setfield() { idle; front; "$BIN/axset" --pid "$PID" "$@"; }
press() { idle; front; "$BIN/axpress" --pid "$PID" "$1"; }
shot() {  # shot <file> <window title prefix>: the largest on-screen window of this pid with that title
  local wid
  wid=$("$BIN/windowid" "$PID" "$2")
  if [[ "$wid" != 0 ]]; then
    screencapture -x -o -l "$wid" "$OUT/$1" 2>/dev/null && echo "picture: $OUT/$1" || echo "window $wid (\"$2\") couldn't be pictured"
  else echo "no window \"$2\" to picture"; fi
}
shotsheet() {  # shotsheet <file>: this pid's untitled window wider than 300 points (a sheet such as Talk Settings)
  local wid
  wid=$("$BIN/windowid" "$PID" --sheet)
  if [[ "$wid" != 0 ]]; then screencapture -x -o -l "$wid" "$OUT/$1" 2>/dev/null && echo "picture: $OUT/$1"; else echo "no sheet to picture"; fi
}
j() { python3 -I -c "import json,sys; d=json.load(sys.stdin); print($1)"; }
post() { curl -s -X POST $H -H 'Content-Type: application/json' -d "$2" "$BASE$1"; }
cleanguest() {  # after quitapp: the guest stopped by its pid if a dialog kept it, then its own container cleaned
  if [[ -n "$PID" ]] && kill -0 $PID 2>/dev/null; then
    kill $PID 2>/dev/null; for i in {1..20}; do kill -0 $PID 2>/dev/null || break; sleep 0.25; done
  fi
  scripts/guest-clean.sh >/dev/null 2>&1 || echo "guest not cleaned (still running?)"
}
quitapp() {
  if [[ "${UI_LANG:-en}" == sv ]]; then menu "Drömmer" "Avsluta Drömmer" || true; else menu "Drömmer" "Quit Drömmer" || true; fi
  # The test's talks are invented and unsaved: macOS asks about them; they are thrown away (only this pid's own dialog).
  sleep 1
  if kill -0 $PID 2>/dev/null; then
    "$BIN/axbuttons" --pid "$PID" || true
    # Which buttons: scripts/e2e-quit-buttons.zsh ("Delete Copy" only in the guest copy).
    local -a buttons=("${(@f)$(quit_buttons "$APP")}")
    for b in "${buttons[@]}"; do "$BIN/axpress" --pid "$PID" "$b" 2>/dev/null && break; done
    sleep 1
    # A second dialog (one talk after another): the same once more.
    kill -0 $PID 2>/dev/null && for b in "${buttons[@]}"; do "$BIN/axpress" --pid "$PID" "$b" 2>/dev/null && break; done
  fi
  for i in {1..20}; do kill -0 $PID 2>/dev/null || break; sleep 0.5; done
  kill -0 $PID 2>/dev/null && echo "the app didn't quit from the menu (a dialog may be open)" || { echo "quit from the menu"; rm -f "$PIDFILE"; }
}
