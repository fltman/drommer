#!/usr/bin/env python3
"""No script deletes anything of the real app's or the Debug build's (2026-11-26: four e2e scripts emptied the Debug
build's slide library and its session journal). A delete (rm, rmdir, unlink, find -delete, removeItem, rmtree,
os.remove, trash) may not name com.brattoo.drommer or com.brattoo.drommer.debug: their containers, their Saved
Application State, anything with their id, literally or through a variable set to such a path. Only the guest copy's
com.brattoo.drommer.debug.guest is a test's own. Run by scripts/test.sh; it checks itself on planted lines first."""
import os
import re
import sys

PROTECTED = re.compile(r"com\.brattoo\.drommer(?!\.debug\.guest)")
DELETE = re.compile(r"\b(?:rm|rmdir|unlink)\b|-delete\b|removeItem|rmtree|os\.remove|\btrash\b")
ASSIGN = re.compile(r"^\s*(?:local\s+|export\s+|readonly\s+)?([A-Za-z_][A-Za-z0-9_]*)=(.*)$")


def problems(lines):
    protected_vars = set()
    found = []
    for n, line in enumerate(lines, 1):
        code = line.split("#", 1)[0] if not line.lstrip().startswith("#!") else ""
        m = ASSIGN.match(code)
        if m and PROTECTED.search(m.group(2)):
            protected_vars.add(m.group(1))
        if not DELETE.search(code):
            continue
        uses = [v for v in protected_vars if re.search(r"\$\{?" + re.escape(v) + r"\b", code)]
        if PROTECTED.search(code) or uses:
            found.append((n, line.strip()))
    return found


def self_test():
    bad = [
        'rm -rf "$HOME/Library/Containers/com.brattoo.drommer.debug/Data/Library/Application Support/Library"',
        'L="$HOME/Library/Containers/com.brattoo.drommer/Data"\nrm -f "$L/x"',
        'rm -rf ~/Library/"Saved Application State"/com.brattoo.drommer.savedState',
        'find "$HOME/Library/Containers/com.brattoo.drommer.debug" -delete',
    ]
    good = [
        'rm -rf "$HOME/Library/Containers/com.brattoo.drommer.debug.guest/Data/Library/Application Support/Library"',
        'id=com.brattoo.drommer.debug.guest\ndata="$home/Library/Containers/$id/Data"\nrm -f -- "$f"',
        'J="$HOME/Library/Containers/com.brattoo.drommer.debug/Data/x.json"   # read only\ncat "$J"',
        'rm -f "$OUT"/*(N)',
    ]
    for b in bad:
        assert problems(b.split("\n")), "missed: " + b
    for g in good:
        assert not problems(g.split("\n")), "flagged: " + g


self_test()
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
me = os.path.abspath(__file__)
found = []
for folder, _, files in os.walk(os.path.join(root, "scripts")):
    for name in sorted(files):
        path = os.path.join(folder, name)
        if path == me or not name.endswith((".sh", ".zsh", ".py", ".swift", ".mts", ".mjs")):
            continue
        for n, line in problems(open(path, encoding="utf-8", errors="replace").read().split("\n")):
            found.append(f"{os.path.relpath(path, root)}:{n}: {line}")
if found:
    print(f"check-no-app-deletes: {len(found)} delete(s) in the app's or the Debug build's own data")
    for f in found:
        print("  " + f)
    sys.exit(1)
print("check-no-app-deletes: nothing deletes the app's or the Debug build's data (the guest's only)")
