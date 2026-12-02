#!/bin/zsh
# A release must carry none of the Debug-only test hooks (scripts/check-debug-only.py checks the source in every test;
# this checks the built app): the DrommerTest… switches, the paid stub, the debug API's actions and their texts. And a
# release is signed without get-task-allow. Read-only: it reads the binaries and the signature, changes nothing.
#
#   scripts/check-release-binary.sh <path to Drömmer.app>
#
# Exit 0 = clean. Run against a Release build before signing (PLAN §7, Release step 2). Its proof: the Debug build,
# which has every hook, fails it.
set -uo pipefail
APP="${1:?usage: check-release-binary.sh <Drommer.app>}"
[[ -d "$APP/Contents/MacOS" ]] || { echo "No app at $APP"; exit 2; }
markers='DrommerTest|PaidStub|InsightStub|Agents test, and a|mark-generated|import-list|menu-shortcuts|key-tab|key-state|menu-state|announced|presenter-same-turn|stub-not-a-key|Test stub: nothing left this Mac|prefetch-off|next-preview-off|presenter-off|phone-off|agent-control-on|slow-save-on|pressure-relief|save-to-container'
# The debug API's actions, read from the Debug-only block of AgentServer.swift so a new one is never left out (2026-12-02,
# the coordinator: the release check covers every Debug-only route, stub and argument). Hyphenated names only: a
# single word such as "duplicate" is also an ordinary string elsewhere.
src="${0:A:h}/../App/AgentServer.swift"
if [[ -f "$src" ]]; then
  routes=$(awk '/#if DEBUG/ {on=1} on && /#endif/ {exit} on' "$src" | grep -oE 'case "[a-z0-9-]+"(, "[a-z0-9-]+")*' | grep -oE '"[a-z0-9]+-[a-z0-9-]+"' | tr -d '"' | sort -u)
  (( $(echo "$routes" | grep -c .) >= 20 )) || { echo "✘ couldn't read the debug API's actions from $src"; exit 2; }
  markers="$markers|$(echo "$routes" | sed 's/[.]/\\./g' | paste -sd'|' -)"
  echo "  (with the $(echo "$routes" | grep -c .) debug API actions read from AgentServer.swift)"
fi
found=0
for bin in "$APP"/Contents/MacOS/*(.N) "$APP"/Contents/Frameworks/*.dylib(N); do
  hits=$(strings -a "$bin" | grep -E "$markers" | sort -u | head -8)
  if [[ -n "$hits" ]]; then
    echo "✘ ${bin:t} carries Debug-only hooks:"; echo "$hits" | sed 's/^/    /'; found=1
  else
    echo "✔ ${bin:t}: no Debug-only hooks"
  fi
done
if codesign -d --entitlements - --xml "$APP" 2>/dev/null | grep -q "get-task-allow"; then
  echo "✘ signed with get-task-allow (a debugger could attach)"; found=1
else
  echo "✔ no get-task-allow"
fi
exit $found
