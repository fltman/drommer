# Drommer (visible name: Drömmer)

Native macOS app for talks, the fourth in the Brattoo series with Glimmer (images), Flimmer (video) and Jämmer (audio). Built on Anders's web prototype presenter-2 (read only, never changed). Free and open source (MIT). Start with `docs/START.md`; the plan is `docs/PLAN.md`.

## Build and test

```sh
scripts/test.sh          # the string catalog check, then the package tests (Swift Testing)
scripts/build.sh         # xcodegen + xcodebuild Debug into build/dd (the .xcodeproj is generated, not committed)
~/Projekt/the-apps/tools/with-gui-lock.sh drommer -- scripts/e2e.sh   # the real app, by curl, under the GUI lock
```

- macOS 27, arm64, Swift 6, Xcode 27. AppKit + NSDocument with SwiftUI views (`App/`).
- `Packages/DrommerKit` holds everything testable: `DrommerCore` (talk model, edits, `.drommer` package), `DrommerSession` (live session reducer, stage projection, crash journal), `DrommerAgent` (HTTP parsing and rules, the operation register, the router, the guide).

## Rules that are expensive to break

- **Edits are value changes on `Talk`.** Every change, from a menu, the list or the API, goes through `TalkEdit` and `TalkDocument.apply`; undo is the previous value. API edits are separate undo steps (`UndoManager.separateStep`).
- **One register.** Operations and commands live in `DrommerAgent/Operations.swift`; `GET /api/v1/operations`, the guide (`site/agents.md`), the Slide menu and context menus come from it. Schemas are closed; unknown parameters are refused by name.
- **The stage never sees private fields.** It gets `StageState`/`StageSlide`, built field by field; a test enumerates them.
- **No user-visible text in code.** Words come from `App/Localizable.xcstrings`, generated from `scripts/strings.tsv` by `scripts/make-strings.py`; `scripts/check-strings.py` checks both languages, placeholders, use, and literals.
- **The site guide is generated.** After changing the register or the guide: `DROMMER_WRITE_GUIDE=1 scripts/test.sh`.

## Series conventions

- Technical identifiers are ASCII (`Drommer`, `com.brattoo.drommer`, `/drommer`); "Drömmer" only in `CFBundleDisplayName` and text. Debug is `com.brattoo.drommer.debug`, a visiting test's copy `.debug.guest` (`scripts/guest-copy.sh`, `scripts/guest-clean.sh`).
- Agent API: 127.0.0.1 only, port 9004, then 9401–9419. Non-GET needs `X-Drommer-Agent: 1`; `Origin` → 403; errors `{error:{code,message}}`; a failed step is 422 `step_failed` with `step`. The API never starts the microphone or opens the stage.
- Sandboxed. Keys (later) in the Keychain, never in env, logs or files. Tests run without keys.
- GUI work only under `/tmp/gui-test.lock` (`the-apps/tools/with-gui-lock.sh`) and after `user-idle.sh --atleast 90`; pictures only of Drömmer's own windows; sample material invented.
- Commit locally; no push, release, publication or deploy without Anders's yes. Nothing that downloads, signs for release, notarizes or touches keys without his yes in this window.
- Never read presenter-2's `.env` or `.local/`.
