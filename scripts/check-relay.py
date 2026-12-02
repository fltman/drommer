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
# The guide's copy served by the app at GET /drommer/relay-setup is the guide itself.
need(read("Packages/DrommerKit/Sources/DrommerAgent/Resources/relay-setup.md") == guide,
     "Packages/DrommerKit/Sources/DrommerAgent/Resources/relay-setup.md isn't the same as relay/README.md (copy it over)")
# The manual's chapter is the plain-words version for a person (2026-12-02): the same clone, image, check and place in
# Settings as the guide's quick start, and a link to the full guide.
manual = read("site/manual/17-setting-up-the-phone-relay.md")
for phrase in ["git clone --depth 1 --filter=blob:none --sparse https://github.com/fltman/drommer.git drommer-src",
               "git -C drommer-src sparse-checkout set relay", "Settings › Relay", "Test Connection", '{"ok":true}',
               "https://github.com/fltman/drommer/blob/main/relay/README.md", "/drommer/relay-setup"]:
    need(phrase in manual, f"the manual's chapter 17 doesn't have: {phrase}")
    need(phrase in guide or phrase.startswith("https://github.com/fltman/drommer/blob") or phrase == "/drommer/relay-setup", f"the guide doesn't have what the manual says: {phrase}")
for image in re.findall(r"node:\S+@sha256:\w+", manual):
    need(image in guide, f"the manual's image {image} isn't the guide's")
# The install register's entries say what the guide says: where it lives, how to remove it, how to check it
# (compared with the guide's line breaks taken out).
flat = " ".join(guide.split())
for rid in ["relay", "sms-bridge"]:
    m = re.search(r'Requirement\(id: "' + re.escape(rid) + r'".*?modes:', register, re.S)
    need(m is not None, f"the register has no {rid}")
    if not m: continue
    entry = m.group(0)
    for field in ["whereItLives", "remove"]:
        v = re.search(field + r': "([^"]+)"', entry)
        need(v and (v.group(1) in flat or v.group(1)[0].upper() + v.group(1)[1:] in flat), f"{rid}.{field} isn't in the guide word for word")
    c = re.search(r'check: "(.+?)   →   (.+?)"\)', entry)
    need(c is not None, f"{rid} has no check")
    if c:
        cmd = c.group(1).replace('\\"', '"')
        need(cmd in flat, f"{rid}'s check command isn't in the guide: {cmd}")
        need(c.group(2).replace('\\"', '"') in guide, f"{rid}'s check answer isn't in the guide")
# The SMS bridge: the guide's addresses and key are the server's.
need("process.env.SMS_KEY" in server and "SMS_KEY" in guide, "SMS_KEY differs between the server and the guide")
for route in ["/sms/in/", "/sms/next/"]:
    need(route in guide and f"'{route.split('/')[2]}'" in server, f"{route} differs between the server and the guide")
need("smsKey.length < 32" in server, "the SMS key's length rule differs")
need("nothing is installed or deployed for the user\nwithout asking" in guide or "nothing is installed or deployed for the user without asking" in guide.replace("\n", " "), "the guide doesn't say that nothing is installed without asking")

if problems:
    print(f"check-relay: {len(problems)} problem(s)"); [print("  " + p) for p in problems]; sys.exit(1)
print("check-relay: the guide, compose, the lock file and the register agree with the server")
