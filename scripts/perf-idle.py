"""The agent server's idle close, both ways (App/AgentServer.swift: a connection that sends nothing for 30 s is
closed; one that sends is answered and never closed by an earlier wait's timer).
    perf-idle.py <port>
Three connections at once:
  silent   sends nothing: must be closed between 30 and 35 s;
  late     sends a whole GET /api/v1/status after 25 s (inside the idle time): must get a 200;
  halves   sends half a request, the rest 25 s later (past the first wait's 30 s): must still get a 200.
One line each, then "idle close: ok" or "idle close: FAIL"."""
import socket
import sys
import threading
import time

port = int(sys.argv[1])
results = {}
REQUEST = b"GET /api/v1/status HTTP/1.1\r\nHost: 127.0.0.1:%d\r\nConnection: close\r\n\r\n" % port


def answer(s):
    data = b""
    while True:
        try:
            chunk = s.recv(65536)
        except OSError:
            break
        if not chunk:
            break
        data += chunk
    return data


def silent():
    s = socket.create_connection(("127.0.0.1", port))
    s.settimeout(60)
    t = time.monotonic()
    got = answer(s)
    took = time.monotonic() - t
    results["silent"] = (30 <= took <= 35 and not got, "silent: closed after %.1f s%s" % (took, ", with data!" if got else ""))


def late():
    s = socket.create_connection(("127.0.0.1", port))
    s.settimeout(60)
    time.sleep(25)
    s.sendall(REQUEST)
    got = answer(s)
    ok = got.startswith(b"HTTP/1.1 200")
    results["late"] = (ok, "late: %s after 25 s of quiet" % ("answered 200" if ok else "NOT answered (%r)" % got[:40]))


def halves():
    s = socket.create_connection(("127.0.0.1", port))
    s.settimeout(60)
    s.sendall(REQUEST[:20])
    time.sleep(25)
    s.sendall(REQUEST[20:])
    got = answer(s)
    ok = got.startswith(b"HTTP/1.1 200")
    results["halves"] = (ok, "halves: %s, the second half 25 s after the first" % ("answered 200" if ok else "NOT answered (%r)" % got[:40]))


threads = [threading.Thread(target=f) for f in (silent, late, halves)]
for t in threads:
    t.start()
for t in threads:
    t.join()
for k in ("silent", "late", "halves"):
    print(results.get(k, (False, k + ": no result"))[1])
print("idle close: " + ("ok" if all(results.get(k, (False,))[0] for k in ("silent", "late", "halves")) else "FAIL"))
