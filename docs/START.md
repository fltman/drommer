# Drömmer: where to start

Set up by the coordinator (the-apps) on 2026-11-25, on Anders's word: "vi tar drömmer, sätter du upp en projektmapp, den ska baseras på min presenter-2".

## Identity

| | |
|---|---|
| Name | Drömmer (`app.name` in the API: `Drommer`) |
| Slug | `drommer` |
| Bundle id | `com.brattoo.drommer` (Debug `com.brattoo.drommer.debug`, guest `com.brattoo.drommer.debug.guest`) |
| Team | Brattoo AB (V783A2L763) |
| Agent API | `127.0.0.1:9004`, fallback 9401–9419, header `X-Drommer-Agent: 1` |
| Site | `drommer.brattoo.com` (not created yet) |
| Accent colour | night blue #5b8cff (Anders 2026-11-25); icon in `design/icon/` |
| Licence | MIT, free |
| Languages | English and Swedish from the start |

## What it is built on

**presenter-2** (`~/Projekt/presenter-2`, `github.com/fltman/presenter-2`, last commit `1eb056c`, 2026-11-16): a Vite + React + TypeScript web app with an Express/WebSocket server. Read, never change it:

- `VISION.md`: the idea (a presentation that follows the speaker's thought), the four work surfaces (Studio, the audience's stage, the presenter view, the phone), voice that follows the reasoning, rehearsal, and the decisions from trying it.
- `README.md`: what is built and how it is verified: two separate work surfaces, building with the chat, media/QR/LinkedIn, sharing with the audience (polls, SMS, relay), settings and generation, rehearsal, the imported talks (242 slides from ten earlier presentations), voice-requested library slides, the terminal intro, transitions, film captions, live agents, backgrounds, credits.
- `src/` (the stage, editor, slide tree, transitions, particle and glitch effects, polls, captions, phone remote) and `server/` (session bus, slide pool, library, editor chat and AI, insights, audience relay, SMS gateway, LinkedIn archive).
- `IMPROVEMENTS.md`, `EDITOR_AUDIT.md`, `AUDIENCE_POLLS.md`, `AUDIENCE_SMS.md`, `MOBILE_RELAY.md`.

Never read or copy `.env`, `.local/` or anything with keys or personal data. The imported talks and the LinkedIn archive are Anders's own material: they are read where they are, not copied into this repo.

## The series' rules

Read these in `~/Projekt/the-apps` before planning:

- `SIBLINGS.md`: how the apps find and call each other, guests, languages, states, unknown price, paid actions always ask (with the text exemption), installation register, comfort list, voice profiles.
- `PROVIDERS.md`: AI services, keys in the keychain, user's own keys.
- `COMFORT.md`: the comfort patterns found in the other three apps. Build them in from the start.
- `FILMS.md`: how product films are made.
- `site/CONTRACT.md`: the site's `app.json`.

Standing rules from Anders that apply here too: build first, then one gathered test round per block; no push, release, publication or deploy without his yes; anything that downloads, signs, notarizes or touches keys needs his yes in this session's window; questions to him one at a time; GUI work only under the series' GUI lock and after `user-idle.sh --atleast 90`; screenshots only of the app's own windows; sample material fictional or his own approved material.

## First task for the session that takes this on

1. Read presenter-2 (read-only) and the series' rules.
2. Write `docs/PLAN.md`: the architecture (SwiftUI, macOS 27, like the siblings), what from presenter-2 becomes native and what stays a server (audience relay and SMS need something reachable from phones), the agent API and its operation register from the start, the phases, and the open questions.
3. Send the plan to the coordinator (the-apps) before building anything.
4. Ask Anders, one question at a time, what must be decided: accent colour and icon, which surface comes first, whether the audience features (phone relay, SMS, polls) are in the first version, and how it relates to presenter-2 going forward.
