# The chat and your material

## Building with the chat

![The talk window with the assistant open on the right: the request "add a closing slide: start small this week, one task, one agent, one review", the answer "Added the closing slide", and the new slide selected in the list and shown in the middle](../screens/chat.webp)

The assistant opens on the right when you click the **Chat** chip at the top right, or press ⌘Return in the omnibar under the slide. At its top it says where it runs (the service and the model, or that no key is saved), and you type at the bottom. It builds and changes the talk with you:

- "Build a 20-minute talk from the brief, using slides from my library"
- "Add a slide with two subslides about the pilot"
- "Make a 10-minute version"

It uses the same operations as the window and agents. It can read your slide library and, when you have chosen an archive, your own LinkedIn posts. Everything it changes in one answer is **one step** in Edit › Undo, named *Changes by Chat*. When the answer is in, the first slide it added (or, if it added none, the first it changed) is selected and shown, and the list scrolls to it, unless you selected another slide while it worked.

- A change it proposes is checked as it comes; one that isn't allowed is refused and it is told why. Nothing changes until it is done, and then all of it or nothing.
- **Stop** stops the chat; nothing it hadn't finished is changed, though a request that had already left may still be charged. If the answer had already come, its changes aren't made either: the chat says so and offers **Apply**, which makes them after all as one step (Edit › Undo takes them back).
- Under each answer: what it actually did ("Done: Add Slide"). A sentence with a number that can't be checked (not in your message, not in the talk) is held back, and the answer says so. If it claims a change that didn't happen, Drömmer shows its own line instead.
- If a message can't be sent, it stays in the field, and **Try Again** sends it again; a missing key gives **Open Settings**.

## What the chat sends

The chat runs on the text service and chat model you chose in **Settings › AI Services**, with your own key. The first time with each service, Drömmer tells you what goes there and asks; you can take the yes back in Settings. Each message sends:

- your message and the conversation so far (up to 60 earlier messages);
- the talk: its slides' titles, notes, summaries and points, and the talk's brief and audience;
- library slides the assistant looks at (their notes and summaries), and excerpts from your own LinkedIn posts when it looks in your archive.

Never sound, and never other people's posts or comments. See [AI services, keys and what leaves the Mac](11-ai-services.md) for every feature.

## Material for your audience

In the slide library (Window › Slide Library), **Suggest for the Talk in Front** proposes library slides and your own posts that would add to the talk for its audience, each with why, an angle, and where it fits. **Add** puts it there; a post becomes a slide with its text as the source, its link, and its stored pictures (the first on the slide, the rest as subslides).

Suggestions send the talk's title, audience, brief and outline, the titles and summaries of up to 120 library slides, and short excerpts of up to 30 of your posts, to the same text service. They ask the same question as the chat the first time.

## Your LinkedIn archive

**Settings › Material › Choose Archive Folder…**: the folder with `linkedin.db` from linkedinexporter. Drömmer reads it where it lies and never writes to it, and only your own posts (not reposts) and articles are ever read. Choosing an archive asks again before the chat may send excerpts from it. **Forget** removes the folder from Drömmer.

## Pictures and translations with AI

These run from the inspector and show their progress in the status band with **Stop**. If one fails, the status band says so with **Try Again** (a paid one asks again, with its price); a missing key names the service, with **Open Settings**.

- **Generate Image…** (inspector › Media): describe the image, optionally starting from the slide's current picture. It runs on the image service you chose in Settings (OpenRouter, OpenAI, Google Gemini, fal or Hedra). A paid call: Drömmer asks first, every time, and says when the price isn't known in advance; Return never starts it, and Cancel is the default. The image lands on the slide and stays in the talk, even if you undo (see Generated Pictures… in [The Studio](03-the-studio.md)). Starting from a picture sends that picture too; on Hedra it is uploaded to Hedra's file storage first, and Drömmer says so.
- **Describe with AI** (inspector › Media): writes what the picture shows into the slide's **What the picture shows** field, in the Notes tab. Live analysis uses it, and so does asking for a library slide by voice. The picture goes to your text service (Settings › AI Services), to its model that can see pictures, so it asks first, every time, with the price.
- **Translate with AI** (inspector › Language): fills the other language's version from the slide's text (title, second line, notes, summary, points, question and cue); you can change it after. It is a paid text request: Stop says it may still be charged. A translation that came back after a Stop isn't put into the slide, but Drömmer keeps it: asking again for the same slide, language and text (after a Stop or an Undo) uses it without paying again, and says so.

The ticks that say you understand an image's or a description's price can't be shown before it is made are in **Settings › Material › Paid Steps**, where you can take them back. Every paid step still asks each time.
