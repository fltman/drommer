#!/bin/zsh
# The film's pictures no other test takes (film/script.json; about a minute, invented talk, no key):
#   presenter-listen  a rehearsal line typed in the presenter, the next step suggested and never taken by itself;
#   continue-window   after Drömmer stopped mid-talk, the question Continue the Talk or Start Over.
# stage-insight needs the live analysis on Anders's own key: not taken here. Drömmer's own windows only. GUI lock:
#   ~/Projekt/the-apps/tools/with-gui-lock.sh drommer -- scripts/e2e-film.sh
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="$PWD/build/e2e-film"
source scripts/e2e-common.zsh
idle
launch; findport || { echo "no agent API" >&2; exit 1; }
D=$(post /api/v1/documents '{"name": "Agents at Work"}' | j 'd["document"]["id"]')
post /api/v1/documents/$D/steps '{"steps": [
  {"op": "talk_set", "params": {"title": "Agents at Work", "duration": 20}},
  {"op": "slide_add", "params": {"fields": {"title": "We have learnt to ask", "accent": "and it answers.", "notes": ["Describe the familiar."]}}},
  {"op": "slide_add", "params": {"fields": {"title": "But what if it also did the work?", "cue": "But what if AI could also do the work for us?", "keywords": ["agent", "do the work"]}}},
  {"op": "slide_add", "params": {"fields": {"title": "Next step", "accent": "starts with you."}}}]}' >/dev/null
sleep 1
menu "Play" "Present"; sleep 1.2; press "preflightPresent"; sleep 2
setfield rehearseLine "But what if AI could also do the work for us?"
sleep 1.2
shot presenter-listen.png "Presenter"
curl -s "$BASE/api/v1/presentation" | j '"still on step", d["step"], "(a suggestion waits for the speaker)"'
# Drömmer stops mid-talk (as a crash would): the next start asks.
kill -9 $PID; sleep 1
launch; sleep 3
shot continue-window.png "Continue the talk"
"$BIN/axbuttons" --pid "$PID" || true
front; "$BIN/axpress" --pid "$PID" "Start Over" || true
findport || true
quitapp
echo "e2e-film: done"
# The guest's own container goes again.
scripts/guest-clean.sh >/dev/null 2>&1 || echo "guest not cleaned (still running?)"
