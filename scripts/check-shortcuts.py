#!/usr/bin/env python3
"""The manual's keyboard shortcuts page against the running app's menus (2026-12-01).

  python3 -I scripts/check-shortcuts.py site/manual/14-keyboard-shortcuts.md <menu-shortcuts.json>
  python3 -I scripts/check-shortcuts.py --selftest

The JSON is the Debug build's POST /api/v1/debug/menu-shortcuts (every menu item as the menu bar has it, with its key
equivalent and modifiers); scripts/e2e-a11y.sh writes it and runs this in English, the manual's language.
Checked: every "Menu › Item" in the page's first table is in the menus with that shortcut; every item the page lists
"Without a shortcut" is in the menus with none; and every menu item with a shortcut is in the table, apart from
macOS's own items that are the same in every app (STANDARD). A "Show …" in the page also matches the item while it
reads "Hide …" (View › Show Sidebar is Hide Sidebar while the list shows). The presenter keys, which aren't menu
items, are checked against PresenterKeys by a package test (PresenterKeysManualTests).
"""
import json
import re
import sys

# macOS's own menu items, with the shortcuts every Mac app has: not repeated in Drömmer's manual.
STANDARD = {
    "Drömmer › Hide Drömmer", "Drömmer › Hide Others", "Drömmer › Quit Drömmer",
    "Edit › Paste and Match Style", "Edit › Find › Find…", "Edit › Find › Find Next", "Edit › Find › Find Previous",
    "Edit › Find › Use Selection for Find", "Edit › Find › Jump to Selection",
    "Edit › Spelling and Grammar › Show Spelling and Grammar", "Edit › Spelling and Grammar › Check Document Now",
    "View › Enter Full Screen", "View › Show Tab Bar", "View › Show All Tabs", "Window › Bring All to Front",
    "Edit › Emoji & Symbols", "Edit › Start Dictation", "Window › Show Next Tab", "Window › Show Previous Tab",
    "Window › Center", "Window › Fill",
}
# Whole submenus of macOS's own (window tiling).
STANDARD_MENUS = ("Window › Move & Resize › ",)

KEYS = {"\b": "⌫", "\x7f": "⌫", "": "⌦", "": "↑", "": "↓", "": "←", "": "→",
        "\r": "↩", "\x1b": "⎋", "\t": "⇥", " ": "Space"}


def shown(key, mods):
    """A key equivalent as the menu shows it: ⌃⌥⇧⌘ then the key."""
    if not key:
        return ""
    mods = set(mods)
    if len(key) == 1 and key.isalpha() and key.isupper():
        mods.add("shift")   # an upper-case key equivalent carries Shift
    glyphs = "".join(g for m, g in (("control", "⌃"), ("option", "⌥"), ("shift", "⇧"), ("command", "⌘")) if m in mods)
    return glyphs + KEYS.get(key, key.upper())


def strip_parens(text):
    return re.sub(r"\s*\([^)]*\)", "", text).strip()


def parse_manual(text):
    """(table: {path: shortcut}, without: [path], unchecked rows) from the page."""
    table, without, unchecked = {}, [], []
    section = None
    for line in text.splitlines():
        if line.startswith("## "):
            section = line[3:].strip()
            continue
        if section == "In the talk window" and line.startswith("|") and not line.startswith("|---"):
            cells = [c.strip() for c in line.strip().strip("|").split("|")]
            if len(cells) != 2 or cells[0] == "Command":
                continue
            what, keys = strip_parens(cells[0]), strip_parens(cells[1])
            if "›" not in what:
                unchecked.append(cells[0])
                continue
            menu, _, rest = what.rpartition(" › ")
            items = [i.strip() for i in rest.split(",")]
            shortcuts = [k.strip() for k in re.split(r",\s+", keys)]   # "⌘," is one shortcut
            if len(items) != len(shortcuts):
                raise ValueError(f"the row “{cells[0]}” names {len(items)} items and {len(shortcuts)} shortcuts")
            for item, key in zip(items, shortcuts):
                table[f"{menu} › {item}"] = key
        elif section == "Without a shortcut" and "›" in line:
            sentence = line.split(". Every")[0].rstrip(".")
            without += [p.strip() for p in re.split(r",\s*|\s+and\s+", sentence) if p.strip()]
    return table, without, unchecked


def lookup(app, path):
    if path in app:
        return path
    # Undo and Redo read as what they would undo ("Undo Add Media"): the page names them plainly.
    if path in ("Edit › Undo", "Edit › Redo"):
        return next((p for p in app if p.startswith(path + " ")), None)
    for a, b in (("Show ", "Hide "), ("Hide ", "Show ")):
        menu, _, item = path.rpartition(" › ")
        if item.startswith(a) and f"{menu} › {b}{item[len(a):]}" in app:
            return f"{menu} › {b}{item[len(a):]}"
    return None


def check(manual_text, items):
    # An Option alternate (Close All under Close, Minimize All, Quit and Keep Windows) shows only with ⌥ held.
    app = {i["path"]: shown(i["key"], i["mods"]) for i in items if not i.get("alternate")}
    table, without, _ = parse_manual(manual_text)
    problems = []
    for path, key in table.items():
        found = lookup(app, path)
        if found is None:
            problems.append(f"the page has “{path}” ({key}); the menus have no such item")
        elif app[found] != key:
            problems.append(f"the page says {path} is {key}; the app has {app[found] or 'no shortcut'}")
    for path in without:
        found = lookup(app, path)
        if found is None:
            problems.append(f"the page lists “{path}” without a shortcut; the menus have no such item")
        elif app[found]:
            problems.append(f"the page lists {path} without a shortcut; the app has {app[found]}")
    listed = {lookup(app, p) for p in table}
    for path, key in sorted(app.items()):
        if key and path not in listed and path not in STANDARD and not path.startswith(STANDARD_MENUS):
            problems.append(f"the app has {path} on {key}; the page doesn't list it")
    return problems, len(table), len(without)


def selftest():
    page = """# Keyboard shortcuts
## In the talk window
| Command | Shortcut |
|---|---|
| File › New | ⌘N |
| Edit › Cut, Copy (slides) | ⌘X, ⌘C |
| Slide › Delete Slide | ⌘⌫ (or ⌫ in the list) |
| View › Show Sidebar (the list) | ⌃⌘S |
| Slide › Move Up | ⌥⌘↑ |
| Copy the line (in Agent Access) | ⇧⌘C |
## Without a shortcut
Play › Connect Phone…, File › Rename… and Help › Agent Guide. Every one of them can be found with ⌘K.
"""
    def item(path, key, *mods):
        return {"path": path, "key": key, "mods": list(mods) or ["command"]}
    good = [item("File › New", "n"), item("Edit › Cut", "x"), item("Edit › Copy", "c"), item("Slide › Delete Slide", "\b"),
            item("View › Hide Sidebar", "s", "control", "command"), item("Slide › Move Up", "", "option", "command"),
            item("Play › Connect Phone…", "", ), item("File › Rename…", ""), item("Help › Agent Guide", ""),
            item("Drömmer › Quit Drömmer", "q")]
    good[6]["mods"] = good[7]["mods"] = good[8]["mods"] = []
    problems, n, m = check(page, good)
    assert problems == [] and n == 6 and m == 3, (problems, n, m)
    assert shown("N", ["command"]) == "⇧⌘N" and shown("\x7f", ["command"]) == "⌘⌫"
    # Each kind of drift is caught.
    cases = [
        ([dict(good[0], key="m")] + good[1:], "is ⌘N; the app has ⌘M"),
        ([g for g in good if g["path"] != "Edit › Copy"], "“Edit › Copy” (⌘C); the menus have no such item"),
        (good[:7] + [dict(good[7], key="r", mods=["command"])] + good[8:], "without a shortcut; the app has ⌘R"),
        (good + [item("Slide › New Thing", "j")], "Slide › New Thing on ⌘J; the page doesn't list it"),
    ]
    for items, expected in cases:
        problems, _, _ = check(page, items)
        assert any(expected in p for p in problems), (expected, problems)
    print("check-shortcuts: selftest passed (1 page that matches, 4 kinds of drift caught)")


def main():
    if sys.argv[1:] == ["--selftest"]:
        selftest()
        return 0
    if len(sys.argv) != 3:
        print(__doc__.strip().splitlines()[2], file=sys.stderr)
        return 2
    manual = open(sys.argv[1], encoding="utf-8").read()
    items = json.load(open(sys.argv[2], encoding="utf-8"))["items"]
    problems, n, m = check(manual, items)
    if problems:
        print("\n".join(problems))
        return 1
    print(f"The manual's {n} shortcuts and {m} items without one are as the menus have them, and no shortcut is missing from it.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
