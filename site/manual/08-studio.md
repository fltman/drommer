# The Studio

A talk's window is dark, like the other apps in the series. The selected slide sits in the middle, as the audience will see it. Panels float over the dark background: the slide list on the left and the inspector on the right. The talk's name is small at the top left, with how many slides it has and its planned length beside it.

The chips at the top right turn things on and off:

| Chip | What it does |
|---|---|
| **Slides** | Shows or hides the slide list (also View › Show Sidebar, ⌃⌘S). |
| **Inspector** | Shows or hides the inspector (also View › Show Inspector, ⌥⌘I). |
| **Chat** | Opens the assistant in the inspector's place (see [The chat and your material](10-chat-and-material.md)). |
| **Library** | Opens the slide library. |
| **Present** | Starts presenting (Play › Present). |
| **⌘** | The command palette (⌘K). |

In a narrow window the chips show only their icons; hold the pointer over one to see its name.

Along the bottom runs a slim status band: where agents reach Drömmer, who asked for the last change ("Requested by Flimmer"), work in progress with **Stop**, and how many slides and subslides the talk has.

## The omnibar

Under the slide is a field that says **Describe a change, or type a command…**:

- Type part of a command's name and press **Return**: Drömmer runs the command that matches best, the same search as ⌘K ("add slide", "present", "settings"). If none matches, it says so.
- Describe a change and press **⌘Return**: it goes to the assistant, which opens on the right, as if you had typed it there.

## The slide list

- Click a slide to select it; ⌘-click or ⇧-click selects several. Delete, Duplicate and Skip work on all selected slides as one step.
- Drag slides to reorder them. A main slide brings its subslides along. A subslide dropped under another slide becomes its subslide; dropped at the very top, it becomes a main slide.
- **Edit › Cut, Copy and Paste** work on slides, also between talks: the images and films they use come along. Subslides pasted next to a subslide stay subslides.
- Drop image or film files on the list to make a new slide for each; drop one on the slide in the middle to make it that slide's picture. Dropped anywhere else in the window (the inspector, the chat, the margins) they become new slides too. A file Drömmer can't use shows the not-allowed pointer, and nothing changes.
- Space shows the selected slide's picture or film in Quick Look.
- Right-click the empty part of the list for **Paste Here** (what you copied goes at the end of the talk) and **Add Slide**.
- **View › Command Palette…** (⌘K) finds any command in the menus by typing, forgiving typos; a command that can't run now says why.

## The inspector

**Generated Pictures…** (in the Media tab, once the talk has any) shows every picture made with Generate Image. They stay in the talk even when you undo the step that put one on a slide, because they were paid for. Put one on the selected slide with **Use on This Slide**, or take out the ones no slide uses with **Remove Unused…**, which asks first and says how many; Edit › Undo brings them back while the talk is open. An agent can use them but never removes them.

Each change is one step in Edit › Undo, named after what it changed. A text field saves when you press Return or leave it; Esc lets your typing go. Switching slides never loses what you typed.

Saving writes on another thread, so the window goes on working while a talk with many pictures is written; the footer says **Saving…** if it takes more than a moment.

- **Slide:** title and second line, whether the title shows on the stage, Skip When Presenting, the slide's own entrance (or Follow the Talk), and a QR code with its corner.
- **Media:** what the slide shows: nothing, an image, a film, a web page, a link (opened from the presenter window, not shown on the stage), the green terminal intro, or an audience poll (a question of at most 180 characters and 2–6 different options of at most 80). Images and films: Choose Image…/Choose Film…, Fill the Stage; films also Start by Itself and a blurred copy behind. A silent background film can go behind any slide.
- **Notes:** speaker notes (one per line), question, cue, summary, key points, keywords, and the source. Only you see these: never the audience or the handout.
- **Language:** the slide in the talk's other language (English or Swedish). An empty field shows the base version.

## Talk Settings

**File › Talk Settings…** holds the title, subtitle, speaker, planned length, audience, brief and customer context (private), the languages (what the stage shows, what you speak, what live insights are in), and the look: background, colour strength (the value shows while you drag; one drag is one step), moving or frozen, and the default transition.

## The slide library

Keep slides for other talks: select one and choose **Slide › Save Slide to Library**. It is saved as a copy with its subslides and media. **Window › Slide Library** (⇧⌘L) lists them; search forgives typos and accents and looks in notes too. **Add to Talk** puts a copy after the selected slide in the talk in front: changing it never changes the library or another talk. Deleting from the library asks first, and talks that use a copy keep it.

## Share with the audience

**File › Share with Audience…** makes a web page or a PDF with what the audience saw: pictures, a still from each film, visible titles, terminal text, poll questions, QR codes and links, one slide per page. Your notes, the brief and the customer context are never in it; summaries and key points only when you tick that box. The web page is one file that works anywhere. Each kind of file remembers the folder you saved it in last.
