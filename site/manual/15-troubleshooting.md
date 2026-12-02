# Troubleshooting

## Talks and the window

**A talk won't open.** Drömmer says why: the file may have been saved by a newer Drömmer, or a media file may be missing from inside it.

**The window is in the wrong language.** Drömmer follows the language set for it in System Settings › General › Language & Region › Applications. A talk's own languages are in File › Talk Settings….

**A command is greyed out.** Hold the pointer over it: it says why, for example "Select a slide first."

**A dropped file did nothing.** Drömmer takes images and films. Other files show the not-allowed pointer, and the status band says how many were left out.

## Presenting

**Present is greyed out in the check.** The talk has no steps, or every slide is skipped.

**The stage opened on the wrong screen, or in a window.** Choose the screen under **Stage** in the check before presenting. *In a window on this screen* is for rehearsing.

**A film doesn't play.** A film that doesn't start by itself waits for Next (it reads *Start Film*). If its file is missing, the check said so, and the slide shows without it.

**A web slide shows its address with a globe.** The page didn't load on this Mac (no network, or the address is wrong). The stage shows the address rather than a white page.

**The terminal intro doesn't move on.** It waits while the talk is held or the stage is black, and when the slide's **Go On by Itself** is off; press → to go on.

**A film shows no captions.** The slide's captions are off, or the film has none yet: see [The stage](07-the-stage.md).

**Drömmer asks to Continue the Talk.** It stopped while you were presenting. **Continue the Talk** opens on the same step; **Start Over** forgets it.

## Listening

**Listen says Drömmer may not use the microphone.** Allow it in System Settings › Privacy & Security › Microphone.

**Swedish isn't heard well.** Start Jämmer and turn on its work for the other apps, or install Apple's Swedish speech model in Settings › Speech.

**No live insights come.** Turn on **Live Analysis** in the voice bar. It needs a key for your text service and your yes to text requests; without them Drömmer says so and the rehearsal engine works instead.

## AI

**An AI step failed.** Generate Image, Describe with AI and Translate say so in the window's status band, with **Try Again**, which runs the same step again (a paid one asks again, with its price). A missing key names the service, with **Open Settings**.

**The chat couldn't send.** Your message stays in the field; **Try Again** sends it again. A missing key gives **Open Settings**.

**The chat or suggestions ask what may be sent.** That is the first time with that service: see [AI services, keys and what leaves the Mac](11-ai-services.md).

## Phone, polls and SMS

**Connect Phone says the relay couldn't be reached.** Check the relay's address and server key in Settings › Relay, and that the relay is running (`https://<your relay>/health` answers `{"ok":true}`). **Try Again** connects again. The talk goes on on this Mac either way; when the relay comes back the phone reconnects by itself.

**Connect Phone says to set up a relay first.** Enter your relay in Settings › Relay; see [Your own relay](16-relay.md).

**The phone says the code isn't active, or the room is full.** Each talk, and each **New Code**, makes a new room; a room takes four phones. Scan the code in the window again.

**Open Voting says the relay couldn't be reached.** Polls use the same relay as the phone; see above.

**A poll slide has no poll controls.** The question is over 180 characters, an answer over 80, or two answers are the same.

**SMS says the bridge answered HTTP 401 (or another number), or returned a web page.** The bridge's address in Settings › Relay is wrong or lacks its key. Drömmer tries again every five seconds while SMS is on.

**SMS shows messages without an answer.** Answers need a key for your text service and your yes to text requests. Without them the messages still show.

## Agents and the other apps

**The status band says "Agent API off".** Ports 9004 and 9401–9419 are all taken by other programs; Help › Agent Access says so. Quit the other copy of Drömmer, or the program using those ports, and open Drömmer again.

**An agent's change was refused.** The agent gets the reason in words, naming the parameter or the slide; nothing in the talk changes when a request fails.

**An agent can't move the talk I'm presenting.** Turn on **Allow Agent Control** in the presenter window. It is off at every start.

**Edit in Glimmer says Glimmer isn't installed.** Install Glimmer (or Flimmer for films). A Debug build of Drömmer only opens Debug builds of its siblings.

**Transcribe with Jämmer says Jämmer isn't running.** Open Jämmer and turn on transcription for the other apps in its settings.
