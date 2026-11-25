"""How quickly the app's main thread answers while it works: GET /api/v1/status (the router runs on the main actor)
every 20 ms for a while, then one line: how many, the median, the 95th, the worst, and how many waited 100 ms or more
(a hitch you see) and 500 ms or more (a hang).   perf-poll.py <base url> <seconds> <label> [raw file]"""
import json
import sys
import time
import urllib.request

base, seconds, label = sys.argv[1], float(sys.argv[2]), sys.argv[3]
raw = open(sys.argv[4], "w") if len(sys.argv) > 4 else None
times = []
end = time.monotonic() + seconds
while time.monotonic() < end:
    t = time.monotonic()
    try:
        urllib.request.urlopen(base + "/api/v1/status", timeout=30).read()
        ms = (time.monotonic() - t) * 1000
    except Exception:
        ms = 30000.0
    times.append(ms)
    if raw:
        raw.write("%.3f %.1f\n" % (t, ms))
    time.sleep(0.02)
s = sorted(times)
print("%-28s %4d polls  median %6.1f ms  95th %7.1f ms  worst %7.1f ms  ≥100 ms: %3d  ≥500 ms: %3d" % (
    label, len(s), s[len(s) // 2], s[int((len(s) - 1) * 0.95)], s[-1],
    sum(1 for x in s if x >= 100), sum(1 for x in s if x >= 500)))
