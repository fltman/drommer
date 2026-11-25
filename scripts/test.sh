#!/bin/sh
# Runs the package tests and the string catalog check. No keys in the environment, no network beyond this Mac.
#   scripts/test.sh                      everything
#   DROMMER_WRITE_GUIDE=1 scripts/test.sh   also rewrites site/agents.md from the guide
set -eu
cd "$(dirname "$0")/.."
python3 -I scripts/check-strings.py
python3 -I scripts/check-snippets.py
python3 -I scripts/check-relay.py
cd Packages/DrommerKit
env -u OPENROUTER_API_KEY -u OPENAI_API_KEY -u ELEVENLABS_API_KEY swift test "$@"
