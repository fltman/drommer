## What is Drömmer?

A native Mac app for talks. You build a talk of slides, each of which can unfold in subslides, and an AI agent can build and change the talk with you. Presenting it on a stage screen, with a presenter view and your phone as a remote, is what comes next.

## What does it need?

macOS 27 or later on a Mac with Apple silicon.

## Is it free?

Yes. Drömmer is free and open source under the MIT License. The source code will be on GitHub from the first release, and the only way to support it is Patreon.

## Does it cost anything to use AI?

Nothing in this version calls a paid service. When AI features arrive, the ones that cost money use your own key (for example OpenRouter), ask before every paid step with its price, and say so when a price isn't known in advance.

## What stays on my Mac?

Everything. Your talks are files on your Mac, and the agent API only listens on your Mac (127.0.0.1). Drömmer has no account and sends nothing anywhere.

## Do I need a server?

No. Drömmer runs on its own. When the phone remote and audience polls arrive, they will need a small relay that you run yourself if you want them; everything else works without it.

## How do agents drive it?

Choose Help › Agents… and give your agent the line shown there. It points the agent at a guide that Drömmer serves on your Mac, which explains every call. Changes an agent makes appear in the talk's window and can be undone.

## How do I uninstall it?

Quit Drömmer and move it to the Trash. Its settings and autosaved talks are in ~/Library/Containers/com.brattoo.drommer; remove that folder too if you want them gone. Your saved talks are wherever you saved them.
