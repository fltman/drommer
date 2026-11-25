# Your own relay

The phone remote and audience polls go through a relay that you run yourself; Drömmer has no
servers. The relay is small: one program with one dependency, no database, no accounts, nothing
kept on disk. It forwards the Mac's and the phones' packets, encrypted with a key it never sees,
and the polls' questions, answers and counts.

## What you need

- A computer your phones can reach over the internet: a VPS, or a computer at home with ports
  80 and 443 forwarded to it.
- A domain name pointing at it, for HTTPS.
- Node.js 26.13.1 and Caddy 2.11.9 (or Docker with the images the guide names), each checked
  against its published sum or digest.

## Setting it up

The relay and its guide are in Drömmer's source, in `relay/`. The guide (`relay/README.md`)
walks through Linux or a VPS with Docker compose, or a Mac with launchd, with a check after every
step. Your own agent can follow it with you: it runs nothing without your yes, never prints the
relay's key, and never opens the relay's own port to the outside.

When it runs, enter its address (`https://…`, no path) and its key in **Settings › Phone**.
`https://<your relay>/health` answers `{"ok":true}` when it is up.

## Safety

- The key that encrypts the phone's packets is made on your Mac for each talk and travels only
  in the link you scan; the relay can't read what passes.
- The relay's server key (in Settings › Phone) only lets your Drömmer open rooms. Keep it
  secret; Drömmer keeps it in your Keychain.
- A phone room takes at most four phones and ends when the talk ends, a minute after your Mac
  goes offline, or after six hours. A poll room takes at most 500 voters.
