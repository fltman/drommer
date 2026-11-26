#!/bin/zsh
# The film's pictures (film/script.json): the newest test pictures of Drömmer's own windows, gathered under each shot's
# name in build/film-shots/, plus the one picture no test takes, a card with an agent's real requests (rendered here
# in the series' colours). Prints which shots still have no picture. Reads only; takes no screenshots itself.
#   scripts/film-shots.sh
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=build/film-shots; mkdir -p "$OUT"
# The helper tools, built beforehand by scripts/build-tools.sh under the build lock: a GUI run compiles nothing.
BIN="$PWD/build/perf/bin"
for t in film-card; do
  [[ -x "$BIN/$t" ]] || { echo "Build the helper tools first: scripts/build-tools.sh (no $BIN/$t)" >&2; exit 1; }
done
take() {  # take <shot id> <picture>: the newest copy of that picture
  if [[ -f "$2" ]]; then cp "$2" "$OUT/$1.png"; echo "  $1 ← $2"; else echo "  $1: no picture yet ($2)"; fi
}
echo "shots:"
take agent-splash build/e2e-stage/splash.png
take studio-built build/e2e-theme/after/studio.png
take phone-qr build/e2e-phone/phone-sheet.png
take stage-poll-open build/e2e-phone/stage-poll-open.png
take stage-poll-result build/e2e-phone/stage-poll-result.png
take captions-jammer build/e2e-jammer/drommer-captions.png
take glimmer-linked build/e2e-glimmer/glimmer-linked.png
take stage-particles build/e2e-stage/stage-particles.png
take palette build/e2e-theme/after/palette.png
take presenter-listen build/e2e-film/presenter-listen.png
take continue-window build/e2e-film/continue-window.png
# The card: the requests an agent sends to build a talk (the exact calls of the agent guide), in Drömmer's colours.
"$BIN/film-card" "$OUT/agent-requests-card.png" >/dev/null
echo "  agent-requests-card ← rendered"
echo "still to take: title-card (made in assembly), stage-insight (the live analysis on Anders's own key)"
