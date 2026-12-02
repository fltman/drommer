# Setting up your relay

Drömmer works on its own. Three things need a small server that you run yourself, called a
**relay**: your **phone as a remote**, **audience polls**, and **audience SMS**. Phones can't reach
your Mac directly, not even on the same Wi-Fi, so they meet it at the relay. Everything else
works without one: presenting, the stage, keys and clickers, listening and live insights, and
agents on your Mac.

The relay can't read what passes through it: the phone's packets are encrypted with a key made on
your Mac for each talk. It has no database and keeps nothing on disk.

## Do you need one?

If you only present from your Mac, with its keyboard or a clicker, no. If you want your phone in
your hand as a remote, or the audience to vote or text questions from their phones, yes.

## What you need

- **A server your phones can reach over the internet.** A small rented server (a "VPS", a few
  euros a month at any hosting company) is easiest. A computer at home works too, if your router
  forwards ports 80 and 443 to it.
- **A domain name** for it, such as `relay.yourname.com`, pointing at the server. Your domain's
  provider has a page for that (an "A record" with the server's address).
- **About half an hour**, and either some comfort typing commands on the server, or an agent to do
  it with you.

## The easy way: let an agent do it with you

1. Open **Drömmer › Settings › Relay** and press **Copy Instructions for an Agent**.
2. Paste it to the agent you use (Claude Code, for example), on a computer that can reach your
   server.
3. The agent shows you each step and runs it only after your yes. It never sees the relay's key:
   you paste that into Drömmer yourself, at the end.

![Settings › Relay: what a relay is for and what works without one, the relay's address and server key, Test Connection, How to Set Up a Relay and Copy Instructions for an Agent, and the Audience SMS part below](../screens/settings-relay.webp)

## Doing it yourself

On the server (Linux, with Docker installed from your distribution's packages). These steps were tried from a fresh copy on a Mac without Docker, connecting Drömmer to the relay directly; the Docker and HTTPS parts run the same relay in the same pinned image, and need a real server and domain to try.

1. **Get the relay**, only its folder from Drömmer's source:

   ```sh
   git clone --depth 1 --filter=blob:none --sparse https://github.com/fltman/drommer.git drommer-src
   git -C drommer-src sparse-checkout set relay
   cp -R drommer-src/relay ~/drommer-relay && cd ~/drommer-relay
   ```

2. **Install its one part** (a library called `ws`), exactly the version it was made with:

   ```sh
   docker run --rm -v "$PWD":/relay -w /relay node:26.13.1-trixie-slim@sha256:e6bedef217677b276c591795e169840edd9096dbf13f29df8ef8d1856b8820bc npm ci --omit=dev
   ```

   You should see `added 1 package`.

3. **Make its key and name its domain.** This makes a long random key and keeps it in a file only
   you can read:

   ```sh
   ( umask 077
     echo "RELAY_SECRET=$(openssl rand -hex 32)" > .env
     chmod 600 .env )
   echo "RELAY_DOMAIN=relay.yourname.com" >> .env
   ```

4. **Start it:** `docker compose up -d`. It starts the relay and Caddy, which gets the HTTPS
   certificate for your domain by itself.

5. **Check it**, from any computer: open `https://relay.yourname.com/health` in a browser. It
   should say `{"ok":true}`.

## Connect Drömmer

1. In **Drömmer › Settings › Relay**, enter `https://relay.yourname.com` (no path after it).
2. Show the key on the server with `grep RELAY_SECRET .env | cut -d= -f2`, copy it from there, and
   paste it into **Relay server key**, then **Save Key**. Drömmer keeps it in your Keychain.
3. Press **Test Connection**. What it can say:

| It says | What to do |
|---|---|
| The relay answers and takes this Mac's key | Nothing: your phone, polls and SMS can use it. |
| The relay answers. Paste its server key above | Paste the key and save it. |
| Nothing answered at that address | Check the address, that the relay is running (`docker compose ps`), and your Mac's network. |
| Something answered, but not as Drömmer's relay does | The address points at something else: use https:// and the relay's own domain, no path. |
| The relay answers but refused this key | Paste the key from the server's `.env` again. |

Then, while presenting, **Play › Connect Phone…** shows the code to scan.

## Audience SMS (optional)

The same relay can pass on text messages from the audience. You need a phone number at an SMS
service that forwards incoming texts to a web address (46elks does; it costs money). The steps,
with a second key and the addresses to enter, are in the full guide below, under "Audience SMS".

## Updating and removing

When you update Drömmer, update the relay too: get the folder again (step 1), copy it over the old
one keeping `.env`, run step 2 again, and `docker compose up -d`. To remove it:
`docker compose down -v` in its folder, then delete the folder. Nothing else was installed.

## The full guide

The complete guide, with every version and checksum, a Mac without Docker, the SMS bridge, and
what the relay holds back against floods, is
[relay/README.md in Drömmer's source](https://github.com/fltman/drommer/blob/main/relay/README.md).
Your agent can also read it from Drömmer itself: `http://127.0.0.1:9004/drommer/relay-setup` while
Drömmer runs. See also [Your own relay](16-relay.md).
