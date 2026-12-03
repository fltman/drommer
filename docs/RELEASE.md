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
| 6. Sparkle (updates) | Klart | Sparkle 2.10.1, pinned by its SHA-256 as Jämmer (`scripts/fetch-sparkle.sh`, fetched 2026-12-02 on his yes, not committed), embedded and signed, its licence in the app; `SUFeedURL` https://drommer.brattoo.com/appcast.xml; sandboxed: `SUEnableInstallerLauncherService` and the `-spks`/`-spki` mach-lookup names; Drömmer › Check for Updates…; the updater never starts in Debug, nor without `SUPublicEDKey`; `sign-release.sh` signs Sparkle inside out; `check-sparkle.py` holds it all. The EdDSA key made 2026-12-02 in his Keychain (account drommer, on his yes; he backs up the private half); `SUPublicEDKey` 3vw+RtJQc95kftxraUEIBrCsnoBsnQyWQ8r8gIECyp4=. |
| 7. Appcast | Mall klar | `Config/appcast-template.xml` with 0.9.0, its download `Dr%C3%B6mmer-0.9.0.zip` (NFC, percent-encoded, checked); `sign_update --account drommer` on the notarized zip fills in the signature and length. |
| 8. Site | Klart (publicerad utan nedladdning) | https://drommer.brattoo.com/, published 2026-11-28 on Anders's word by the coordinator, with "Download coming soon". The strict check passed the same day (zero warnings). |
| 9. GitHub | Klart (public) | https://github.com/fltman/drommer, public, created 2026-11-28 on Anders's word ("skapa ett repo", then "public, cleaned first" and "yes, create and push"). Before the push every commit was scanned (COMFORT 9f7c520: no key or secret file anywhere; the home folder's path and the disk's name in 7 commits), the tree cleaned (73024a9 in the new history), the older commits rewritten on a copy (filter-branch: files and messages), and the 209 rewritten commits scanned again: none with a private path, key or secret; the newest tree identical to the local one. Only main was pushed. Every hash changed; the old history is kept locally as the branch before-public. Pushes after this one wait for his word, as always. |
| 10. Version | Klart | 0.9.0 (build 2), the first release (Anders, 2026-12-02); 0.1.0 was never published. |
| 11. Release notes | Klart | `docs/release-notes/0.9.0.en.md` and `0.9.0.sv.md` (the drafts, numbered on the release branch). |
| 12. Licences | Klart | Drömmer: MIT (`LICENSE`). Sparkle 2.10.1 (MIT, with bsdiff's and SUSignatureVerifier's BSD-2 notices) embedded, its LICENSE in the app as Sparkle-LICENSE.txt. The relay (`relay/`, run on the user's own server, not bundled) depends on `ws` 8.23.1 (MIT) and Node. Apple's speech models are fetched by macOS. AI services are the user's own, under their terms (Settings shows them, PROVIDERS rule 8). |
| 13. Strings | Klart | 750 keys (2026-12-02), each in English and Swedish (`check-strings`). |
| 14. Entitlements | Klart | Sandbox, microphone, app-scoped bookmarks, user-selected files read-write, network client and server (the agent API on 127.0.0.1). No get-task-allow in a release (step 3 checks the signed app). |
| 15. Manual and FAQ | Klart | 16 chapters and the FAQ; the guide (`site/agents.md`) is generated from the register; the providers' table is held to the register (`check-providers-manual`). |
| 16. The film | Väntar på Anders | FILMS.md: his voice and his track (both his yes), and his look at the shots. |
| 17. Signed-app smoke test | Väntar på Anders | After step 5: launch, the splash, a talk from the agent API, present in a window. |
| 18. His manual checks | Klart till största delen | 2026-11-28, points 1–11 and Present→Esc: all ok after two fixes found in the round (Esc ends presenting and the presenter window never opens under the stage; the inspector's cut-off buttons and wrapped labels). Still to see: Delete in the library, the rehearsal line, the microphone level, Show for an agent's change out of sight; 12–15 (his talks, his key, the phone, the film). |

## 0.9.1 (build 3), 2026-12-03
Anders, 2026-12-03 (in the coordinator's chat): release the series' four bug-fix versions. Two fixes since 0.9.0,
nothing else: text set through accessibility (Voice Control) reaches every field (9769741), and every text field has
a name, with e2e-a11y failing one without (7d52e18).
| Step | |
|---|---|
| Release branch | `release/0.9.1` from main: version 0.9.1 (3), app.json version and download, agents.md, the appcast with 0.9.1 first and 0.9.0 unchanged, the notes |
| The gate | `scripts/test.sh` and the commit gate green on the branch (b698fe0); `check-sparkle` holds the newest item to 0.9.1 (3) |
| Built and signed | Developer ID Application: Brattoo AB (V783A2L763), on Anders's yes in this window (2026-12-03: "Yes, all three": signing, notarization, the appcast's signature); hardened runtime everywhere, no get-task-allow; `check-release-binary.sh`: no Debug-only hooks (33 debug actions read from the source); the app says 0.9.1 (3) |
| Notarized | profile `brattoo-notary`: Accepted (submission 4edac87f-2980-4a14-9023-167f99493fce), stapled, Gatekeeper "Notarized Developer ID" |
| The archive | `build/release-signed/Drömmer-0.9.1.zip` (NFC name), 5,671,893 bytes; unzipped fresh: Gatekeeper accepted (Notarized Developer ID), `codesign --verify --deep --strict` and `stapler validate` pass, 0.9.1 (3) |
| Appcast | `sign_update --account drommer` on the zip; verified with `sign_update --verify`, a changed signature refused; 0.9.1 (3), length 5671893, Thu, 03 Dec 2026 01:19:27 GMT, first; 0.9.0 (2) unchanged below |
| Smoke test of the signed app | from the zip: launched in front; 0.9.1 and com.brattoo.drommer over the agent API, no debug block, the debug route 404; the splash; a two-slide talk from the agent API; Play › Present, the preflight, presenting in a window; Stop Presenting; Quit with the talk thrown away |
| Publish folder | `build/publish-0.9.1`: `appcast.xml` (0.9.1 first, 0.9.0 unchanged from v0.9.0), `releases/Drömmer-0.9.1.zip` (identical to the notarized one), `releases/notes/0.9.1.en.html` and `.sv.html`, and `site/` (52 files) built from release/0.9.1 with `--prod --strict --self drommer --src` (no warnings; the download is Dr%C3%B6mmer-0.9.1.zip). Not published: the coordinator publishes on Anders's word |

## 0.9.0 (build 2), 2026-12-02

| Step | |
|---|---|
| Release branch | `release/0.9.0`: 4be72c3 (version, app.json version and download, agents.md, the appcast template, the notes), ccabfec (Info.plist's version from the build settings: it said 1.0 (1) until then) |
| The gate | `scripts/test.sh` and the commit gate green on the branch; `check-sparkle` holds the appcast's newest item to 0.9.0 (2) |
| Built and signed | Developer ID Application: Brattoo AB (V783A2L763), on Anders's yes; Sparkle signed inside out; hardened runtime everywhere, no get-task-allow; `check-release-binary.sh`: no Debug-only hooks (33 debug actions read from the source) |
| Notarized | on Anders's yes, profile `brattoo-notary`: Accepted (submission 8e6dc204-c39c-435f-aa75-d1adabe863aa), stapled, Gatekeeper "Notarized Developer ID" |
| The archive | `build/release-signed/Drömmer-0.9.0.zip` (NFC name), 5,646,887 bytes; unzipped fresh: Gatekeeper accepted, `codesign --verify --deep --strict` and `stapler validate` pass |
| Appcast | `sign_update --account drommer` on the zip (on Anders's yes); verified with `sign_update --verify`, a changed signature refused; 0.9.0 (2), length 5646887, Wed, 02 Dec 2026 08:45:20 GMT |
| Smoke test of the signed app | from the zip: launched in front with the splash; version 0.9.0 and bundle id com.brattoo.drommer over the agent API, no debug block, the debug route 404, the 0.9.0 guide served; a two-slide talk from the agent API; Play › Present, the preflight, presenting in a window; Stop Presenting; Quit with the talk thrown away |
| Anders's own checks | asked in the window and not answered there; **waived by Anders** when he gave the word to publish ("Ja, publicera nu", in the coordinator's chat): Listen with Live Analysis, one Generate Image, the phone through a relay, one of his presenter-2 talks, Delete in the library, the rehearsal line, the microphone level, Show for an agent's change |
| Published | 2026-12-02 on Anders's word, by the coordinating session: tag v0.9.0 on 8b7a924 with the branch release/0.9.0; the GitHub release https://github.com/fltman/drommer/releases/tag/v0.9.0 (the zip named Drommer-0.9.0.zip there); drommer.brattoo.com with all 56 files identical, the appcast with 0.9.0 and the zip served (5,646,887 bytes); the hub lists Drömmer as released. Merged back into main (ec9b66e). |

## Release readiness, 2026-12-02 (Anders: "then I think we finish the apps"; no new features)

What still stands between today's main and a signed, notarized Drömmer a stranger can download and use, most
important first. Each waits for Anders; nothing here is started without his word in this window.

1. **Updates: Sparkle and the appcast** (rows 6–7). Built on main (the coordinator's call, 2026-12-02), and the key
   made in his Keychain on his yes (2026-12-02); its public half is in Info.plist.
2. **The release itself** (rows 2–5, 17): the Release build, `check-release-binary.sh` on it (it now reads all 33
   debug actions from the source; the Debug build fails it, as it must), Developer ID signing, notarization and
   stapling, then the signed-app smoke test. Scripts ready; his keys and yes.
3. **Publication**: the GitHub release with the notarized zip, the site's download link in place of "Download coming
   soon", the appcast; push of what is local. His word.
4. **The AI services**: only OpenRouter has worked from Drömmer with a real call; nine are built after their
   documentation and say so in Settings. Try them with his keys (paid), or ship them labelled as they are.
5. **His remaining checks** (row 18): Delete in the library, the rehearsal line, the microphone level, Show for an
   agent's change out of sight; his own presenter-2 talks; a minute of Listen with Live Analysis and one Generate
   Image on his key; the phone through a relay.
6. **Untried on real hardware**: the stage stepping aside when its screen goes (c4ac980; a second screen and two
   minutes), and the relay's compose and HTTPS path on a real server and domain (the quick start was proved from a
   fresh clone without Docker, 07609be).
7. **The package's name** (PLAN §6: `Drömmer.app` like Jämmer, or `Drommer.app`), asked when the release nears.
8. **The film**: his voice and his track. It doesn't hold back the app.

Done without a decision since 2026-11-28 (see git log): a film that sometimes didn't start (fa056e1), the display
kept awake while presenting (18c2fb1), the stage stepping aside when its screen goes (c4ac980), the relay in Settings
with Test Connection, a quick start and plain words in the manual (07609be), always dark and ws 8.23.1 for the
relay's high-severity advisory (6184d62), the release notes brought up to date.

Small, not blocking: the microphone's permission text is English only (no Swedish InfoPlist.strings); the presenter-2
importer's warnings are English only (the package has no catalogue).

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
