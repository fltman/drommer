# Setting up a Drömmer relay

Drömmer runs on its own. Two features need a small server that you run yourself: your **phone as
a remote** and **audience polls**; a third, **audience SMS**, can use the same server. This relay
is that server. The Mac and the phones connect out to it, and it forwards packets it can't read:
they are encrypted with AES-GCM, and the key is made on the Mac for each talk and only travels in
the fragment of the link the phone scans (the part after `#`, which a browser never sends to a
server). Polls carry only the question, the answers and the counts. The relay has no database, no
accounts and keeps nothing on disk; a room ends when the talk ends, a minute after the Mac goes
offline, or after six hours.

This guide sets one up, with a check after every step and the answer to expect. An agent shows the
user each step and runs it only after the user's yes: nothing is installed or deployed for the user
without asking.

## First: do you need a relay?

Ask the user: **"Do you want to use your phone as a remote, or let the audience vote, during
your talks?"**

- **No:** say "Drömmer works without a relay. Nothing to install." and stop here.
- **Yes:** go on. They need a computer that their phones can reach over the internet (a VPS, or
  a computer at home with ports 80 and 443 forwarded), and a domain name for it.

## Rules for an agent

1. Run no command without the user's yes for each step that changes the machine.
2. No `curl … | sh`, and `sudo` only where the step says why.
3. Never open the database port to the outside.
4. Never print secrets.
5. Ask before anything that costs money, for example a VPS or a domain.

The relay has no database; in its place: never open the relay's own port (4320) to the outside,
only HTTPS through Caddy. A check (a command that only reads) may be run when the user has said
yes to its step. Every download in this guide is named with its source and its sum or digest:
show them to the user before anything is fetched, and compare the sum after.

## Quick start

The whole setup in order, for a Linux server with Docker; each step is explained below, and a Mac
without Docker is in [A Mac](#a-mac). Run each step only after the user's yes.

1. **What the user needs:** a server their phones can reach over the internet, with ports 80 and
   443 open to it, and a domain name whose A (and AAAA) record points at it. On the server:
   `git`, `openssl`, Docker Engine and Docker Compose v2.24.0 or later.
2. **Get relay/** from Drömmer's source, only that folder:

   ```sh
   git clone --depth 1 --filter=blob:none --sparse https://github.com/fltman/drommer.git drommer-src
   git -C drommer-src sparse-checkout set relay
   cp -R drommer-src/relay ~/drommer-relay && cd ~/drommer-relay
   ```

   Check: `ls` → `Caddyfile`, `README.md`, `compose.yml`, `package-lock.json`, `package.json`,
   `public`, `server.mjs`, `test`. When the user's Drömmer version has a tag (`v` and the version
   in Drömmer › About Drömmer), clone it with `--branch v<version>`.
3. **Its one dependency**, with the official Node image, checked against the lock file:
   `docker run --rm -v "$PWD":/relay -w /relay node:26.13.1-trixie-slim@sha256:e6bedef217677b276c591795e169840edd9096dbf13f29df8ef8d1856b8820bc npm ci --omit=dev`
   → `added 1 package`.
4. **The secret and the domain**, as in [The secret](#the-secret): `.env` with `RELAY_SECRET` and
   `RELAY_DOMAIN`, mode 600, never printed.
5. **Start:** `docker compose up -d`, then `docker compose ps` → `relay` and `caddy` running.
   Caddy gets the domain's certificate from Let's Encrypt.
6. **Check**, from another computer: `curl -sS https://<your relay>/health` → `{"ok":true}`.
7. **Connect Drömmer:** the user opens **Drömmer › Settings › Relay**, enters
   `https://<your relay>`, pastes the key from the server's own screen
   (`grep RELAY_SECRET .env | cut -d= -f2`), and presses **Test Connection**. Expect: "The relay
   answers and takes this Mac's key". Drömmer takes the address and the key only there, typed by
   the user: the API can't set them, so an agent can't point the user's phones at a relay, and the
   key never passes through the agent. `GET /api/v1/requirements` says whether a relay is set up.
8. **Audience SMS (optional):** see [Audience SMS](#audience-sms-optional).

## What this installs

The same entries as Drömmer's install register (`GET /api/v1/requirements`):

- **relay**, your own phone relay. Where it lives: on your server, in the folder you copied relay/ to.
  Remove: stop it and delete the folder. Check: `curl -sS https://<your relay>/health` → `{"ok":true}`.
- **sms-bridge**, optional: the relay's SMS bridge and an SMS provider account. Where it lives: in the
  same relay, turned on by SMS_KEY in its .env; the number lives at your SMS provider. Remove: take
  SMS_KEY out of .env, restart the relay, and remove the webhook at your SMS provider. Check:
  `curl -s -o /dev/null -w '%{http_code}' https://<your relay>/sms/next/<SMS_KEY>` → `200`.

Ports: 80 and 443 open to the server (Caddy, with a Let's Encrypt certificate for your domain);
the relay's own port 4320 is never opened to the outside. TLS is Caddy's; the relay itself speaks
plain HTTP on 127.0.0.1 or the compose network only.

## Fixed versions

- **Node.js 26.13.1** (LTS). On a Mac `node-v26.13.1-darwin-arm64.tar.xz`, sha256
  `af6202f5370a3a5209e85dc543758dfd9f44c8726626a236730cd603a67a8559`. In a container the official
  image `node:26.13.1-trixie-slim@sha256:e6bedef217677b276c591795e169840edd9096dbf13f29df8ef8d1856b8820bc`.
- **Caddy 2.11.9**: `caddy:2.11.9-alpine@sha256:003a97808e781aa9f7e75cc2f43d34d461099031faf5e20faefb9f61126836f0`,
  or on a Mac `caddy_2.11.9_mac_arm64.tar.gz`, SHA-512
  `166a8fdd183dc597ebe3a12d71e2e8eb313ab673ae8d3e286cb92bb0078d04233c23347543f7d7e8285b44136416e6718b0d106afe973de8ede4d81b6809c6bb`
  (Caddy publishes SHA-512, not sha256).
- **ws 8.23.1**, the relay's only dependency, pinned with its integrity in `package-lock.json`
  (`npm ci` refuses anything else). MIT.

These are the versions the series' Flimmer server guide uses and checks. The relay itself has
been tried with Node 25.9 (with the same ws), and needs Node 22 or later.

## The secret

The relay needs one secret, `RELAY_SECRET`: the server key that Drömmer gives when it connects
(phones never see it). It is made on the server with `openssl rand`, written to `.env` in the
relay's folder with mode 600, and never printed, not even in a check. In the relay's folder:

```sh
( umask 077
  echo "RELAY_SECRET=$(openssl rand -hex 32)" > .env
  chmod 600 .env )
echo "RELAY_DOMAIN=relay.example.com" >> .env
```

Check: `stat -c %a .env` (Linux) or `stat -f %Lp .env` (Mac) → `600`; `cut -d= -f1 .env` →
`RELAY_SECRET` and `RELAY_DOMAIN`, one a line. Never `cat .env`.

The user copies the key into **Drömmer › Settings › Relay** themselves, from the server's own
terminal, so it never passes through the agent: `grep RELAY_SECRET .env | cut -d= -f2 | pbcopy`
on a Mac, or read it on the server's screen. Drömmer keeps it in the Keychain.

## Linux or a VPS: with compose

### 1. The tools

```sh
docker version --format '{{.Server.Version}}'
docker compose version
openssl version
```

Expect: a Docker Engine version; `Docker Compose version v2.24.0` or later; any openssl.
Docker Engine comes from the distribution's or Docker's signed package repository, never from a
script off the web: `sudo apt install docker.io docker-compose-v2` on Ubuntu (sudo: it installs
system packages).

### 2. The relay's code

Copy `relay/` from Drömmer's source at the same version as the user's Drömmer (the version is
in Drömmer › About Drömmer) to the server, for example to `~/drommer-relay`. Then, in it,
install its one dependency with the official Node image, checked against the lock file:

```sh
docker run --rm -v "$PWD":/relay -w /relay node:26.13.1-trixie-slim@sha256:e6bedef217677b276c591795e169840edd9096dbf13f29df8ef8d1856b8820bc npm ci --omit=dev
```

Expect: `added 1 package`. Check: `ls node_modules` → `ws` only.

### 3. The secret and the domain

As in [The secret](#the-secret), with the user's own domain in `RELAY_DOMAIN`. The domain's A
(and AAAA) record points at the server; ports 80 and 443 are open to it, nothing else.

### 4. Start

```sh
docker compose up -d
docker compose ps
```

Expect: `relay` and `caddy` running. The relay has no published port; only Caddy reaches it.
Caddy gets a certificate from Let's Encrypt for the domain (it needs port 80 for that).

Check, from another computer: `curl -sS https://relay.example.com/health` → `{"ok":true}`.

## A Mac

### 1. Node.js

From nodejs.org, checked with its sha256:

```sh
mkdir -p ~/drommer-relay-tools && cd ~/drommer-relay-tools
curl -fLO https://nodejs.org/dist/v26.13.1/node-v26.13.1-darwin-arm64.tar.xz
shasum -a 256 node-v26.13.1-darwin-arm64.tar.xz
```

Expect `af6202f5370a3a5209e85dc543758dfd9f44c8726626a236730cd603a67a8559`. Anything else: stop,
and delete the file. Then `tar -xJf node-v26.13.1-darwin-arm64.tar.xz` and
`./node-v26.13.1-darwin-arm64/bin/node --version` → `v26.13.1`. Never remove a quarantine flag
and never turn Gatekeeper off: fetched with curl the file has no such flag, and the sum is its
check.

### 2. The relay's code and the secret

Copy `relay/` to `~/drommer-relay`, then in it:
`PATH=~/drommer-relay-tools/node-v26.13.1-darwin-arm64/bin:$PATH npm ci --omit=dev` → `added 1
package`. Make `.env` as in [The secret](#the-secret).

### 3. Start, with launchd

`~/Library/LaunchAgents/local.drommer.relay.plist` with `ProgramArguments`
`/Users/me/drommer-relay-tools/node-v26.13.1-darwin-arm64/bin/node`, `--env-file=.env`,
`server.mjs`, `WorkingDirectory` `/Users/me/drommer-relay`, `RunAtLoad` and `KeepAlive` true.
Then `launchctl load ~/Library/LaunchAgents/local.drommer.relay.plist`. It listens on
127.0.0.1:4320 only. Check: `curl -sS http://127.0.0.1:4320/health` → `{"ok":true}`.

### 4. Caddy

From Caddy's own releases, checked with its SHA-512:

```sh
cd ~/drommer-relay-tools
curl -fLO https://github.com/caddyserver/caddy/releases/download/v2.11.9/caddy_2.11.9_mac_arm64.tar.gz
curl -fLO https://github.com/caddyserver/caddy/releases/download/v2.11.9/caddy_2.11.9_checksums.txt
shasum -a 512 caddy_2.11.9_mac_arm64.tar.gz
grep ' caddy_2.11.9_mac_arm64.tar.gz$' caddy_2.11.9_checksums.txt
```

Expect, both times: `166a8fdd183dc597ebe3a12d71e2e8eb313ab673ae8d3e286cb92bb0078d04233c23347543f7d7e8285b44136416e6718b0d106afe973de8ede4d81b6809c6bb`.
Anything else: stop, and delete the files. Then `mkdir caddy && tar -xzf
caddy_2.11.9_mac_arm64.tar.gz -C caddy && ./caddy/caddy version` → `v2.11.9` ….

Run it with launchd too: `~/Library/LaunchAgents/local.drommer.caddy.plist`, with
`ProgramArguments` `/Users/me/drommer-relay-tools/caddy/caddy`, `run`, `--config`,
`/Users/me/drommer-relay/Caddyfile`, `--adapter`, `caddyfile`, and `EnvironmentVariables`
`RELAY_DOMAIN` (the domain) and `RELAY_UPSTREAM` `127.0.0.1:4320`. The `Caddyfile` sets
`skip_install_trust`: Caddy never puts its own authority into the Mac's keychain. A real domain
needs its A record pointing at the Mac and ports 80 and 443 forwarded to it by the user's
router. Check, from another computer: `curl -sS https://relay.example.com/health` →
`{"ok":true}`.

## Audience SMS (optional)

Ask the user: **"Do you want the audience to send questions by SMS during your talks?"** If not,
skip this section. If so, they need a phone number at an SMS provider that can forward each
incoming text to a web address (46elks does; it costs money: ask before they sign up).

1. In the relay's folder, add a second key to `.env`, never printed:
   `( umask 077; echo "SMS_KEY=$(openssl rand -hex 32)" >> .env )`, then restart the relay
   (`docker compose up -d`, or the `launchctl kickstart` below). Check: `cut -d= -f1 .env` →
   `RELAY_SECRET`, `RELAY_DOMAIN`, `SMS_KEY`.
2. At the SMS provider, the user sets the number's incoming-SMS address themselves. If the provider
   takes a user name and password in the address, use
   `https://sms:<SMS_KEY>@relay.example.com/sms/in`: it is sent as a Basic `Authorization` header,
   which Caddy never logs, so the key stays out of every log. Otherwise
   `https://relay.example.com/sms/in/<SMS_KEY>`. The relay takes the `message` field of a form post,
   as 46elks sends it, or of JSON.
3. In **Drömmer › Settings › Relay**, under Audience SMS, **SMS bridge address**, the user enters
   `https://relay.example.com/sms/next/<SMS_KEY>` themselves. Drömmer keeps it in the Keychain.

The relay keeps only each message's text, never the sender's number, in memory only: at most 200,
each for an hour, handed out once; invisible direction marks are stripped from the text. A wrong key
answers 404. Caddy keeps no access log by default; don't add one. With the key in the path, one
place still sees it: when the relay is down, Caddy's error line for that request carries the
address (compose keeps at most 10 MB of logs and rotates them). Check:
`curl -s -o /dev/null -w '%{http_code}' https://relay.example.com/sms/next/<SMS_KEY>` → `200`
(run on the server, so the key stays there).

## What it holds back

- **Floods.** Each address may hold 60 connections (10 not yet past their first message, which
  must come within 2 seconds), 5000 in all; the Mac never counts against these, so a flood
  can't lock it out. Phones and voters may send at most 16 KB per message, a few per second.
- **Guessed poll codes.** After 20 wrong codes from one address in ten minutes, that address can't
  join for the rest of the ten minutes; and at most 90 joins per minute per address. The limits
  are generous because a venue's Wi-Fi puts a whole audience behind one address.
- **What it can't stop.** Polls are anonymous: someone with the code and many addresses can still
  vote many times. Use polls for a show of hands, not for a decision.
- **Replays.** Each phone page counts its commands, and Drömmer refuses a count it has seen, so
  a packet kept and sent again does nothing. The relay serves the phone page itself, so run your
  own relay: whoever runs it is trusted with that page.

## Connect Drömmer

In **Drömmer › Settings › Relay**, the user enters `https://relay.example.com` (https, no path)
and pastes the key. While presenting, **Play › Connect Phone…** shows a QR code; the window says
when a phone is connected. Without a working relay Drömmer says so and the talk goes on.

## Updating and removing

Update with the user's Drömmer: copy the new `relay/` over the old (keep `.env`), `npm ci
--omit=dev` again, and restart (`docker compose up -d`, or `launchctl kickstart -k
gui/$(id -u)/local.drommer.relay`). Remove: `docker compose down -v` (or unload both launch
agents and delete their plists), then delete the folders. Nothing else was installed. Remove the SMS
bridge alone: take `SMS_KEY` out of `.env`, restart, and remove the webhook at the SMS provider.
