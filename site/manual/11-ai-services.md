# AI services, keys and what leaves the Mac

Drömmer has no AI of its own and no servers, and you need no account. The AI features run on a service you choose, with your own key, and are billed by that service. This chapter says which features use which service, how keys are kept, and exactly what leaves your Mac and when.

## Choosing a service

![Settings › AI Services: the text service OpenRouter with its model and chat model and List Models buttons, and the image service with its image model; under them OpenRouter's key, saved in the Keychain, with Remove Key](../screens/settings-ai-services.webp)

In **Drömmer › Settings… › AI Services** (⌘,):

- **Text:** the service, the **model** and the **chat model**. Type a model's name, or click **List Models** to choose from the service's own list. The text service runs the chat, live analysis, Translate with AI, suggestions and SMS answers, and **Describe with AI**, on a model of that service that can see pictures (named in the question before it sends).
- **Images:** the service for **Generate Image** (OpenRouter, OpenAI, Google Gemini, fal or Hedra) and its image model.

Below that, every service has its own section with its key (**Remove Key** takes it out of the Keychain), its terms in short with a link to the full terms, and whether you have said yes to sending it text. The services and their state are listed in [Settings](12-settings.md).

## Keys

- A key is kept in your Mac's **Keychain**, never in a file, a log or the talk, and is sent only to its own service.
- Agents never see keys: the agent API has no way to read or set one.
- Tests and the guest copies Drömmer's own checks use have no keys.
- Removing Drömmer doesn't remove the keys: use **Remove Key** for each service first, or delete them in the Keychain Access app.

## Asking first

- **Text** goes to a service only after you have said yes to that service. The first feature you use there (the chat, Translate, suggestions or live analysis) tells you what goes and asks. Choosing a LinkedIn archive asks again before the chat may send excerpts from it. You can take each yes back in Settings › AI Services.
- **Paid pictures** (Generate Image, Describe with AI) ask every time, with the price, or say that the price isn't known in advance. Cancel is the default and Return never starts one.
- **Agents** can ask for a paid picture only when they say they may spend money and accept an unknown price; no question is shown then, so a good agent asks you first (see [Agents and the API](13-agents.md)).

## What leaves the Mac

| Feature | What is sent | To | When it asks |
|---|---|---|---|
| The chat | your message and up to 60 earlier ones; the talk's slide titles, notes, summaries and points, its brief and audience; library slides it looks at; excerpts of your own LinkedIn posts it looks at | the text service | once per service (again after choosing an archive) |
| Live analysis | what you said, as text (up to six recent lines); for the current and next slide: title, second line, notes, source text, summary, points, what the picture shows, question, keywords; the talk's title, brief, customer context, audience and your name | the text service | once per service, when you turn it on |
| A library slide by voice, with live analysis on | your library's descriptions: summaries, what the pictures show, sources or notes | the text service | under live analysis |
| Translate with AI | the slide's title, second line, notes, summary, points, question and cue | the text service | once per service |
| Suggestions | the talk's title, audience, brief and outline; titles and summaries of up to 120 library slides; excerpts of up to 30 of your posts | the text service | once per service |
| SMS answers | the audience member's message, and the talk's public text (titles, second lines, summaries, points) | the text service | needs your earlier yes to that service |
| Describe with AI | the picture, as a JPEG of at most 1568 pixels on its longest side | the text service, its model that sees pictures | every time, with the price |
| Generate Image | your description, and the slide's picture if you start from it (on Hedra uploaded to its file storage, kept an hour) | the image service | every time, with the price |
| AI credits | your OpenRouter key, to read what is left | OpenRouter | once a minute while presenting, when an OpenRouter key is saved |
| List Models | the key, where the service needs it | that service | when you click |
| The phone remote | encrypted packets the relay can't read | your relay | when you connect a phone |
| Polls | the question, the answers and the counts | your relay | when you open voting |
| Audience SMS | requests for the next message | your SMS bridge | while SMS is on |
| Web slides | a request for the page | the page's address | when the slide is shown |
| A speech model | macOS downloads it from Apple | Apple | when you click Download |

What never leaves: sound (speech is turned into text on this Mac, by macOS or by Jämmer), your talks' files, other people's posts or comments, and keys other than to their own service. The agent API and Jämmer's work stay on this Mac (127.0.0.1).

## Terms to know

Each service costs what it charges your key, and has its own terms. Some to know:

- **Google**'s API is for professional or business use, and in the EEA, Switzerland and the UK only its paid services may be used.
- **fal**'s terms ask that apps integrating fal be authorized by fal in writing, and uploads to fal's storage are public by default, so Drömmer sends pictures as data and never uses that storage.
- **Hedra** takes only material of yourself and gets a licence to what is made; a picture you start from is uploaded to Hedra's file storage first (kept an hour), and Drömmer says so before it goes. Its API terms say a customer may not build it into an app and that customer content may be used for training.

Read the full terms from each service's section in Settings before you use it.
