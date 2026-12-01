# Performance notes (so the same thing isn't hunted twice)

Measured with the 250-slide invented talk (`scripts/perf.sh`, `e2e-perf.sh`, `e2e-probe.sh`), in the guest copy, under
the GUI lock. Numbers are from the Debug build unless said.

## Settled

- **Saving a big talk** (2026-11-26): a save after a small edit 6107 → about 116 ms (unchanged media files are
  hard-linked, the write runs on another thread); a new talk's first write of 60 MB in 80–140 ms with no main-thread
  stall; autosave waits while a talk is presented and moving (AutosaveHold).
- **Next on the stage**: no frame gap over 50 ms per 20 Nexts once pictures are decoded ahead and the picture cache is
  held to 192 MB.
- **The NSTableView reentrancy line at open** ("reentrant operation in its NSTableView delegate"): it comes from the
  slide List itself and depends on the number of rows, not on any part of it. The gathered round of 2026-11-26 20:35:
  250 slides give one line in every case (every part, no part, selection, plain style or commands alone, and the List
  made a run-loop turn later); 10 slides give none. The move, menu, drop and overlay modifiers were ruled out earlier.
  Accepted as one harmless AppKit log line at open (coordinator 2026-11-26); not to be hunted again.
- **Opening the presenting windows in two steps** (present-start #2 (e), 83c9056, reverted in ae818ef): present.windows
  went from 145 ms to 18.8 ms (the stage's view 22.8 ms, the presenter's 86.0 ms on later turns), but the worst frame
  gap at Present stayed (574 ms against 0.48–0.53 s before). The time is elsewhere: preflightAppeared 122 ms,
  presenterAppeared 263 ms after Present.
- **The preflight sheet's audio check** (9049459, round 2 2026-11-27): present.preflightAppeared 122 → 47.1 ms. The
  output device is read at launch and on change, off the main thread, so it is no longer in Present's path at all
  (preflight.audio isn't among the steps at Present); preflight.counts 4.6 ms.
- **Memory per Present/Stop: a cache that fills, not a leak** (2026-11-27/28; e2e-probe's heap snapshots, then its
  bisect, da3bd43). Each Present/Stop added four picture-sized blocks (3.7 MB each: 1280 × 720 × 4, the probe talk's
  photos) to DefaultPurgeableMallocZone, about 14 MB a cycle, the same with 10 slides as with 250, with CoreGraphics'
  image-data cache growing alongside (rip_image_data_key_retain +24 with the 24 blocks); no image object grew. The
  blocks stop at 32 (113 MB) at the eighth Present and stay there: cycles 8 to 15 added nothing, malloc in use 160.5 →
  160.2 MB. Every earlier run stopped at cycle 8, so it read as a leak. Nonvolatile (VOLATILE 0 in vmmap): macOS swaps
  it rather than discarding it. So Drömmer carries up to ~113 MB more after about eight Presents, once.
  Ruled out on the way: the hitch meter, the phone, polls, SMS and credits; the colour conversion of the pictures
  (a17f47c, kept: pictures decoded into the screen's colour space) and NSImage drawing (c3fb8fd, kept: one CGImage
  shared by the views). Which view's drawing fills the cache wasn't credited (the ceiling came before the decisive
  segments); not chased further (coordinator 2026-11-28: 113 MB once on a 16 GB Mac doesn't justify another run; if it
  comes back, it is a code question). Stack logging stays lite in the sandboxed guest, also with
  MallocStackLoggingDirectory in its container. e2e-probe's criterion is now "levels off": malloc in use under 2 MB
  more per cycle over cycles 8–12 of twelve.

- **The first frame at Present: the check sheet's close** (2026-11-30, `scripts/e2e-present-frame.sh`, the 250-slide
  talk, six Presents per run with the frame gaps and step timings reset before each). Pressing Present in the check
  before presenting closed the sheet first, and AppKit closes a sheet inside `orderOut`/`endSheet` on the main thread:
  present.sheetClose 265 ms every time, whatever `animationBehavior` or `animationResizeTime` say (both tried; neither
  changed it). Then start() (present.windows 20–330 ms) and the first Core Animation commit (present.firstCommit, from
  start to the end of that commit, 60–420 ms) came on top. Now the stage starts first and the sheet closes a second
  later, on a still slide: the worst gap in the first 0.8 s went from 428–449 ms to 247–262 ms (Presents 2–4, with the
  presenter window), 676 → 583 ms for the first Present after launch, 345–365 → 77–121 ms with the stage alone. The
  sheet's 265 ms is still there, a second later, where nothing on the stage moves visibly. SwiftUI's layout passes
  (timed per window as layout.<View>) are not the cost: 0.03–0.25 ms each.

- **The moving background ran every window's layout at the display's rate** (2026-11-30, `scripts/e2e-present-idle.sh`:
  an invented four-slide talk, layouts per second per window, the app's CPU and frame gaps on a still slide and during
  one Glide). Its TimelineView (minimum interval 1/30 s) ticked every window's SwiftUI layout about 244 times a second,
  in every open window, talk window included: 22 % CPU presenting a still slide, 8.8 % with only the talk window open;
  with the background held still, 0.8 % and one layout a second (the clock). Now a moving background is Core Animation
  layers (MovingBackgroundLayers: radial lights on endless keyframe animations along the same path, started where the
  clock puts them so every window shows the same phase), which the render server moves alone: 22 → 0.8–1.4 % CPU and
  244 → 1 layout a second on a still slide, 8.8 → 0.6–1.0 % for the talk window. During an entrance the cost is the
  entrance's own (about 150 layouts a second, 26–39 % CPU for its second, as before). Single slow frames during an
  entrance (67–432 ms) turned up in some runs, in a different variant each run, also with the background held still
  (drawn exactly as before); none in the same variant the next run: load from elsewhere on the Mac, not the layers.
  ImageRenderer can't draw an AppKit view, so the flash tests' sampler and the swirl's snapshot draw the background
  with SwiftUI (environment `stageBackgroundLayers` false).

- **The first frame at Present: the presenter window waits for the stage's first commit** (2026-12-01,
  `AB=1 scripts/e2e-present-frame.sh`: ten Presents of the 250-slide talk in one session, alternating A and B so both
  share the Mac's state). present.windows split into its parts showed the presenter's (its window 6, its view's
  hosting 22–61, showing it 11–26 ms) built in the same turn as the stage, so the stage's first frame waited for it.
  Now the presenter window is built just after the stage's first Core Animation commit (a one-shot observer after
  Core Animation's own; nothing if a Stop or a new Present came in between). A (same turn, as before) against B
  (after the commit): the stage appeared 79–147 ms after Present (median 87) against 41–51 (median 41); the first
  commit 104–194 against 46–58 ms; the presenter window appeared 79–147 (median 87) against 68–83 ms (median 69), so
  not later; the worst gap in the first 0.8 s 106–201 (median 119) against 74–148 ms (median 81). Still in Present's
  path: the stage's own hosting (12–16 ms) and the check sheet's close a second later (264 ms, above), where nothing
  on the stage moves. The A/B stays as Debug switches (`presenter-same-turn`, `presenter-after-commit`).
- The session journal on every Next (2026-12-01, looked at again): the whole talk (~390 KB of JSON for the 250-slide
  talk) is encoded and written atomically on the main thread at each change. e2e-perf measured it at 3.4–3.5 ms a
  step (40 Nexts, worst 5 ms), against 7.6 ms for decoding the next picture. Left as it is: it can't be seen, and a
  write on another queue would have to be ordered against the journal's removal at Stop (a late write would bring back
  a Continue question for a talk that ended), which costs more than it saves. If the talk ever grows the write past a
  frame, the talk can be written once at Present and only the state at each step.

## Open

- Nothing open about Present's first frame. If it is chased again, the stage's hosting (present.windows.stageHost)
  is what remains on the stage's path.
