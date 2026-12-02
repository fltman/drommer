# Voice and transcription

While you present, Drömmer can listen and help: a short **live insight** on the stage that restates your point, private support in the presenter window and on your phone, a suggested next step, and a library slide when you ask for one. Speech is turned into text on this Mac; the sound never leaves it.

## Listening

Press **Listen** in the presenter window. Only you can turn the microphone on; an agent or another app never can. The first time, macOS asks whether Drömmer may use the microphone; if you said no, Drömmer says where to allow it (System Settings › Privacy & Security › Microphone).

The menu beside Listen says which microphone it uses: **System Microphone** (the one chosen in System Settings › Sound) or one of the Mac's inputs, such as a headset. Drömmer remembers your choice; while that microphone isn't connected, the menu says so and Listen uses the system's. Choosing another while listening starts listening again on it.

The bar says which engine listens ("Listening: …"), and a small level beside it moves with your voice, so you can see the microphone hears you. **Stop Listening** turns it off; nothing you said after that is used.

## Who listens

Two engines on this Mac turn speech into text:

- **For Swedish, Jämmer first,** when it runs on this Mac: its local Pianissimo or KB-Whisper engine. Measured on an invented talk they made 0–4 % word errors against 5–7 % for the Mac's own dictation. When you press Listen, Drömmer sends Jämmer a second of near-silence so its model starts loading before you speak. If Jämmer isn't running, or its setting for the other apps is off, Drömmer says so and uses this Mac.
- **This Mac:** Apple's speech recognition. It comes first for English, with Jämmer after it; for Swedish it uses the dictation engine, whose Swedish model has to be installed.

There is no cloud speech engine. **Settings › Speech** shows which engine would listen for each language and why one isn't there, with **Download Apple's … Speech Model** when this Mac's model for a language is missing. Jämmer shows in its own window that it is working for Drömmer.

## Modes

The **Mode** in the voice bar decides whether Drömmer suggests steps:

- **Manual:** you move; no suggestions.
- **Assisted:** Drömmer may suggest moving on when you clearly make the transition. **Next step?** appears with **Show Next Step**, which moves, and **Not Now**, which drops it. Drömmer never moves by itself, and no suggestion comes while the talk is held. Words that hold you back ("not yet", "don't", "inte", "vänta", "stanna", "håll kvar", "senare") never count as a transition.

## Live analysis

![The presenter window during a talk: the slide "You stay in charge" with the live insight "Agents can test their own work." on it in italics, a quote; beside the next slide, the support card names the kind and has Remove and Insight Now; Live Analysis is on, with a typed rehearsal line](../screens/insight.webp)

**Live Analysis** in the voice bar sends what you say to the text service you chose in Settings › AI Services, as text, never sound, for:

- **Live insight:** a short line (at most about 70 characters) in your own voice, on the stage. Its words gather from the middle one after another, and the one or two your point leans on show in a lighter blue (with Reduce Motion on, the line simply appears). It has to be supported word for word by what you just said; commentary like "the speaker says…", stage directions, questions, numbers you didn't say and the wrong language are filtered out. **Remove** takes it away. The language is set in Talk Settings (*Live insights in*).
  - **Three kinds**, each drawn its own way: a **quote** (your own words, in italics), a **statement** (your point reworded, in bold) and an **insight** (your point distilled hard). A line is only shown as a quote when its words really are among what you said on this step; otherwise it is shown as a statement, whatever the service called it. The presenter window names the kind beside the line.
  - **No repeats on a slide:** the insights already shown on the current slide (the last eight) go to the service as ones not to repeat or resemble, and one that comes back anyway is dropped. A new slide starts afresh; **Remove** doesn't, so a removed insight doesn't come back.
  - **Insight Now** lifts an insight from the last few things you said on this step (up to four), at once, also when you haven't said anything new. It only lifts an insight: it never suggests a move or asks for a library slide. It is off, with the reason as its help, until Live Analysis is on and you have said something on this step; when there is nothing new to lift, it says so.
- **Private support:** a short tip, a question you could ask the audience, and a careful answer when someone asked something (a suggestion to judge, not a checked answer). In the presenter window and on your phone, never on the stage.
- **Next-step suggestions** in Assisted mode.

What it sends: the last few lines of what you said (up to six); for the current and the next slide their title, second line, notes, source text, summary, points, what the picture shows, question and keywords; and the talk's title, brief, customer context and audience, with your name as the speaker. You are asked once per service, and you can take the yes back in Settings. It is free of Drömmer and costs what that service charges your key. Without a key, Drömmer says so and the rehearsal engine works instead.

## Without live analysis: rehearsing

With Live Analysis off, a limited rehearsal engine on this Mac suggests the next step when you say a slide's cue, or a transition phrase with one of its keywords. Nothing leaves the Mac.

To rehearse without a microphone, type a line in **Type a line to rehearse**: it is treated as if you had said it. After each line, a *Heard:* or *Typed:* line shows what was taken in.

## A library slide by asking

Say for example "show the slide about the team" (or "visa sliden om teamet"). Drömmer finds it in your slide library and shows it on top of the talk: → walks through its subslides and then returns, ← returns at once, and **Back to the Talk** returns from anywhere. With Live Analysis on, the text service picks the slide from your library's descriptions (summaries, what the pictures show, sources or notes); with it off, the library's own search on this Mac does. If nothing matches, the stage stays as it is.
