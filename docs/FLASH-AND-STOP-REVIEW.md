# Flashing and stopping: a read-only review (2026-11-26)

Asked by the coordinator: everything on Drömmer's stage and windows against the series rule "Inget blinkar mer än tre
gånger i sekunden" (WCAG 2.3.1, three flashes), and every Stop and cancel. Read from the code at d319437, nothing run
(the series is in a memory pause). Nothing is fixed yet; the fixes below wait for the coordinator's word.

**The measure.** WCAG's general flash: a pair of opposing changes in relative luminance of 10 % or more where the
darker is under 0.80, over an area of at least 25 % of a 10° field (on a 1024×768 screen 341×256 px; on the stage
about 2.8 % of the picture, any shape, added up); "three flashes" is six such changes inside any one second. The red
flash threshold counts the same way for saturated red (R/(R+G+B) ≥ 0.8). Transitions below are counted as changes per
second at one point of the picture, then by area.

## Part 1: what can flash

| # | What | Where | Changes / flashes per second | Reduce Motion | Verdict |
|---|---|---|---|---|---|
| 1 | Transitions (Dream Light, Glide, Portal, Prism, Cinema, Morph) | `StageTransitions.swift:20–70`, driven at `StageView.swift:121–149`, 0.75–0.9 s (`:156`) | One monotone change per Next (≤ 2 changes, 1 flash, for a step) | Instant cut (`StageView.swift:59–64`); the background still | **OK for one Next** |
| 2 | **Many Nexts in a second**: key repeat, a clicker pressed fast, the phone, an agent's `goto` | keys `PresentationController.swift:297–316` (no `isARepeat` check, every repeat calls `tap`); every command reaches the stage at once (`show`, `:135`) | A held → or Space repeats at the system key rate (about 12–30/s): each a whole new slide. Light and dark slides in turn give 6–15 flashes a second over the whole picture | Worse: instant cuts, no fade to soften them | **VIOLATES** (as soon as two neighbouring slides differ in brightness) |
| 3 | **Blackout toggled fast** (B held, the phone's Black, an agent) | `Session.swift:292` (`toggle`), stage `StageView.swift:111–112` (0.4 s fade) | Each toggle is a full-picture change towards black; 5+ toggles a second is 2.5+ flashes over 100 % of the picture, black against the slide | Same | **VIOLATES** when repeated; once is OK |
| 4 | **Poll results shown and hidden fast** (the phone's Reveal/Hide, an agent) | `PhoneController.swift:221–222`; the results plate is 92 % black over the whole stage (`StageView.swift:359`) | Each Reveal/Hide is a full-picture change; no limit on how often | Same | **RISK** (needs a person pressing fast; the same remedy as 2) |
| 5 | Particle Swirl | `StageTransitions.swift:168–206` (96×54 cells, turning by up to 2.4 rad plus a quarter turn in 0.9 s), shown at `StageView.swift:83–85` | The picture's mean changes once; but locally, cells of a high-contrast slide (black text on white, stripes, a chessboard) sweep past a point: at 500 px from the centre about 60 cells pass in 0.9 s. Whether neighbouring cells alternate light/dark over 2.8 % of the picture depends on the slide | Not shown (instant cut) | **RISK** for high-contrast slides; to be measured (test F2). The talk's own choice of transition and its own slides: a Studio warning, not a block |
| 6 | Prism's light sweep | `StageTransitions.swift:105–124` | One sweep up and down (white 0.6 at most, screen blend) per transition | Not shown | OK |
| 7 | The easter egg (glitch) | drawing `StageView.swift:430–495`; timing `Session.swift:124–155` | Bands change 3 times a second (`changesPerSecond`, `:146`; `tick` at `StageView.swift:453`); the white 20 % flash once a second for 1/6 s in the surge only (`:152`, drawn `:479`). At a point: band changes at 0, ⅓, ⅔ s plus the flash's end at ⅙ s, with its start on a band change: 4 changes, 2 flashes a second. The red tint is steady. The eye's pulse is smooth (period 2.9 s, `:486`) | Bands still, no flash, no pulse (`:453`, `:465`, `:479`, `:486`) | **OK by design, close to the line** (2 of 3); not yet proven by a sampled test (F3). The red bands count towards the red flash threshold too, at the same rate |
| 8 | Glitch started and stopped fast (the phone's glitch / glitch-stop) | `Session.swift:315–323`: a running glitch can't restart, but stop then start can | Each stop/start puts the red tint and bands on or off; tint 4.5 % (under 10 %), bands up to 30 % | Bands still | **RISK**, small; the same remedy as 2 |
| 9 | Terminal intro: the cursor | `StageView.swift:537` | Blinks once a second (two changes), a block one character in size: far under 2.8 % of the picture | Steady (`:537`) | OK |
| 10 | Terminal: "Thinking" dots, the scan sweep | `StageView.swift:545`, `:565` | Dots change twice a second (small text); the sweep is a 6 % green band every 12 s | Sweep off | OK |
| 11 | Moving backgrounds | `StageBackground.swift:20` | Lights drift over 72–113 s | Still (`:19`) | OK |
| 12 | Insight text | `StageView.swift:93–105` (fade, 0.6 s from `PresentationController`) | One per analysis, seconds apart | Fade only | OK |
| 13 | SMS card | `StageView.swift:393–424`; one card at a time with its own duration (`DrommerRemote/SMS.swift:258`) | One change per card | Opacity only (`:412`) | OK |
| 14 | Poll bars while votes come in | `StageView.swift:336–354` | Only when revealed; a vote changes a bar's length by a little (no animation, small area) | – | OK |
| 15 | The agent splash's breath | `AgentSplash.swift:198–207` | 2 s each way | Off (`:192`) | OK |
| 16 | Talk Settings' Try transition | `SheetsView.swift:277–279` | One transition per press, in a 126 pt preview | – | OK |
| 17 | Recording or live indicators (Listen, Analyzing) | Presenter chips: no `symbolEffect`, no repeating animation anywhere in `App/` | Steady | – | OK |
| 18 | The talk's own media: films, web pages | `StageView.swift:221–260`; films play as they are, web pages as the site draws them | Whatever the film or page does | – | **RISK, the person's own content**: a Studio warning for films (F4); web pages can't be measured, a line in the manual. Animated GIFs show their first frame only (`NSImage` in `Image`), so they don't flash |

## Part 1: the fixes proposed

**F1. The stage takes at most three changes a second** (fixes 2, 3, 4, 8). A `StagePacer` in DrommerSession sits
between the session and the stage window: the presenter window and the journal see every command at once; the stage
gets the newest `StageState` at once if its last change was ⅓ s ago or more, otherwise at the end of that ⅓ s (only the
newest, so five fast Nexts show as two changes: the first and the last). A change is a new step, blackout on/off,
results shown/hidden, glitch on/off. Every path to the stage goes through `show` already, so this is one place. Key
repeat stays on for moving through the talk (people hold → to skip), since the pacer bounds what the audience sees. The
presenter window is not paced (it's the speaker's).
- Test (logic): 20 Nexts in one second → at most 3 stage changes in any second, the last one the 20th step; blackout
  toggled 10 times → at most 3; one Next after a quiet second → shown at once (no delay on a normal press).
- Test (dense sampling): a talk of alternating white and black slides; the pacer's output for 10 Nexts a second,
  rendered with `ImageRenderer` at 60 samples a second (the transition's progress set for each sample, not left to the
  clock), luminance read on a 32×18 grid; the flash counter (below) finds ≤ 3 flashes in any second.

**F2. Particle Swirl measured, and softened if it fails.** A test renders `ParticleSwirl` at 60 progress samples
across its 0.9 s for three hard pairs (black text on white → white on black, a 1-cell chessboard, 8-cell stripes) and
counts. If any fails: blur the cell colours towards their neighbours' while the burst is high (the swirl keeps its
look, the light-dark alternation at a point goes), and test again. If the talk's own slides still fail (measured when
the transition is chosen, on the talk's real neighbouring pairs, in the background), Talk Settings says "Particle
Swirl may flicker between slides X and Y" beside the picker; it is a warning, not a block.

**F3. The glitch proven.** A test calls the overlay's drawing for t = 0…13 s at 60 samples a second (the drawing as a
function of t, out of the `TimelineView`), on a mid-grey and on a white picture, and counts general and red flashes:
both ≤ 3 in every second. Today's numbers say 2; the test keeps them there. With Reduce Motion: 0.

**F4. The person's own films.** When a film is added (or on Check before presenting), frames are read at 10 per second
(`AVAssetImageGenerator`, small), counted the same way; a film over the line gets a warning in the inspector and in the
preflight list ("This film may flash more than three times a second; some viewers can have seizures"). Never a block,
never changed. The manual says the same about web pages.

**The flash counter** (shared by the tests and F2/F4): `FlashCounter` in DrommerStage: frames of relative luminance
on a grid with their times → for each cell the changes of ≥ 10 % (with the darker under 0.80), for each one-second
window the area of cells with more than six changes, and the same for saturated red. Pure and tested on made-up
sequences (a 2 Hz square wave over half the picture passes, a 4 Hz one fails, a 4 Hz one in 1 % of the picture
passes).

## Part 2: does Stop stop, and is paid work kept

| # | What | Where | Stops? | A paid result that came back | Verdict |
|---|---|---|---|---|---|
| S1 | **The window's AI step** (Generate Image, Describe, Translate) after Stop and a new step | `AIActions.swift:60–69`: the task's end clears `model.aiWork` and `model.aiTask` whatever they are now | The old step stops; but when it ends after a newer step has begun, it clears the newer one's Stop and task: that step can't be stopped any more | – | **BUG**. Fix: clear only if `aiWork` is still this step's (as `FilmCaptions.swift:31` already does) |
| S2 | **Translate** is a paid text request but runs as `paid: false` | `AIActions.swift:125` | Yes (the task) | Stop says "Stopped", not "may have been charged"; an arrived translation is dropped | **RISK**. Fix: `paid: true`; whether an arrived translation is kept like a description (COMFORT 59) is the coordinator's call (proposal: keep it in `PaidResults`, not applied) |
| S3 | **Chat Stop** | `ChatController.swift:41` sets a flag; `Chat.swift:113`, `:119` check it between rounds | The request in flight isn't cancelled (it runs and is charged to the end), and a Stop during the last round is never seen: the loop ends and the edits are applied (`Chat.swift:115–117`, then `finish`) | Edits of earlier rounds are dropped on Stop (consistent: nothing is applied) | **BUG** (Stop doesn't stop in the last round). Fix: keep the `Task` and cancel it (URLSession stops; `Chat.swift:208` already maps it to `.canceled`), and check the flag after the loop before returning; "Stopped" says a request may have been charged |
| S4 | **Stop Listening** (and rehearsal) | `VoiceController.swift:133–139` stops the microphone; a turn being transcribed (`:154–166`) and its analysis task (`:190–216`) carry on | The microphone stops; the last turn is still transcribed, and with Live Analysis a paid analysis runs after Stop, and its insight can reach the stage | Not wanted after Stop | **BUG** (a paid call and a stage change after Stop). Fix: `stop()` raises a generation; text and analyses of an older generation are dropped; analysis tasks are kept and cancelled on Stop and on Stop Presenting; `setAnalyzing(false)` |
| S5 | **Captions via Jämmer** | Stop cancels the task (`FilmCaptions.swift:55`), the client sends DELETE to Jämmer (`JammerFile.swift:119–127`, the 2026-11-25 fix) | Yes. But if Jämmer's "done" arrived just before Stop, the window applies the captions after Stop: no `isCancelled` check after the await (`FilmCaptions.swift:37–45`) | Free (Jämmer is local) | **RISK**, small. Fix: check before applying |
| S6 | **Agent jobs** (`DELETE /api/v1/jobs/{id}`) | `Jobs.swift:92–100` cancels the task; generate/describe keep the paid result before looking at the cancel (`AgentServer.swift:210–211`, `:229–230`); `mayHaveBeenCharged` (`Jobs.swift:125`) | Yes | Kept in the talk, not applied | OK |
| S7 | **Generate / Describe in the window** | `AIActions.swift:89`, `:108`: kept (`keepPaid`) before the cancel check | Yes; a cancel mid-response loses the bytes (URLSession), the status says it may have been charged | Kept when it arrived | OK |
| S8 | **The presenting folder's background copy** (new in d319437) | `PresentingMedia.stop` cancels and removes the folder | Yes (tested: `PresentingMediaTests`) | – | OK |

## Order proposed

1. F1 (it removes all three violations at once), with its two tests.
2. S1, S3 and S4 (they don't stop as promised; S4 can also spend money and change the stage).
3. F3 and F2 (prove the glitch; measure the swirl).
4. S2 and S5.
5. F4 (the person's own films), after the rest; it needs a film to try on (an invented one, made with `ffmpeg` from
   generated frames).

## Status (2026-11-26, all unbuilt until the build turn)

| Fix | Commit | Test |
|---|---|---|
| F1 the stage paced, key repeats dropped | 81697fa | `FlashTests` (20 Nexts in a second: > 3 flashes unpaced, ≤ 3 changes paced), `SessionTests` (repeats) |
| S1 a late end leaves a newer step alone | 5b9b9b1 | `WindowStepTests` |
| S3 chat Stop cancels; a late answer kept with Apply | f1d356a | `ChatTests.stopDuringTheLastRoundKeepsTheAnswerUnapplied`, `stopCancellingTheRequest` |
| S4 nothing after Stop Listening | ed52d7e | `ListenGateTests` |
| F3 the glitch proven | 03411c5 | `GlitchFlashTests` (60 Hz over 15 s, grey/white/black, Reduce Motion) |
| F2 the swirl measured | 9e35932 | `SwirlFlashTests` (three hard pairs at particle size); softening and the Talk Settings warning only if a pair fails |
| S2 Translate paid, kept | 1b19508 | `PaidResultsTests.aTranslationThatCameIsKeptForTheSameText` |
| S5 captions done before Stop are used, said so | 8237030 | `JammerStopAfterDoneTests` |
| F4 the person's films | 49e6642 | `FilmFlashTests` (invented films via AVAssetWriter) |
