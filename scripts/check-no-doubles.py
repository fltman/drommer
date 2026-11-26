#!/usr/bin/env python3
"""No script in scripts/ defines the same top-level shell function twice or has the same numbered section heading
("# 2. ...") twice (2026-11-26: an edit appended a second copy of e2e-probe.sh to itself, and a run would have done
everything twice). Run by scripts/test.sh; it checks itself on planted text first."""
import collections
import os
import re
import sys

FUNC = re.compile(r"^([A-Za-z_][A-Za-z0-9_]*)\(\)\s*\{")
SECTION = re.compile(r"^# (\d+)\. ")   # a section heading; a header's list ("#   1. ...") is not one


def doubles(text):
    seen = collections.defaultdict(list)
    for n, line in enumerate(text.split("\n"), 1):
        if m := FUNC.match(line):
            seen["function " + m.group(1)].append(n)
        elif m := SECTION.match(line):
            seen["section " + m.group(1)].append(n)
    return {k: v for k, v in seen.items() if len(v) > 1}


assert doubles("a() { :; }\n# 1. one\nb() { :; }\n# 2. two\n") == {}
assert doubles("a() { :; }\n# 1. one\na() { :; }\n# 1. one\n") == {"function a": [1, 3], "section 1": [2, 4]}
assert doubles("if x; then\n  a() { :; }\nfi\na() { :; }\n") == {}   # an indented helper isn't a top-level one
assert doubles("#   1. listed\n#   2. listed\n# 1. one\n# 2. two\n") == {}   # a header's list isn't a heading

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
found = []
for name in sorted(os.listdir(os.path.join(root, "scripts"))):
    if name.endswith((".sh", ".zsh")):
        for what, lines in doubles(open(os.path.join(root, "scripts", name), encoding="utf-8").read()).items():
            found.append(f"scripts/{name}: {what} at lines {', '.join(map(str, lines))}")
if found:
    print(f"check-no-doubles: {len(found)} repeated in a script (a copy appended?)")
    for f in found:
        print("  " + f)
    sys.exit(1)
print("check-no-doubles: no script repeats a function or a numbered section")
