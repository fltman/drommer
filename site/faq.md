## What is Drömmer?

A native Mac app for talks. You build a talk of slides, each of which can unfold in subslides, and an AI agent can build and change the talk with you. Presenting it on a stage screen, with a presenter view and your phone as a remote, is what comes next.

## What does it need?

macOS 27 or later on a Mac with Apple silicon.

## Is it free?

Yes. Drömmer is free and open source under the MIT License. The source code will be on GitHub from the first release, and the only way to support it is Patreon.

## Does it cost anything to use AI?

The AI features use your own key for the service you choose, and are billed there: OpenRouter, OpenAI, Anthropic, xAI, Google Gemini, Berget or Grunden for text (the editor chat, Translate, material suggestions), and OpenRouter, OpenAI, Google Gemini, fal or Hedra for Generate Image (Describe Image uses OpenRouter). Generate Image and Describe Image ask every time and say the price isn't known in advance. Of these, an agent can ask Drömmer only for the two image steps, and only when it says it may spend money and accepts the unknown price on every call. Transcription with Jämmer, the handout and the stage stay on your Mac and cost nothing.

## What stays on my Mac?

Your talks, your library and your voice. Talks are files on your Mac, the agent API only listens on your Mac (127.0.0.1), and speech is turned into text on your Mac (by macOS or by Jämmer). Drömmer has no account.

What leaves the Mac, and only when you use it: AI features send text (and, for Describe, a picture) to the service you chose, with your own key, after you have said yes to that service; the phone remote and polls go through your own relay, which forwards encrypted packets it can't read (polls send only the question, the answers and the counts); SMS is fetched from your own bridge. Your LinkedIn archive is only read where it lies, and only your own posts are ever sent, and only when you ask.

## Do I need a server?

No. Drömmer runs on its own. The phone remote and audience polls need a small relay that you run yourself (Settings › Phone), and audience SMS your own SMS bridge; without them everything else works, and the app says why those features are off. Drömmer has no servers of its own and never depends on one.

## How do agents drive it?

Copy the line from the window Drömmer shows at launch (or Help › Agent Access) and give it to your agent. It points the agent at a guide that Drömmer serves on your Mac, which explains every call. Changes an agent makes appear in the talk's window and can be undone.

## How do I uninstall it?

Quit Drömmer and move it to the Trash. Its settings and autosaved talks are in ~/Library/Containers/com.brattoo.drommer; remove that folder too if you want them gone. Your saved talks are wherever you saved them.

## Can I use my phone as a remote?

Yes, through your own relay: scan a code in the presenter window and the phone shows your notes and what comes next, and moves the talk. See the manual's Phone and audience chapter. A phone on the same Wi-Fi without a relay isn't possible in this version: a phone's browser can only encrypt on a secure (https) page, which a Mac on a local network can't offer without certificate warnings.

## Can the audience vote or ask questions?

Yes. A poll slide lets the audience vote on their own phones with a six-digit code, and you show the result when you choose. With your own SMS bridge the audience can text questions, shown on the stage with a short AI answer.

## Does Drömmer replace presenter-2?

Yes. It imports presenter-2's talks with their pictures and films (File › Import from presenter-2…), and speaks presenter-2's phone relay protocol, so an existing relay works unchanged.
