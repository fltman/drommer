# Glimmer, Flimmer and Jämmer

Drömmer is one of four apps for your Mac; they talk to each other only through their local APIs, on this Mac.

## Edit in Glimmer and Edit in Flimmer

Select a slide with a picture and choose **Slide › Edit in Glimmer** (or a film and **Slide › Edit in Flimmer**); the same buttons are in the inspector's Media tab. Drömmer hands the sibling a working copy, which opens there linked to Drömmer: save it there (⌘S, "Save Back") and the new version comes back to the slide as one step that **Edit › Undo** takes away. The original picture stays in the talk; nothing is overwritten. Choosing the command again for the same picture brings the sibling's window forward with your work in it.

Drömmer opens a copy of the sibling that is already running, or else the newest installed. A Debug build of Drömmer only works with Debug builds of its siblings.

## Jämmer for speech and captions

A film's captions can be transcribed by Jämmer too (see [The stage](12-the-stage.md)).


For Swedish, Drömmer asks Jämmer to turn your speech into text when Jämmer is running (see [Voice](09-voice.md)). Jämmer shows in its own window that it is working for Drömmer, keeps neither the sound nor the text, and can be told not to in its settings.

## What the siblings can ask of Drömmer

The same as any agent: open and change talks through the agent API (see [Agents](03-agents.md)). They are named in the window as "Requested by …". Like an agent, a sibling can never start presenting, open the stage or start the microphone, and can move a talk being presented only while you have turned on Allow Agent Control.
