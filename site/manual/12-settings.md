# Settings

**Drömmer › Settings…** (⌘,) has four tabs: AI Services, Speech, Material and Relay.

## AI Services

The text service with its model and chat model, the image service with its image model, and a section for every service: its key (**Remove Key** takes it out of the Keychain), its terms in short with a link to the full terms, and whether you have said yes to sending it text, which you can take back here. A service that hasn't yet been tried with a real call from Drömmer says so in its section. What each feature sends, and when Drömmer asks, is in [AI services, keys and what leaves the Mac](11-ai-services.md).

| Service | Used for | State |
|---|---|---|
| OpenRouter | text, images | tried with a real call |
| OpenAI | text, images | built after the documentation, not yet tried with a real call |
| Anthropic | text | built after the documentation, not yet tried with a real call |
| xAI | text | built after the documentation, not yet tried with a real call |
| Google Gemini | text, images | built after the documentation, not yet tried with a real call |
| Berget AI | text | built after the documentation, not yet tried with a real call |
| Grunden | text | built after the documentation, not yet tried with a real call |
| fal | images | built after the documentation, not yet tried with a real call |
| Hedra | images | built after the documentation, not yet tried with a real call |

*Built after the documentation* means Drömmer follows the service's published API, but nobody has yet made a real, paid call to it from Drömmer. Each costs what that service charges your key.

## Speech

Which engine would listen for each language, and why one isn't there: this Mac's speech recognition (and whether its model for the language is installed, with **Download Apple's … Speech Model** when it isn't) and whether Jämmer is running. See [Voice and transcription](09-voice.md).

## Material

- **LinkedIn Archive:** **Choose Archive Folder…** picks the folder with your archive from linkedinexporter. Drömmer only reads it, where it lies, and only your own posts and articles. **Forget** removes it from Drömmer.
- **Paid Steps:** the ticks that say you understand an image's or a picture description's price can't be shown before it is made, for the image service chosen now. Every paid step still asks each time; Cancel is always the default.

## Relay

- **Relay:** what a relay is for (your phone as a remote, audience polls and audience SMS) and what works without one; the address (`https://…`, no path) and server key of your own relay, the key kept in the Keychain; **Test Connection**, which says whether the relay answers and takes the key; **How to Set Up a Relay** (the manual's chapter) and **Copy Instructions for an Agent** (what an agent you run needs to set one up with you, never the key).
- **Audience SMS:** your SMS bridge's address (kept in the Keychain, since it carries a key) and the number the audience texts.

See [Setting up your relay](17-setting-up-the-phone-relay.md), [Phone and audience](08-phone-and-audience.md) and [Your own relay](16-relay.md).

## Always dark

Every Drömmer window is dark (Settings, sheets and questions too), whatever the Mac's own appearance is; the stage shows the talk's own design.

## The language of the app

Drömmer's menus and windows are in English or Swedish, following the language set for it in System Settings › General › Language & Region › Applications. A talk's own languages are set in Talk Settings.
