#!/usr/bin/env python3
"""Every build in scripts/ takes the series' build lock itself (the-apps e570991; Glimmer's finding 2026-11-26): a
shell script that runs swift build, swift test, swift run, swiftc or xcodebuild either starts by running itself under
tools/with-build-lock.sh (DROMMER_BUILD_LOCKED, as build.sh and test.sh do) or runs that line through
with-build-lock.sh (build first under the lock, then run without building). Run by scripts/test.sh; self-tested."""
import os
import re
import sys

BUILDS = re.compile(r"\b(?:swift\s+(?:build|test|run)|swiftc|xcodebuild)\b")
REEXEC = re.compile(r"DROMMER_BUILD_LOCKED=1\s+exec\s+\S*with-build-lock\.sh")


def problems(text):
    if REEXEC.search(text):
        return []
    out = []
    for n, line in enumerate(text.split("\n"), 1):
        code = line.split("#", 1)[0] if not line.lstrip().startswith("#!") else ""
        if BUILDS.search(code) and "with-build-lock.sh" not in code:
            out.append((n, line.strip()))
    return out


assert problems("(cd Packages/DrommerKit && swift build --product x)")
assert problems("xcodebuild -project P -scheme S build")
assert not problems('DROMMER_BUILD_LOCKED=1 exec "$HOME/x/with-build-lock.sh" a --wait 1 -- "$0"\nswift test')
assert not problems("\"$HOME/x/with-build-lock.sh\" a --wait 1 -- sh -c 'swift build --product x'")
assert not problems("# swift build is done elsewhere\nexec .build/debug/x")

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
found = []
for name in sorted(os.listdir(os.path.join(root, "scripts"))):
    if name.endswith((".sh", ".zsh")):
        for n, line in problems(open(os.path.join(root, "scripts", name), encoding="utf-8").read()):
            found.append(f"scripts/{name}:{n}: {line}")
if found:
    print(f"check-build-lock: {len(found)} build(s) without the build lock")
    for f in found:
        print("  " + f)
    sys.exit(1)
print("check-build-lock: every build in scripts/ takes the build lock")
