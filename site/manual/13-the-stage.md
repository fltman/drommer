# The stage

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

**Try** under the Transition menu plays the chosen entrance between two of the talk's own pictures, as the stage will. Every entrance takes under a second. With **Reduce Motion** on (System Settings › Accessibility › Display) steps change without movement.

## The terminal intro

A slide whose media is a **terminal** shows a prompt being typed in green phosphor, 20 letters a second in lines that a room can read, with any part between `<mark>` and `</mark>` highlighted. Then it shows "Thinking" for five seconds (or holds one second when Thinking is off) and moves on to the next step by itself, unless the slide says not to. It waits while the talk is held or the stage is black. Reduce Motion shows whole lines at the same pace.

## Film captions

A film can have captions: what is said in it, with times, and translations. A film slide shows one track over the film (the original or a translation), drawn on top and never burned into the film. In the inspector's Media tab, a film slide has **Captions** (Off, Original or a translation) and **Transcribe with Jämmer**: Drömmer takes the film's sound and Jämmer turns its speech into captions on this Mac, once, in the talk's spoken language; While it works, the window's status band says so with **Stop**, whichever slide you are on; Stop also stops the work in Jämmer. If Jämmer had already finished when you pressed Stop, its captions are put on the film and Drömmer says so; Edit › Undo takes them off. It needs Jämmer running with transcription for the other apps turned on in its settings (Drömmer says so if it isn't). An agent can ask for the same transcription (`captions_transcribe`), give a film its captions with `captions_set` and choose the track with the slide's `captionTrack` (see the agent guide).

## The easter egg

Press **1** while presenting (or the egg on the phone): the stage corrupts, a red eye watches for half a minute, and the talk comes back. It has no sound in this version. A second press while it runs does nothing; moving to another step ends it. Reduce Motion keeps the colours and the eye without the flicker.
