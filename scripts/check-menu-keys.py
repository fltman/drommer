#!/usr/bin/env python3
"""The menus leave macOS's keys and the views' keys alone (Flimmer K2a, the-apps COMFORT 706a66d). Run by test.sh.

The register's commands are checked by RegisterTests; this checks what the package test can't see: the hand-made items
in App/MainMenu.swift. Each may only have its standard key (Quit ⌘Q, Undo ⌘Z, ...); any other key equivalent there
must not be one Operations.reservedShortcuts lists (⌘G, ⇧⌘G, ⌘E, ⌘J, ⌥⌘D, ...), nor a key a view takes by itself
(space, the arrows, ⌫, Return, Tab, Esc) without ⌘, ⌥ or ⌃. SwiftUI .keyboardShortcut in App/ is held to the same.
"""
import re, sys, pathlib

root = pathlib.Path(__file__).resolve().parent.parent
ops = (root / "Packages/DrommerKit/Sources/DrommerAgent/Operations.swift").read_text()
block = ops[ops.index("reservedShortcuts: Set<String> = ["):]
reserved = set(re.findall(r'"([a-z+]+(?:\+[a-z0-9]+)?)"', block[:block.index("]")]))
reserved |= set(re.findall(r'"(cmd[^"]*)"', block[:block.index("]")]))

# The standard items and their standard keys (macOS's own: allowed although reserved).
standard = {
    "orderFrontStandardAboutPanel": None, "showSettings": "cmd+comma", "hide(": "cmd+h", "hideOtherApplications": "cmd+option+h",
    "unhideAllApplications": None, "terminate": "cmd+q", "newDocument": "cmd+n", "openDocument": "cmd+o",
    "clearRecentDocuments": None, "performClose": "cmd+w", "NSDocument.save(": "cmd+s", "duplicate(": "cmd+shift+s",
    "rename(": None, "move(": None, "browseVersions": None, "undo:": "cmd+z", "redo:": "cmd+shift+z", "cut(": "cmd+x",
    "copy(": "cmd+c", "paste(": "cmd+v", "delete(": None, "selectAll": "cmd+a", "toggleSidebar": "cmd+control+s",
    "performMiniaturize": "cmd+m", "performZoom": None, "arrangeInFront": None,
}
names = {",": "comma", "/": "slash", "`": "grave", ".": "period", " ": "space", "\\u{8}": "delete", "\\u{7F}": "forwarddelete",
         "\\u{F700}": "up", "\\u{F701}": "down", "\\u{F702}": "left", "\\u{F703}": "right", "\\r": "return", "\\t": "tab", "\\u{1B}": "esc"}
view_keys = {"space", "delete", "forwarddelete", "up", "down", "left", "right", "return", "tab", "esc"}
order = ["cmd", "control", "option", "shift"]

def shortcut(key, mods):
    m = [x for x in order if x in mods]
    return "+".join(m + [names.get(key, key)])

fail = []
menu = (root / "App/MainMenu.swift").read_text()
for m in re.finditer(r'item\("([\w.]+)",\s*([^,]+?\([^)]*\)\)|Selector\(\("[^"]+"\)\))(?:,\s*"([^"]*)")?(?:,\s*\[([^\]]*)\])?\)', menu):
    title, selector, key, mods = m.group(1), m.group(2), m.group(3) or "", m.group(4)
    if not key: continue
    mods = {"cmd"} if mods is None else {x.strip(" .").replace("command", "cmd") for x in mods.split(",")}
    s = shortcut(key, mods)
    std = next((v for k, v in standard.items() if k in selector), "unknown")
    if std == s: continue
    if s in reserved: fail.append(f"MainMenu {title}: {s} is macOS's (Operations.reservedShortcuts)")
    if names.get(key, key) in view_keys and not mods & {"cmd", "option", "control"}: fail.append(f"MainMenu {title}: {s} is a view's own key")
for f in sorted((root / "App").glob("*.swift")):
    for m in re.finditer(r'\.keyboardShortcut\("([^"]+)"(?:,\s*modifiers:\s*\[([^\]]*)\])?\)', f.read_text()):
        key, mods = m.group(1), m.group(2)
        mods = {"cmd"} if mods is None else {x.strip(" .").replace("command", "cmd") for x in mods.split(",")}
        s = shortcut(key, mods)
        if s in reserved: fail.append(f"{f.name}: .keyboardShortcut {s} is macOS's")
        if names.get(key, key) in view_keys and not mods & {"cmd", "option", "control"}: fail.append(f"{f.name}: {s} is a view's own key")
if "cmd+option+d" not in reserved or "cmd+g" not in reserved: fail.append("check-menu-keys: couldn't read Operations.reservedShortcuts")
if fail:
    print("\n".join("FAIL: " + x for x in fail)); sys.exit(1)
print(f"check-menu-keys: the hand-made menu items keep their standard keys; none takes macOS's ({len(reserved)} reserved) or a view's own")
