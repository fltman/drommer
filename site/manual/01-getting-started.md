# Getting started

Drömmer is a Mac app for talks. You build a talk out of slides, and each slide can unfold in subslides. You present it with the stage on a projector or second screen while the presenter window on your own screen shows your notes, what comes next and the time. An AI agent you run yourself, or the assistant built into Drömmer, can build and change the talk with you, in a window you can see.

Drömmer needs macOS 27 or later on a Mac with Apple silicon. It is free and open source.

![The Drömmer talk window: the slide list on the left, the selected slide in the middle as the audience will see it, the inspector on the right, the omnibar under the slide and the status band along the bottom](../screens/studio.webp)

## The first window

When you open Drömmer, a new, empty talk opens in a window. A small window in front, **Welcome to Drömmer**, shows a line of text to give an AI agent, with **Copy**. Close it, or turn off **Show at launch**; it stays under **Help › Agent Access** (see [Agents and the API](13-agents.md)).

The talk window has three parts:

- the **slide list** on the left, with subslides indented under their slide;
- the **selected slide** in the middle, the way the audience will see it, with the **omnibar** under it, where you describe a change or type a command;
- the **inspector** on the right, where you fill in the selected slide: its title, picture or film, QR code, notes and other language.

Along the bottom runs a slim **status band**: the address agents use, who asked for the last change, any work in progress with **Stop**, and how many slides and subslides the talk has.

## Your first talk

1. **Add a slide:** Slide › Add Slide (⇧⌘N). It goes after the selected slide, or at the end.
2. **Give it a title** in the inspector's Slide tab, and a picture: drag an image file onto the slide in the middle, or choose one in the Media tab.
3. **Add a subslide:** with a slide selected, choose Slide › Add Subslide (⌥⇧⌘N). Subslides are steps inside a slide that unfold the same thought.
4. **Write your notes** in the Notes tab. Only you see them, never the audience.
5. **Save:** File › Save… (⌘S). A talk is one `.drommer` file with its images and films inside. Drömmer also saves as you work, and File › Revert To shows earlier versions.
6. **Present:** Play › Present (⌥⌘P). A short check comes first, then the stage and the presenter window open (see [Presenting](06-presenting.md)).

Every change is one step in Edit › Undo (⌘Z), named after what it did.

## Other ways to build a talk

- **The assistant:** click the **Chat** chip at the top right and describe what you want: "Build a 20-minute talk from the brief" (see [The chat and your material](04-chat-and-material.md)).
- **Your own agent:** give it the line from Help › Agent Access (see [Agents and the API](13-agents.md)).
- **The slide library:** reuse slides you kept from other talks (see [The Studio](03-the-studio.md)).
- **presenter-2:** if you used Drömmer's web prototype, File › Import presenter-2 Talk… brings a talk over (see [Importing from presenter-2](05-importing.md)).

## What stays on your Mac

Your talks, your library and your voice stay on your Mac. Drömmer has no servers and no account. The AI features run on a service you choose, with your own key, and Drömmer asks before anything goes there for the first time; [AI services, keys and what leaves the Mac](11-ai-services.md) lists exactly what is sent, and when.
