# The Studio

A talk's window is dark, like the other apps in the series. The selected slide sits in the middle, as the audience will see it, with its speaker notes under it. Panels float over the dark background: the slide list on the left and the inspector on the right. The talk's name is small at the top left, with how many slides it has and its planned length beside it.

## The chips

The chips at the top right turn things on and off:

| Chip | What it does |
|---|---|
| **Slides** | Shows or hides the slide list (also View › Show Sidebar, ⌃⌘S). |
| **Inspector** | Shows or hides the inspector (also View › Show Inspector, ⌥⌘I). With the chat open, it brings the inspector back. |
| **Chat** | Opens the assistant in the inspector's place (see [The chat and your material](04-chat-and-material.md)). |
| **Library** | Opens the slide library. |
| **Present** | Opens the check before presenting (Play › Present). |
| **⌘** | The command palette (⌘K). |

In a window narrower than about 1080 points the chips show only their icons; hold the pointer over one to see its name.

Along the bottom runs a slim status band: where agents reach Drömmer, who asked for the last change ("Requested by Flimmer"), work in progress with **Stop**, and how many slides and subslides the talk has.

## The omnibar

Under the slide is a field that says **Describe a change, or type a command…**:

- Type part of a command's name and press **Return**: Drömmer runs the command that matches best, the same search as ⌘K ("add slide", "present", "settings"). If none matches, it says so.
- Describe a change and press **⌘Return**: it goes to the assistant, which opens on the right, as if you had typed it there.

**View › Slide Overview** shows the main slides large, in a grid you can size, to see the whole story at once. Drag a slide onto another to put it there, or use the arrows under it; its subslides go with it, and each move can be undone. A skipped slide is dimmed. Click a slide to open it in the Studio.

**View › Command Palette…** (⌘K) finds any command in the menus by typing, forgiving typos. Return runs it, Esc closes it, and a command that can't run now says why.

## The slide list

- Click a slide to select it; ⌘-click or ⇧-click selects several. Delete, Duplicate and Skip work on all selected slides as one step.
- Drag slides to reorder them. A main slide brings its subslides along. A subslide dropped under another slide becomes its subslide; dropped at the very top, it becomes a main slide.
- **Edit › Cut, Copy and Paste** work on slides, also between talks: the images and films they use come along. Subslides you copied stay subslides when you paste them next to a subslide, or with a main slide selected (they go at the end of its subslides).
- Right-click the empty part of the list for **Paste Here** (what you copied goes at the end of the talk, as main slides) and **Add Slide**.
- **Space** shows the selected slide's picture or film in Quick Look; a slide without one beeps.

## Dropping files

- Drop image or film files on the list, the inspector, the chat or the window's margins: each becomes a new slide, titled with the file's name (the title hidden on the stage).
- Drop one on the slide in the middle: it becomes that slide's picture or film. If you drop several there, the first becomes its picture or film and the rest its subslides, right after it, in the order you dropped them; it is one step to undo.
- A file Drömmer can't use shows the not-allowed pointer, and nothing changes. When some of the dropped files can't be used, the status band says how many.

## The inspector

The inspector has four tabs. A text field saves when you press Return or leave it; Esc lets your typing go. Switching slides never loses what you typed. Each change is one step in Edit › Undo, named after what it changed.

**Slide:** the title and second line, **Show Title on the Stage**, **Skip When Presenting**, the slide's own entrance (or *Follow the Talk*) with **Try**, which plays it from the step before, as presenting will, and a QR code with its address and corner.

**Media:** what the slide shows (**Shows**):

- **Nothing:** the stage shows the title and the live insight.
- **Image:** Choose Image…, Fill the Stage, and the AI steps Generate Image…, Describe with AI and Edit in Glimmer.
- **Film:** Choose Film…, Fill the Stage, Start by Itself, Blurred Copy Behind, Next When the Film Ends, Edit in Flimmer, the film's captions (Off, Original or a translation) with Transcribe with Jämmer, and a warning if the film may flash more than three times a second.
- **Web page:** the address of a page shown on the stage.
- **Link:** an address you open from the presenter window; it isn't shown on the stage.
- **Terminal:** the text typed on the stage, Show Thinking… After, and Go On by Itself (see [The stage](07-the-stage.md)).
- **Poll:** a question of at most 180 characters and 2–6 different options of at most 80, one per line.

Under it, **Background Film** puts a silent film behind any slide (Choose Film…, Remove). A slide with nothing on it also offers Generate Image…

**Generated Pictures…** (in the Media tab, once the talk has any) shows every picture made with Generate Image. They stay in the talk even when you undo the step that put one on a slide, because they were paid for. Put one on the selected slide with **Use on This Slide**, or take out the ones no slide uses with **Remove Unused…**, which asks first and says how many; Edit › Undo brings them back while the talk is open. An agent can use them but never removes them.

**Notes:** speaker notes (one per line), the question, the cue, the summary, key points (one per line), keywords (separated by commas), the source (a text and an address) and **What the picture shows**. Only you see these: the presenter window, your phone and the AI services you use. Never the audience.

**Language:** the slide in the talk's other language (English or Swedish): title, second line, notes and question. A field left empty shows the base version. **Translate with AI** fills it from the slide's text (see [The chat and your material](04-chat-and-material.md)).

## Talk Settings

![Talk Settings: the talk's title, speaker, planned length, audience and languages, and its look with background, colour strength and transition](../screens/talk-settings.webp)

**File › Talk Settings…** holds:

- **Talk:** title, subtitle, speaker, and the planned length (1 to 600 minutes, in steps of 5).
- **Audience:** who is listening, the brief, and the customer context. These are private: they help you and AI prepare, and never reach the audience or the handout.
- **Languages:** what the stage shows, what you speak, and what live insights are in (English or Swedish).
- **Look:** the background (Mist, Aurora, Depth, Dusk, Graphite or Black), its colour strength, whether it moves, and the talk's transition. Colour strength can be dragged (the value shows while you drag, and one drag is one step), typed, or nudged with ↑ and ↓; double-click or ⌥-click the slider to reset it. **Try** plays the chosen transition between two of the talk's own slides, as the stage will.

Esc or **Done** closes it.

## The slide library

![The slide library: kept slides with their pictures on the left, a preview on the right, the search field at the top and Suggest for the Talk in Front at the bottom](../screens/library.webp)

Keep slides for other talks: select one and choose **Slide › Save Slide to Library**. It is saved as a copy with its subslides and media. **Window › Slide Library** (⇧⌘L) lists them, with the cursor in the search field; search forgives typos and accents and looks in notes too. Selecting one shows a preview with its subslides, notes and the date it was saved.

- **Add to Talk** puts a copy after the selected slide in the talk in front. Changing it never changes the library or another talk.
- **Delete from Library…** asks first; talks that use a copy keep it.
- **Show Library Folder** shows where the library lives in the Finder.
- **Suggest for the Talk in Front** asks the AI for library slides and your own posts that would add to the talk (see [The chat and your material](04-chat-and-material.md)).

## Share with the audience

**File › Share with Audience…** makes a web page or a PDF with what the audience saw: a cover with the title, subtitle and speaker, then one slide per page with its picture, a still from each film, visible titles, terminal text, poll questions and QR codes, and a closing page of links. Skipped slides are left out.

- Your notes, the brief and the customer context are never in it. Summaries and key points go in only when you tick **Include Summaries and Key Points** (the box shows when the talk has any).
- **Language** picks the talk's English or Swedish version.
- **Save as Web Page…** makes one file that works anywhere; **Save as PDF…** makes 16:9 pages. Each remembers the folder you saved it in last, and **Show in Finder** shows the file afterwards. If a media file couldn't be read, it is left out and Drömmer says how many.

## Saving

Saving writes on another thread, so the window goes on working while a talk with many pictures is written; the footer says **Saving…** if it takes more than a moment. Drömmer also saves as you work, and **File › Revert To** shows earlier versions. File › Duplicate (⇧⌘S), Rename… and Move To… work as in other Mac apps.
