# Agents

Drömmer has a small local API that any agent you run yourself can use: Claude Code, Codex, or another that can make HTTP requests on your Mac. Drömmer shows the line to give your agent when it starts, and again under **Help › Agent Access**; **Copy** (⇧⌘C) puts it on the clipboard. Turn off **Show at launch** if you don't want the window each time. **Help › Agent Guide** opens the guide the agent reads, in your browser.

- The API listens only on your Mac, on port 9004 (or the first free port up to 9419 when another copy has it). The window's footer shows the address.
- An agent can open a talk, add images and films, and add, change, move, duplicate and delete slides and subslides, all in a window you can see. One request is one step in Edit › Undo.
- When another app in the series makes a change, the footer says "Requested by" and its name.
- While you present, an agent can see where the talk is and, only after you turn on **Allow Agent Control** in the presenter window, move it (next, back, a given step, hold, black stage, the timer, the film). It is off at every start.
- Drömmer never starts presenting, opens the stage or starts the microphone for an agent, and nothing it does costs money.

The full guide, with every call, is what your agent reads: [the guide for agents](../agents.md).
