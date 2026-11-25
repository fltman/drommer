#!/bin/zsh
# The comfort rows that automation can check without synthetic keys or a pointer (≤6 min, invented talk):
#   12 repeated Move Down is one undo step per press; 27 a dialog's first field has focus; 57 typing survives a tab
#   switch in the inspector; 62 a panel opened by its shortcut puts the cursor in its field.
# Rows 21, 23, 38, 41, 48, 74 need a real pointer or eyes: Anders's round. Under the GUI lock, Anders idle 90 s:
#   ~/Projekt/the-apps/tools/with-gui-lock.sh drommer -- scripts/e2e-comfort.sh
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="$PWD/build/e2e-comfort"
source scripts/e2e-common.zsh
idle
focus() { idle; front; swift scripts/axfocus.swift --pid "$PID"; }
fieldvalue() {  # the value of the one text field with this identifier
  swift - "$PID" "$1" <<'SWIFT'
import AppKit
import ApplicationServices
let pid = Int32(CommandLine.arguments[1])!, id = CommandLine.arguments[2]
func attr(_ e: AXUIElement, _ n: String) -> AnyObject? { var v: AnyObject?; AXUIElementCopyAttributeValue(e, n as CFString, &v); return v }
var found: [String] = []
func walk(_ e: AXUIElement, _ d: Int) {
    guard d < 30 else { return }
    if attr(e, kAXIdentifierAttribute) as? String == id, let v = attr(e, kAXValueAttribute) as? String { found.append(v) }
    for k in attr(e, kAXChildrenAttribute) as? [AXUIElement] ?? [] { walk(k, d + 1) }
}
for w in attr(AXUIElementCreateApplication(pid), kAXWindowsAttribute) as? [AXUIElement] ?? [] { walk(w, 0) }
print(found.count == 1 ? found[0] : "(\(found.count) fields)")
SWIFT
}
titles() { curl -s "$BASE/api/v1/documents/$D" | j '[s["content"]["title"] for s in d["document"]["talk"]["slides"]]'; }

launch; findport || { echo "no agent API" >&2; exit 1; }
D=$(post /api/v1/documents '{"name": "Invented Comfort Talk"}' | j 'd["document"]["id"]')
post /api/v1/documents/$D/steps '{"steps": [
  {"op": "slide_add", "params": {"fields": {"title": "One"}}},
  {"op": "slide_add", "params": {"fields": {"title": "Two"}}},
  {"op": "slide_add", "params": {"fields": {"title": "Three"}}}]}' >/dev/null
sleep 1
echo "start: $(titles)"

# 12: Move Down twice, then one Undo takes back one move.
menu "Slide" "Move Down"; sleep 0.3; menu "Slide" "Move Down"; sleep 0.3
echo "after two Move Down: $(titles)"
menu "Edit" "Undo Move Slide"; sleep 0.4
echo "after one Undo: $(titles)   (row 12: one step per press when this shows one move back)"

# 57: typing in the inspector's title (not confirmed), Notes tab, back to Slide: the typing is still there.
setfield inspectorTitle "Typed, not yet saved" --no-confirm; sleep 0.3
press "Notes"; sleep 0.4; press "Slide"; sleep 0.4
echo "row 57: the title field says \"$(fieldvalue inspectorTitle)\" after a tab switch"

# 27: Talk Settings: the first field has the focus.
menu "File" "Talk Settings…"; sleep 1.2
echo "row 27: $(focus)"
press "Done"; sleep 0.5

# 62: Window › Slide Library (⇧⌘L): the cursor is in its search field.
menu "Window" "Slide Library"; sleep 1.2
echo "row 62: $(focus)"

quitapp
echo "e2e-comfort: done"
