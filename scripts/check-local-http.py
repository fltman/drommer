#!/usr/bin/env python3
"""HTTP to 127.0.0.1 goes through LocalHTTP.session (ephemeral, no URL cache), never URLSession.shared (COMFORT 620092e,
from Flimmer: the shared disk cache keeps a 301/308 for good, also for 127.0.0.1, and sent a test to a dead port).
A URLSession.shared call fails this check when the eight lines before it name a sibling or the loopback (Jammer,
127.0.0.1, localhost). Run by scripts/test.sh; it checks itself on planted text first."""
import os
import re
import sys

LOCAL = re.compile(r"Jammer|127\.0\.0\.1|localhost")


def problems(text):
    lines = text.split("\n")
    return [(n + 1, lines[n].strip()) for n in range(len(lines))
            if "URLSession.shared" in lines[n] and not lines[n].lstrip().startswith("//")
            and LOCAL.search("\n".join(lines[max(0, n - 8):n + 1]))]


assert problems('let j = JammerTranscriber(ownBundleID: id) { r in\n    let (d, _) = try await URLSession.shared.data(for: r)')
assert problems('let u = URL(string: "http://127.0.0.1:9003/x")!\nlet (d, _) = try await URLSession.shared.data(from: u)')
assert not problems('let j = JammerTranscriber(ownBundleID: id) { r in\n    let (d, _) = try await LocalHTTP.session.data(for: r)')
assert not problems('return OpenRouterModel(model: id, key: key) { r in\n    let (d, _) = try await URLSession.shared.data(for: r)')

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
found = []
for top in ("App", "Packages/DrommerKit/Sources"):
    for folder, _, files in os.walk(os.path.join(root, top)):
        for name in sorted(files):
            if name.endswith(".swift"):
                path = os.path.join(folder, name)
                for n, line in problems(open(path, encoding="utf-8").read()):
                    found.append(f"{os.path.relpath(path, root)}:{n}: {line}")
if found:
    print(f"check-local-http: {len(found)} call(s) to a local server through URLSession.shared (use LocalHTTP.session)")
    for f in found:
        print("  " + f)
    sys.exit(1)
print("check-local-http: every call to 127.0.0.1 goes through LocalHTTP (nothing cached)")
