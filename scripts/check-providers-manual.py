#!/usr/bin/env python3
"""The manual's table of AI services follows the one register (PROVIDERS rules 2 and 3). Run by test.sh.

Every service in Provider.all (Packages/DrommerKit/Sources/DrommerAI/Providers.swift) has a row in
site/manual/15-settings.md with its name, and the row says "tried with a real call" exactly when the register's
triedWithRealCall is true ("built after the documentation, not yet tried with a real call" otherwise). No row names a
service the register doesn't list.
"""
import re, sys, pathlib

root = pathlib.Path(__file__).resolve().parent.parent
src = (root / "Packages/DrommerKit/Sources/DrommerAI/Providers.swift").read_text()
entries = {}
for m in re.finditer(r'public static let (\w+) = Provider\((.*?)\n\n', src, re.S):
    body = m.group(2)
    name = re.search(r'name: "([^"]+)"', body).group(1)
    entries[m.group(1)] = (name, "triedWithRealCall: true" in body)
listed = re.search(r'static let all: \[Provider\] = \[([^\]]+)\]', src).group(1)
services = [entries[v.strip().lstrip(".")] for v in listed.split(",")]

manual = (root / "site/manual/15-settings.md").read_text()
rows = {}
for line in manual.splitlines():
    cells = [c.strip() for c in line.strip().strip("|").split("|")]
    if len(cells) == 3 and cells[0] not in ("Service", "---") and not set(cells[0]) <= set("-"):
        rows[cells[0]] = cells[2]
fail = []
for name, tried in services:
    if name not in rows: fail.append(f"{name}: no row in site/manual/15-settings.md"); continue
    says = rows[name]
    if tried and says != "tried with a real call": fail.append(f"{name}: tried, but the manual says \"{says}\"")
    if not tried and "not yet tried with a real call" not in says: fail.append(f"{name}: not tried, but the manual says \"{says}\"")
for name in rows:
    if name not in [n for n, _ in services]: fail.append(f"{name}: in the manual's table but not in the register")
if fail:
    print("\n".join("FAIL: " + f for f in fail)); sys.exit(1)
print(f"check-providers-manual: the manual's table has the register's {len(services)} services, each with what is true about it")
