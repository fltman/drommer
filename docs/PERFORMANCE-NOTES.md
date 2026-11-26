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

## Open

- **Memory per Present/Stop**: the stage pacer's self-capture is fixed (f5cccc3, 4b45f78; PacedStage 0 live after every
  Stop), but the footprint still grows about 10.8 MB per cycle from cycle 2 to 8 with the hitch meter on, with no
  counted object growing (hosting 2, StagePlayer 4, pictures 0). Without the meter three cycles gave 95.0, 108.2 and
  107.5 MB, too few to tell. Next: malloc zone bytes, the IOSurface count and the CALayer count in `debug.memory`.
