## What is Drömmer?

A native Mac app for talks. You build a talk of slides, each of which can unfold in subslides, and present it on a stage screen while a presenter window shows your notes, what comes next and the time. An AI agent you run yourself, or the assistant built into Drömmer, can build and change the talk with you. Your phone can be the remote, and the audience can vote from theirs.

## What does it need?

macOS 27 or later on a Mac with Apple silicon.

## Is it free?

Yes. Drömmer is free and open source under the MIT License. The source code is on GitHub at [github.com/fltman/drommer](https://github.com/fltman/drommer), and the only way to support it is Patreon.

## Does it cost anything to use AI?

Only what your chosen service charges your own key. The text features (the chat, live analysis, Translate, suggestions and SMS answers) run on OpenRouter, OpenAI, Anthropic, xAI, Google Gemini, Berget AI or Grunden; Generate Image runs on OpenRouter, OpenAI, Google Gemini, fal or Hedra; Describe with AI uses the text service, on its model that can see pictures. Generate Image and Describe ask every time, with the price or that it isn't known in advance. An agent can ask Drömmer only for those two image steps, and only when it says it may spend money and accepts the unknown price on every call. Transcription, the handout, the stage and the agent API stay on your Mac and cost nothing.

## What stays on my Mac?

Your talks, your library and your voice. Talks are files on your Mac, the agent API only listens on your Mac (127.0.0.1), and speech is turned into text on your Mac (by macOS or by Jämmer). Drömmer has no account and no servers.

What leaves the Mac, and only when you use it: AI features send text (and, for Describe and for Generate Image from a picture, that picture) to the service you chose, with your own key, after you have said yes to that service; the phone remote and polls go through your own relay, which forwards encrypted packets it can't read (polls send only the question, the answers and the counts); SMS is fetched from your own bridge. Your LinkedIn archive is only read where it lies, and only excerpts of your own posts are ever sent, when the chat or suggestions use them. The manual's chapter [AI services, keys and what leaves the Mac](manual/11-ai-services.html) lists every case.

## Where are my keys kept?

In your Mac's Keychain, never in a file, a log or a talk, and each is sent only to its own service. Agents can't read them; the agent API only says whether one is saved.

## Do I need a server?

No. Drömmer runs on its own. The phone remote and audience polls need a small relay that you run yourself (Settings › Relay), and audience SMS a bridge, which the same relay can be; without them everything else works, and the app says why those features are off. The relay and a step-by-step guide are in Drömmer's source, and the manual's chapter [Your own relay](manual/16-relay.html) explains it.

## How do agents drive it?

Copy the line from the window Drömmer shows at launch (or Help › Agent Access) and give it to your agent. It points the agent at a guide that Drömmer serves on your Mac, which explains every call. Changes an agent makes appear in the talk's window and can be undone. An agent can never start presenting, open the stage or turn on the microphone, and it moves a talk you present only after you allow it.

## How do I uninstall it?

Quit Drömmer and move it to the Trash. Its settings and autosaved talks are in ~/Library/Containers/com.brattoo.drommer; remove that folder too if you want them gone. Keys stay in the Keychain until you remove them (Settings › AI Services › Remove Key, or the Keychain Access app). Your saved talks are wherever you saved them.

## Can I use my phone as a remote?

Yes, through your own relay: scan a code in the presenter window and the phone shows your notes and what comes next, and moves the talk. See the manual's [Phone and audience](manual/08-phone-and-audience.html) chapter. A phone on the same Wi-Fi without a relay isn't possible in this version: a phone's browser can only encrypt on a secure (https) page, which a Mac on a local network can't offer without certificate warnings.

## Can the audience vote or ask questions?

Yes. A poll slide lets the audience vote on their own phones with a QR code or a six-digit code, and you show the result when you choose. With an SMS bridge the audience can text questions, shown on the stage with a short AI answer.

## Does Drömmer work in Swedish?

Yes. The app is in English and Swedish, following macOS's language for it. A talk can have an English and a Swedish version of every slide, and Drömmer listens in both; for Swedish it uses Jämmer's local engines when Jämmer runs.

## Does Drömmer replace presenter-2?

Yes. It imports presenter-2's talks with their pictures and films (File › Import presenter-2 Talk…), and speaks presenter-2's phone relay protocol, so an existing relay works unchanged.
