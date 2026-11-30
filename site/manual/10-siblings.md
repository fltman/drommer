# Glimmer, Flimmer and Jämmer

Drömmer is one of four free apps for your Mac: **Glimmer** for images, **Flimmer** for video, **Jämmer** for audio, and Drömmer for talks. Each works on its own. When more than one is installed, they help each other, on this Mac only.

## Edit in Glimmer and Edit in Flimmer

Select a slide with a picture and choose **Slide › Edit in Glimmer** (or a film and **Slide › Edit in Flimmer**); the same buttons are in the inspector's Media tab. Drömmer writes a working copy and opens it in the sibling, linked to Drömmer. Save it there (⌘S, "Save Back") and the new version comes back to the slide as one step that **Edit › Undo** takes away. The original stays in the talk; nothing is overwritten. Choosing the command again for the same picture brings the sibling's window forward with your work in it.

A film that comes back from Flimmer is a new film, so the old film's captions don't come with it; transcribe it again if you need them (see [The stage](07-the-stage.md)).

**Which copy opens:** a copy of the sibling that is already running. Otherwise the newest version installed; with equal versions, the one in Applications; then the most recently built. When Drömmer can't read the copies' versions (the sandbox often can't), macOS's own choice for that app decides. A Debug build of Drömmer only works with Debug builds of its siblings.

If the sibling isn't installed, Drömmer says so.

## Jämmer for speech and captions

For Swedish, Drömmer asks Jämmer to turn your speech into text when Jämmer is running (see [Voice and transcription](09-voice.md)), and a film's captions can be transcribed by Jämmer (see [The stage](07-the-stage.md)). Both go through Jämmer's local API on this Mac; the sound never leaves it. Jämmer shows in its own window that it is working for Drömmer, and its settings can turn off work for the other apps.

## What the siblings can ask of Drömmer

The same as any agent: make and change talks through the agent API (see [Agents and the API](13-agents.md)). The window names them: "Requested by Flimmer". Like an agent, a sibling can never start presenting, open the stage or start the microphone, and can move a talk being presented only while you have turned on **Allow Agent Control**.
