# Agents

Drömmer has a small local API that any agent you run yourself can use: Claude Code, Codex, or another that can make HTTP requests on your Mac. Drömmer shows the line to give your agent when it starts, and again under **Help › Agent Access**; **Copy** (⇧⌘C) puts it on the clipboard. Turn off **Show at launch** if you don't want the window each time. **Help › Agent Guide** opens the guide the agent reads, in your browser.

- The API listens only on your Mac, on port 9004 (or the first free port up to 9419 when another copy has it). The status band at the bottom of the window shows the address.
- An agent can open a talk, add images and films, and add, change, move, duplicate and delete slides and subslides, all in a window you can see. One request is one step in Edit › Undo.
- When another app in the series makes a change, the status band says "Requested by" and its name.
- An agent reaches what the window does: the slide library, the handout (as a web page or a PDF), undo and redo, a film's captions from Jämmer, and reading back a picture to edit it in Glimmer. What it can't do, and why (the stage, the phone and the microphone are yours; keys never go through the API), is listed in the guide.
- Longer work an agent starts (a PDF, captions, an image) shows in the status band of every talk window with **Stop**.
- While you present, an agent can see where the talk is and, only after you turn on **Allow Agent Control** in the presenter window, move it (next, back, a given step, hold, black stage, the timer, the film). It is off at every start.
- Drömmer never starts presenting, opens the stage or starts the microphone for an agent.
- Two things an agent can ask for cost money on your own key: generating an image (on the image service you chose in Settings) and describing one (on OpenRouter). Drömmer refuses them unless the agent says it may spend money and accepts that the price isn't known in advance, so a good agent asks you first. While one runs, the talk window shows it with **Stop**. A picture or description you paid for stays in the talk even if you undo the step.

The full guide, with every call, is what your agent reads: [the guide for agents](../agents.md).
