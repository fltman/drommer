#!/bin/sh
# The fast checks (seconds, no build), run by both scripts/test.sh and scripts/test-changed.sh.
set -eu
cd "$(dirname "$0")/.."
python3 -I scripts/check-strings.py
python3 -I scripts/check-snippets.py
python3 -I scripts/check-relay.py
python3 -I scripts/check-sparkle.py
python3 -I scripts/check-debug-only.py
python3 -I scripts/check-a11y.py
python3 -I scripts/check-ax-follow.py --selftest
python3 -I scripts/check-ax-follow.py
python3 -I scripts/check-colours.py --selftest
python3 -I scripts/check-colours.py
python3 -I scripts/check-shortcuts.py --selftest
python3 -I scripts/check-title-case.py --selftest
python3 -I scripts/check-title-case.py --source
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
