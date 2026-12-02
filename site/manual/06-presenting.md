# Presenting

When you present, the audience sees the **stage**: on a projector or second screen, or in a window when you rehearse. You see the **presenter window**: what the audience sees now, what comes next, your notes, the time, and the buttons that move the talk.

## The check before presenting

Choose **Play › Present** (⌥⌘P), or the **Present** chip. A short check comes first:

- **Stage:** the screen the audience sees. With a second screen or a projector connected, Drömmer picks it and the stage fills it, over its menu bar, with the pointer hidden. *In a window on this screen* puts the stage in a window instead, for rehearsing on one screen.
- **Sound:** the output films play through.
- **Steps:** how many steps the talk has, and how many are skipped. **Present** is greyed out when there are no steps.
- **Media:** whether every image and film is there; a missing one is said, and its slide shows without it.
- **Flashing:** how many films may flash more than three times a second, because some viewers can have seizures. The inspector names the film and where the flashing starts. Drömmer shows your film as it is; it only says so. Web pages can't be checked; look at those yourself. Drömmer's own effects never flash that fast, and the stage takes at most three changes a second however fast the talk is moved.
- **Web pages:** slides that show a web page need the internet.

**Present** freezes the talk as it is: changing it in its window afterwards doesn't change what the audience sees. The presenter window opens where you left it, but never under the stage: if that place is on the screen the stage now fills, it opens on another screen.

## The presenter window

![The presenter window during a poll slide: the step menu, the time and the time of day at the top, the poll's controls under them, the voice bar with Listen and the microphone menu, the current slide large, the next one on the right with On the Stage below it, the notes, and Back, Hold, Black, Stop Timer and Next along the bottom](../screens/polls.webp)

- **At the top:** the step ("Step 4 of 5"), which is also a menu of every step: choose one to go straight there (a subslide is indented under its slide, the step you are on has a checkmark), the time against the talk's planned length (the timer starts with the talk; **T** stops and starts it), the time of day, who moved the talk last if it wasn't you, **Allow Agent Control**, **Phone**, **Start Over** (the round arrow) and **Stop Presenting**. Start Over is for a rehearsal: after you confirm, the talk goes back to its first step, the timer starts again from 0:00, and what was said, suggested or held is forgotten, without leaving presenting; Timer on Stage and Calm Motion stay, and so do a poll's results. A poll slide adds its own row (see [Phone and audience](08-phone-and-audience.md)).
- **The voice bar:** **Listen**, the Manual or Assisted mode, **Live Analysis**, and a field to type a line when you rehearse (see [Voice and transcription](09-voice.md)). After Listen, a *Heard:* or *Typed:* line shows what was taken in.
- **In the middle:** what the audience sees now, large, and the next step on the right. A link slide's address, and a web slide's page, are there under the notes to open in your browser on this screen.
- **Under it:** the slide's private notes and question.
- **At the bottom:** **Back**, **Hold**, **Black** and the timer as chips (lit while they are on), a **Play/Pause Film** chip on a film slide (with where the film is, its length and how long is left beside it), and **Next**, the large blue button on the right. While a film waits, Next reads **Start Film**. During a library slide you asked for, **Back to the Talk** appears. Each button says its key when you hold the pointer over it.
- **On the Stage**, under the next step: **Timer on Stage** shows the audience the time too, in the stage's lower left corner, with the planned length after it; it has a pause sign while the timer is stopped and turns red past the planned time. **Calm Motion** makes the stage move as with Reduce Motion for the rest of the talk, whatever the Mac is set to: slides change plainly, and backgrounds and background films stand still. Both last until you stop presenting, and through Continue the Talk.

## Keys

| Key | Does |
|---|---|
| → ↓ space Page Down | Next step (a clicker works) |
| ← ↑ Page Up | Back |
| H | Hold: the picture stays |
| B | Black stage (and back) |
| K | Play or pause the film |
| T | Start or stop the timer |
| 1 | The easter egg (see [The stage](07-the-stage.md)) |
| Esc or ⌘. | Stop presenting |

The keys work with the presenter window or the stage in front. While the easter egg runs, Esc stops the egg; the next Esc stops presenting. A key held down moves once, not again and again. A focused field keeps every key; a focused button keeps Space, and a slider or a segmented control keeps the arrows; a clicker's Page Down and Page Up always move the talk. The same commands are in the **Play** menu while presenting (Next Step, Previous Step, Hold, Black Stage, Start or Stop Timer, Play or Pause Film, Listen); the menu shows no single-letter shortcut there, so the letters never leave a text field.

## Films

A film that doesn't start by itself waits on its slide without controls: the first **Next** (reading *Start Film*) starts it, the one after moves on. Films play with sound, without a click, and K pauses and plays. A film starts when its picture is on the stage, so a step skipped while a change was waiting never sounds.

## Stopping, and continuing after a crash

If the stage's screen goes away during the talk (a projector cable pulled out), the stage steps aside into a small window behind the presenter window, so you keep your notes, and the presenter window says so; when that screen comes back, the stage fills it again. While you present, the Mac's display doesn't go to sleep or start the screen saver, however long you stay on one slide; that ends when you stop. **Stop Presenting** (Esc or ⌘. with the stage or the presenter window in front, the button, or closing the presenter window) closes the stage and ends the talk. In a text field, such as the rehearsal line, Esc only leaves the field.

If Drömmer stops while presenting (it crashes, the Mac restarts, or you quit it), the next start asks in a small window whether to **Continue the Talk**: the stage opens on the same step, the timer is stopped at its time (counting the time Drömmer was away, if it was running), and a film waits for you before it plays again. Its images and films come from the saved talk; if that talk has been moved or deleted since, the slides whose media can't be found show without it, and the presenter window says how many. **Start Over** forgets it, and starting another talk puts the question away. The menus keep working while it is open.

While you present and move through the talk, the talk you edit isn't autosaved in the middle of it, so a save never takes time from the stage: the autosave waits until you stop presenting, or until a minute has passed without a step change (Hold doesn't count as one). File › Save… (⌘S) still saves at once, and so do closing the talk and quitting.

## Agents during a talk

Agents and the other apps can't move a talk you are presenting until you turn on **Allow Agent Control** in the presenter window. It is off at every start, and you can turn it off at any time. An agent can never start presenting, open the stage or start the microphone. When one moves the talk, the presenter window says who.

## With VoiceOver

The presenter window tells VoiceOver what changes in the talk, whoever changed it: a key, a clicker, the presenter's buttons, your phone, an agent or your voice. A new step is said as "Step 3 of 12: its title", a library slide asked for by voice as "Library slide: its title", and a new live insight as "Insight:" and its words. Hold and black on and off are said, and so are the timer starting and stopping, two minutes left of the planned time (in a talk planned for more than five minutes) and the planned time being up. A poll on the stage is said as it opens and as its result is shown or hidden. When an agent made the change, "Requested by" and its name are said with it, as one announcement.

## More

Entrances, the terminal intro, film captions and the hidden easter egg are in [The stage](07-the-stage.md); the phone remote, audience polls and SMS in [Phone and audience](08-phone-and-audience.md); listening and live insights in [Voice and transcription](09-voice.md).
