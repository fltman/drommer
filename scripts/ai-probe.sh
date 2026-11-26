#!/bin/zsh
# Real calls to OpenRouter with invented material (live analysis, translation, the editor chat, optionally one image),
# to see that Drömmer's AI parts work with the real provider. Paid: run only on Anders's yes in the session's window.
# The key is read from the shell environment for this run only and never printed.
#   scripts/ai-probe.sh [--image]
set -euo pipefail
cd "$(dirname "$0")/.."
# Built under the series' build lock (only the build: the run after it takes long and builds nothing).
"$HOME/Projekt/the-apps/tools/with-build-lock.sh" drommer-native-1a --wait 1800 -- sh -c 'cd Packages/DrommerKit && swift build --product ai-probe >/dev/null'
zsh -c 'set -a; source ~/.zprofile >/dev/null 2>&1; set +a; exec Packages/DrommerKit/.build/debug/ai-probe build/ai-probe "$@"' -- "$@"
