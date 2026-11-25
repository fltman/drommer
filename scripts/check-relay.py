#!/usr/bin/env python3
"""relay/README.md says what relay/ does: the same versions, digests and sums as compose.yml, package.json,
package-lock.json and the install register; every environment name it sets is read by server.mjs; the port and
/health are the server's; the agent's rules are the series' words. Run by scripts/test.sh."""
import json, os, re, sys
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
read = lambda p: open(os.path.join(root, p), encoding="utf-8").read()
guide, compose, server = read("relay/README.md"), read("relay/compose.yml"), read("relay/server.mjs")
pkg, lock = json.loads(read("relay/package.json")), json.loads(read("relay/package-lock.json"))
register = read("Packages/DrommerKit/Sources/DrommerAgent/Requirements.swift")
problems = []
def need(cond, msg):
    if not cond: problems.append(msg)

for image in re.findall(r"image: (\S+)", compose):
    need(image in guide, f"compose image {image} isn't in the guide")
ws = pkg["dependencies"]["ws"]
need(set(pkg["dependencies"]) == {"ws"}, "the relay has a dependency besides ws")
need(lock["packages"]["node_modules/ws"]["version"] == ws and set(k for k in lock["packages"] if k) == {"node_modules/ws"}, "the lock file isn't ws alone at package.json's version")
need(f"ws {ws}" in guide and f"ws {ws}" in register, f"ws {ws} isn't named in the guide and the register")
for v in ["Node.js 26.13.1", "Caddy 2.11.9"]:
    need(v in guide and v in register, f"{v} isn't named in both the guide and the register")
need("node:26.13.1" in compose and "caddy:2.11.9" in compose, "compose doesn't run the guide's versions")
for name in sorted(set(re.findall(r"\b(RELAY_SECRET|PORT|BIND_HOST)\b", guide + compose))):
    need(f"process.env.{name}" in server, f"{name} is set in the guide or compose but server.mjs doesn't read it")
need("process.env.PORT || 4320" in server and "4320" in guide, "the port isn't 4320 in both")
need("'/health'" in server and "/health" in guide and '{"ok":true}' in server, "/health differs")
need("secret.length < 32" in server and "openssl rand -hex 32" in guide, "the secret's length rule differs")
rules = ["1. Run no command without the user's yes for each step that changes the machine.",
         "2. No `curl … | sh`, and `sudo` only where the step says why.",
         "3. Never open the database port to the outside.", "4. Never print secrets.",
         "5. Ask before anything that costs money, for example a VPS or a domain."]
for r in rules: need(r in guide, f"the agent's rule isn't word for word: {r}")
need("cat .env" in guide and "Never `cat .env`" in guide, "the guide doesn't forbid printing .env")
need(".env" in read("relay/.gitignore"), ".env isn't ignored")
if problems:
    print(f"check-relay: {len(problems)} problem(s)"); [print("  " + p) for p in problems]; sys.exit(1)
print("check-relay: the guide, compose, the lock file and the register agree with the server")
