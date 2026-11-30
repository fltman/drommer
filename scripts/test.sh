#!/bin/sh
# The whole suite: the fast checks (scripts/checks.sh) and every package test. No keys in the environment, no network
# beyond this Mac. Run once when a block merges and before every release (the-apps SIBLINGS.md 60820e0); the commit
# gate runs scripts/test-changed.sh.
#   scripts/test.sh                      everything
#   DROMMER_WRITE_GUIDE=1 scripts/test.sh   also rewrites site/agents.md from the guide
set -eu
# One heavy build or test suite at a time across the series' sessions: the series' build lock (the-apps
# tools/with-build-lock.sh), taken here so no caller can forget it. Take it before the GUI lock, never inside it.
if [ -z "${DROMMER_BUILD_LOCKED:-}" ] && [ -x "$HOME/Projekt/the-apps/tools/with-build-lock.sh" ]; then
  DROMMER_BUILD_LOCKED=1 exec "$HOME/Projekt/the-apps/tools/with-build-lock.sh" drommer-native-1a --wait 1800 -- "$0" "$@"
fi
cd "$(dirname "$0")/.."
sh scripts/checks.sh
cd Packages/DrommerKit
# With a watchdog: a blocked test is stopped after DROMMER_TEST_LIMIT seconds and named (COMFORT 79).
env -u OPENROUTER_API_KEY -u OPENAI_API_KEY -u ELEVENLABS_API_KEY sh ../../scripts/swift-test.sh "$@"
