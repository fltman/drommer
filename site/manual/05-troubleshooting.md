# Troubleshooting

**The status band says "Agent API off".** Ports 9004 and 9401–9419 are all taken by other programs; Help › Agent Access says so. Quit the other copy of Drömmer, or the program using those ports, and open Drömmer again.

**An agent's change was refused.** The agent gets the reason in words, naming the parameter or the slide; nothing in the talk changes when a request fails.

**A talk won't open.** Drömmer says why: the file may have been saved by a newer Drömmer, or a media file may be missing from inside it.

**The window is in the wrong language.** Drömmer follows the language set for it in System Settings › General › Language & Region › Applications.

**Connect Phone says the relay couldn't be reached.** Check the relay's address and server key in Settings › Phone, and that the relay is running. The talk goes on on this Mac either way; when the relay comes back the phone reconnects by itself.

**The phone says the code is no longer active.** Each talk, and each **New Code**, makes a new room: scan the code in the window again.

**Open Voting says the relay couldn't be reached.** Polls use the same relay as the phone; see above.

**SMS says the bridge answered HTTP 401 (or another number), or returned a web page.** The bridge's address in Settings › Phone is wrong or lacks its token. Drömmer tries again every five seconds while SMS is on.

**SMS shows messages without an answer.** Answers need a key for the text service you chose and your yes to text requests (asked the first time you use the chat or Translate). Without them the messages still show.

**An AI step failed.** Generate Image, Describe with AI and Translate say so in the window's footer, with **Try Again**, which runs the same step again (a paid one asks again, with its price). A missing key names the service, with **Open Settings**. In the chat, **Try Again** puts your message back in the field.

**A web slide shows its address with a globe.** The page didn't load on this Mac (no network, or the address is wrong). The stage shows the address rather than a white page.

**A film shows no captions.** The slide's captions are off, or the film has none yet: see [The stage](13-the-stage.md).

**Edit in Glimmer says Glimmer isn't installed.** Install Glimmer (or Flimmer for films). A Debug build of Drömmer only opens Debug builds of its siblings, and a guest copy only guests.

**The terminal intro doesn't move on.** It waits while the talk is held or the stage is black, and when the slide is set not to move on by itself; press → to go on.
