# Drömmer <VERSION>

The first release of Drömmer, a native Mac app for talks: build them, rehearse them and present them, alone or with
an AI agent at your side. The fourth app in the Brattoo series, beside Glimmer, Flimmer and Jämmer. Free and open
source (MIT). Requires macOS 27 or later on Apple silicon.

## What it does

- **Talks with slides and subslides.** A slide list with subslides you can show or skip, a canvas, an inspector,
  pictures, films, web pages, QR codes and polls, six moving backgrounds, and transitions from Dream Light to
  Particle Swirl. A slide library keeps slides to reuse in other talks.
- **Present on a second screen.** The stage on its own screen (or in a window, for rehearsing), the presenter's
  window with the slide, the next one, your notes and the timer; keys and clickers; hold and blackout. If the Mac
  restarts mid-talk, Continue the Talk picks up where you were.
- **Listen while you talk.** Your Mac transcribes (Apple's on-device speech, or Jämmer for Swedish); assisted
  navigation suggests the next step and you confirm; big live insights in your own words on the stage, and private
  support that only you see.
- **The audience joins from their phones**, through a relay you run yourself: the phone as a remote, polls with live
  results, and questions by SMS, shown on the stage with a short AI answer.
- **An editor chat and AI help.** Build or change a talk by asking (every answer is one undo step), suggestions from
  your library and your own LinkedIn archive, translation, picture descriptions, and Generate Image. Text runs on the
  service you choose (OpenRouter, OpenAI, Anthropic, xAI, Google Gemini, Berget or Grunden), images on OpenRouter,
  OpenAI, Google Gemini, fal or Hedra, each with your own key.
- **Agents can drive it** through a local API on 127.0.0.1 (the guide is served by the app); it never starts the
  microphone or opens the stage. **Works with Glimmer and Jämmer**: edit a picture in Glimmer, get a film's captions
  from Jämmer.
- **A handout** for the audience as a web page or a PDF, and import of talks from presenter-2.

## Good to know

- Your keys stay in the Keychain and go only to the service they belong to. Paid steps ask first, every time, with
  the price or with a plain "the price isn't known in advance".
- What leaves your Mac is said before it leaves, once per service: text to the AI service you chose, never sound.
- Services other than OpenRouter are built after their documentation and say so in Settings until a real call from
  Drömmer has worked.
- Local models in Ollama are offered only once one passes Drömmer's own test in Swedish and with tools; none has yet.
- English and Swedish; Drömmer follows your Mac's language.
