# Drömmer: architecture and phase plan

Status: **approved as the basis, 2026-11-25** (the coordinator the same day; Anders's answers in §0 and §6). Phase 0 is next.
Sources: presenter-2 at `1eb056c`, read only (VISION, README, IMPROVEMENTS, EDITOR_AUDIT, AUDIENCE_POLLS, AUDIENCE_SMS, MOBILE_RELAY, `shared/`, `server/session.ts`, `server/relay-server.ts`, `server/phone-relay.ts`, `server/editor-chat.ts`, `server/audio-turns.ts`, `server/linkedin.ts`), the series rules in `the-apps` (SIBLINGS, PROVIDERS, COMFORT, FILMS, site/CONTRACT), and the plans of Glimmer and Jämmer for form. `.env` and `.local/` in presenter-2 were not opened. References to the web code are written `p2/<path>`.

## 0. Decisions already made (START.md)

| | |
|---|---|
| Name | Drömmer (`Drommer` in API and identifiers; "Drömmer" only in `CFBundleDisplayName` and text) |
| Bundle id | `com.brattoo.drommer`, Debug `.debug`, guest `.debug.guest` |
| Team | Brattoo AB (V783A2L763) |
| Agent API | `127.0.0.1:9004`, fallback 9401–9419, header `X-Drommer-Agent: 1` |
| Platform | macOS 27, Apple silicon, Swift 6, Xcode 27, XcodeGen, like the siblings |
| Licence | MIT, free; AI with the user's own keys |
| Languages | English and Swedish from the start, string catalogs |
| Accent | night blue **#5b8cff** (Anders 2026-11-25); also the site's `--accent` and the breathing glow |
| Icon | a presentation screen on a tripod, neon, no moon (Anders chose variant A, 2026-11-25): `design/icon/`, and `the-apps/icons/drommer` (2469543). Generated with the series' `neon.py` and masked with `mask.sh` |
| First surface | **Presenting** (Anders 2026-11-25) |
| Phone, polls, SMS | in the first version, in **phase 5** as planned (Anders 2026-11-25) |
| presenter-2 | **Drömmer replaces it** (Anders 2026-11-25): presenter-2 is frozen at `1eb056c` as the reference and is used until Drömmer holds a real talk; nothing more is built in it |

## 1. What presenter-2 is, and what is *not* copied

presenter-2 is about 9k lines: a React stage, editor and phone page, and an Express/WebSocket server that owns the session. Most of its complexity exists because a browser is the host:

| presenter-2 does | Drömmer does instead |
|---|---|
| A local Node server owns the session; presenter view, stage and phone are browser tabs that talk to it over WebSocket, with role tokens so the stage never sees private data. | One process. The session is a `@MainActor` value with a pure reducer (port of `p2/server/session.ts`); the presenter window and the stage window observe it directly. The public projection (`publicState`) stays as a type, so the stage *cannot* be handed private fields, and the phone gets its own projection (`RemoteSnapshot`). |
| The stage is a browser window the user drags to the projector and clicks **Start** in, for fullscreen and for permission to play sound. | The app picks the display (`NSScreen`), opens the stage borderless fullscreen there, and plays video with sound without a click. A "Show stage on" menu lists the screens; the presenter window stays on the laptop. |
| Live state is in server memory; a restart loses position, poll results and insights (IMPROVEMENTS §1). | A **session journal** from the first phase: frozen version of the talk, step, timer, published insight, poll tallies. After a crash or restart: **Continue the Talk** or **Start Over**; old phone and voice commands stay invalid (new epoch). |
| Effects in CSS, WebGL and html-to-image capture (particle swirl, prism, glitch, scanlines). | Core Animation for morph and glides, Metal for the particle swirl (the slide is rendered to a texture directly, no DOM capture), SwiftUI shader effects for glitch, scanlines, prism and dream light. Reduce Motion respected everywhere. |
| Steps are a flat list with `parentId` reconstructed from legacy names (`p2/shared/editor.ts:editorSteps`). | Slide and subslide are separate types with stable UUIDs from the start (EDITOR_AUDIT "data model" points 1–4). |
| Library slide and its use in a talk share data unless copied. | A library slide is placed into a talk as a **local copy with a link to its origin**; editing the copy never changes the library or another talk. |
| Source text, notes and audience text mixed in `notes` for imported slides. | Separate fields: source text, speaker notes, audience question, cue, media description, source URL. |
| Keys in `.env`, sent from the Node server. | Keys in the Keychain per PROVIDERS rule 1, sent only with each call. |
| Editor chat tools are a hand-written list (`p2/server/editor-chat.ts:25`). | The chat's tools are generated from the **operation register**, the same one that drives menus, ⌘K, App Intents and the agent API. |

Kept as they are, because they were decided in trying it (VISION "Beslut från provningen", EDITOR_AUDIT "Beslut som fortsätter gälla"): the stage shows only media, QR, optional title and big live insights; no automatic reading aloud of slides; only **manual** and **assisted** navigation (AI never moves without confirmation, except an explicit spoken request for a library slide); insights are 3–10 words with verbatim support from the last utterance; private support never reaches the stage; one video player and one audio source on the stage.

## 2. Architecture

```
┌──────────────────────────── Drömmer.app (SwiftUI + AppKit) ─────────────────────────────┐
│  Studio window (DocumentGroup)   Presenter window   Stage window (chosen screen)        │
│  slide tree · canvas · chat      now/next · notes   media · QR · title · insight        │
│  inspector · library             timer · support    transitions · backgrounds           │
└──────┬───────────────────────────────┬──────────────────────────┬────────────────────────┘
       │                               │                          │
┌──────▼───────┐  ┌────────────────────▼─────┐  ┌─────────────────▼──────┐  ┌──────────────┐
│ DrommerCore  │  │ DrommerSession           │  │ DrommerStage           │  │ DrommerAgent │
│ talk model,  │◀─│ state + reducer, epochs, │─▶│ scene graph, morph,    │  │ register,    │
│ library,     │  │ command ids, projections,│  │ Metal particles,       │  │ HTTP server, │
│ edits, undo, │  │ journal, timer           │  │ shaders, AVPlayer,     │  │ guide, jobs, │
│ .drommer,    │  └──────┬──────────┬────────┘  │ WKWebView slides       │  │ requirements │
│ p2 importer  │         │          │           └────────────────────────┘  └──────────────┘
└──────────────┘  ┌──────▼──────┐ ┌─▼─────────────────┐  ┌──────────────────────────────┐
                  │ DrommerVoice│ │ DrommerRemote     │  │ DrommerAI                    │
                  │ mic, turns, │ │ relay host (WSS,  │  │ provider register, insight/  │
                  │ local + cloud│ │ AES-GCM), polls,  │  │ coach/analysis, editor chat, │
                  │ transcription│ │ SMS bridge        │  │ image, describe, translate   │
                  └─────────────┘ └───────────────────┘  └──────────────────────────────┘
```

### 2.1 Project layout

```
drommer-native/
  project.yml                  XcodeGen; .xcodeproj is generated, not committed
  App/                         SwiftUI scenes, windows, menus, settings
  Packages/DrommerKit/
    Sources/DrommerCore/       model, edits, undo, .drommer format, presenter-2 importer (pure Swift)
    Sources/DrommerSession/    session reducer, projections, journal
    Sources/DrommerStage/      stage rendering, transitions, effects
    Sources/DrommerVoice/      microphone, turn detection, transcription engines
    Sources/DrommerRemote/     relay host, audience polls, SMS bridge client
    Sources/DrommerAI/         providers, prompts, chat loop
    Sources/DrommerAgent/      operation register, AgentServer, guide, jobs, requirements
    Tests/                     Swift Testing per target
  relay/                       the phone relay as a user-hosted service (see 2.7)
  site/                        site content per site/CONTRACT.md
  scripts/                     test.sh, guest-copy.sh, guest-clean.sh, test-app.sh, window-shot
  docs/
```

### 2.2 The talk model (`DrommerCore`)

- **Talk** (`Presentation`): id, title, subtitle, speaker, duration, audience, brief, customer context, language, spoken language, insight language, transcription context, appearance (background, default transition), terminal intro, intro film, ordered **slides**.
- **Slide**: stable id, optional `origin` (library slide id + revision it was copied from), enabled, title, accent, show title, kind (`none`, `image`, `video`, `web`, `link`, `terminal`, `poll`, later `scanner` (the laser scan) and `agentdemo`), media, QR (url + corner), fullscreen media, background film, blurred video backdrop, autoplay and start label, captions, transition override, private fields (notes, source text, source URL, media description, summary, points, question, cue, keywords), translations per language, ordered **subslides** (same shape, no children).
- **Scene objects**: VISION wants objects that keep their identity between steps. The model has named objects per step (title, media, QR, diagram nodes, insight) with stable ids, so the morph can match them. Imported flat images stay one object.
- **Media** are references (security-scoped bookmark + relative path + content hash), optionally collected into the package (File › Collect Media, as in Jämmer).
- **Library**: the slide pool, in the app's container, the same model, with Export Library, Import Library and Move Library… to a chosen folder (security-scoped bookmark). A talk is a `.drommer` document saved wherever the user wants. Saving a slide to the library and placing one into a talk are explicit operations.
- **Edits are value changes.** Undo is the previous value, each edit one named step ("Undo Move Slide"); API and chat edits are separate steps (`UndoManager.separateStep`, SIBLINGS §2); a chat build is one step.
- **Versions**: macOS document versions plus the talk's own history of the last 20 saved revisions, including the one before each chat build (as presenter-2).

### 2.3 Session (`DrommerSession`)

A port of `p2/server/session.ts` as a pure reducer: `state`, `epoch`, `version`, step, held, blackout, timer, suggestion, insight, coach/question/answer, detour (library slide by voice), poll view, glitch, video start/pause. Commands carry ids; duplicates are ignored; results from an older epoch are dropped. The existing unit tests (`p2/tests/session.test.ts`, `presentation.test.ts`, `slide-order.test.ts`) are re-expressed as Swift tests, case by case.

- **Presenting** freezes the saved version of the talk; editing in the Studio never surprises the stage.
- **Journal**: written on every change of step, insight or poll tally, to the app's container, so a crash costs at most the change in flight.
- **Projections**: `StageState` (no notes, transcripts or support) for the stage window, `RemoteSnapshot` for the phone, full state for the presenter window and the agent API.

### 2.4 Stage (`DrommerStage`)

- A SwiftUI scene graph per step, rendered at 1920×1080 logical and scaled to the screen.
- Transitions from `p2/shared/transitions.ts`: Automatic, Morph, Particle Swirl, Dream Light (`dissolve`, also the quiet fade used around the terminal intro, web pages and QR), Glide, Portal, Prism, Cinematic, with the automatic choreography of `resolveTransition` and a per-slide override; Calm Motion and Reduce Motion turn them off.
- Backgrounds from `p2/shared/backgrounds.ts` (Mist, Aurora, Depth, Dusk, Graphite, Black) as shaders, frozen on Freeze, paused on blackout.
- Video: one `AVPlayer`, a still of the outgoing film during the fade, captions as an overlay track, the "film waits for Next" rule.
- Web slides: `WKWebView`, with the careful transitions presenter-2 uses for them.
- Terminal intro: green retro text, scanlines, cursor, a quiet synthetic key sound, Thinking…, auto-continue.
- Easter egg (glitch, red eye, droid sound): the droid sound is Anders's material and is never read from presenter-2's `.local/` at runtime and never put in the app or the repo unless he approves it for publication. Until then the effect runs with a synthetic sound or none.

### 2.5 Voice (`DrommerVoice`)

- **Measured 2026-11-25 (asked of the system):** SpeechTranscriber supports 45 languages on macOS 27 but not Swedish; DictationTranscriber supports sv_SE (its model not installed here). Order approved by the coordinator: Apple (SpeechTranscriber, then DictationTranscriber) → Jämmer via `POST /api/v1/transcribe` (KB-Whisper or Pianissimo, both local; sketch approved, Jämmer builds it; 403 `sibling_transcription_off` falls through) → a built-in whisper.cpp + KB-Whisper if needed → the cloud last. Latency per turn is measured next to WER.
- **Local by default** (PROVIDERS rule 7): Apple's on-device speech transcription (SpeechAnalyzer) where it supports the talk's language. Free, nothing leaves the Mac, no paid question. How well it handles Swedish on macOS 27 is measured early in phase 3. If it is not good enough, Jämmer's local engines (KB-Whisper, Pianissimo) are tried through the sibling route before any cloud service. The cloud is never the Swedish default by itself; Anders decides the default after the measurement (coordinator 2026-11-25).
- **Cloud alternatives** from PROVIDERS: OpenAI realtime transcription (as presenter-2, with its turn detector `p2/server/audio-turns.ts` ported), ElevenLabs Scribe. Transcription always asks before starting (SIBLINGS "Betalt kräver alltid en fråga").
- **Rehearsal** with recorded or simulated speech, clearly marked (VISION P0), and the limited local rehearsal engine (`demoAnalysis`) for runs with no AI.
- The agent API can never start the microphone (SIBLINGS §5: a sibling may never start recording).

### 2.6 AI (`DrommerAI`)

- Provider register as in the siblings (PROVIDERS): OpenRouter first, then the others for text; image providers for "Generate Image"; one list drives key fields, model lists, missing-key messages, the API's key status and the manual.
- **Live analysis** (insight, coach, answer suggestion, advance suggestion, library slide request) with the prompts and filters of `p2/server/insights.ts` and `slide-request.ts`, and their tests ported with invented utterances. Text calls fall under the **text exemption** (notice on first use, per-service checkbox).
- **Editor chat**: real tool calling over the operation register, the same atomic "apply edits" contract (all or nothing), quoted source material marked as data, a 60-message history per talk, Stop that stops only the chat.
- Image generation, media description and translation always ask with the price (or "unknown"), per SIBLINGS.
- Numbers in the assistant's answers are checked as SIBLINGS "Siffror i assistentens svar" requires; "done" claims only for steps that ran.

### 2.7 What stays a server: the phone and the audience

Phones must reach something on the internet; a sandboxed Mac app on hotel wifi cannot be that. presenter-2 already solved it with a small relay (`p2/server/relay-server.ts`, `audience-relay.ts`) running at mobil.bjarby.com: the computer connects *out* over WSS, the relay only forwards AES-GCM-encrypted packets, the key is in the QR fragment and never reaches the relay.

Proposal:

1. **Drömmer speaks presenter-2's relay protocol unchanged** as host (URLSessionWebSocketTask + CryptoKit AES-GCM, same additional data `presenter2:<room>:<direction>`, same `RemoteSnapshot` and commands). Then the relay and the phone page that are already deployed work with Drömmer from day one, with **no deploy**. A protocol test runs against presenter-2's relay code started locally.
2. **Polls** use the same relay's `/audience/host` the same way.
3. **SMS** stays the HTTP bridge it is (46elks → `fetch-messages.php`); the app polls the configured URL.
4. **For release**, the series rule is "no servers of ours, none required" (site/CONTRACT). So the relay becomes an *optional, user-hosted* service: its source moves into `relay/` here (a copy, presenter-2 untouched) with a guide in the same form as Flimmer's server guide (fixed versions, secrets in the Keychain, no open ports beyond what is needed, the agent's rules in the guide). The relay URL and secret are settings. Without a relay everything works except the phone and polls, and the app says why. mobil.bjarby.com may be used during development because it is Anders's own; the release must never depend on it (coordinator 2026-11-25).
   **Same Wi-Fi: not in v1, a later option** (coordinator 2026-11-25). The phone page encrypts with WebCrypto, and browsers only offer `crypto.subtle` in a secure context (https, or localhost on the phone itself); a page from the Mac at `http://192.168…` has none, so the relay's encryption can't run there. A self-signed TLS listener is ruled out for good: every phone would show a certificate warning to click past, which teaches people to ignore warnings. The later option is AES-GCM in plain JavaScript inside a page Drömmer serves itself: the audited `@noble/ciphers` (MIT) vendored with a fixed version and its hash, fetched once only with Anders's yes, nothing fetched at runtime; the listener as first planned (serves only the phone page and its WebSocket, never the agent API; off by default, per talk, only while the talk runs; bound to 127.0.0.1 in automatic tests so macOS's local network prompt never appears; the real LAN binding tried with Anders at the Mac). Until then the phone goes through the person's own relay only, and without one the app says why.
   _First plan:_ a separate listener that serves only the phone page and its WebSocket, never the agent API; off by default, turned on by the user per talk, listening only while the talk runs; pairing with a random token in the QR code and the same encryption as the relay. macOS's local network prompt may appear, and no session answers it for Anders.
5. A native iPhone app is out of scope for now.

### 2.8 Agent API and the operation register (`DrommerAgent`)

From phase 0, the same shape as the siblings:

- `GET /api/v1/status` (`app.name: "Drommer"`, `app.bundleID`, `pid`, `port`, providerKeys, linkJournal), `GET /drommer` (the guide, also `site/agents.md`), `GET /api/v1/operations`, `GET /api/v1/requirements`, `GET/POST /api/v1/documents`, `POST /api/v1/documents/{id}/steps`, `POST /api/v1/documents/{id}/export`, `GET /api/v1/jobs/{id}`.
- POST needs `X-Drommer-Agent: 1`; any `Origin` → 403; unknown parameters refused by name; closed JSON Schemas with `x-byType` for per-kind settings; `rationale` accepted; `allowPaid` / `allowUnknownPrice`; prices with source and date; `X-Sibling` shown as "Requested by …".
- **One register** (`DrommerAgent/Operations.swift`) generates menus, ⌘K, App Intents, the agent API, the guide and the editor chat's tools. 10–15 operations are `core`.
- First operations, from `p2/shared/editor.ts:EditorAction` and the chat tools: `talk_create`, `talk_set` (title, audience, brief, duration, languages…), `slide_add`, `slide_update`, `slide_remove`, `slide_move`, `slide_copy`, `slide_from_library`, `subslide_add`, `translation_set`, `appearance_set`, `library_search`, `library_read`, `library_save`, `talk_list`, `talk_read`, `media_add` (bytes or `{fromDocument}`), `image_generate` (paid, job), `media_describe` (paid, job), `translate` (text), `handout_export` (job).
- **Live control**: `present_next`, `present_prev`, `present_goto`, `present_hold`, `present_blackout`, `insight_clear`, `poll_open/close/reveal/hide`. A talk in front of an audience is not a place for surprises, so these only work while **Allow Agent Control** is on and visible in the presenter window (now a series rule, SIBLINGS §5: what reaches an audience or a device needs a visible choice in the window). Starting the stage on a screen and starting the microphone are never available to the API.

### 2.9 Siblings

What Drömmer can ask of the others, all through their existing APIs (SIBLINGS §1–4, §6):

- **Glimmer**: "make an image for this slide", and Edit in Glimmer on a slide's image as a linked file; the result comes back as a new media version, never an overwrite.
- **Flimmer**: Edit in Flimmer on a slide's film (trim, cut); an intro film made in Flimmer.
- **Jämmer**: film captions. presenter-2 runs whisper.cpp itself (`p2/server/captions.ts`); here the film's audio goes to Jämmer's transcription and the words come back, so Drömmer needs no whisper of its own. Without Jämmer, captions say so.
- What they can ask of Drömmer: add an image, a film or a still as a slide (`media_add` + `slide_add`), read a talk's structure, and (with Allow Agent Control) move the live talk.

### 2.10 Windows and UI

- **Studio** (`DocumentGroup`, one window per talk): slide tree on the left (slides with collapsible subslides, drag to reorder, multi-select), the slide canvas in the middle with the stage preview, inspector on the right (Content, Media & QR, Transition, Languages, Notes), the chat in the inspector or a sidebar, the library as a sheet with preview, search and "for your audience" suggestions. Talk Settings as its own view, as presenter-2 learned.
- **Presenter window**: current and next step, timer, notes, live insight, support card, suggestion with Confirm, microphone, phone, polls, SMS, credits. Keys as in presenter-2 (←/→/space, H hold, B blackout, 1 the easter egg), checked against system shortcuts.
- **Stage window**: on the chosen screen; Esc never quits it by accident; the presenter window has "Stop Presenting".
- **Preflight check** before presenting (IMPROVEMENTS §1): stage screen, sound, microphone, missing media, relay, in about a minute.
- The comfort list (SIBLINGS "Komfort", COMFORT.md 1–77) is built in from the start: cursors and handles in the slide tree and canvas, context menus from the register, disabled commands say why, every wait can be stopped, written text is never lost, Return never pays, three states for loading/empty/error, named undo steps, Esc cancels a drag.
- State symbols per SIBLINGS "Tillstånd i fönstret" (error = `xmark.square.fill`, warning triangle, info circle), as one type with contrast tests.

### 2.11 File format

- **`.drommer`** package: `manifest.json` (versioned from day one: talk, slides, subslides, appearance, chat history), `media/` (collected files), `thumbnail.png` for Quick Look.
- **Import from presenter-2** (File › Import presenter-2 Talk…): only when Anders himself chooses to import; the app reads the chosen talk once (read only, presenter-2 unchanged) and **copies the media it uses into the `.drommer` package**, so Drömmer never depends on presenter-2's folders. The app never reads presenter-2's `.local/` on its own at runtime, and neither the app nor the repo carries any of Anders's media unless he approves it for publication; `.env` is never opened (coordinator 2026-11-25). The importer is written from the code (`p2/server/library.ts`, `editor.ts`, `shared/types.ts`) and tested with invented fixtures in that format; the first run on real talks is Anders's, in the app.
- **Handout export**: one self-contained HTML file and PDF, as `p2/src/handout.ts`, never with notes, brief or sources.

### 2.12 Distribution and safety

Bundle id, executable, target and script paths are ASCII (`Drommer`) from phase 0; only `CFBundleDisplayName` is "Drömmer". Whether the release ships as `Drömmer.app` in `Drömmer-<version>.zip` like Jämmer (73c4da9: folder renamed to NFC after stapling, signature and ticket checked again, the appcast URL percent-encoded) is asked of Anders when the release nears.

Hardened Runtime, sandbox (`network.client`; `network.server` for the agent API on 127.0.0.1; user-selected files; microphone; camera never), Developer ID and notarisation, Sparkle, as the siblings. Nothing is downloaded, signed, notarised or published without Anders's yes in this window.

## 3. Phases

Each phase ends in a usable app and **one gathered test round** with Anders. Presenting comes first (Anders 2026-11-25).

| Phase | Content | Done when |
|---|---|---|
| **0 Foundation** · S · **done 2026-11-25** | XcodeGen project, DrommerKit (Core, Session, Agent; the other targets come with their phases), talk model and `.drommer`, undo, the session reducer with its stage projection and crash journal (tested in the package; the window uses it from phase 1), string catalog (en+sv) with its check, operation register, agent API (status, operations, requirements, documents, steps, undo, media, guide), Slide menu and context menus from the register, guest copy scripts, `scripts/test.sh`, `scripts/e2e.sh`, `site/` | Done: an agent made a talk with an image, three slides and a subslide by curl, it showed in the window, undo took the build back; 39 package tests green |
| **1 Present a talk** · L · **done 2026-11-25** | presenter-2 importer (only on the user's choice; media copied into the talk; what is left out is listed); presenter window and stage window (its own screen, or a window for rehearsing); manual navigation, hold, blackout, timer, keys and clickers; image, film (sound, no click; waits for Next when not autoplay), web, QR, title, background film, video backdrop; Morph and Dream Light (the others fall back to Dream Light until phase 6); the six backgrounds; session journal and Continue the Talk (quitting keeps it, Stop Presenting ends it); preflight check; live control operations behind Allow Agent Control | In the app (3 + 1 runs under the coordinator's budget): Present from the menu, agent refused until Allow Agent Control, a retried command moved once, the film waited and played, kill -9 at step 3 → Continue on step 3 with the film paused and agent control off, Stop Presenting ended the talk and cleared the journal. The stage window in rehearsal mode was found too small to picture (sized by its content); fixed after the last run, to be seen in the phase 2 test round |
| **2 Studio** · L · **done 2026-11-25** | slide tree with subslides, canvas, inspector, media and QR, Talk Settings, library with local copies, languages, versions, handout export, comfort review of the Studio | Build a talk from three library slides, move a slide with its subslides, make a customer variant, save, reopen; other talks unchanged |
| **3 Voice** · L · **done 2026-11-25** (Jämmer route pending on Jämmer's side) | local transcription, cloud alternatives, live insights, private support, assisted navigation, library slide by voice, rehearsal mode | A ten-minute rehearsal with assisted navigation; no private text ever on the stage |
| **4 Chat and material** · M · **done 2026-11-27** (no-key round trip passed in the GUI 2026-11-26; the acceptance test passed 2026-11-27 on Anders's key and yes, in the Debug build: three chat turns built a 20-minute talk of 6 slides from an invented brief, added a slide with two subslides, and made a 10-minute version by skipping two slides; three undo steps took the talk back to empty) | editor chat over the register, material suggestions, LinkedIn archive (read only, where it lies), image generation, media description, translation | EDITOR_AUDIT's acceptance test: a 20-minute talk from an invented brief, then a slide with two subslides and a shorter version, all undoable |
| **5 Phone and audience** · M · **done 2026-11-25** (GUI test passed 15:00: the phone moves the talk, a poll gets a vote and shows the result, SMS on the stage, the easter egg from the phone; Same Wi-Fi a later option, §2.7) | relay host (protocol-compatible), phone remote, polls, SMS, AI credits, the easter egg (silent) | Navigation, a poll and the easter egg from the phone, through the existing relay |
| **6 The rest of the stage** · M · **done 2026-11-25** (stage GUI test passed 15:24: every transition tried in Talk Settings, the terminal intro, Particle Swirl, captions on the stage, the agent splash and ⌘K; Edit in Glimmer passed against Glimmer's guest; captions from Jämmer's file route passed live against Jämmer's guest, Stop mid-job to be seen with a longer clip) | Particle Swirl, Dream Light, Glide, Portal, Prism, Cinematic, terminal intro, glitch, captions via Jämmer, siblings (Glimmer, Flimmer) | Every transition from presenter-2 can be tried in Talk Settings with the talk's own images |
| **7 Release** · M | full comfort review against COMFORT.md, manual and FAQ, agents.md, screens, the film (FILMS.md), `relay/` for self-hosting | Site builds with `--strict`, zero warnings; Anders's yes |

Kept out of the first version unless Anders says otherwise: the live agents demo (it needs `liveagentspresentation` running and a Phaser game; later as a web slide), automatic navigation, an AI co-host, a native iPhone app, languages beyond English and Swedish.

## 4. Testing

- Swift Testing per package target; the reducer, projections and importer are pure and tested without UI.
- presenter-2's test cases are the starting list: session, presentation, slide order, insights (invented utterances), slide request, polls, relay crypto, handout privacy.
- Privacy tests: the stage projection and the phone snapshot never carry notes, transcripts, brief or support (a test enumerates the fields).
- Relay protocol test against presenter-2's relay code run locally on a free port, never against mobil.bjarby.com without Anders.
- No keys in the environment for tests (`env -u OPENROUTER_API_KEY`); injected providers in documented form; no paid calls without Anders.
- GUI only under the series GUI lock after `user-idle.sh --atleast 90`, in a guest copy, screenshots only of Drömmer's own windows; sample talks invented.

**Run by automation** (coordinator 2026-11-25), **both passed 2026-11-25**:
- `scripts/e2e-jammer.sh <jämmer guest pid> <port>` (≤4 min, against a Jämmer guest Jämmer's session starts): an agent's `captions_transcribe` job and its captions set with `captions_set`, then the window's Transcribe Again stopped from the footer while Jämmer works (a 4-minute invented `say` clip). **Passed 21:44** ("stopped: the captions are unchanged (89 cues)"), after the live run found Stop didn't reach Jämmer and 88b6e2c fixed it.
- `scripts/e2e-paid.sh`, Generate Image / Describe Image: only the price question and Cancel, through the Debug-only paid stub (bae21de; nothing paid). **Passed 21:29.**
- `scripts/e2e-keys.sh` (2026-12-01, Flimmer's bug): a key removed and saved in Settings reaches the open talk at once (the chat's line, the chat's and the footer's "needs a key"), with placeholder keys in memory through the paid stub (only "stub-" is taken; nothing leaves the Mac). **Passed 2026-12-01.**
- `scripts/e2e-a11y.sh` (2026-12-01, after Glimmer's pass; `UI_LANG=sv` for Swedish): the-apps `axaudit --strict` on the Studio, the chat with a conversation, the inspector's four tabs, Generate Image, Generated Pictures (one picture used, one not), Talk Settings, Share, the library with a slide, Settings' four tabs, Agent Access, the command palette, the presenter-2 import list (on an invented folder the Debug build writes to its own temporary folder; the system's open panel before it is never pressed in), every menu, the preflight check, the presenter window with the stage in a window (first slide and a poll), the phone sheet, and the Continue the Talk question after quitting mid-talk; the app must survive each read; English menu and button titles in Title Case (`scripts/check-title-case.py`, which also runs on the source in `scripts/checks.sh`). Nothing leaves the Mac (the paid and chat stubs; the phone and SMS services on a closed local port). The first run found six fields named only by their placeholder, the length stepper and colour slider read as bare numbers, palette rows named with their reason, the key buttons not in Title Case, and Edit in Glimmer/Flimmer telling a chosen slide to select a slide; all fixed. Once, Slide › Save Slide to Library read off 0.6 s after a sheet closed with a slide chosen; probed in four more runs (off only while a sheet is up, on again about 40 ms after each of 45 closes) it never came again, so the pass saves through the menu, waits up to 2 s after each sheet for the item, and if it stays off prints the app's key window, first responder and the command's target (Debug-only `menu-state`). **Passed in English and Swedish 2026-12-01.** Generated Pictures, the import list and the Continue question added the same day: nothing to fix in them. Once, in the first run with the import list, Play › Present read off after it was closed with File › Close; the pass now waits up to 2 s for it and, if it stays off, says what the app had then; probed in 20 more rounds (opened and closed), it was on at the first read every time. **Passed again in English and Swedish 2026-12-01.**
- `scripts/e2e-keyboard.sh` (2026-12-01; `UI_LANG=sv` for Swedish): Tab round every part (the Studio with each inspector tab and the chat, the sheets, Settings' four tabs, the library, Agent Access, the palette, the import list, the preflight check, the presenter window, the phone sheet, the Continue question) with `scripts/axkeywalk.swift`, which names every enabled control no Tab reached; Return and Escape on each sheet (Return never starts Generate Image; it presents from the preflight check and continues the talk from the Continue question); each sheet takes the focus and gives it back where it was. The keys are the Debug build's own NSEvents (`key-tab`, `key-return`, `key-escape`), nothing system-wide. The Mac's Full Keyboard Access is read, never changed (AppKit takes it from the global domain only): off, as on this Mac, text fields and lists are owed and the other controls are listed; on, every control is owed. The first run found that Escape never closed Talk Settings: the focus can only be in a field there, and the field kept every Escape, also with nothing to undo. Now a field undoes a change typed in it and otherwise hands Escape to the sheet (`SheetWindow`, every talk sheet). Return in a field commits that field, as everywhere in Drömmer, and leaves Talk Settings open for Done. **Passed in English and Swedish 2026-12-01** (Full Keyboard Access off).
- The manual's keyboard shortcuts page (2026-12-01): `scripts/check-shortcuts.py` compares site/manual/14-keyboard-shortcuts.md with every menu item as the running app has it (the Debug build's `menu-shortcuts`), in e2e-a11y's English run: each shortcut on the page is the app's, each item listed without one has none, and every shortcut in the menus is on the page (macOS's own items and Option alternates aside); its selftest is in `scripts/checks.sh`. The presenter keys are checked both ways against PresenterKeys by a package test (PresenterKeysManualTests). The first run found Play › Stop Presenting (⌘.) missing from the page's table; added. **Passed 2026-12-01.**
- VoiceOver follows the talk (2026-12-01): every step change, from a key, a clicker, the presenter's buttons, the phone, an agent or the voice, is said in the presenter as "Step 3 of 12: title" (a library slide by voice as one), and so are hold, blackout, the timer starting or stopping, two minutes left of the planned time and the time up, and the poll on the stage opening, closing or showing or hiding its result. The rules are `PresenterSpeech` and `PollRound.spoken` (PresenterSpeechTests, PollSpokenTests). The app says them in one place (`show()`), as one announcement, and e2e-a11y checks what was said after the Next button and after an agent's next (the Debug build's `announced`). The first run found the agent's "Requested by an agent" cutting off the step; now both go out as one announcement. **Passed in English and Swedish 2026-12-01.**
- Live insights as aipresenterv5 had them (Anders's choice, 2026-12-01; `core/presentation_support.py`, `static/control.js`): each step keeps the insights shown on it (the last eight), which go to the text service as ones never to repeat or resemble, and one that comes back anyway is dropped (words compared, case, emphasis and punctuation aside); each insight has a kind, drawn on the stage and named in the presenter window: a **quote** (italic) only when its words were really said on this step, else a **statement** (bold), or an **insight** (as before); **Insight Now** in the presenter window lifts an insight from the step's last four utterances at once, on the chosen text service, and never moves or asks for a library slide. Package tests (InsightKindAndHistoryTests, InsightHistoryTests, the stage's field list); `scripts/e2e-insight.sh` runs the whole path through the paid stub's scripted analysis (`-DrommerTestInsightStub`, Debug only, in check-release-binary.sh's markers): a quote, a "quote" shown as a statement, a repeat dropped by Insight Now, a new insight from Insight Now. **Passed 2026-12-01**, and e2e-a11y in English and Swedish with the new button.
- Contrast and Drömmer's own accent (2026-12-01; the accent on Anders's word: "a user's system accent must not change Drömmer's identity colour"): `CONTRAST=aqua` and `CONTRAST=darkAqua` runs of e2e-a11y measure every text of every window but the stage as drawn (`scripts/axcontrast.swift`: the app's own windows pictured, WCAG 2.1, 4.5 : 1 and 3 : 1 for large text), with the test app alone in that appearance and with a purple system accent of its own (`-AppleAccentColor 5` in the argument domain; the Mac's settings are never touched), and fail wherever that purple shows; each run ends with a contact sheet of the windows measured (`scripts/contactsheet.swift`). Found and fixed: the poll's letters on the stage preview at 2.75 : 1 (now the insight's emphasis with a shadow); macOS's own secondary grey at 3.4 : 1 on the light sheets and Settings (now `Theme.secondary`, the series' grey in light, 6.2 : 1 on white; also LabeledContent's values); Settings, the sheets, ⌘K, the Continue question, the import list and the phone sheet tinted by nobody, so the user's accent would have shown (every window root is now tinted through `App/WindowHosting.swift`: Nattblå on the dark windows, the fill on the light ones); a list's chosen row in the user's accent, which neither `tint` nor `listItemTint` reaches (`App/ChosenRow.swift`: the table under the list draws no selection and the row draws Drömmer's, as ⌘K's). Focus rings, the insertion point and selected text keep the user's own colour (the coordinator, 2026-12-01: accessibility and Apple's guidance), and the run leaves them out. `scripts/check-colours.py` (in `checks.sh`) keeps it so: no system accent, system blue or system grey for text, SwiftUI hosted only through the tinting helper, and the asset's AccentColor equal to `ThemeColors.accentFill`. The journal write on every Next was measured too and left as it is (PERFORMANCE-NOTES). **Passed in light and dark 2026-12-01**, 23 states each.
- presenter-2 parity still open (a read-only sweep of presenter-2, 2026-12-01; captions, speaker cards, the voice co-presenter, camera moments and songs are Anders's to order and not listed). For presenting live, needing no new service, paid call or permission: ~~jump to any step from the presenter window~~ (**built 2026-12-02**: the step counter in the presenter's top bar is a menu of every step, subslides indented, the current one checked; checked in e2e-present; a number then Return as in Keynote isn't built, since 1 starts the easter egg); ~~the timer on the stage for the audience, a wall clock, and the timer starting with the talk~~ (**built 2026-12-02**: the timer runs from Present, the time of day sits beside it, and the Timer on Stage chip puts minutes, seconds and the planned length in the stage's lower left corner, only those numbers in `StageTimer`; not in the agent API, since what the audience sees beyond the talk is the presenter's call); ~~a microphone picker (Drömmer always takes the system's default input)~~ (**built 2026-12-02**: a menu beside Listen, remembered by CoreAudio uid, the system's default when it is unplugged; `AudioInputs` lists the inputs without any permission and the choice is set on the engine's input unit when Listen starts); ~~a Calm Motion switch during the talk~~ (**built 2026-12-02**: a checkbox under On the Stage in the presenter's side column, with Timer on Stage moved there from the chips; `StageState.calm` makes the stage's views read it as Reduce Motion, and a background film stands still with either); ~~Start Over for a rehearsal without leaving presenting~~ (**built 2026-12-02**: the round arrow in the presenter's top bar, confirmed first; `SessionCommand.startOver` keeps the session's id, the stage choices, the mode and the commands seen; poll results stay, as they live in the poll controller); ~~a film's length and time left in the presenter window~~ (**built 2026-12-02**: beside the film chip, from the stage's player once a second on a film slide only); ~~an intro film that moves on to the first slide when it ends (the importer drops p2's flag)~~ (**built 2026-12-02**: `SlideContent.nextWhenFilmEnds`, in the Media tab, the register and the importer; the stage player's end moves the talk once per visit, not while held, black, on a library slide or during the egg); ~~the terminal's quiet synthetic key sound (promised in §2.4)~~ (**built 2026-12-02**: `TerminalClick` synthesizes presenter-2's click, `TerminalSound` plays it through an output-only engine from the presenting controller's terminal watch; counted in e2e-stage) and ~~Esc stopping the easter egg on the Mac~~ (**built 2026-12-02**: `PresenterKeys.stopsGlitch`; the next Esc stops presenting). Later or the editor: the laser scan slide (its 14 poses a second must be calmed under the 3-flashes rule), ~~a slide overview grid~~ (**built 2026-12-02**: View › Slide Overview, presenter-2's slide sorter: main slides large, arrows and drag to reorder as one undo step each, click to open), browsing your own LinkedIn archive without AI, media and stage text per language, ~~a web slide opened from the presenter~~ (**built 2026-12-02**: its address under the notes, as a link slide's, web addresses only), ~~several files dropped on a slide becoming subslides~~ (**built 2026-12-02**: `MediaDropPlan`, the first the slide's picture and the rest its subslides right after it, one undo step), ~~trying one slide's transition~~ (**built 2026-12-02**: Try under the inspector's entrance, from the step before in presenting order, with the Talk Settings tryout made general). Paid or Anders's: one-click notes and audience question per slide, film captions translated, the talk exported as a narrated film.
- **Open, found 2026-12-02: a film that sometimes doesn't start.** In one of five e2e-present runs, after Start Film the session said playing, but the stage's player stayed at 0:00 for over 8 s (the presenter's film time read 0:00 of 0:06, and the stage showed the first frame); the other runs started it within about 2 s. Not tied to the run's change (a web slide later in the talk; its view exists only when shown). Caught once more with Debug's film-state (2026-12-02): the player was fine (item ready, no error, paused) and the session said playing, but the film cue the paced stage last passed to the player was still the waiting one, so the start never reached the player. Reading PacedStage and StageWindowView finds no path that loses it. The pacer now keeps its last events (Debug), and e2e-present prints them whenever the cue isn't playing; five runs since have all started the film, so it waits for the next time it happens.

## 7. Phase 7: the plan (planning only until Anders says yes)

Nothing here builds for release, signs, notarizes, pushes or publishes. Those steps are under "Release" and each
waits for Anders's yes in this window.

**Can be done now** (tests and GUI under the series' rules). **All done as of 2026-11-30**; what is left of phase 7 is
Anders's gathered round and the release steps below.
1. Last automated runs: `e2e-paid.sh` (the price questions and Cancel, through the Debug-only paid stub) and the Stop run of
   `e2e-jammer.sh` (a Jämmer guest from Jämmer's session). **Both passed 2026-11-25** (§4).
2. Site pictures: `e2e-screens.sh` (≤6 min, Drömmer's own windows, invented talk). **Retaken on the series' shape
   2026-11-25 (b0ab4ed); once more after the presenter's slide became the hero (624cc48).** **Retaken 2026-12-01** on the series film's talk "Agents at Work" and its drawn pictures, with a new `insight.webp` (a live insight, a quote, in the presenter window; the product page's listening feature and the voice chapter); the product film (YouTube) on the product page; the manual's VoiceOver section; `--strict` with zero warnings. Taken once on the old look (12b4c5b): `hero.webp` and `studio.webp` (the Studio), `presenter.webp` and
   `polls.webp` (the presenter), `talk-settings.webp` (a sheet; it follows the system). `stage.webp` keeps the talk's
   own design and stands.
3. Manual pass: every chapter against the app as it is now (Help › Agent Access, ⌘K, Paste Here, Continue the Talk as a
   window, the presenter's poll row, captions from Jämmer, what costs money). FAQ the same. `site/agents.md` is generated.
   **Done** (0972c03, 647049d, 738dc58; the last pass 9098a07 on 2026-11-28 for what was built since: Esc, Quick Look,
   drops anywhere, Try Again, the services).
4. `site/app.json`: features brought up to date (the agent splash, ⌘K, film captions, the phone and polls). **Done**
   (0972c03, 04d08ab: 12 features, the contract's most).
5. Site check: the-apps' `build.mjs --strict` on a scratch copy (never rebuilding the-apps' own `site/dist`), zero warnings. **Passed 2026-11-26** after d0e7131 and 64b1605 (a scratch copy with `site/` and `icons/` side by side, under the build lock; 4 app sites and the hub, zero warnings). Since 2026-11-30 the gate runs it whenever site/ changes: `scripts/check-site.sh`, the-apps' builder with `--out` a temporary folder (faa2b7d), removed afterwards.
5b. Swedish in the GUI (a run with `-AppleLanguages '(sv)'`): the longest button and menu labels fit without being cut:
   "Importera föredrag från presenter-2…" (36), "Föreslå för föredraget överst" (29), "Transkribera igen med Jämmer"
   (28), "Föredragets inställningar…" (26), "Spara slide i biblioteket" and "Starta eller stoppa tiden" (25),
   "Radera från biblioteket…", "Tillbaka till föredraget", "Spela eller pausa filmen", "Använd på den här sliden" (24),
   and the presenter's top bar with "Tillåt agentstyrning" at the window's narrowest (900 pt). **Done** (9843a1b,
   `scripts/e2e-swedish.sh` in the guest copy, 8aa4dfd).
6. Comfort: all 77 rows of COMFORT.md are ok or fixed (docs/COMFORT-REVIEW.md); a last pass over what is new since
   (splash, palette, Continue window, footer job line, paid stub only in Debug). **Done** (716460f and the rows built
   2026-11-27/28); the rows that need a pointer, his eyes or the microphone (21, 23, 28, 38, 41, 48, 56, 74, 77) are in
   his round below. FLASH-AND-STOP-REVIEW's F1–F4 and S1–S5 are fixed, each with its test (its status table).
7. Film (FILMS.md, Glimmer's film as the model): `script.json` and the shot scripts, leading with what is new: an agent
   building a talk through the local API (real requests), Listen with insights in your own words, the phone and a poll,
   captions from Jämmer and Edit in Glimmer. Pictures only of Drömmer's own windows. Voice (ElevenLabs `eleven_v4`, his
   cloned voice) and music cost money and need his yes and his track. **Script and shots done** (8436115, 98eca3e;
   the series film's Drömmer shots 1c2808c, 953860e, 7296c0d, and clips D1 and D2 on 2026-11-30); `stage-insight`,
   the voice and the music wait for him (his round, 4 and 6).
8. Housekeeping: LICENSE (MIT, added 2026-11-25), README status, third-party notes (the relay's `ws` and Node; Apple's
   speech models are fetched by macOS), the version (0.1.0, build 1). **Done** (e56eba9, 37ee738).

**Anders's gathered round** (what automation can't do: a real pointer, his eyes, his key, his material). About 20
minutes at the Mac, in the Debug build, with any invented talk of three or more slides:
1. *Pointer* (COMFORT rows 21, 23, 38, 41, 48, 74):
   - hover over the chips, the slide list and the presenter's buttons: each lights up, the pointer is an arrow (21);
   - Tab through the Studio and the presenter: the focus ring is visible and never jumps on its own (23);
   - in the slide list and the library, a click selects, a double click opens or uses (38);
   - drag a slide in the list and press Esc mid-drag: it goes back (41);
   - drag a file Drömmer can't use (a .zip) onto the slide: the pointer shows "not allowed" and nothing changes (48);
   - in a talk of 30+ slides, drag one towards the list's bottom edge: the list scrolls by itself (74).
   - *Keys* (COMFORT 8, 26, 34): Space on a slide with a picture shows it in Quick Look, in the slide list and in the
     library (a slide without one beeps); Delete in the library asks first, Cancel is the default; in the presenter,
     a rehearsal line typed and sent stays in its field only when it couldn't be taken;
   - drop a picture on the inspector or the window's margin: it becomes a new slide, as on the list (22);
   - an AI step that fails (Generate Image, Describe, Translate; easiest with the network off) says so in the footer
     with Try Again, and a missing key with Open Settings; the chat's error has Try Again (50);
   - while Listening, the small level beside the engine's name moves with your voice (28); a web slide whose page
     can't load shows its address with a globe on the stage, not a white page (69).
2. *Drag reorder* in the slide list: the slide lands where it was dropped, ⌘Z puts it back in one step.
2b. *The chat's change in view* (COMFORT 56, 77; 30c55c1): in a talk longer than the list, ask the chat to add a slide:
   the new slide is selected, shown on the canvas, and the list scrolls to it. Ask again and click another slide while
   it works: your click stays. Without a key or a paid call: open the Debug build with `-DrommerTestChatStub YES` (a
   scripted chat that adds one slide at the end; nothing leaves the Mac; the chat's header still names your chosen
   service). `scripts/e2e-chat-focus.sh` checks the same in the guest copy.
3. *Your talks*: File › Import presenter-2 Talk… on one or two of your real talks (read where they are, never copied
   into the repo); slides, media and notes come over; anything odd goes into PLAN.
4. *Your key* (each a paid call, only on your yes): Listen with Live Analysis for a minute, so the film's
   `stage-insight` shot can be taken; one Generate Image and one Describe Image at the price shown.
5. *The phone* through your relay (mobil.bjarby.com is yours): scan the QR code, vote in a poll, send a question.
6. *The film*: the 12 shots in `film/` look right to you; your voice and your track (both your yes).

**Release** (each step only after Anders's yes in this window, in this order):
1. A Release build (`scripts/build.sh Release`, under the build lock).
2. `strings` on the Release binary finds no `DrommerTest…` and no `PaidStub` (the Debug-only hooks; the source check
   `scripts/check-debug-only.py` runs in every test).
3. Signing with Developer ID, notarizing, stapling (they touch keys: his yes).
4. A last smoke test of the signed app (launch, the splash, a talk from the agent API, present in a window).
5. Push, the GitHub release with the notarized app, and the site through the-apps' `publish-site.sh` (publication: his
   yes).
6. The film published with the site (only after he has seen it).

Also waiting for his word (coordinator 2026-11-25):
- ~~Phase 4's acceptance test~~: passed 2026-11-27 on his key and yes (see the phase table).
- A GitHub repository: none exists, the git is local. He decides the name, public or private, and when.
- drommer.brattoo.com: a subdomain and webroot at one.com, set up by the coordinator with a line in `publish-site.sh`.
- Updates with Sparkle and `appcast.xml`, as the siblings: Drömmer has no Sparkle yet, and adding it fetches the package
  from GitHub (a download: his yes), pinned as Glimmer pins it; then its own EdDSA key, made in the Keychain in this
  window on his yes, and `SUPublicEDKey` in Info.plist.
- The hub on apps.brattoo.com with Drömmer as the fourth app: built by the coordinator, published on his word.

## 5. Risks

- **Transitions as good as the web's.** The particle swirl and morph are what people remember; Metal makes them cheaper, but matching the look takes iteration on the real projector.
- **Local Swedish transcription** may be too weak for insights; then the cloud path is the default for Swedish, with its paid question.
- **Relay ownership.** Compatibility with mobil.bjarby.com is quick, but the deployed relay is Anders's personal server; for a public release it must become something users run.
- **Importer without seeing the data.** It is written from the code; surprises in the real 242 slides only show when Anders runs it.
- **Scope.** presenter-2 grew fast; the phases keep presenting usable before the rest.

## 6. Questions and answers (2026-11-25)

From Anders, one at a time:

1. Accent and icon: night blue #5b8cff; a presentation screen on a tripod without a moon, variant A.
2. First surface: presenting.
3. Phone remote, polls and SMS: in the first version, in phase 5, on the existing relay during development.
4. presenter-2: Drömmer replaces it; presenter-2 is frozen at `1eb056c` as the reference.

From the coordinator (the-apps):

5. Relay for release: optional and user-hosted, with a guide like Flimmer's server guide; the release never depends on mobil.bjarby.com (§2.7).
6. Same Wi-Fi: not in v1 (coordinator 2026-11-25, §2.7): no WebCrypto over plain LAN http; later as vendored `@noble/ciphers` if Anders wants it.
7. Live control only while Allow Agent Control is on and visible: now SIBLINGS §5 (§2.8).
8. Swedish transcription: local first; measure in phase 3, then Jämmer's local engines, never cloud as the default by itself; Anders decides after the measurement (§2.5).
9. A talk is a `.drommer` document anywhere; the library in the container with Export, Import and Move Library… (§2.2).
10. presenter-2's `.local/` is never read at runtime; importing a talk, by Anders's own choice, copies its media into the `.drommer` package; none of his media goes into the app or repo without his approval (§2.11, §2.4).

Still open, for later: the release package name (`Drömmer.app` like Jämmer), asked when the release nears.

## Local models (PROVIDERS rule 6)

Drömmer offers a model in Ollama only once it has passed Drömmer's own evaluation (`ollama-eval`, under the series'
model lock: two translations into Swedish, a Swedish JSON answer, and three edits through Drömmer's own operation
tools, in English and Swedish, each checked by the schema). 2026-11-28, Ollama 0.15.6: none passed (gemma3:1b and
gemma3:4b have no tool support; qwen3:8b got one tool call of three right). The report is in `build/ollama-eval/`.
MLX waits, as PROVIDERS says.
