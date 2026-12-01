# Agents and the API

Drömmer has a small local API that any agent you run yourself can use: Claude Code, Codex, or another that can make HTTP requests on your Mac. Drömmer doesn't start agents and never sees an agent's login. Everything an agent does happens in a talk window you can see, and can be undone.

## Getting an agent started

![The Welcome to Drömmer window: the line to give an agent, which points it at the guide on this Mac, with Copy, Show at launch and Close](../screens/agent-access.webp)

Drömmer shows the line to give your agent when it starts, and again under **Help › Agent Access**. **Copy** (⇧⌘C) puts it on the clipboard; paste it into your agent. It points the agent at a guide that Drömmer serves on this Mac, which explains every call. Turn off **Show at launch** if you don't want the window each time. **Help › Agent Guide** opens the same guide in your browser.

Then ask your agent for what you want: "Build a talk about our pilot from these notes", "Give every slide a Swedish version", "Make the talk fit 15 minutes".

## What an agent can do

- Make a new talk, and work on the talks you have open: add images and films, and add, change, move, duplicate, skip and delete slides and subslides. It can't open or save files on its own; you open the talk, and it works on what is open.
- Use the slide library (search, read, save, add to a talk, remove and put back), make the handout (as a web page or a PDF), undo and redo.
- Ask Jämmer for a film's captions, set captions, and read back a picture so you can edit it in Glimmer.
- See where a talk you present is, and, only after you turn on **Allow Agent Control** in the presenter window, move it: next, back, a given step, hold, black stage, the timer, the film, remove the live insight, and confirm or drop a suggested step. It is off at every start.

One request is one step in Edit › Undo, named after what it did (*Changes by Agent* when it did several things). A request that fails changes nothing, and the agent gets the reason in words, naming the parameter or the slide.

When another app in the series makes a change, the status band says "Requested by" and its name. Longer work an agent starts (a PDF, captions, an image) shows in the status band of every talk window with **Stop**.

## What an agent can't do

- Start presenting, open the stage on a screen, or start the microphone. Those are yours.
- Read or set keys. Keys are typed by you in Settings, and the API only says whether one is saved.
- Connect your phone, or open voting.

## Paid calls

Two things an agent can ask for cost money on your own key: generating an image (on the image service you chose in Settings) and describing one (on your text service, by its model that can see pictures). Drömmer refuses them unless the agent says it may spend money and accepts that the price isn't known in advance, so a good agent asks you first. While one runs, the talk window shows it with **Stop**. A picture or description you paid for stays in the talk even if you undo the step.

## Where it listens

- The API listens only on your Mac (127.0.0.1), on port 9004, or the first free port from 9401 to 9419 when another copy has 9004. The status band at the bottom of the window shows the address.
- Requests from web pages are refused, and every change needs a header that only a program sends, so a web page you visit can't drive Drömmer.
- If every port is taken, the status band says *Agent API off*; see [Troubleshooting](15-troubleshooting.md).

## The guide

The full guide, with every call, is what your agent reads: [the guide for agents](../agents.md). It also explains how an agent can help you set up your own phone relay, step by step and with your yes for each step ([Setting up a Drömmer relay](17-setting-up-the-phone-relay.md)).
