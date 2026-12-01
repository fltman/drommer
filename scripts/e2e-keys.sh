#!/bin/zsh
# A key saved or removed in Settings reaches an open talk at once, without reopening it (Flimmer's bug, 2026-12-01:
# there a key added in Settings reached an open project's model list only when it was reopened). No real key and no
# request out: -DrommerTestPaidStub (Debug only) keeps the keys as placeholders in memory, never the Keychain, takes
# only a "stub-" placeholder, and answers every AI request locally. In the guest copy, about a minute:
#   1. with the stub's OpenRouter key the chat's line names the service and model;
#   2. Remove Key in Settings: the line says No key at once; the chat and Generate Image say a key is needed;
#   3. a key that isn't a placeholder is refused; the placeholder saved: the footer's and the chat's "needs a key"
#      lines go and the chat's line names the service again, all in the window that stayed open.
#   ~/Projekt/the-apps/tools/with-gui-lock.sh drommer -- scripts/e2e-keys.sh
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="$PWD/build/e2e-keys"
source scripts/e2e-common.zsh
cleanguest() { stopapp; sleep 1; scripts/guest-clean.sh >/dev/null 2>&1 || true; }
trap cleanguest EXIT INT TERM
TRAPZERR() { cleanguest; }
idle
launch -DrommerTestPaidStub YES
findport || { echo "no agent API" >&2; exit 1; }
D=$(post /api/v1/documents '{"name": "Invented Keys Talk"}' | j 'd["document"]["id"]')
post /api/v1/documents/$D/steps '{"steps": [{"op": "slide_add", "params": {"fields": {"title": "A plain slide"}}}]}' >/dev/null
value() { "$BIN/axvalue" "$PID" "$1"; }
fail() { echo "FAIL: $*" >&2; exit 1; }
NEEDS="This needs a key for OpenRouter (Settings › AI Services)."

# 1. The stub's key: the chat's line names where it runs.
press "Chat"; sleep 0.8
LINE=$(value chatRunsOn)
[[ "$LINE" == "OpenRouter · "* ]] && echo "1: the chat runs on \"$LINE\"" || fail "1: the chat's line says \"$LINE\""

# 2. Remove Key in Settings, the talk left open.
menu "Drömmer" "Settings…"; sleep 1
press "Remove the Key for OpenRouter"; sleep 0.8
[[ "$(value chatRunsOn)" == "No key" ]] && echo "2: the chat's line says No key at once" || fail "2: the chat's line still says \"$(value chatRunsOn)\""
setfield chatField "Add a slide about invented tea." --no-confirm; sleep 0.3
press "Send"; sleep 0.8
[[ "$(value chatError)" == *"needs a key for OpenRouter"* ]] && echo "2: the chat says \"$(value chatError)\"" || fail "2: the chat's error line says \"$(value chatError)\""
press "Inspector"; sleep 0.6
press "Media"; sleep 0.4
press "Generate Image…"; sleep 0.8
setfield imagePrompt "A calm invented sky"
press "paidGenerate"; sleep 1
[[ "$(value statusLine)" == "$NEEDS" ]] && echo "2: Generate Image says \"$NEEDS\"" || fail "2: the footer says \"$(value statusLine)\""
shot keys-needed.png "Invented Keys Talk"

# 3. A real-looking key is refused in this mode; the placeholder is saved.
setfield key-openrouter "not-a-placeholder" --no-confirm; sleep 0.3
press "Save the Key for OpenRouter"; sleep 0.6
[[ "$(value statusLine)" == "$NEEDS" ]] && echo "3: a key that isn't a placeholder is refused, nothing changed" || fail "3: the footer says \"$(value statusLine)\" after a refused key"
setfield key-openrouter "stub-not-a-key" --no-confirm; sleep 0.3
press "Save the Key for OpenRouter"; sleep 0.8
[[ "$(value statusLine)" == "(0 fields)" ]] && echo "3: the footer's \"needs a key\" line went at once" || fail "3: the footer still says \"$(value statusLine)\""
press "Chat"; sleep 0.8
LINE=$(value chatRunsOn)
[[ "$LINE" == "OpenRouter · "* ]] && echo "3: the chat runs on \"$LINE\" again" || fail "3: the chat's line says \"$LINE\""
[[ "$(value chatError)" == "(0 fields)" ]] && echo "3: the chat's \"needs a key\" line went" || fail "3: the chat still says \"$(value chatError)\""
shot keys-saved.png "Invented Keys Talk"

quitapp
cleanguest; echo "drömmer guest cleaned"
echo "e2e-keys: done"
