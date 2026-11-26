#!/usr/bin/env python3
"""Test hooks are compiled out of Release: every use of a `DrommerTest…` launch argument (and type, such as
DrommerTestHitchMeter), of `PaidStub`, and of the host's `debugStatus` (the status endpoint's "debug" field) and `debugAction` (the
POST /api/v1/debug/{name} test hooks) in App/
must sit inside an `#if DEBUG` block (with no `#else` branch between). Run by scripts/test.sh. A Release binary isn't
built here (no release builds without Anders's yes), so this reads the source, the only place they can come from."""
import os, re, sys

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
pattern = re.compile(r'DrommerTest[A-Za-z]+|\bPaidStub\b|\bdebugStatus\b|\bdebugAction\b')
problems = []
for name in sorted(os.listdir(os.path.join(root, "App"))):
    if not name.endswith(".swift"):
        continue
    stack = []   # True for each open #if DEBUG still in its DEBUG branch
    for n, line in enumerate(open(os.path.join(root, "App", name), encoding="utf-8"), 1):
        t = line.strip()
        if t.startswith("#if"):
            stack.append(t == "#if DEBUG")
            continue
        if t.startswith("#else") or t.startswith("#elseif"):
            if stack: stack[-1] = False
            continue
        if t.startswith("#endif"):
            if stack: stack.pop()
            continue
        code = line.split("//", 1)[0]
        if pattern.search(code) and not any(stack):
            problems.append(f"App/{name}:{n}: {pattern.search(code).group(0)} outside #if DEBUG")
if problems:
    print(f"check-debug-only: {len(problems)} problem(s)")
    for p in problems: print("  " + p)
    sys.exit(1)
print("check-debug-only: test hooks only in Debug")
