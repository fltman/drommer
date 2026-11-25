# Voice and live insights

While you present, Drömmer can listen and help: a short **live insight** on the stage that restates your point, private support in the presenter window, a suggested next step, and a library slide when you ask for one.

## Listening

Press **Listen** in the presenter window. Only you can turn the microphone on; an agent or another app never can. The bar says which engine listens:

- **This Mac** first: Apple's speech recognition. For English it is ready; for Swedish it uses the dictation engine, whose Swedish model has to be installed.
- **Jämmer** next, when it runs on this Mac: Swedish goes to its KB-Whisper or Pianissimo engine, and the sound never leaves the Mac. If Jämmer's setting for siblings is off, Drömmer says so and goes on without it.
- A cloud service comes last, always asks first, and is never chosen for you.

Settings › Speech shows which engine would listen for each language, and why one isn't there.

## What you get

- **Live insight:** a short line (at most about 70 characters) in your own voice, on the stage. It has to be supported word for word by what you just said; commentary like "the speaker says…", stage directions, questions, numbers you didn't say and the wrong language are filtered out. **Remove** takes it away.
- **Private support:** a short tip, a question you could ask the audience, and a careful answer when someone asked something (a suggestion to judge, not a checked answer). Only in the presenter window.
- **Next step?** In Assisted mode Drömmer may suggest moving on when you clearly make the transition. **Show Next Step** moves; **Not Now** drops it. Drömmer never moves by itself. "Not yet", "wait" or "later" never counts. In Manual mode there are no suggestions.
- **A library slide by asking:** say for example "show the slide about the team". With live analysis on, Drömmer picks the slide from your library and shows it on top of the talk; → walks through its subslides and then returns, ← returns at once.

## Live analysis and rehearsing

**Live Analysis** sends what you say (as text, never sound), the current and next slide's notes and the talk's brief to OpenRouter with your own key (Settings › AI Services). You are asked once; you can take it back in Settings. It is free of Drömmer and costs what OpenRouter charges your key.

With live analysis off, a limited rehearsal engine on this Mac suggests the next step when you say a slide's cue, or a transition phrase with one of its keywords. To rehearse without a microphone, type a line in **Type a line to rehearse**: it is treated as if you had said it, and marked as typed.
