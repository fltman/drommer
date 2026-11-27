#!/bin/sh
# Runs the package tests and the string catalog check. No keys in the environment, no network beyond this Mac.
#   scripts/test.sh                      everything
#   DROMMER_WRITE_GUIDE=1 scripts/test.sh   also rewrites site/agents.md from the guide
set -eu
# One heavy build or test suite at a time across the series' sessions: the series' build lock (the-apps
# tools/with-build-lock.sh), taken here so no caller can forget it. Take it before the GUI lock, never inside it.
if [ -z "${DROMMER_BUILD_LOCKED:-}" ] && [ -x "$HOME/Projekt/the-apps/tools/with-build-lock.sh" ]; then
  DROMMER_BUILD_LOCKED=1 exec "$HOME/Projekt/the-apps/tools/with-build-lock.sh" drommer-native-1a --wait 1800 -- "$0" "$@"
fi
cd "$(dirname "$0")/.."
python3 -I scripts/check-strings.py
python3 -I scripts/check-snippets.py
python3 -I scripts/check-relay.py
python3 -I scripts/check-debug-only.py
python3 -I scripts/check-a11y.py
zsh scripts/check-quit-buttons.zsh
python3 -I scripts/check-no-app-deletes.py
python3 -I scripts/check-no-doubles.py
python3 -I scripts/check-local-http.py
python3 -I scripts/check-gui-guest.py
python3 -I scripts/check-build-lock.py
python3 -I scripts/check-agent-steps.py
python3 -I scripts/check-menu-keys.py
python3 -I scripts/check-providers-manual.py
zsh scripts/check-commit-gate.zsh
cd Packages/DrommerKit
env -u OPENROUTER_API_KEY -u OPENAI_API_KEY -u ELEVENLABS_API_KEY swift test "$@"
