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

## Open

- **Memory per Present/Stop** (round 2, 2026-11-27, 05e1e74's counters, 250 slides, Present → Next ×5 → Stop):
  the footprint grows 11.5 MB per cycle from cycle 2 to 8 (97.2 → 177.3 MB), and it is the malloc heap: mallocInUse
  36.9 → 159.4 MB, about 14.3 MB per cycle, mallocAllocated the same (real allocations, not fragmentation). Flat:
  graphics (1.8–1.9 MB), media (0), CALayers (605–609), windows (3), pictures (0), PacedStage (0), hosting (2),
  StagePlayer (4). Without the hitch meter: 95.5, 111.8, 121.7 MB, the same slope, so not the meter. Ruled out: GPU
  surfaces, AV, layers, windows, the picture caches. About 57 KB per slide per cycle, so a guess to test, not a finding:
  something per slide made at each Present and kept (the session's steps, the journal, the preflight's lists).
  Next: the same cycles with the 10-slide talk (does the slope scale with slides?), then counters for what is kept.
- **The first frame at Present** (round 2): present.windows 202.8 ms; presenterAppeared, presenterStageAppeared,
  stageAppeared and nextAppeared all at 250.2 ms, in the same turn, so the split doesn't separate them; the worst
  frame at Present is 645 ms (574 before). The time is the first drawing after the views appear (about 400 ms), not
  one view's building. Left as it is for now (coordinator 2026-11-27); if it is chased: a timing at each window's
  first committed frame.
