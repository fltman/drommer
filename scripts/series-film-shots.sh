#!/bin/zsh
# Gathers Drömmer's shots for the series film (the-apps film/PLAN.md) from the test pictures into the film's folder,
# with shots.tsv (id, file, crop, what it shows), section 8's card, and a contact sheet. Reads and copies; takes no
# screenshot itself (scripts/e2e-series-film.sh and scripts/e2e-phone.sh do, under the GUI lock).
#   scripts/series-film-shots.sh <the film's folder>      (the one with shots/ and cards/)
set -euo pipefail
cd "$(dirname "$0")/.."
FILM=${1:?give the folder of the series film, the one with shots/ and cards/}
SHOTS="$FILM/shots/drommer"; CARDS="$FILM/cards"
[[ -d "$FILM" ]] || { echo "No film folder at $FILM" >&2; exit 1; }
mkdir -p "$SHOTS" "$CARDS"
S=build/e2e-series-film P=build/e2e-phone J=build/e2e-jammer
tsv="$SHOTS/shots.tsv"
print -r -- $'id\tfile\tcrop\twhat it shows' > "$tsv"
missing=()
add() {  # add <id> <source> <what it shows> [crop]
  local file="$1.png"
  if [[ -f "$2" ]]; then cp "$2" "$SHOTS/$file"; print -r -- "$1"$'\t'"$file"$'\t'"${4:-}"$'\t'"$3" >> "$tsv"; else missing+=("$1 ($2)"); fi
}
add s5-studio "$S/studio.png" "The Studio: the invented talk Agents at Work, slides with two subslides in the list, a picture slide on the canvas"
add s5-chat "$S/chat-request.png" "The chat with a request typed, not sent (a real answer needs Anders's key and his yes)"
add s5-stage "$S/stage.png" "The stage in a window for rehearsing: the title slide, its picture filling the stage"
add s5-stage-chart "$S/stage-chart.png" "The stage: Where the hours go, the chart on the talk's background"
add s5-presenter "$S/presenter.png" "The presenter's window: the slide, the next one, the notes, the timer and the controls"
add s5-rehearsal "$S/presenter-rehearsal.png" "A rehearsal line typed: Drömmer suggests the next step and waits for the speaker"
add s5-phone "$P/phone-sheet.png" "Connect Phone: the QR code that makes a phone the remote, over the speaker's own relay"
add s5-poll-open "$P/stage-poll-open.png" "A poll on the stage, voting open with a six-digit code"
add s5-poll-result "$P/stage-poll-result.png" "The poll's result on the stage after Show Result"
add s6-palette "$S/palette-disabled.png" "⌘K: Stop Presenting found but unavailable, with the reason (nothing is being presented)" "560:190:0:0"
add s6-price "$S/price-question.png" "Generate Image asks first: the service, the model and that the price isn't known in advance (shown, never answered)"
add s8-window-after "$S/agent-window-after.png" "The window after the agent's request: the new slide Next step in the list and on the canvas"
# s5-chat with a real answer: one chat request on Anders's key in the Debug build, on his yes (2026-11-28); taken by a
# one-off runner outside the repo (the repo's GUI scripts run only the guest copy, which has no key).
[[ -f build/chat-shot/chat-answer.png ]] && add s5-chat-answer build/chat-shot/chat-answer.png "The chat's real answer: Added a customer support subslide under Where the hours go, and 2.1 Customer Support in the list"
# Section 7 (scripts/e2e-jammer.sh in film mode, inside a Jämmer slot): only when its film pictures are there.
if [[ -f "$J/stage-captions-1.png" ]]; then
  add s7-transcribing "$J/jammer-working.png" "Transcribe with Jämmer from the window: Jämmer is transcribing the film, Stop in the footer"
  add s7-captions-on "$J/captions-studio.png" "The captions back from Jämmer and turned on: Captions Original (English) in the inspector"
  add s7-stage-1 "$J/stage-captions-1.png" "The stage: the film's chart with the caption Every week our team spent six hours"
  add s7-stage-2 "$J/stage-captions-2.png" "The stage: You, Agent and Review with the caption an agent and kept the review for"
  add s7-stage-3 "$J/stage-captions-3.png" "The stage: the sunrise with the caption One task, one agent, one review."
fi
[[ -f "$S/agent-card.json" ]] && cp "$S/agent-card.json" "$CARDS/drommer-agent-step.json" || missing+=("card ($S/agent-card.json)")
[[ -f "$S/agent-window-after.png" ]] && cp "$S/agent-window-after.png" "$CARDS/drommer-agent-window-after.png"
# The contact sheet: every shot with its id under it.
pics=("$SHOTS"/s*.png(N))
(( ${#pics} )) && magick montage "${pics[@]}" -label '%t' -geometry 480x300+12+12 -tile 4x -background '#14161a' -fill white -pointsize 14 "$SHOTS/contact-sheet.png" 2>/dev/null \
  || montage "${pics[@]}" -geometry 480x300+12+12 -tile 4x "$SHOTS/contact-sheet.png"
echo "series-film-shots: ${#pics} shots in $SHOTS, shots.tsv, contact-sheet.png; card in $CARDS"
(( ${#missing} )) && { echo "missing:"; printf '  %s\n' "${missing[@]}"; }
true
