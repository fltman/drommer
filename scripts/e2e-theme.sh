#!/bin/zsh
# Before and after the series' look (≤6 min): the same invented talk in the copy saved before the theme
# (build/theme-before) and in today's build, pictured window by window: the Studio, the library, ⌘K, the splash and
# the presenter. Then today's build with -DrommerTestAppearance aqua for Settings and a sheet in the light pair (the
# Mac's own light/dark setting is never touched). Drömmer's own windows only. Under the GUI lock, Anders idle 90 s:
#   ~/Projekt/the-apps/tools/with-gui-lock.sh drommer -- scripts/e2e-theme.sh
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
pictures() {  # pictures <label> [launch arguments…]
  local label=$1; shift
  OUT="$ROOT/build/e2e-theme/$label"
  source scripts/e2e-common.zsh
  idle
  magick -size 1600x900 gradient:'#0b1a3a'-'#5b8cff' -fill '#ffd75e' -draw "circle 1180,280 1260,280" "$OUT/sky.png"
  launch "$@"; findport || { echo "no agent API" >&2; exit 1; }
  D=$(post /api/v1/documents '{"name": "Invented Theme Talk"}' | j 'd["document"]["id"]')
  A=$(curl -s -X POST $H -H 'Content-Type: image/png' --data-binary @"$OUT/sky.png" "$BASE/api/v1/documents/$D/media?name=sky.png" | j 'd["asset"]["id"]')
  post /api/v1/documents/$D/steps '{"steps": [
    {"op": "slide_add", "params": {"fields": {"title": "The sky", "media": {"kind": "image", "asset": "'$A'"}, "notes": ["An invented note"]}}},
    {"op": "slide_add", "params": {"fields": {"title": "Which one first?", "media": {"kind": "poll", "question": "Coffee or tea?", "options": ["Coffee", "Tea"]}}}},
    {"op": "slide_add", "params": {"fields": {"title": "Thanks"}}}]}' >/dev/null
  resize() {  # resize <width> <height>: the talk window (it remembers its frame between launches)
    swift - "$PID" "$1" "$2" <<'SWIFT'
import AppKit
import ApplicationServices
let a = CommandLine.arguments, pid = Int32(a[1])!
func attr(_ e: AXUIElement, _ n: String) -> AnyObject? { var v: AnyObject?; AXUIElementCopyAttributeValue(e, n as CFString, &v); return v }
for w in attr(AXUIElementCreateApplication(pid), kAXWindowsAttribute) as? [AXUIElement] ?? [] where (attr(w, kAXTitleAttribute) as? String ?? "").hasPrefix("Invented Theme Talk") {
    var size = CGSize(width: Double(a[2])!, height: Double(a[3])!)
    AXUIElementSetAttributeValue(w, kAXSizeAttribute as CFString, AXValueCreate(.cgSize, &size)!)
}
SWIFT
  }
  sleep 1.5
  resize 1180 760; sleep 0.8   # the normal size, whatever an earlier run left
  shot studio.png "Invented Theme Talk"
  if [[ "$label" != before ]]; then
    # The assistant column (its chip), and the window at its smallest: the chips fold to icons, nothing is cut off.
    press "Chat"; sleep 0.8; shot studio-chat.png "Invented Theme Talk"; press "Chat"; sleep 0.4
    resize 1000 560
    sleep 0.8; shot studio-narrow.png "Invented Theme Talk"
    resize 1180 760; sleep 0.5
  fi
  menu "Window" "Slide Library"; sleep 1; shot library.png "Slide Library"
  menu "File" "Close"; sleep 0.5   # the library is key; Present needs the talk window
  if [[ "$label" == before ]]; then menu "View" "Command Palette…"; else press "Command Palette…"; fi   # the chip, after
  sleep 1; shot palette.png "Command Palette"
  menu "View" "Command Palette…" || true; sleep 0.4
  menu "Help" "Agent Access"; sleep 1.2; shot splash.png "Welcome to"; press "Close"; sleep 0.4
  menu "Play" "Present"; sleep 1.5; shotsheet preflight.png
  { press "preflightPresent" || press "Present" || true; }; sleep 2   # the copy saved before the theme has no identifier yet
  shot presenter.png "Presenter"
  menu "Play" "Stop Presenting"; sleep 1
  quitapp
}
APP="$ROOT/build/theme-before/Drommer.app" pictures before
unset APP
pictures after
# The light pair: Settings and a sheet (the dark windows stay dark).
OUT="$ROOT/build/e2e-theme/light"; source scripts/e2e-common.zsh; idle
launch -DrommerTestAppearance aqua; findport || exit 1
menu "Drömmer" "Settings…"; sleep 1.2; shot settings-light.png "Settings"
menu "File" "Talk Settings…"; sleep 1.2; shotsheet talk-settings-light.png
quitapp
echo "e2e-theme: done"
