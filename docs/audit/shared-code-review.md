# Review of the shared code

Two independent reviewers read the code every game now runs through: the host controller
(`MessagesViewController.swift`, for regressions in Gin, Crazy 8s and Golf) and the new session base
(`Utility/TableSession.swift`, `Utility/SeatedTable.swift`, `Views/ViewComponents/TableNoticeView.swift`).
Neither found a blocker. This is what they found, what was done about it, and what only a device can settle.

## Fixed

| # | Finding | Where | Fix |
|---|---|---|---|
| 1 | The last seat of a table was given to whoever opened the lobby, with no tap. A second device of someone already seated (their iPad) took the seat meant for the person still missing | session base | No seat without the Join button. On a table with one seat and one person left, Join takes the seat on that device with no message of its own; their first move tells everyone |
| 2 | With Speak Selection, Speak Screen, AssistiveTouch, Switch Control or VoiceOver on, a move sent by an ordinary tap was never confirmed, so pulling the drawer back up could say "Your move wasn't sent" for a move that was | host | A send that reports no error counts as sent. Messages telling the extension the user deleted the message from the input field (`didCancelSending`) takes that back and raises the notice |
| 3 | A join that never left the device left its sender seated on their own screen only, with no way back, and after a relaunch blamed "another player joined at the same time" | host + session base | A failed or deleted join gives the seat back and the Join button returns. The join record now holds the join's turn, so a lost join is no longer told as a race |
| 4 | A doctored payload with `turnNumber` at `Int.max` passed the checks and crashed the extension | session base | `turnNumber` and `chatSize` are bounded. Each game bounds its own counters (see the per-game reports) |
| 5 | A reply that arrived while the player's own move was still animating was marked seen early; closing at that moment lost its animation | session base | Unseen steps are tracked by id, not by count |
| 6 | A message for another game re-pointed the host's "active game", so leaving Messages saved the wrong game's mid-turn state | host | The game on screen stays the active one |
| 7 | With the menu open, a message for a game the manager was holding from earlier (possibly from another conversation) was refused, and dragging the drawer up showed the old table | host | For the eight new games, a game that is not on screen gives way to the message that just arrived |
| 8 | The cache of Messages sessions was not tied to a conversation: if Messages reuses the controller for another chat, a move could have been posted into the wrong chat (the released app crashes there instead) | host | The cache is dropped when the conversation changes, a game left on screen from the old one gives way to the menu, and a move never falls back to another game's session |
| 9 | A move dropped before it reached Messages (no conversation, no session) left Gin, Crazy 8s and Golf showing the move as made, with both players waiting | host | The next load of that game starts the turn over, as the crash and relaunch used to |
| 10 | A join tried again from version 3.8 or 3.9 arrives flagged as 1v1, which Gin and Golf cannot read | host | The payload decides: a Gin or Golf payload with seats is a group game whatever the flag says |
| 11 | Collapsing to the menu and expanding dropped cards picked but not yet played | host | The eight new games save their mid-turn state on collapse. Golf and Gin are left as they are until Golf's stash is made turn-safe (released-games.md, F2 and F3) |
| 12 | A move sent again carried the summary of some earlier move | session base | A resent move takes the standard caption |
| 13 | A watcher's finished-game bubble showed the loss mark | shared view | `SeatedGameOverMark(playerWon: nil)` draws a flag |

### Found later, by the games' own final reviewers

| # | Finding | Where | Fix |
|---|---|---|---|
| 14 | After the extension was relaunched and Messages handed back the message from before, what the player had already done this turn was thrown away. In Cribbage the last discarder got six cards back and could discard again knowing the starter | session base | A stash from a newer turn than the bubble being opened is kept, and the newest turn someone else sent the device is kept on disk, so the older bubble is replaced by the newest straight away. Harness checks `LOST INPUT` and `REWOUND` |
| 15 | A player whose extension closes on the send never saw how their own move came out: who took the trick they completed, or the results of the hand they ended. It closes on every send with VoiceOver, Switch Control, AssistiveTouch, Speak Screen or Speak Selection on | session base | A turn counts as seen by its sender once its own steps have been shown. Until then the next open plays it back before anything newer. Hearts keeps its own stored hand result only for Skip and for a notice over the table. The harness's `NOT SHOWN` check covers the sender's own turn |

| 16 | That playback started at the beginning of the turn, so a turn of several taps showed again what the player had watched before the last tap sent it: up to ten steps in Cribbage (last card, show, deal) when only the discard was unseen | session base | The base notes how many steps of a device's own last turn it has shown, at the send and as each later one lands, and the next open starts after them. Harness checks `SEEN STEPS SHOWN AGAIN` and `STEPS NOT SHOWN`; the harness now also has a sender watch part of a move and close |
| 17 | A message doctored to name a seat that isn't at the table as the one that took a recorded turn passed the envelope's check. Yaniv's bubble did arithmetic on that number and trapped, which takes the bubble down for everyone in the chat | envelope | `SeatedEnvelope.isWellFormed` refuses a recorded turn or a sender seat outside the table, and more recorded turns than a payload carries. Yaniv's own code was also made safe. The harness pushes every recorded turn's seat out of range |
| 18 | The harness only counted a turn's decisions across a close and reopen, so a game that forgot to hand back picked-but-unplayed input (raised cards, a bid, a swap) still passed. Idiot had exactly that fault | harness | `LOST INPUT` compares what the game's `stashExtra()` returns before the close and after the reopen |
| 19 | A playback of a device's own turn that was itself closed half-way started over when a later message had arrived: steps were shown and spoken twice, and Cribbage put a show panel up a second time. Found by the Cribbage re-check | session base | Closing moves that turn's record on, so the next open starts where the playback stopped, on any message. The harness now has someone who is not to act open, watch part and close |
| 20 | A payload carried `2 x seats - 2` turns: everything since the player's last move, but not that move. Once the base played a sender's unseen steps back, two tricks' worth of other seats (six turns at four seats) pushed them out of reach. Found by the Euchre re-check | envelope | `2 x seats - 1` turns at three seats or more (still 2 head to head). Messages grow by 50 to 140 characters; the longest seen is 3,020 of 5,000 |
| 21 | Someone catching up, with a move arriving while they watched, closed Messages part of the way: turns they had never seen were skipped on the next open. The saved count of steps belonged to one queue and was applied to another. Found by the last reviewer of the shared code, with a simulation of many devices | session base | The four separate records of what had been seen are gone. One record says how far this device has watched: the first step it has not shown, as turn and step. It is written as each step lands, for every seat's turns |
| 22 | A move made on the person's other device wasn't kept on disk, so a relaunched iPhone that was handed the older bubble gave the turn back, and playing it again split a two-person game in two | session base | The newest turn is kept whoever took it |
| 23 | Whole turns already watched were played again when another message arrived before the catch-up had finished; so was another seat's half-watched turn | session base | Follows from the record in 21 |
| 24 | The host's report that a send was done could arrive when another game was open, and threw away that game's unfinished turn | session base | The report clears nothing. The turn's saved state is dropped when it is sent |
| 25 | "Send Again" stayed after the same turn had gone out from the person's other device, and sent a competing version | session base | The version in the conversation is taken up and the offer goes away |
| 26 | A message arriving on an open table found its place by the first carried turn that began on the table on screen. A table can come back (in Idiot a pile is picked up and the same cards are played again), so an older turn matched and turns already watched played again. Found by the table harness in Idiot, 3 times in 40 games of five people | session base | The turn is looked up by its number, then by its table |
| 27 | How far an unsent turn had been watched was saved only at the next tap or as Messages closed the extension. If iOS killed it first, those steps, and a results panel among them, played again | session base | Saved as each step lands. Cribbage and Yaniv had each fixed it for themselves; those copies are gone |
| 28 | In Spades, Hearts and Euchre every trick card flew past its place (30 points for the player and the partner, 56 for the side seats) and jumped back as it landed, and the sweep began from the same wrong places. No still picture shows it: a reviewer filmed the frames | trick views | The slot's offset is counted once |

14 to 16 and 18 to 20 were proved the same way as the rest: all eight games pass the harness with the change, and
undoing the fix in a scratch copy turns it red (`NOT SHOWN`, `LOST INPUT`, `REWOUND`, `SEEN STEPS SHOWN AGAIN`,
`STEPS NOT SHOWN`; for 20, the harness counts the moves left out of reach: 22, 18 and 8 in eight four-seat
games of Hearts, Spades and Euchre with the old number, and 0, 0 and 2 with the new; I did not trace the
remaining 2, and Euchre is the one of the three where a seat can sit a whole hand out). 17 is not proved by the harness: with the bound taken out again every game still passes,
because the managers never trusted that number and the harness does not draw bubbles. It rests on the Yaniv
reviewer's reproduction of the crash and on reading.

21 to 25 were proved with that reviewer's simulation, now `docs/testing/session-walk`: all eight games pass with one
and with two devices for each person, and the previous session base fails it (`SEEN STEP AGAIN`, `NOT SHOWN`,
`REWOUND`). The table harness was made exact to the step for everyone, not only for a sender, and gained the case
in 21; the previous base fails that too (`SHOWN AGAIN`).

26 and 27 were proved the same way. For 26, two harness seeds that failed (five people in Idiot, six in the Vändtia
variant) pass with the change and fail again without it. For 27, the session walk no longer forgives a step shown
again after the extension is killed: 56 runs over the eight games pass, and with the saving taken out 11 of 20 fail.

Also changed late: `docs/testing/typecheck.sh` checks a frozen copy of the sources, keeps going after the first
file with errors, and has a `--release` mode (two reviewers showed it could print "0 errors" for a game it never
reached, and nothing compiled the configuration the App Store build uses). The whole extension passes both modes.

## How the fixes were checked

- The reviewer's own scratch scenarios, rerun against the fixed code (second device, lost join, overflow payload,
  unconfirmed send, reply during the player's own animation), plus three new ones (seat by tap, join failure
  reported, move staged then deleted). All behave as the table above says.
- The table harness now loses joins, deletes staged moves, and fails with `SEATED WITHOUT A TAP` if opening a
  bubble seats anyone.
- Six deliberate breaks, each undoing one of the fixes in a scratch copy of the shared code (a seat given on
  open, a failed join ignored, a lost join told as two people joining at once, a cancelled send still counted as
  sent, no bound on the turn number, a silent last seat at a table smaller than the chat): the harness went red
  on all of them and stayed green on the unbroken copy. The last one slipped through at first, so the harness
  gained a check for it (`QUIET SEAT AT AN OPEN TABLE`).
- `docs/testing/typecheck.sh`: no errors in the shared files or the host.

The host is not covered by the harness, which drives the managers directly. Its changes were read against the
released version line by line by the host reviewer, and a probe ran the three released managers through the
changed paths, but nothing here has run inside Messages.

## Only a device can settle

1. Whether Messages reuses one controller for two conversations (decides whether finding 8 was ever reachable).
2. Whether `didStartSending` and `didCancelSending` arrive as documented for a move staged in the input field.
3. Whether a send's completion handler reports an error when the message was only staged.
4. Texting yourself: what `remoteParticipantIdentifiers` holds. If it is empty, every message is "from me" and a
   two-person game cannot start in a self-chat.
5. iPad floating card: tapping another game's bubble while a table is open.
6. Returning to Messages after the process was killed, restored straight into the expanded style: the table may
   not be presented until the bubble is tapped.
7. A Release build for a device. Everything above was type-checked as a Debug simulator build.

## Not done, on purpose

- **A second device of the same person is still a stranger in a group game.** Participant identifiers are
  per device, so an iPad cannot tell it belongs to someone seated from their iPhone. It now takes a deliberate
  Join to take a seat from it, as in Gin, Crazy 8s and Golf. Two-person chats don't have the problem: a seat is
  known from who sent the message. Making group seats portable is in features.md.
- **Two people joining from the same lobby message.** Every device that sees both joins settles on the same
  one, and the person whose join lost gets the Join button back with a notice. But a device only learns of the
  other join when a message reaches it, so for a moment someone can believe they are seated when the bubble the
  rest of the chat sees says otherwise. It corrects itself at the next message of the game. Letting "whichever
  arrived last" decide would not help: devices do not agree on arrival order.
- **Someone still on a 3.x version can bury a new game's bubble.** Traced in the 3.6.4 release, not run: an
  unreadable game type leaves whatever game that person last had open on screen, and a move made there is posted
  into the tapped bubble's session, replacing the new game's bubble for the whole chat. Shipped clients cannot be
  fixed. The new host keeps the table that is on screen, but a player who has to open the bubble to act can no
  longer reach it. Re-posting the bubble (features.md 1.3, "Nudge", step two) would also bring a buried game
  back; it was not built blind.
- **What the tools still cannot do.** Neither the harness nor the session walk draws bubbles, so arithmetic a
  bubble does on a doctored payload is checked only by reading and by Yaniv's own tool
  (`docs/yaniv/tools/manager-checks`). Neither runs the views: a view that starts its animations wrongly after the
  queue changes is seen only in TableSim or on a device.
- Gin, Crazy 8s and Golf's own managers were not changed. Findings 6, 8, 9 and 10 change the host they share,
  each in a way that replaces a crash or an unreadable message; released-games.md lists the rest.
