# Drömmer

A native macOS presentation app: build a talk with the slide library and a chat, present it on a stage screen with a presenter view and a phone, and let an AI agent drive it through a small local API.

Drömmer is the fourth app in the Brattoo series, beside Glimmer (images), Flimmer (video) and Jämmer (audio). It is built on Anders Bjarby's web prototype **presenter-2** (`~/Projekt/presenter-2`), the way Glimmer and Flimmer were built on their web versions.

Status (2026-11-25): phases 0–5 are built, and phase 6 is mostly built. Each phase has been tried in the real app under the series' test rules.
- 0–1: the talk model and `.drommer` document, the agent API on 127.0.0.1:9004, presenting with a stage and a presenter window, Continue the Talk after a crash, and importing from presenter-2.
- 2: the Studio and the slide library.
- 3: voice (Apple's on-device speech, and Jämmer for Swedish), live insights and rehearsal.
- 4: the editor chat, the LinkedIn archive, images and translation.
- 5: the phone remote, audience polls and SMS over the person's own relay (presenter-2's protocol).
- 6: every entrance, the terminal intro, film captions, and Edit in Glimmer/Flimmer.
Still to do: film transcription (it waits for a route in Jämmer) and release (phase 7). Build with `scripts/build.sh`, test with `scripts/test.sh`. Start with `docs/START.md`; the plan is `docs/PLAN.md`.

Free and open source (MIT). English and Swedish.
