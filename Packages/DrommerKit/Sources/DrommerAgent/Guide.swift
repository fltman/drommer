import DrommerAI
import Foundation

/// What an agent fetches first (`GET /drommer`, and `site/agents.md`): what Drömmer is and exactly how to drive it.
/// Made from the register, so it only describes what works.
public enum Guide {
    /// The services from the one register (PROVIDERS rule 2), as the guide and site/agents.md show them.
    static var servicesTable: String {
        var t = "| Service | Slug | Serves | Tried with a real call |\n|---|---|---|---|\n"
        for p in Provider.all {
            t += "| \(p.name) | `\(p.id)` | \(p.serves.map(\.rawValue).sorted().joined(separator: ", ")) | \(p.triedWithRealCall ? "yes" : "no: built from the documentation") |\n"
        }
        return t
    }

    /// The relay's setup guide (a copy of relay/README.md, kept equal by scripts/check-relay.py).
    public static var relaySetup: String? {
        Bundle.module.url(forResource: "relay-setup", withExtension: "md").flatMap { try? String(contentsOf: $0, encoding: .utf8) }
    }

    public static func text(port: UInt16, appVersion: String) -> String {
        let base = "http://127.0.0.1:\(port)"
        let h = AgentAPI.agentHeader
        var s = """
        # Drömmer: guide for agents

        Drömmer \(appVersion) is a native macOS app for talks: build a talk of slides and subslides, and present it on a stage screen with a presenter view, the person's phone as a remote and audience polls. This page tells an agent how to drive the running app through its local HTTP API. Everything here works today. Any agent the user runs themselves can use it (Claude Code, Codex, or another that can make HTTP requests on this Mac): Drömmer doesn't start agents and never sees an agent's login.

        - Base URL: `\(base)` (this Mac only; the server listens on loopback). Before you change anything, check that `app.name` in `GET /api/v1/status` is exactly `"Drommer"` (ASCII, no ö); `app.bundleID` is `com.brattoo.drommer`, or `com.brattoo.drommer.debug` for a development build. The window says "Drömmer"; it's the same app. Glimmer, Flimmer and Jämmer run similar APIs on nearby ports.
        - Every request that isn't a GET needs the header **`\(h): 1`**. Without it you get `403 forbidden`.
        - Don't send an `Origin` header: requests that look like they come from a web page are refused.
        - Images and films travel as request bodies. The API never reads or writes file paths.
        - Changes land in talk windows the user can see, and can be undone. One `steps` request is one undo step.
        - A parameter the call doesn't know is refused by name before anything is done: a `2xx` means every value you sent was used. Every operation also takes `rationale` (why you are making the call), which has no effect.
        - Two calls cost money on the person's own key: `generate_image` (on the image service they chose in Settings: OpenRouter, OpenAI, Google Gemini, fal or Hedra) and `describe_image` (OpenRouter). They are refused unless you pass `"allowPaid": true` (402 `paid_not_allowed`, also when no key is saved) and `"allowUnknownPrice": true` (422, reason `unknown_price`): Drömmer never knows the price in advance (`GET /api/v1/operations` says `"price": null, "priceKnown": false`). Ask the person before you send one. Everything else is free and stays on the Mac (`captions_transcribe` goes to Jämmer on the same Mac).

        ## Quick start

        ```sh
        BASE=\(base)

        # 1. Is Drömmer there? Check "app": {"name": "Drommer", …}.
        curl -s $BASE/api/v1/status

        # 2. Open a new talk. The reply has its id.
        curl -s -X POST -H '\(h): 1' -H 'Content-Type: application/json' -d '{"name": "Kickoff"}' $BASE/api/v1/documents
        ID=…

        # 3. Add an image to the talk. The reply has the asset's id.
        curl -s -X POST -H '\(h): 1' -H 'Content-Type: image/png' --data-binary @picture.png "$BASE/api/v1/documents/$ID/media?name=picture.png"

        # 4. Title the talk and add two slides, the second with the image and a subslide.
        curl -s -X POST -H '\(h): 1' -H 'Content-Type: application/json' -d '{"steps": [
          {"op": "talk_set", "params": {"title": "Kickoff", "duration": 20}},
          {"op": "slide_add", "params": {"fields": {"title": "Welcome", "notes": ["Say hello."]}}},
          {"op": "slide_add", "params": {"id": "6F9619FF-8B86-D011-B42D-00C04FC964FF",
                                          "fields": {"title": "Where we are", "media": {"kind": "image", "asset": "m-…"}}}},
          {"op": "slide_add", "params": {"parent": "6F9619FF-8B86-D011-B42D-00C04FC964FF", "fields": {"title": "The detail"}}}
        ]}' $BASE/api/v1/documents/$ID/steps

        # 5. Read the whole talk back.
        curl -s $BASE/api/v1/documents/$ID
        ```

        ## Endpoints

        | Method | Path | What it does |
        |---|---|---|
        | GET | `\(AgentAPI.guidePath)` | This guide (Markdown). |
        | GET | `\(AgentAPI.guidePath)/relay-setup` | Setting up the user's own phone relay and its SMS bridge (Markdown; see "Setting up the phone relay"). |
        | GET | `/api/v1/status` | App name, version and bundle id, API version, port, pid, number of open talks, running jobs (`[{"id", "kind", "progress"}]`), `providerKeys` (per AI service: whether a key is saved, never the key; see "AI services") and `linkJournal`. |
        | GET | `/api/v1/operations` | Everything this API can do, as JSON: each step operation with its parameters as a closed JSON Schema (`additionalProperties: false`; media settings per kind under `x-byType`, keyed by `x-byTypeKey`), and the calls with an endpoint of their own, which carry `"call": {"method", "path"}` and are not valid in `steps`. |
        | GET | `/api/v1/requirements` | What Drömmer may need installed, each with whether it is there: Apple's speech models, the person's own relay and its SMS bridge (see "What Drömmer may need installed"). |
        | GET | `/api/v1/documents` | The open talks: `id`, `name`, `title`, `slides`, `subslides`, `assets`, `edited` (unsaved changes) and `frontmost` (the one the user has in front: "this talk"). |
        | POST | `/api/v1/documents` | Open a new, empty talk in a window: JSON `{"name"}` (optional). Answers `201` with `{"document"}`. If the empty talk Drömmer opened at launch is still untouched, it is used instead of leaving it behind. |
        | GET | `/api/v1/documents/{id}` | The talk: `{"document": {…, "talk": {"settings", "appearance", "assets", "slides": [{"id", "content", "subslides": [{"id", "content"}]}]}}}`. |
        | POST | `/api/v1/documents/{id}/steps` | Run steps in order, all or none, as one undo step. Body: `{"steps": [{"op": "…", "params": {…}}]}`. Answers `{"applied": [{"op", "id"}], "document"}`; `id` is the new slide's for `slide_add` and `slide_copy`. |
        | POST | `/api/v1/documents/{id}/undo` | Undo the last change. Answers `{"undone": "<name of the change>", "document"}`, or `409` when there is nothing to undo. |
        | POST | `/api/v1/documents/{id}/redo` | Redo what undo took back last. Answers `{"redone": "<name of the change>", "document"}`, or `409` when there is nothing to redo. |
        | GET | `/api/v1/documents/{id}/media/{asset}` | A picture's or film's bytes, with its media type. To edit one in Glimmer or Flimmer: read it here, edit it through that app's own API, add the result with `media` below, and point the slide at it with `slide_update`. |
        | GET | `/api/v1/presentation` | The talk being presented: `{"presenting": true, "document", "step", "count", "held", "blackout", "timer" (seconds), "current" and "next" (titles), "videoWaiting", "videoPlaying", "allowAgentControl", "epoch", "version"}`, or `{"presenting": false}`. Never notes or other private fields. |
        | POST | `/api/v1/presentation/commands` | Move the live talk: `{"command": "next"\\|"prev"\\|"goto"\\|"hold"\\|"blackout"\\|"timer"\\|"video"\\|"clear_insight"\\|"confirm"\\|"dismiss", "step" (goto only), "id"}`. `confirm` takes the next step that listening suggested (the presenter's Confirm), `dismiss` turns it down. Only while a talk is being presented **and** the presenter has turned on Allow Agent Control in the presenter window; otherwise `409` with `reason` `not_presenting` or `agent_control_off`. `next` on a film that waits for its start starts the film. Pass a unique `id`: a retried command with the same id answers `"applied": false` and moves nothing. |
        | GET | `/api/v1/library` | The user's slide library, optionally `?q=` (forgives typos and accents; looks in titles, notes and sources): `{"slides": [{"id", "title", "subslides", "assets", "savedAt", "revision", "excerpt"}]}`. |
        | GET | `/api/v1/library/{id}` | One library slide with its subslides and content: `{"librarySlide": {…, "slide", "assets"}}`. |
        | POST | `/api/v1/library` | Save a copy of a talk's slide in the library: `{"document", "slide", "subslides": true}`. The talk is unchanged. Answers `201`. |
        | DELETE | `/api/v1/library/{id}` | Take a slide out of the library; talks that used it keep their copies. Answers `{"removed", "restore"}`. Its media is kept until Drömmer quits, so it can be put back until then. |
        | POST | `/api/v1/library/{id}/restore` | Put back a slide taken out of the library since Drömmer started. Answers `201` with `{"restored"}`. |
        | POST | `/api/v1/documents/{id}/library-slides` | Place a library slide in the talk as its own copy: `{"library", "after" or "before"}`. New ids, the media copied in, `origin` pointing back; changing it never changes the library. One undo step. Answers `{"applied": [{"op", "id"}], "document"}`. |
        | POST | `/api/v1/documents/{id}/handout` | The audience handout. `{"format": "html"}` (default) answers with one self-contained HTML page (`text/html`); `{"format": "pdf"}` (16:9, one slide per page, free) starts a job: `202 {"job"}`, then fetch the PDF once from `GET /api/v1/jobs/{id}/result`. Also `"language"` and `"includeSummary"`, both optional. Never notes, the brief, customer context, sources or media descriptions. The header `X-Drommer-Omitted-Media` says how many media couldn't be read. |
        | POST | `/api/v1/documents/{id}/captions-transcription` | Jämmer listens to a slide's film once: `{"slide", "language"?, "engine"?: "auto"\\|"whisper"\\|"pianissimo"}`. A job (`202 {"job"}`); the finished job's result is `{"captions": {"asset", "language", "engine", "cues": [{"start", "end", "text"}]}}` with times in ms, ready for `captions_set`. Nothing in the talk changes until you call that. Free and local; needs Jämmer running with sibling transcription on. Its refusals come back as the job's `error.code` and `error.reason` (the same word, as in an up-front refusal): `busy`, `sibling_transcription_off`, `model_missing`, `unavailable` (Jämmer not running). `422 not_a_film` when the slide shows no film. |
        | POST | `/api/v1/documents/{id}/image-generation` | **Paid.** `{"slide", "prompt", "fromCurrent"?, "allowPaid": true, "allowUnknownPrice": true}`: an image from the prompt (and the slide's picture with `fromCurrent`) on the image service the person chose, with their key (the picture goes as data, never as a link), put on the slide as one undo step. What was paid for is kept: undo takes it off the slide, never out of the talk's media (`"paid": true` on the asset), also when the job is stopped after the picture came back. A job; its result is `{"asset", "slide"}`. Stopping it after the request left may still be charged (`mayHaveBeenCharged`). |
        | POST | `/api/v1/documents/{id}/image-description` | **Paid.** `{"slide", "allowPaid": true, "allowUnknownPrice": true}`: the slide's picture goes to a model that sees pictures on the person's text service, and what it shows becomes the slide's media description (private: never on the stage), one undo step; the text is also kept on the picture (`aiDescription`), whatever undo does. A job; its result is `{"description", "slide"}`. `422 not_an_image` when the slide shows no picture; `422 cant_describe` when the text service has no such model. |
        | GET | `/api/v1/jobs/{id}` | A job: `{"job": {"id", "kind", "status" (queued, running, done, failed, canceled), "progress" (0…1), "error"? (`{"code", "reason", "message"}`), "result"?}}`. A JSON result comes with the first read that says `done` and is then gone (`"result": {"gone": true, "why": "fetched"}`); a file result names its URL. An unread result expires 10 minutes after the job ends; jobs are kept an hour. A canceled paid job says `mayHaveBeenCharged`. Talk windows show running jobs with a Stop. |
        | GET | `/api/v1/jobs/{id}/result` | The file a finished job made (a PDF), once. `409` when there is none (not done, not a file, or already fetched). |
        | DELETE | `/api/v1/jobs/{id}` | Stop a running job; what it was making is not used. `409` when it had already ended. |
        | POST | `/api/v1/documents/{id}/media` | Add an image (PNG, JPEG, HEIC, GIF, WebP, TIFF) or film (MP4, MOV, M4V): the raw bytes, optional `?name=`. The type is read from the bytes. Answers `201` with `{"asset": {"id", "kind", "name", "bytes", …}}`. The same bytes twice give the same asset. |

        ## Step operations

        | Op | What it does | Parameters |
        |---|---|---|

        """
        for op in Operations.all {
            s += "| `\(op.name)` | \(op.description) | \(op.params.propertyNames.map { "`\($0)`" }.joined(separator: ", ")) |\n"
        }
        s += """

        A slide's `fields`: `title`, `accent` (the title's second line), `showTitle`, `enabled` (false skips it when presenting), `media`, `qr` (`{"url", "position"}`), `fullscreenMedia`, `backgroundFilm` (a video asset id), `videoBackdrop`, `nextWhenFilmEnds` (a film slide moves on by itself when its film ends), `transition` (null follows the talk), `captionTrack` (a film's captions: `"original"` or a translation's language, null none), and the private fields that never reach the stage: `notes` (a list), `sourceText`, `sourceURL`, `mediaDescription`, `summary`, `points`, `question`, `cue`, `keywords`.

        `media` by `kind`: `image` and `video` take `asset` (an id from `…/media`; a video also `autoplay` and `startLabel`), `web` and `link` take `url`, `terminal` takes `prompt` (and `showThinking`, `autoAdvance`), `poll` takes `question` (≤ 180 characters) and `options` (2–6 different, ≤ 80 each). `null` removes media, a QR code or a background film.

        ## Errors

        Errors are JSON: `{"error": {"code", "message"}}`, with `step` (its index) when a step failed and `reason` for why. `400 bad_request` means the call itself was wrong (an unknown parameter, a wrong type: the message names it). `404 not_found` names what wasn't found. `422 step_failed` means the step was well formed but the talk doesn't allow it (for example `reason: "unknown_asset"`, or making a slide with subslides into a subslide). Nothing is changed when a request fails.

        ## Rules

        - Drömmer never starts the microphone, never starts presenting and never opens the stage on a screen for an agent. A talk in front of an audience moves only while the presenter allows it, visibly, in the presenter window.
        - The API listens only on this Mac. What leaves it goes only on the person's own choice: the two paid calls above, on their key, and the AI features they turn on in the window.
        - Sibling apps call like any agent, with `X-Sibling: <slug>` added; the window shows "Requested by …". It gives no extra rights.

        ## AI services

        Drömmer's AI features (live analysis, translation, suggestions, the editor chat, the phone's SMS answers; images below) run on the service the person chose in Settings › AI Services, with their own key from the Keychain. `GET /api/v1/status` has `providerKeys`: per service whether a key is saved (never the key), what it serves, whether a real call from Drömmer has worked, and which one the text features use. Keys are typed by the person in Settings: never ask for one or pass one on. A service with `"triedWithRealCall": false` is built from its documentation and not yet tried with a real call.

        \(Self.servicesTable)

        ## What Drömmer may need installed

        Nothing is needed to build or present a talk. Some features need one of these; `GET /api/v1/requirements` lists them with `installed` (true, false, or null when Drömmer can't tell). The API never downloads or installs anything: explain, and let the user do it.

        """
        for r in Requirements.all {
            s += "### `\(r.id)`: \(r.name)\n\n"
            s += "- Needed by: \(r.neededBy.joined(separator: ", ")) (\(r.required ? "required" : "optional")).\n"
            s += "- Source: \(r.publisher), \(r.url), \(r.version). Licence: \(r.license.spdx) (\(r.license.url)).\n"
            if let note = r.checksumNote { s += "- Checksum: \(r.checksum ?? "none") (\(note)).\n" }
            switch r.install {
            case .inApp(let w): s += "- Install: the user clicks \(w) in Drömmer; macOS fetches it.\n"
            case .byUser(let steps, let check):
                s += "- Install (the user does this; show the steps and run nothing without their yes):\n"
                for (i, step) in steps.enumerated() { s += "  \(i + 1). \(step)\n" }
                if let check { s += "- Check: `\(check)`\n" }
            }
            s += "- Where: \(r.whereItLives). Remove: \(r.remove).\n\n"
        }
        s += """

        ## Setting up the phone relay

        The phone remote, audience polls and audience SMS need a small server the user runs: Drömmer's own relay (`relay/` in Drömmer's source). Without it everything else works (presenting, the stage, keys and clickers, listening, this API); phones can't reach the Mac directly, not even on the same Wi-Fi. It only forwards AES-GCM packets it can't read; the key travels only in the fragment of the link the phone scans. The full setup guide, with fixed versions, sums, checks, TLS and ports, a Mac without Docker, the SMS bridge, updating and taking it down, is `GET /drommer/relay-setup` (Markdown; the same text as `relay/README.md`); for the user, in plain words, the manual chapter [Setting up your relay](manual/17-setting-up-the-phone-relay.md). It covers the requirements `relay` and `sms-bridge` above. Show the user each step and run it only after their yes: nothing is installed or deployed for the user without asking, and keys are typed or pasted by the user, never passed through you.

        ### Set up a Drömmer relay (quick start)

        For a Linux server with Docker. Each step, its check and why are in `GET /drommer/relay-setup`; run each only after the user's yes. Tried from a fresh clone on 2026-12-02 without Docker (steps 2, 4, 6 with plain HTTP on 127.0.0.1, and 7); the compose path runs the same relay in the same pinned image, and Caddy's TLS needs a real domain, so those two weren't tried here.

        1. **Ask first:** "Do you want your phone as a remote, or audience polls or SMS, during your talks?" No: stop, nothing to install. Yes: the user needs a server their phones reach over the internet (ports 80 and 443 open), a domain whose A (and AAAA) record points at it, and on it `git`, `openssl`, Docker Engine and Docker Compose v2.24.0 or later. Ask before anything that costs money (a server, a domain).
        2. **Get relay/** (only that folder): `git clone --depth 1 --filter=blob:none --sparse https://github.com/fltman/drommer.git drommer-src`, `git -C drommer-src sparse-checkout set relay`, `cp -R drommer-src/relay ~/drommer-relay && cd ~/drommer-relay`. With a tag for the user's Drömmer version (`v` and the version from `GET /api/v1/status`), add `--branch v<version>`.
        3. **Its one dependency:** `docker run --rm -v "$PWD":/relay -w /relay node:26.13.1-trixie-slim@sha256:e6bedef217677b276c591795e169840edd9096dbf13f29df8ef8d1856b8820bc npm ci --omit=dev` → `added 1 package` (ws 8.23.1, pinned in the lock file).
        4. **The secret and the domain:** `( umask 077; echo "RELAY_SECRET=$(openssl rand -hex 32)" > .env; chmod 600 .env )`, then `echo "RELAY_DOMAIN=<domain>" >> .env`. Never print `.env`; check with `cut -d= -f1 .env`.
        5. **Start:** `docker compose up -d`; `docker compose ps` → `relay` and `caddy` running. The relay's own port 4320 is never published; Caddy serves HTTPS with a Let's Encrypt certificate.
        6. **Check** from another computer: `curl -sS https://<domain>/health` → `{"ok":true}`.
        7. **Connect Drömmer:** the user opens Drömmer › Settings › Relay, enters `https://<domain>`, pastes the key from the server's own screen (`grep RELAY_SECRET .env | cut -d= -f2`), and presses Test Connection → "The relay answers and takes this Mac's key". This API can't set the relay or its key (an agent can't point the user's phones at a relay); `GET /api/v1/requirements` then shows `relay` as installed.
        8. **SMS (optional):** add `SMS_KEY` to `.env` the same way, `docker compose up -d`, have the user point their SMS provider's incoming address at `https://<domain>/sms/in/<SMS_KEY>` and enter `https://<domain>/sms/next/<SMS_KEY>` in Settings › Relay under Audience SMS (the guide's "Audience SMS").

        Without Docker (a Mac, or Linux with Node.js 22 or later): `npm ci --omit=dev` in the relay's folder, `node --env-file=.env server.mjs` (it listens on 127.0.0.1:4320), and Caddy in front for HTTPS; the guide's "A Mac" has the checked downloads and launchd.

        """
        s += Coverage.guideSection
        s += """

        ## Changes

        - 2026-12-02 (0.9.0, the first release): a slide's `nextWhenFilmEnds` (a film slide moves on by itself when its film ends, as an intro film); `GET /api/v1/requirements` says whether the relay and its SMS bridge are set up in Settings › Relay; "Set up a Drömmer relay (quick start)" above. The relay and its key are set only in Settings › Relay, never through this API.
        - 2026-11-27: more AI services, from one register as in the other apps (OpenAI, Anthropic, xAI, Google Gemini, Berget, Grunden beside OpenRouter for text; OpenAI, Google Gemini, fal and Hedra beside OpenRouter for images): `GET /api/v1/status` fills `providerKeys`, the guide lists the services, and `generate_image` runs on the image service the person chose.
        - 2026-11-27: a failed job's `error` has `reason` (the same word as its `code`), as an up-front refusal does. A call to a talk that isn't open is checked first for its own shape: a wrong request is answered `400`, not `404`.
        - 2026-11-25: `generate_image` and `describe_image`, paid, with `allowPaid` and `allowUnknownPrice`, as jobs.
        - 2026-11-25: `captions_transcribe`: a film's captions from Jämmer, as a job, for `captions_set`.
        - 2026-11-25: jobs (`GET`/`DELETE /api/v1/jobs/{id}`, `…/result`); the handout as a PDF (`format: pdf`) is the first.
        - 2026-11-25: `redo`; `media_read` (`GET …/media/{asset}`) reads a picture or film back, which is also how an agent edits one in Glimmer or Flimmer; `library_remove` and `library_restore`.
        - 2026-11-25: `captions_set` gives a film its captions (original or a translation), and a slide's `captionTrack` chooses the track the stage shows.
        - 2026-11-25: `GET /api/v1/presentation` has `audience`: phones connected, the poll's code and counts (as the audience sees them), SMS state and the easter egg. Nothing private.
        - 2026-11-25: `GET /api/v1/requirements` lists Apple's speech models and the user's own phone relay; before, it answered an empty list.
        - 2026-11-25: a talk with slides always has one selected; the first slide an agent adds is selected.
        - 2026-11-25 (0.1.0): the first version of this API.

        """
        return s
    }
}
