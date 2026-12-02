# The stage

The stage is what the audience sees: the slide's title and picture or film over the talk's background, with each step entering in its own way. It never shows your notes, the brief, the customer context or anything else private; it is built only from what is meant for the room.

![The stage in a window: the opening slide "Agents at Work, what changes when AI does the work, not just the answering" over its picture, a drawn wave of light on deep blue](../screens/stage.webp)

## Backgrounds

The talk's background is set in **File › Talk Settings… › Look**: Mist, Aurora, Depth, Dusk, Graphite or Black, with its colour strength. Moving backgrounds drift slowly (over more than a minute); turn off **Moving** for a still one. With **Reduce Motion** on (System Settings › Accessibility › Display) the background stands still.

## Entrances

Each step enters the stage with the talk's entrance (**File › Talk Settings… › Transition**), or the slide's own (inspector, Slide tab):

- **Automatic** follows the story: Morph within a slide and its subslides, a quiet Dream Light around QR codes and web pages, and otherwise a rotation of Cinematic, Glide, Portal, Prism and Dream Light between sections.
- **Morph**: titles, pictures and QR codes that both steps have glide to their new places.
- **Particle Swirl**: the picture bursts into a swirl of particles that gathers into the next one. A film or a web page gets Dream Light instead.
- **Dream Light**: soft focus and a long breath.
- **Glide**: a sweep with depth, in the direction you are going.
- **Portal**: the next picture opens from the middle.
- **Prism**: a diagonal cut with a sweep of light.
- **Cinematic**: the picture opens like a wide horizon.

A step to or from the terminal intro always gets Dream Light, so the opening stays quiet. **Try** in Talk Settings plays the chosen entrance between two of the talk's own pictures, as the stage will. Every entrance takes under a second. With Reduce Motion on, steps change without movement.

The stage takes at most three changes a second however fast you move: press → quickly and it catches up calmly instead of flashing. None of Drömmer's effects flash more than three times a second.

## Pictures, films and web pages

- A picture or film fills the whole stage with **Fill the Stage**.
- A film plays with sound. Unless it starts by itself, it waits for Next (see [Presenting](06-presenting.md)). **Blurred Copy Behind** puts a soft, blurred copy of the film behind it. **Next When the Film Ends** moves the talk on to the next step by itself as the film ends, for an intro film; it waits instead while the talk is held or black. A presenter-2 intro film comes in with it on.
- A background film plays silently behind any slide.
- A web page loads on this Mac from its address when its slide is shown. If it can't load (no network, or the address is wrong), the stage shows the address with a globe instead of a white page.
- A QR code sits in the corner you chose.

## The terminal intro

A slide whose media is a **terminal** shows a prompt being typed in green phosphor, 20 letters a second in lines that a room can read, with any part between `<mark>` and `</mark>` highlighted. Then it shows "Thinking" for five seconds (or holds one second when **Show Thinking… After** is off) and moves on to the next step by itself, unless **Go On by Itself** is off. It waits while the talk is held or the stage is black. As it types, the Mac plays a quiet key click, made by Drömmer itself, not a recording; it is silent while the talk is held or black, and with Reduce Motion or Calm Motion. Reduce Motion shows whole lines at the same pace.

## Film captions

A film can have captions: what is said in it, with times, and translations. A film slide shows one track over the film (the original or a translation), drawn on top and never burned into the film.

In the inspector's Media tab, a film slide has **Captions** (Off, Original or a translation) and **Transcribe with Jämmer** (**Transcribe Again with Jämmer** once it has captions): Drömmer takes the film's sound and Jämmer turns its speech into captions on this Mac, in the talk's spoken language. While it works, the window's status band says so with **Stop**, whichever slide you are on; Stop also stops the work in Jämmer. If Jämmer had already finished when you pressed Stop, its captions are put on the film and Drömmer says so; Edit › Undo takes them off.

It needs Jämmer running with transcription for the other apps turned on in its settings; Drömmer says so if it isn't. An agent can ask for the same transcription (`captions_transcribe`), give a film its captions with `captions_set`, and choose the track with the slide's `captionTrack` (see the [guide for agents](../agents.md)).

## The easter egg

Press **1** while presenting (or the egg on the phone): the stage slowly corrupts, a red eye watches for more than half a minute, and the talk comes back by itself, about a minute after it began. It has no sound in this version. A second press while it runs does nothing; moving to another step or starting a film ends it. Reduce Motion keeps the colours and the eye without the flicker. Its bands change three times a second at most.
