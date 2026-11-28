#!/bin/zsh
# Drömmer as host of presenter-2's phone relay, end to end, all on 127.0.0.1 (never mobil.bjarby.com): presenter-2's
# own relay server and its own crypto in a stand-in phone (presenter-2 read only, not changed), Drömmer's RelayHost;
# an audience vote through the same relay; one SMS from a stand-in bridge.
set -euo pipefail
cd "$(dirname "$0")/.."
P2="${PRESENTER2:-$HOME/Projekt/presenter-2}"   # presenter-2, read where it lies (never changed)
# A free port each time, so a relay left by an earlier run never answers in its place.
port=$(python3 -I -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1]); s.close()')
secret=$(openssl rand -hex 32)
out=build/relay-check; mkdir -p $out; rm -f $out/link $out/link.audience
# Built under the series' build lock (only the build: the run after it takes long and builds nothing).
"$HOME/Projekt/the-apps/tools/with-build-lock.sh" drommer-native-1a --wait 1800 -- sh -c 'cd Packages/DrommerKit && swift build --product relay-probe >/dev/null'
# RELAY=own runs Drömmer's own relay/ (with presenter-2's installed ws, read only: nothing is downloaded); else presenter-2's.
if [[ "${RELAY:-p2}" == own ]]; then
  rm -rf build/relay-own; mkdir -p build/relay-own; cp -R relay/server.mjs relay/package.json relay/public build/relay-own/
  ln -s $P2/node_modules build/relay-own/node_modules
  smskey=$(openssl rand -hex 32)
  (cd build/relay-own && RELAY_SECRET=$secret SMS_KEY=$smskey PORT=$port exec node server.mjs) > $out/relay.log 2>&1 &
else
  (cd $P2 && exec node --import tsx "$OLDPWD/scripts/relay/relay.mts" $port $secret) > $out/relay.log 2>&1 &
fi
relay=$!
host=""
smsport=$(python3 -I -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1]); s.close()')
python3 -I scripts/relay/sms-bridge.py $smsport &
bridge=$!
cleanup() { kill $relay $bridge ${host:-} 2>/dev/null || true; }
# zsh skips an EXIT trap when errexit ends the script inside a function or a failing line: stop them on ZERR too.
trap cleanup EXIT INT TERM
TRAPZERR() { cleanup; }
for i in {1..50}; do curl -s -m 0.3 http://127.0.0.1:$port/health >/dev/null && break; sleep 0.2; done
bridgeurl=http://127.0.0.1:$smsport/fetch
if [[ "${RELAY:-p2}" == own ]]; then
  # The relay's own SMS bridge: a provider's webhook posts the text (form fields as 46elks sends them); Drömmer fetches it.
  [[ "$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:$port/sms/next/wrong-key)" == 404 ]] || { echo "FAIL: a wrong SMS key answered"; exit 1; }
  curl -sf -X POST --data-urlencode "from=+46700000000" --data-urlencode "to=+46766000000" --data-urlencode "message=What does the relay see? (invented)" http://127.0.0.1:$port/sms/in/$smskey >/dev/null
  bridgeurl=http://127.0.0.1:$port/sms/next/$smskey
fi
Packages/DrommerKit/.build/debug/relay-probe http://127.0.0.1:$port $secret $out/link $bridgeurl > $out/host.log 2>&1 &
host=$!
for i in {1..60}; do [[ -s $out/link ]] && break; sleep 0.2; done
[[ -s $out/link ]] || { echo "Drömmer didn't pair:"; cat $out/host.log; exit 1; }
result=0; for i in {1..60}; do [[ -s $out/link.audience ]] && break; sleep 0.2; done
(cd $P2 && node --import tsx "$OLDPWD/scripts/relay/audience.mts" http://127.0.0.1:$port "$OLDPWD/$out/link.audience") &
voter=$!
(cd $P2 && node --import tsx "$OLDPWD/scripts/relay/phone.mts" http://127.0.0.1:$port "$OLDPWD/$out/link") || result=$?
wait $voter || result=1
wait $host || result=1
echo "--- host"; cat $out/host.log
if [[ "${RELAY:-p2}" == own ]]; then
  # The phone page and its crypto: served, and reading presenter-2's own test packet.
  curl -sf http://127.0.0.1:$port/remote | grep -q remote.js && curl -sf http://127.0.0.1:$port/join | grep -q join.js || { echo "FAIL: the pages weren't served"; result=1; }
  node --input-type=module -e "
    import { relayKey, decryptRelay } from '$PWD/relay/public/crypto.js';
    const k = await relayKey('00112233445566778899aabbccddeeff00112233445566778899aabbccddeeff');
    const m = await decryptRelay(k, 'a'.repeat(64), 'phone', { iv: '4dd4b6f04c9aa20e8234317e', data: 'e1247e7128cb59ff2da973bcc5c6e13d0eb8b1f073f751bd547145ef532fb524d044c4b7e8a7f22d8961bea2a225e59b60938427ecbb484a91e0086c1ed8921eef981592250667e2dbbe9cac1f6318a21769863b5556' });
    if (m.command !== 'next' || m.id !== 'test-command-0001') process.exit(1);
    console.log('the phone page reads presenter-2\'s packet');" || { echo "FAIL: the page's crypto"; result=1; }
fi
grep -q 'sms: showing, card "What does the relay see? (invented)", saved \["ready"\]' $out/host.log || { echo "FAIL: the SMS wasn't fetched and shown"; result=1; }
if [[ "${RELAY:-p2}" == own ]]; then
  [[ -z "$(curl -sf http://127.0.0.1:$port/sms/next/$smskey)" ]] && echo "the relay's SMS bridge handed the text out once" || { echo "FAIL: the SMS was handed out twice"; result=1; }
  grep -q "+46700000000" $out/host.log && { echo "FAIL: the sender's number reached Drömmer"; result=1; } || true
fi
exit $result
