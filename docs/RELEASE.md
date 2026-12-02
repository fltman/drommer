# Release

What has to be true, and what has to be decided, before Drömmer is released. Nothing is built for release, signed,
notarized, fetched, created, uploaded or pushed until Anders says so, in this window, step by step (PLAN §7).

## Dry run of the steps, 2026-11-28 (nothing signed, built for release, fetched or published)

Each release step and each point below, as it stands on b1d8c70. **Klart** = checked here without him; **väntar på
Anders** = waits on his yes or his hand; **saknas** = not there yet (what it needs is said).

| Step | State | What was checked, or what is needed |
|---|---|---|
| 1. Tests green | Klart | `scripts/test.sh` green on b1d8c70: 15 checks (strings, snippets, relay, Debug-only, accessibility, quit buttons, no app deletes, no doubles, local HTTP, GUI in the guest, build lock, agent steps, menu keys, the providers' manual table, the commit gate) and every package suite; commits go through `scripts/commit.sh` (nothing changed during the run). The Debug build has no warnings. |
| 2. Release build | Väntar på Anders | `scripts/build.sh Release` (under the build lock); PLAN lists it among the steps that wait for his yes. Not run. |
| 3. Release binary without test hooks | Klart (the check) · väntar (the run) | `scripts/check-release-binary.sh <Drommer.app>` (new): no `DrommerTest…`, paid stub or debug-API action in any binary, and no `get-task-allow`. Its proof: the Debug build fails it (hooks in `Drommer.debug.dylib`, `get-task-allow`). To run on the Release build of step 2. |
| 4. Signing (Developer ID, hardened runtime, timestamp) | Klart (the script) · väntar på Anders | `scripts/sign-release.sh` (modeled on Jämmer's: Developer ID, hardened runtime on every program, timestamps, no get-task-allow, every program checked, then `check-release-binary.sh`); syntax-checked, not run. Release builds are signed ad hoc today (`CODE_SIGN_IDENTITY "-"`, hardened runtime on). Signing touches his keys: his yes. |
| 5. Notarization and stapling | Klart (the script) · väntar på Anders | `scripts/notarize-release.sh`: refuses with 77 unless `DROMMER_UPLOAD_ALLOWED=yes`; staples, checks, and names Drömmer.app in Drömmer-<version>.zip in NFC; syntax-checked, not run. Which notary profile (his Keychain) is his choice. Uploads to Apple: his yes. |
| 6. Sparkle (updates) | Saknas · väntar på Anders | Drömmer has no Sparkle. Needs: the package fetched and pinned as Glimmer and Jämmer pin it (a download: his yes), release builds only; an EdDSA key made in his Keychain (account `drommer`, on his yes); `SUPublicEDKey` and `SUFeedURL` (`https://drommer.brattoo.com/appcast.xml`) in Info.plist. |
| 7. Appcast | Saknas | Follows Sparkle: a template, then `sign_update` on the notarized archive with his key. |
| 8. Site | Klart (publicerad utan nedladdning) | https://drommer.brattoo.com/, published 2026-11-28 on Anders's word by the coordinator, with "Download coming soon". The strict check passed the same day (zero warnings). |
| 9. GitHub | Klart (public) | https://github.com/fltman/drommer, public, created 2026-11-28 on Anders's word ("skapa ett repo", then "public, cleaned first" and "yes, create and push"). Before the push every commit was scanned (COMFORT 9f7c520: no key or secret file anywhere; the home folder's path and the disk's name in 7 commits), the tree cleaned (73024a9 in the new history), the older commits rewritten on a copy (filter-branch: files and messages), and the 209 rewritten commits scanned again: none with a private path, key or secret; the newest tree identical to the local one. Only main was pushed. Every hash changed; the old history is kept locally as the branch before-public. Pushes after this one wait for his word, as always. |
| 10. Version | Klart | 0.1.0 (build 1), never published. |
| 11. Release notes | Utkast | `docs/release-notes/NEXT.en.md` and `NEXT.sv.md`, with `<VERSION>` for the number. |
| 12. Licences | Klart | Drömmer: MIT (`LICENSE`). Nothing vendored in the app. The relay (`relay/`, run on the user's own server, not bundled) depends on `ws` 8.23.1 (MIT) and Node. Apple's speech models are fetched by macOS. Sparkle (MIT) is the one planned addition. AI services are the user's own, under their terms (Settings shows them, PROVIDERS rule 8). |
| 13. Strings | Klart | 667 keys, each in English and Swedish (`check-strings`). |
| 14. Entitlements | Klart | Sandbox, microphone, app-scoped bookmarks, user-selected files read-write, network client and server (the agent API on 127.0.0.1). No get-task-allow in a release (step 3 checks the signed app). |
| 15. Manual and FAQ | Klart | 16 chapters and the FAQ; the guide (`site/agents.md`) is generated from the register; the providers' table is held to the register (`check-providers-manual`). |
| 16. The film | Väntar på Anders | FILMS.md: his voice and his track (both his yes), and his look at the shots. |
| 17. Signed-app smoke test | Väntar på Anders | After step 5: launch, the splash, a talk from the agent API, present in a window. |
| 18. His manual checks | Klart till största delen | 2026-11-28, points 1–11 and Present→Esc: all ok after two fixes found in the round (Esc ends presenting and the presenter window never opens under the stage; the inspector's cut-off buttons and wrapped labels). Still to see: Delete in the library, the rehearsal line, the microphone level, Show for an agent's change out of sight; 12–15 (his talks, his key, the phone, the film). |

## Anders's manual checks (about 20 minutes, the Debug build, any invented talk of 3+ slides)

1. Hover over chips, the slide list and the presenter's buttons: each lights up, the pointer is an arrow.
2. Tab through the Studio and the presenter: the focus ring shows and never jumps by itself.
3. Slide list and library: a click selects, a double click opens or uses.
4. Drag a slide and press Esc mid-drag: it goes back. Drag reorder: it lands where dropped; ⌘Z undoes it in one step.
5. Drop a .zip on the slide: the not-allowed pointer, nothing changes. Drop a picture on the inspector or the margin: a new slide.
6. 30+ slides: drag one to the list's bottom edge: the list scrolls by itself.
7. Space on a slide with a picture: Quick Look (list and library). Delete in the library: asks, Cancel is the default.
8. With the network off: Generate Image, Describe and Translate fail with Try Again; without a key, Open Settings.
9. Agent splash (Help › Agent Access): Copy is filled like Close; ⇧⌘C copies; "Copied" for 2 s.
10. Listen: the microphone level moves with your voice. A web slide that can't load: its address with a globe.
11. An agent changes a talk in a background tab: the front window says so, with Show.
12. Import one or two of your presenter-2 talks (File › Import presenter-2 Talk…): slides, media and notes come over.
13. Your key (paid, on your yes): Listen with Live Analysis a minute; one Generate Image; one Describe.
14. The phone through your relay: scan the QR code, vote in a poll, send a question.
15. The film's shots look right to you.
