#!/usr/bin/env python3
"""GUI tests run only in the guest copy (the series' rule; 2026-11-26): every script in scripts/ that starts Drömmer
(it sources e2e-common.zsh, whose guard refuses any other app, or starts .../Contents/MacOS/Drommer itself) gets its
app from scripts/guest-copy.sh, and none names the Debug build's app to run it. Run by scripts/test.sh; it checks
itself on planted text first."""
import os
import re
import sys

STARTS = re.compile(r'Contents/MacOS/Drommer"|source scripts/e2e-common\.zsh')
DEBUG_APP = re.compile(r'^\s*APP="\$(?:PWD|ROOT)/build/dd/Build/Products/Debug/Drommer\.app"', re.M)


def problem(text, common_guards):
    if not STARTS.search(text):
        return None
    if DEBUG_APP.search(text):
        return "runs the Debug build's own app"
    if "guest-copy.sh" in text or ("source scripts/e2e-common.zsh" in text and common_guards):
        return None
    return "starts Drömmer without the guest copy"


GUARD = "com.brattoo.drommer.debug.guest ]]"
assert problem('APP="$PWD/build/dd/Build/Products/Debug/Drommer.app"\n"$APP/Contents/MacOS/Drommer" &', True)
assert problem('"$APP/Contents/MacOS/Drommer" &', True)
assert not problem('APP=$(scripts/guest-copy.sh)\n"$APP/Contents/MacOS/Drommer" &', True)
assert not problem('source scripts/e2e-common.zsh', True)
assert problem('source scripts/e2e-common.zsh', False)
assert not problem('take x build/e2e-stage/splash.png', True)

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
common = open(os.path.join(root, "scripts/e2e-common.zsh"), encoding="utf-8").read()
guards = GUARD in common and "guest-copy.sh" in common
found = [] if guards else ["scripts/e2e-common.zsh: its guard for the guest copy is gone"]
for name in sorted(os.listdir(os.path.join(root, "scripts"))):
    if name.endswith((".sh", ".zsh")) and name != "e2e-common.zsh":
        why = problem(open(os.path.join(root, "scripts", name), encoding="utf-8").read(), guards)
        if why:
            found.append(f"scripts/{name}: {why}")
if found:
    print(f"check-gui-guest: {len(found)} GUI script(s) outside the guest copy")
    for f in found:
        print("  " + f)
    sys.exit(1)
print("check-gui-guest: every GUI script runs the guest copy")
