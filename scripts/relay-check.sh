#!/bin/zsh
# Drömmer as host of presenter-2's phone relay, end to end, all on 127.0.0.1 (never mobil.bjarby.com): presenter-2's
# own relay server and its own crypto in a stand-in phone (presenter-2 read only, not changed), Drömmer's RelayHost;
# an audience vote through the same relay; one SMS from a stand-in bridge.
set -euo pipefail
cd "$(dirname "$0")/.."
P2=~/Projekt/presenter-2
# A free port each time, so a relay left by an earlier run never answers in its place.
port=$(python3 -I -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1]); s.close()')
secret=$(openssl rand -hex 32)
out=build/relay-check; mkdir -p $out; rm -f $out/link $out/link.audience
(cd Packages/DrommerKit && swift build --product relay-probe >/dev/null)
(cd $P2 && exec node --import tsx "$OLDPWD/scripts/relay/relay.mts" $port $secret) > $out/relay.log 2>&1 &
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
Packages/DrommerKit/.build/debug/relay-probe http://127.0.0.1:$port $secret $out/link http://127.0.0.1:$smsport/fetch > $out/host.log 2>&1 &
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
grep -q 'sms: showing, card "What does the relay see? (invented)", saved \["ready"\]' $out/host.log || { echo "FAIL: the SMS wasn't fetched and shown"; result=1; }
exit $result
