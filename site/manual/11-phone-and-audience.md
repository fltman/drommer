# Phone and audience

## Your phone as a remote

Your phone can show the current step's notes, what comes next and the timer, and move the talk: next, back, hold, black stage, the timer, Confirm and Not Now for a suggested step, the polls and the easter egg.

It goes through a **relay** that you run yourself (Drömmer has no servers): the Mac and the phone both connect out to it, and it forwards packets it can't read. The key that encrypts them is made on your Mac for each talk and travels only in the link you scan; the relay never sees it. Relay software and a guide come with the release; until then the relay from presenter-2 works unchanged.

1. In **Settings › Phone**, enter the relay's address (https, no path) and its server key. The key is kept in your Keychain.
2. While presenting, choose **Play › Connect Phone…** or press **Phone** in the presenter window.
3. Scan the QR code with the phone's camera. The window says how many phones are connected (at most four).

The link is private: anyone who has it can move the talk until you press **New Code**, which makes a new room and key and stops the old links. **Disconnect Phones** ends the room. Stopping the talk ends it too, and a room ends by itself after six hours. If the relay can't be reached the talk goes on on this Mac, and the phone reconnects when the relay is back.

## Audience polls

A slide whose media is a **poll** (a question and two to six answers, set in the inspector's Media tab) gets poll controls in a row of their own under the presenter window's top bar:

- **Open Voting** connects the audience room (on the same relay) and shows a QR code and a six-digit code on the stage. People vote on their own phones; one vote per phone, and a changed mind replaces the vote.
- **Close Voting** stops it. **Show Result** puts the answers as bars with percentages on the stage, in place of the question and its list; **Hide Result** takes them away. **Start Over** forgets this poll's votes.

The votes are counted on your Mac. The audience sees only the question, the answers, how many have voted, and the counts after Show Result. Going back to a poll slide shows its votes again; stopping the talk forgets them. The phone remote can open, close, show and hide a poll too.

## Audience SMS

The audience can text a question to a number you show; each message appears on the stage with a short AI answer, one at a time, for as long as it takes to read (12–60 seconds).

It needs your own **SMS bridge**: a service that receives the texts (for example 46elks) and a small script that hands out one waiting message per request. Enter the bridge's address in **Settings › Phone** (kept in the Keychain, since it often carries a token) and the number people should text.

While presenting, turn on **SMS** in the presenter window. The line beside it says what it is doing; **Skip** takes the current message down. Messages are only fetched while SMS is on and the stage isn't black, and the time a card shows stops while the stage is black. Each message is saved on your Mac before it is answered, so a crash never loses or repeats one.

The answer is a text request to the text service you chose, with your own key: the message and the talk's public material (titles, the second title lines, summaries, points), never your notes. Without a key, or before you have said yes to text requests, the messages show without an answer.

## AI credits

With an OpenRouter key saved, the presenter window shows what is left on your account (or on the key's own limit, when that is lower), read once a minute; nothing is spent by reading it. Click it to open OpenRouter's billing page.
