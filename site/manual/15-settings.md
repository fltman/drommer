# Settings

**Drömmer › Settings…** (⌘,) has four tabs.

## AI Services

Drömmer has no AI of its own. The chat, live analysis, translation, suggestions and SMS answers run on the **text service** you choose at the top of this tab, with the **model** and the **chat model** you pick (type one, or click **List Models** to choose from the service's own list). **Generate Image** runs on the **image service** you choose under it (OpenRouter, OpenAI, Google Gemini, fal or Hedra), with the image model you type; **Describe with AI** uses OpenRouter.

Below it, every service has its own section: its key (kept in the Keychain, never in a file or a log, and sent only to that service), a line saying whether a real call from Drömmer has worked yet, the service's terms in short with a link to the full terms, and whether you have said yes to sending it text. You can take that yes back here.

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

Each costs what that service charges your key. Some terms to know: Google's API is for professional or business use, and in the EEA, Switzerland and the UK only its paid services may be used; fal's terms ask that apps integrating fal be authorized by fal in writing, and uploads to fal's storage are public by default, so Drömmer sends pictures as data and never uses that storage. Hedra takes only material of yourself and gets a licence to what is made; a picture you start from is uploaded to Hedra's file storage first (kept an hour), and Drömmer says so before it goes. Its API terms say a customer may not build it into an app and that customer content may be used for training.

## Speech

Which engine would listen for each language and why one isn't there: this Mac's speech recognition (and whether its model for the language is installed) and Jämmer.

## Material

- **LinkedIn Archive**: the folder with your archive from linkedinexporter. Drömmer only reads it, where it lies, and only your own posts and articles.
- **Paid Steps**: the ticks that say you understand an image's or a picture description's price can't be shown before it is made. Every paid step still asks each time; Cancel is always the default.

## Phone

- **Relay**: the address (https, no path) and server key of your own relay, for the phone remote and audience polls.
- **Audience SMS**: your SMS bridge's address (kept in the Keychain) and the number the audience texts.
