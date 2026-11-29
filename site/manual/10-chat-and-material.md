# The chat and your material

## Building with the chat

The assistant opens on the right when you click the **Chat** chip at the top right, or press ⌘Return in the omnibar under the slide. At its top it says where it runs (the service and the model, or that no key is saved), and you type at the bottom. It builds and changes the talk with you: "Build a 20-minute talk from the brief, using slides from my library", "Add a slide with two subslides about the pilot", "Make the talk shorter". It uses the same operations as the window and agents, it can read your slide library and (when you have chosen it) your own LinkedIn posts, and everything it changes in one answer is **one step** in Edit › Undo, named *Changes by Chat*. When the answer is in, the first slide it added (or, if it added none, the first it changed) is selected and shown, unless you selected another slide while it worked.

- A change it proposes is checked as it comes; one that isn't allowed is refused and it is told why. Nothing changes until it is done, and then all of it or nothing.
- **Stop** stops the chat; nothing it hadn't finished is changed, though a request that had already left may still be charged. If the answer had already come, its changes aren't made either: the chat says so and offers **Apply**, which makes them after all as one step (Edit › Undo takes them back). A message that couldn't be sent stays in the field.
- Under each answer: what it actually did. A sentence with a number that can't be checked (not in your message, not in the talk) is held back, and the answer says so. If it claims a change that didn't happen, Drömmer shows its own line instead.
- The chat uses the text service you chose in Settings › AI Services, with your own key. The first time with each service, you are told what goes there: your messages, the talk's text and brief, and — when the chat looks in your archive — excerpts from your own LinkedIn posts. Never sound, never other people's posts or comments.

## Material for your audience

In the slide library (Window › Slide Library), **Suggest for the Talk in Front** proposes library slides and your own posts that would add to the talk for its audience, each with why, an angle, and where it fits. **Add** puts it there; a post becomes a slide with its text as the source, its link, and its stored pictures (the first on the slide, the rest as subslides).

## Your LinkedIn archive

Settings › Material › **Choose Archive Folder…**: the folder with `linkedin.db` from linkedinexporter. Drömmer reads it where it lies and never writes to it, and only your own posts (not reposts) and articles are ever read. **Forget** removes the folder from Drömmer.

## Pictures and translations with AI

- **Generate Image…** (inspector › Media): describe the image, optionally starting from the slide's current picture. A paid call: Drömmer asks first, every time, and says the price isn't known in advance; Return never starts it. The image lands on the slide and stays.
- **Describe with AI**: writes what the picture shows into the slide's private notes (it helps the chat and live analysis). The picture goes to the service, so it asks first, every time.
- **Translate with AI** (inspector › Language): fills the other language's version from the slide's text; you can change it after. It is a paid request: Stop says it may still be charged. A translation that came back after a Stop isn't put into the slide, but Drömmer keeps it: asking again for the same slide, language and text (after a Stop or an Undo) uses it without paying again, and says so.

The ticks for "the price isn't known in advance" are in Settings › Material, where you can take them back.
