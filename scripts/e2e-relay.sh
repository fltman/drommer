#!/bin/zsh
# Settings › Relay against a real relay (2026-12-02, the relay quick start's proof): a relay already running on this
# Mac (RELAY_DIR: its folder with its .env, RELAY_PORT: its port on 127.0.0.1, both from the quick start run by hand
# in a scratch folder), the guest app pointed at it with its key as a Debug-only argument (never the Keychain), Test
# Connection pressed and its status line read: the key taken; then a wrong key: refused. And Settings › Relay pictured
# for the manual with an invented address (site/screens/settings-relay.webp). The key is read from .env into a
# variable and never printed. Under the GUI lock:
#   RELAY_DIR=… RELAY_PORT=… ~/Projekt/the-apps/tools/with-gui-lock.sh drommer -- scripts/e2e-relay.sh
set -uo pipefail
cd "$(dirname "$0")/.."
OUT="$PWD/build/e2e-relay"
source scripts/e2e-common.zsh
[[ -n "${RELAY_DIR:-}" && -n "${RELAY_PORT:-}" && -f "$RELAY_DIR/.env" ]] || { echo "RELAY_DIR and RELAY_PORT, please (a running relay)" >&2; exit 2; }
[[ "$(curl -s "http://127.0.0.1:$RELAY_PORT/health")" == '{"ok":true}' ]] || { echo "no relay answering on 127.0.0.1:$RELAY_PORT" >&2; exit 1; }
KEY=$(grep '^RELAY_SECRET=' "$RELAY_DIR/.env" | cut -d= -f2)
WRONG=$(openssl rand -hex 32)
tx() { awk -F'\t' -v k="$1" '$1 == k { print $2; exit }' scripts/strings.tsv; }
FAILED=0
ok() { echo "✔ $*"; }
bad() { echo "✘ $*"; FAILED=1; }

tested() {  # tested <key> <what the status line should begin with> <what this is>
  launch -RelayOrigin "http://127.0.0.1:$RELAY_PORT" -DrommerTestRelaySecret "$1"; sleep 3; front
  menu "Drömmer" "$(tx menu.app.settings)" >/dev/null; sleep 1.2
  press "$(tx settings.tabRelay)" >/dev/null; sleep 0.8
  press "relayTest" >/dev/null; sleep 2.5
  local said; said=$("$BIN/axvalue" "$PID" relayStatus)
  [[ "$said" == *"$(echo "$2" | cut -c1-30)"* ]] && ok "$3: $said" || bad "$3: the status line said “$said”"
  shot "relay-$4.png" "$(tx settings.windowTitle)"
  quitapp >/dev/null; cleanguest >/dev/null
}

idle
tested "$KEY" "$(tx relay.ready)" "the relay's own key" ready
tested "$WRONG" "$(tx relay.keyRefused)" "a wrong key" refused

# The manual's picture: an invented address, no key, nothing tested (nothing is reached).
launch -RelayOrigin "https://relay.example.com"; sleep 3; front
menu "Drömmer" "$(tx menu.app.settings)" >/dev/null; sleep 1.2
press "$(tx settings.tabRelay)" >/dev/null; sleep 1
shot settings-relay.png "$(tx settings.windowTitle)"
[[ -f "$OUT/settings-relay.png" ]] && magick "$OUT/settings-relay.png" -resize 1600x\> "site/screens/settings-relay.webp" && echo "screen: site/screens/settings-relay.webp"
quitapp >/dev/null; cleanguest >/dev/null
exit $FAILED
