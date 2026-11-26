#!/bin/zsh
# Measures a speech engine on an invented talk (docs/SPEECH.md): renders the text with a macOS voice to a file (no
# sound, no microphone), cuts it into turns with the app's turn detector, prints WER and time to text per turn.
#   scripts/speech-bench.sh <text file> <voice> <language> <engine: apple|jammer> [words per minute]
set -euo pipefail
cd "$(dirname "$0")/.."
text=$1 voice=$2 language=$3 engine=$4 rate=${5:-180}
out="build/speech-bench"; mkdir -p "$out"
audio="$out/$(basename "$text" .txt)-$voice-$rate.aiff"
say -v "$voice" -r "$rate" -o "$audio" -f "$text"
# Built under the series' build lock (only the build: the run after it takes long and builds nothing).
"$HOME/Projekt/the-apps/tools/with-build-lock.sh" drommer-native-1a --wait 1800 -- sh -c 'cd Packages/DrommerKit && swift build --product speech-bench >/dev/null'
Packages/DrommerKit/.build/debug/speech-bench "$audio" "$language" "$text" "$engine"
