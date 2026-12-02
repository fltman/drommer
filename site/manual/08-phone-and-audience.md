# Phone and audience

Three things reach beyond your Mac while you present: your **phone as a remote**, **audience polls** that people answer on their own phones, and **audience SMS** shown on the stage. All three go through a small relay that you run yourself (Drömmer has no servers); without it everything else works. Setting one up is described in [Your own relay](16-relay.md).

## Your phone as a remote

Your phone can show the current step's title and notes, what comes next, the timer, and the private support from live analysis (a tip, a question, an answer), and move the talk: next, back, hold, black stage, the timer, Confirm and Not Now for a suggested step, the polls and the easter egg.

The Mac and the phone both connect out to the relay, which forwards packets it can't read. The key that encrypts them is made on your Mac for each talk and travels only in the link you scan; the relay never sees it.

1. In **Settings › Relay**, enter the relay's address (`https://…`, no path) and its server key. The key is kept in your Keychain.
2. While presenting, choose **Play › Connect Phone…** or press **Phone** in the presenter window.
3. Scan the QR code with the phone's camera, or **Copy Link** and send it to yourself. The window says how many phones are connected (at most four).

The link is private: anyone who has it can move the talk until you press **New Code**, which makes a new room and key and stops the old links. **Disconnect Phones** ends the room. Stopping the talk ends it too, and a room ends by itself after six hours. If the relay can't be reached, the window says so with **Try Again**, the talk goes on on this Mac, and the phone reconnects when the relay is back.

## Audience polls

A slide whose media is a **poll** (a question and two to six answers, set in the inspector's Media tab) gets poll controls in a row of their own under the presenter window's top bar. A question over 180 characters, an answer over 80, or two answers that are the same means no poll controls until it is fixed.

- **Open Voting** connects the audience room (on the same relay) and shows a QR code and a six-digit code on the stage; the code also shows in the presenter window. People vote on their own phones, in the browser, with nothing to install. One vote per phone, and a changed mind replaces the vote. A poll room takes at most 500 voters.
- **Close Voting** stops it; moving to another slide closes it too. **Show Result** puts the answers as bars with percentages on the stage, in place of the question and its list; **Hide Result** takes them away. **Start Over** forgets this poll's votes.

The votes are counted on your Mac. The relay carries only the question, the answers and the counts; the audience sees the question, the answers, how many have voted, and the counts after Show Result. Going back to a poll slide shows its votes again; stopping the talk forgets them. The phone remote can open, close, show and hide a poll too.

## Audience SMS

The audience can text a question to a number you show; each message appears on the stage with a short AI answer (at most two sentences), one at a time, for as long as it takes to read (12–60 seconds).

It needs an **SMS bridge** that hands out one waiting message per request. Your relay has one built in: turn it on with `SMS_KEY` (see the [relay guide](17-setting-up-the-phone-relay.md)), and an SMS provider such as 46elks posts each text to it. The relay keeps only the message text, never the sender's number, in memory only: at most 200 messages, each for an hour. A script of your own works too.

1. In **Settings › Relay › Audience SMS**, enter the bridge's address (`https://<relay>/sms/next/<key>` for your relay; kept in the Keychain, since it carries a key) and the number people should text.
2. While presenting, turn on **SMS** in the presenter window. The number shows on the stage. The line beside the switch says what it is doing (Waiting for messages, Answering…, On the stage, Paused, Trying again); **Skip** takes the current message down.

Messages are fetched every two seconds while SMS is on and the stage isn't black (every five seconds after an error), and the time a card shows stops while the stage is black. Each message is saved on your Mac before it is answered, so a crash never loses or repeats one.

The answer is a text request to the text service you chose, with your own key: the message and the talk's public material (titles, second lines, summaries, points), never your notes. It needs your yes to text requests, given the first time you used the chat, Translate, suggestions or live analysis; without it, or without a key, the messages show without an answer.

## AI credits

With an OpenRouter key saved, the presenter window shows what is left on your account (or on the key's own limit, when that is lower). Drömmer reads it from OpenRouter once a minute while you present, with your key; nothing is spent by reading it. Click it to open OpenRouter's billing page.
