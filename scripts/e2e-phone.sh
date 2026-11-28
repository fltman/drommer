#!/bin/zsh
# Phase 5 round trip against the real app, everything on 127.0.0.1: presenter-2's own relay (unchanged, read only)
# with a stand-in phone and a stand-in audience member using presenter-2's crypto, and a stand-in SMS bridge.
# No real phone, no mobil.bjarby.com, no key anywhere (the relay's server key is a throwaway made here and passed
# to the Debug build only). The stage in a window. Under the GUI lock, Anders idle 90 s:
#   ~/Projekt/the-apps/tools/with-gui-lock.sh drommer -- scripts/e2e-phone.sh
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="$PWD/build/e2e-phone"
source scripts/e2e-common.zsh
idle
P2="${PRESENTER2:-$HOME/Projekt/presenter-2}"   # presenter-2, read where it lies (never changed)
free() { python3 -I -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1]); s.close()'; }
RPORT=$(free); SPORT=$(free); SECRET=$(openssl rand -hex 32)
(cd $P2 && exec node --import tsx "$OLDPWD/scripts/relay/relay.mts" $RPORT $SECRET) > "$OUT/relay.log" 2>&1 &
RELAY=$!
python3 -I scripts/relay/sms-bridge.py $SPORT &
BRIDGE=$!
helpers() { kill $RELAY $BRIDGE 2>/dev/null || true; }
trap 'helpers; stopapp' EXIT INT TERM
TRAPZERR() { helpers; stopapp; }
for i in {1..50}; do curl -s -m 0.3 http://127.0.0.1:$RPORT/health >/dev/null && break; sleep 0.2; done
live() { curl -s "$BASE/api/v1/presentation" | j "$1"; }
waitfor() {  # waitfor <python expression on d> <seconds>
  for i in {1..$(( $2 * 4 ))}; do [[ "$(live "$1")" == "True" ]] && return 0; sleep 0.25; done
  echo "never true: $1 — $(curl -s "$BASE/api/v1/presentation")" >&2; return 1
}

# DROMMER_FILM=1: the series film's look (the-apps film/PLAN.md): the film's talk, its designed pictures, dark
# throughout and one window size; the checks are the same.
FILM=${DROMMER_FILM:-0}
extra=(); (( FILM )) && extra=(-DrommerTestAppearance darkAqua)
launch -RelayOrigin "http://127.0.0.1:$RPORT" -DrommerTestRelaySecret "$SECRET" -DrommerTestSMSBridge "http://127.0.0.1:$SPORT/fetch" "${extra[@]}"
findport || { echo "no agent API" >&2; exit 1; }
echo "app pid $PID at $BASE; relay :$RPORT; bridge :$SPORT"
if (( FILM )); then
  TALK="Agents at Work"; POLL="Your turn"
  python3 -I scripts/film-art/make-art.py "${OUT}-art" >/dev/null
  D=$(post /api/v1/documents '{"name": "Agents at Work"}' | j 'd["document"]["id"]')
  up() { curl -s -X POST $H -H 'Content-Type: image/png' --data-binary @"${OUT}-art/$1.png" "$BASE/api/v1/documents/$D/media?name=$1.png" | j 'd["asset"]["id"]'; }
  HERO=$(up hero); CLOSE=$(up closing)
  post /api/v1/documents/$D/steps '{"steps": [
    {"op": "talk_set", "params": {"title": "Agents at Work", "duration": 20}},
    {"op": "appearance_set", "params": {"background": "ocean", "intensity": 70}},
    {"op": "slide_add", "params": {"fields": {"title": "Agents at Work", "accent": "What changes when AI does the work, not just the answering", "media": {"kind": "image", "asset": "'$HERO'"}, "fullscreenMedia": true, "notes": ["Welcome. A show of hands: who handed a whole task to an AI this week?"]}}},
    {"op": "slide_add", "params": {"fields": {"title": "Your turn", "media": {"kind": "poll", "question": "Which would you hand over first?", "options": ["Email triage", "Weekly reports", "Meeting notes", "Planning"]}}}},
    {"op": "slide_add", "params": {"fields": {"title": "Start small this week", "accent": "One task, one agent, one review", "media": {"kind": "image", "asset": "'$CLOSE'"}, "fullscreenMedia": true}}}]}' | j '"slides:", d["document"]["slides"]'
else
  TALK="Invented Phone Talk"; POLL="A quick poll"
  D=$(post /api/v1/documents '{"name": "Invented Phone Talk"}' | j 'd["document"]["id"]')
  post /api/v1/documents/$D/steps '{"steps": [
    {"op": "slide_add", "params": {"fields": {"title": "Welcome", "notes": ["Say hello to the room"]}}},
    {"op": "slide_add", "params": {"fields": {"title": "A quick poll", "media": {"kind": "poll", "question": "Coffee or tea?", "options": ["Coffee", "Tea"]}}}},
    {"op": "slide_add", "params": {"fields": {"title": "Thanks"}}}]}' | j '"slides:", d["document"]["slides"]'
fi

menuis off "Play" "Stop Presenting"
menu "Play" "Present"; sleep 1.5
press "preflightPresent"; sleep 2
waitfor 'd["presenting"]' 5
(( FILM )) && { "$BIN/axresize" "$PID" "Stage" 1440 838; "$BIN/axresize" "$PID" "Presenter" 1440 860; sleep 1.5; }
menuis on "Play" "Stop Presenting"; menuis on "Play" "Next Step"; menuis on "Play" "Connect Phone…"

# The phone: Connect Phone… shows the QR code; the link is copied, a stand-in phone moves the talk.
menu "Play" "Connect Phone…"; sleep 2
shot phone-sheet.png "Presenter"
# The link is read from the QR code in the picture (the clipboard is the person's, never the test's).
"$BIN/qrread" "$OUT/phone-sheet.png" > "$OUT/link" || true
[[ "$(cat "$OUT/link")" == http://127.0.0.1:$RPORT/remote#room=* ]] || { echo "no phone link in the QR code" >&2; exit 1; }
echo "the QR code holds the phone link"
press "Done"; sleep 0.5
(cd $P2 && node --import tsx "$OLDPWD/scripts/relay/phone-do.mts" "$OUT/link" next) | tee "$OUT/phone-next.log"
waitfor "d[\"step\"] == 1 and d[\"current\"] == \"$POLL\"" 5
echo "the phone moved the talk to the poll"

# The poll: Open Voting, a stand-in audience member votes, Show Result.
press "Open Voting"
waitfor 'd["audience"]["poll"] and d["audience"]["poll"]["open"] and len(d["audience"]["poll"]["code"]) == 6' 12
CODE=$(live 'd["audience"]["poll"]["code"]')
echo "http://127.0.0.1:$RPORT/join?code=$CODE" > "$OUT/join"
# The film: a room of invented votes, so the count and the result look like a real room (12 votes, 5/4/2/1 with the
# stand-in's own below): seven in before the open poll is pictured, four after.
vote() { for o in "$@"; do (cd $P2 && node --import tsx "$OLDPWD/scripts/relay/voter.mts" http://127.0.0.1:$RPORT "$OUT/join" $o) >> "$OUT/voters.log" 2>&1 || { echo "an invented vote failed: $(tail -1 "$OUT/voters.log")" >&2; exit 1; }; sleep 0.3; done; }
EXPECT=1
if (( FILM )); then vote 0 1 0 2 0 1 3; waitfor 'd["audience"]["poll"]["total"] == 7' 10; EXPECT=12; fi
sleep 1; shot stage-poll-open.png "Stage"
(( FILM )) && vote 0 0 1 2
(cd $P2 && node --import tsx "$OLDPWD/scripts/relay/audience.mts" http://127.0.0.1:$RPORT "$OUT/join") > "$OUT/audience.log" 2>&1 &
VOTER=$!
waitfor "d[\"audience\"][\"poll\"][\"total\"] == $EXPECT" 10
press "Show Result"
wait $VOTER && cat "$OUT/audience.log" || { cat "$OUT/audience.log"; echo "the audience didn't see the result" >&2; exit 1; }
# After the result's entrance has finished (at 1 s the poll's own text still showed through, 2026-11-28).
sleep 2.5; shot stage-poll-result.png "Stage"

# SMS: on, one invented message from the stand-in bridge shown on the stage (no AI answer: no key).
press "smsToggle"
waitfor 'd["audience"]["sms"] == "showing"' 10
sleep 1; shot stage-sms.png "Stage"; shot presenter-sms.png "Presenter"

# The easter egg from the phone: on, the red eye at 13 s, then ended from the phone.
(cd $P2 && node --import tsx "$OLDPWD/scripts/relay/phone-do.mts" "$OUT/link" glitch) > "$OUT/phone-glitch.log"
waitfor 'd["audience"]["glitch"]' 5
sleep 1.5; shot stage-glitch.png "Stage"
sleep 12.5; shot stage-glitch-eye.png "Stage"
(cd $P2 && node --import tsx "$OLDPWD/scripts/relay/phone-do.mts" "$OUT/link" glitch-stop) > "$OUT/phone-glitch-stop.log"
waitfor 'not d["audience"]["glitch"]' 5
echo "the easter egg ran and stopped from the phone"

menu "Play" "Stop Presenting"; sleep 1
menuis off "Play" "Next Step"
waitfor 'not d["presenting"]' 5
quitapp
echo "e2e-phone: done"
# The guest's own container goes again.
cleanguest
