#!/usr/bin/env python3
"""An agent step answers only when its change is in the document (COMFORT e32a6c8, from Glimmer: a step that started
detached work said "done" before it was in the document, and the plan's next step saw the old state). In Drömmer a
step is synchronous, and long work is a job (JobBoard.start: 202 with the job running, "done" only after the work,
which applies its change before it returns). So: the router starts no Task and queues nothing; JobBoard starts its
one Task in start(); the app's AgentHost (AppAgentHost in App/AgentServer.swift, to the end of the file) starts no
Task and queues nothing on a dispatch queue. And a step that calls something returning a Task (found by its
declaration, `-> Task<…>`, `-> [Task<…>]` or `-> Task<…>?`, anywhere in App/ and the package) awaits it on that line.
Run by scripts/test.sh; self-tested."""
import os
import re
import sys

DETACHED = re.compile(r"\bTask(?:\.detached)?\s*(?:\(\s*priority:[^)]*\))?\s*\{|DispatchQueue\.[a-z]+(?:\([^)]*\))?\.async")


def hits(text):
    return [(n, l.strip()) for n, l in enumerate(text.split("\n"), 1) if DETACHED.search(l.split("//", 1)[0])]


assert hits("Task { await x() }") and hits("Task.detached(priority: .utility) {") and hits("DispatchQueue.main.async { }")
assert hits("DispatchQueue.global(qos: .utility).async {")
assert not hits("try await work(handle)") and not hits("// Task { } in a comment")

RETURNS_TASK = re.compile(r"func\s+([A-Za-z_][A-Za-z0-9_]*)\b[^{\n]*->\s*\[?Task<[^\n{]*")


def unawaited(text, names):
    out = []
    for n, l in enumerate(text.split("\n"), 1):
        code = l.split("//", 1)[0]
        for name in names:
            if re.search(r"(?<![A-Za-z0-9_])" + re.escape(name) + r"\(", code) and "func " + name not in code and "await" not in code:
                out.append((n, name, l.strip()))
    return out


assert unawaited("let tasks = StagePictures.prefetch(urls)", {"prefetch"})
assert not unawaited("for t in StagePictures.prefetch(urls) { await t.value }", {"prefetch"})
assert not unawaited("static func prefetch(_ urls: [URL]) -> [Task<Void, Never>] {", {"prefetch"})
assert RETURNS_TASK.search("public func prepare(_ s: Session, ahead: Int = 2) -> Task<Void, Never>? {").group(1) == "prepare"

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
names = set()
for top in ("App", "Packages/DrommerKit/Sources"):
    for folder, _, files in os.walk(os.path.join(root, top)):
        for f in files:
            if f.endswith(".swift"):
                names.update(m.group(1) for m in RETURNS_TASK.finditer(open(os.path.join(folder, f), encoding="utf-8").read()))
agent = os.path.join(root, "Packages/DrommerKit/Sources/DrommerAgent")
found = []
for n, l in hits(open(os.path.join(agent, "Router.swift"), encoding="utf-8").read()):
    found.append(f"Router.swift:{n}: a step starts detached work: {l}")
jobs = open(os.path.join(agent, "Jobs.swift"), encoding="utf-8").read()
start = jobs.find("public func start(kind:")
end = jobs.find("\n    }\n", start)
for n, l in hits(jobs):
    offset = len("\n".join(jobs.split("\n")[:n - 1]))
    if not (start <= offset <= end):
        found.append(f"Jobs.swift:{n}: a Task outside JobBoard.start: {l}")
server = open(os.path.join(root, "App/AgentServer.swift"), encoding="utf-8").read()
host_at = server.find("final class AppAgentHost")
if host_at < 0:
    found.append("App/AgentServer.swift: AppAgentHost not found (the check needs updating)")
else:
    first = server[:host_at].count("\n")
    for n, l in hits(server[host_at:]):
        found.append(f"App/AgentServer.swift:{first + n}: the agent host starts detached work: {l}")
router_text = open(os.path.join(agent, "Router.swift"), encoding="utf-8").read()
for n, name, l in unawaited(router_text, names):
    found.append(f"Router.swift:{n}: {name}(…) returns a Task and isn't awaited: {l}")
if host_at >= 0:
    for n, name, l in unawaited(server[host_at:], names):
        found.append(f"App/AgentServer.swift:{first + n}: {name}(…) returns a Task and isn't awaited: {l}")
if found:
    print(f"check-agent-steps: {len(found)} agent step(s) that could answer before their change is in the document")
    for f in found:
        print("  " + f)
    sys.exit(1)
print(f"check-agent-steps: every agent step answers after its change (long work is a job; {len(names)} functions return a Task, none called unawaited by a step)")
