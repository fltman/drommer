# Drömmer

A native macOS presentation app: build a talk with the slide library and a chat, present it on a stage screen with a presenter view and a phone, and let an AI agent drive it through a small local API.

Drömmer is the fourth app in the Brattoo series, beside Glimmer (images), Flimmer (video) and Jämmer (audio). It is built on Anders Bjarby's web prototype **presenter-2** (`~/Projekt/presenter-2`), the way Glimmer and Flimmer were built on their web versions.

Status (2026-11-26): phases 0–3 and 5–6 are done, each tried in the real app under the series' test rules; phase 4 is built, its no-key round trip passed, and its acceptance test waits for Anders's key; phase 7 (release) is planned and waits for Anders's yes.
- 0–1: the talk model and `.drommer` document, the agent API on 127.0.0.1:9004, presenting with a stage and a presenter window, Continue the Talk after a crash, and importing from presenter-2.
- 2: the Studio, the slide library and ⌘K for every command.
- 3: voice (Apple's on-device speech, and Jämmer for Swedish), live insights and rehearsal.
- 4: the editor chat, the LinkedIn archive, images and translation.
- 5: the phone remote, audience polls and SMS over the person's own relay (presenter-2's protocol, or `relay/` to host your own).
- 6: every entrance, the terminal intro, film captions transcribed by Jämmer, and Edit in Glimmer/Flimmer.
- 2026-11-26: big talks stay quick (250 photos: a save after a small edit in about 0.1 s on another thread, the next pictures decoded ahead, no autosave mid-talk), and the stage stays calm: at most three changes a second, its own entrances under the flashing limit, a film that may flash named before presenting.
- The agent reaches what the window does (a coverage test keeps it so): jobs, the handout as PDF, captions, and the two paid image calls behind `allowPaid` and `allowUnknownPrice`.

Build with `scripts/build.sh`, test with `scripts/test.sh` (both take the series' build lock). The GUI tests' helper tools are built first by `scripts/build-tools.sh`, under the build lock too, so a GUI run compiles nothing; the GUI tests run in a guest copy (`com.brattoo.drommer.debug.guest`) and never delete the app's or the Debug build's own data (`scripts/check-no-app-deletes.py`). Start with `docs/START.md`; the plan is `docs/PLAN.md`.

Third parties: the app uses only Apple's frameworks. Apple's speech models are fetched by macOS when you ask in Settings › Speech. The self-hosted relay in `relay/` uses Node.js and the `ws` package (MIT); see `relay/README.md`.

Free and open source (MIT). English and Swedish.
