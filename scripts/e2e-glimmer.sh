#!/bin/zsh
# Edit in Glimmer (SIBLINGS §6) against Glimmer's GUEST, started and cleaned by Glimmer's own session (never by this
# script); Drömmer's guest copy talks only to guests. This script holds the GUI lock and does all GUI work in both:
# Slide › Edit in Glimmer; Image › Flip Horizontal and Save Back in Glimmer; the version back in Drömmer; then
# File › Close in Glimmer. Invented picture; pictures only of the two apps' own windows.
#   ~/Projekt/the-apps/tools/with-gui-lock.sh drommer -- scripts/e2e-glimmer.sh <glimmer guest pid>
set -euo pipefail
cd "$(dirname "$0")/.."
GPID=${1:?give the Glimmer guest pid}
ps -o command= -p $GPID | grep -q "Glimmer.app" || { echo "pid $GPID isn't Glimmer" >&2; exit 1; }
APP=$(scripts/guest-copy.sh)
OUT="$PWD/build/e2e-glimmer"
source scripts/e2e-common.zsh
idle
gmenu() { idle; swift - "$GPID" <<'SWIFT'
import AppKit
NSRunningApplication(processIdentifier: Int32(CommandLine.arguments[1])!)?.activate()
SWIFT
  sleep 0.8; "$TOOLS/safemenu/safemenu" --pid "$GPID" "$@"; }
gshot() {  # the Glimmer guest's largest window whose title starts so
  local keep=$PID; PID=$GPID; shot "$1" "$2"; PID=$keep; }
magick -size 1200x800 gradient:'#0b1a3a'-'#5b8cff' -fill '#ffd75e' -draw "circle 300,250 380,250" "$OUT/sky.png"

launch; findport || { echo "no agent API" >&2; exit 1; }
curl -s "$BASE/api/v1/status" | j '"drömmer:", d["app"]["bundleID"], d["pid"]'
D=$(post /api/v1/documents '{"name": "Invented Glimmer Talk"}' | j 'd["document"]["id"]')
A=$(curl -s -X POST $H -H 'Content-Type: image/png' --data-binary @"$OUT/sky.png" "$BASE/api/v1/documents/$D/media?name=sky.png" | j 'd["asset"]["id"]')
post /api/v1/documents/$D/steps '{"steps": [{"op": "slide_add", "params": {"fields": {"title": "The sky", "media": {"kind": "image", "asset": "'$A'"}}}}]}' >/dev/null
media() { curl -s "$BASE/api/v1/documents/$D" | j 'd["document"]["talk"]["slides"][0]["content"]["media"]["asset"]'; }
echo "before: $(media)"

menu "Slide" "Edit in Glimmer"; sleep 3
shot drommer-handed-over.png "Invented Glimmer Talk"
gshot glimmer-linked.png "sky"
# No linked window, no change: stop before touching Glimmer's other windows.
swift - "$GPID" <<'SWIFT' || { echo "Glimmer opened no linked window; nothing pressed there" >&2; quitapp; exit 1; }
import CoreGraphics
let pid = Int32(CommandLine.arguments[1])!
let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
let found = list.contains { ($0[kCGWindowOwnerPID as String] as? Int32) == pid && (($0[kCGWindowName as String] as? String) ?? "").hasPrefix("sky") }
exit(found ? 0 : 1)
SWIFT
gmenu "Image" "Flip Horizontal"; sleep 0.8
gmenu "File" "Save Back to sky.png"; sleep 2.5
gshot glimmer-saved.png "sky"
for i in {1..20}; do [[ "$(media)" != "$A" ]] && break; sleep 0.5; done
AFTER=$(media)
[[ "$AFTER" != "$A" ]] && echo "a new version came back: $AFTER (was $A)" || { echo "no version came back" >&2; gmenu "File" "Close" || true; exit 1; }
curl -s "$BASE/api/v1/documents/$D" | j '"assets:", len(d["document"]["talk"]["assets"])'
front; "$TOOLS/safemenu/safemenu" --pid "$PID" --check "Edit" "Undo Version from Glimmer" && echo "undo is named Version from Glimmer"
shot drommer-after.png "Invented Glimmer Talk"
gmenu "File" "Close"; sleep 1
quitapp
scripts/guest-clean.sh >/dev/null && echo "drömmer guest cleaned"
echo "e2e-glimmer: done"
