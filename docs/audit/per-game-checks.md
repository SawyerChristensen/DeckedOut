# Per game: what to look at on a device, and the choices to confirm

From the last independent reviewers. A check that has been settled since is left out.

## Cribbage

**On a device**

- Lay a sixth, seventh and eighth card on the count: the others should close up and get a little smaller while the card is in the air, and nothing should move once it is down. The pile should never touch the deck or the crib.
- Watch a two-part score such as 15 and a pair, or 31 and a run, at default text with three and four people. The callout lies on the lower half of the count's cards and should leave their ranks in sight.
- With three and four people, read the opponents' played cards in their small fans at arm's length, and watch "Go" and "Last card for 1": under the hand across the table, or where the Play button is for your own.
- Play a two-person game to the end and read the last bubble on the loser's phone and in the notification.
- Look at the group bubbles in Messages: Waiting for Left Opponent or Partner, the watcher's starter and count with the scores, and the scores alone while the crib is filled. My drawings of all of these look right.
- With VoiceOver, check the bubbles' turn and scores, the counting panel waiting for Next, and the score board's value.
- Turn on Button Shapes. German Skip falls back to its symbol at the largest text and is whole at default in my drawings.
- Go through a full count of three or four hands plus the crib, closing and reopening the extension while a panel is up.
- Check haptics, and sending again after a failed send.

**Choices made for you; say so if you want any changed**

- Game length: 121 points only. In the harness that averages 104 messages head to head, 170 with three seats and about 140 with four.
- Seats: three people play three-handed; four or more fill four seats as partners by join order, and everyone else watches.
- First deal: the invited player (or the last to join) always deals first and gets the first crib, instead of a cut for deal.
- The last player to discard sees the starter before their message is sent, because the cut and the opening lead belong to the same turn.
- A show panel that was up when the extension closed is not shown again; its total was announced and pegged, but the breakdown is lost.
- Table text stops growing at the first accessibility size (accessibility1).

## Spades

**On a device**

- The partner's last card: the plate's tint should leave with it without a flash. From the code it switches off at once rather than fading, because the card is hidden in an update with animations off (SpadesGameView.swift:703-712). It should come back smoothly with the next deal.
- At accessibility text sizes, go through a round of bidding and watch the side names as the badges appear.
- Results panel at the largest text: it closes by itself where it fits. On a small phone, if it has to scroll, it stays until 'Next' or a tap, and scrolling must not count as a tap.
- A hand that loses points: the red '-69' takes the place of the bag badge and gives it back, and 'Your Team' doesn't change size.
- Real Button Shapes in German: 'Überspringen' is whole, and the prompt comes back once the moves have been shown.
- The bubble with big-letter cards in real Messages at 13, 10 and 7 cards, at the bubble's true width.
- Someone without a seat: the bubble while bids go round, between tricks and at the end, and the 'Game over!' panel on the table with VoiceOver.

**Choices made for you; say so if you want any changed**

- Game length: 500 points, which measured about 580 to 650 messages a game on average and over 1,000 in the longest, each a notification to the whole group
- Partners are set by join order (1st and 3rd against 2nd and 4th), with no names and no way to choose
- A failed Nil's tricks count toward the partner's bid, as the rules page says
- The 10-bag penalty is taken once per hand and the rest carries over, so 20 bags in one hand cost 100 now and 100 later
- No way to end a stalled game: no resign, score floor or hand limit
- One tap plays a card at once, with no confirm or undo
- A hand's results show once for a few seconds and cannot be reopened; there is no last-trick view
- Blind Nil is left out

## Hearts

**On a device**

- Play a hand to its end: '+26' takes the place of the points badge, stays about 1.6 s and gives the badge back. No row should shift and no name should shrink while it shows.
- Open a finished game as someone without a seat: the results panel comes first, then 'Game over!' fades in below the score board, and VoiceOver reads it.
- Real Button Shapes in German: when moves start and end, the words on Rules and Card size go and come back without the row jumping.
- The bubble of someone watching, in real Messages: four totals during the pass, then the cards of the last trick, with the right height and nothing cut.
- A trick with your own card: it lands where it stays, and the sweep starts where the cards lie (the shared anchor change).
- VoiceOver on the bubbles: caption, scores and, at the end, who won.

**Choices made for you; say so if you want any changed**

- One tap plays a card at once, with no confirm or undo: kept as one tap (only the pass has a confirm button).
- Game length: played to 100, which is about 600 messages a game in the harness.
- Passing goes round one player at a time (left, right, across, then none), and cards change hands only after all four have chosen.
- Shooting the moon gives the other three +26; there is no option to take 26 off your own score.
- First trick: no hearts or Queen of Spades unless you hold nothing else; the Queen does not break hearts.
- The game's last hand-results panel is not kept if you close on it; the end screen has the totals.
- There is no way to look back at the last trick.

## Euchre

**On a device**

- Play one whole hand in a real group chat: cards leave the hand and land in the trick without a jump, and the trick is swept to the winner.
- Watch the +1 or +2 appear in the row where the tricks badge was, hold for about 1.6 s and give way to the next hand's badge, including when Skip is tapped during it.
- Play a lone hand from the partner's seat and from an opponent's: the sit-out fan stays on the table, and the plate goes when the last card does.
- Look at the bubbles in Messages for the invite, someone joined, waiting for Partner and watching. Check height, no clipping, and what VoiceOver reads as the value.
- Turn on Button Shapes and check Skip in German or another long language. My off-screen drawing of it is whole at default and largest text.
- Finish a game: see how the win card sits over the board on a small phone and on an iPad.
- Check haptics, and sending again after a failed send.

**Choices made for you; say so if you want any changed**

- Game length: first team to 10, about 210 to 230 messages a game (up to 303 in my run); a shorter target is one number
- No forced plays: a last or only legal card still has to be tapped and sent
- If all four pass twice the hand is redealt by the next dealer; the dealer is never forced to name trump
- Teams follow join order, 1st and 3rd against 2nd and 4th, and nobody can choose a partner
- Exactly four players: in a chat of five or more the others only watch, and a lobby cannot start short
- Going alone has no defending alone; if the dealer's partner goes alone in round 1 the up-card is not picked up, which the rules page does not say
- After Skip, the last scored hand's panel still comes up for up to 4 seconds, over the hand and the bid buttons
- Table text stops growing at the first accessibility size

## Idiot

**On a device**

- Finish a 1v1 game: the winner's place badge should slide from the middle to the bottom before or with the win card, without a jump.
- Close the win card, then use Send Again on an unsent last move: the card must stay closed.
- Group of four (three opponents across) in French at the largest text: two-line names whole, plates the same height, nothing pushed off the page.
- Group of five: compare left and right names and card rows on a real screen.
- Play and pick up quickly, use Skip, close and reopen in the middle of a catch-up: no card may stay hidden or doubled.
- VoiceOver on the bubbles (turn, pile, joined count) and on the table under the win card, which must not be reachable.
- A small phone (iPhone SE) and a phone with a home indicator: the hand and the place badge whole at the bottom.
- Button Shapes on while moves are being shown: Skip whole.

**Choices made for you; say so if you want any changed**

- Who wins: everyone except the Idiot gets the trophy and a counted win.
- Picking up by choice: not allowed in Idiot, allowed in Vändtia; many people who play Shithead allow it.
- Game length: harness games averaged about 144 to 267 messages (longest 571) with its mixed play; sensible play is shorter.
- No stalemate guard: an earlier study found no endless game in 2,400 sensibly played ones, but some when every player rigidly plays the lowest card. I did not repeat that study.
- Vändtia is offered only to creators in Sweden and Åland, and its wins count under Idiot.
- Every seat must send a Ready message after the swaps before play starts.
- Picking up from the face-up row leaves the other face-up cards on the table.

## Scopa

**On a device**

- Open a table as the third or fourth person joins: does the table snap down, and does the pill fade cleanly?
- Play a capture, a scopa and the last trick of a round: do the cards land where they should, and does the gain label appear to the left of the score without moving the number?
- Finish a two-person and a four-person game: how does the win card look over the score board, and does closing it leave the score board and crown clean?
- Turn on Button Shapes with German at default and largest text, and check the row while Skip is up and on your own turn.
- Use VoiceOver for a whole turn, the results panel's Next button and the bubble values, including a watcher's.
- Check the end bubble and score capsule in a real conversation, on a light and a dark background.

**Choices made for you; say so if you want any changed**

- Game length: to 11 points, about 165 messages with two players and about 220 with three; no shorter game is offered
- Taking is compulsory, and a single equal card comes before a sum, as the rules page states
- A side without a card of every suit cannot win the primiera, as the rules page states
- Everyone sees how many cards and coins each side has taken and who holds the 7 of diamonds; ScopaSeatTally.showsCoins switches this off
- With four players the order of joining decides the partners, said under the Join button
- Skip at the very end of a game goes straight to the win screen without the last round's panel; the score board still opens it
- In a chat of five or more the first four to join play and the rest watch

## Whot

**On a device**

- Draw one card, then a Pick Two and a Pick Three: each card should land between its neighbours in the sorted hand, with no drop afterwards and no flicker in the 0.12 s fade.
- General Market in 1v1 and in a group of five: cards leave one after another, everyone's count rises as theirs arrives, and the status does not run ahead of the cards.
- Draw into a big hand that breaks from one row into two: flights must end where the cards then lie.
- Skip and close/reopen in the middle of a draw: no card may stay hidden or hang over the table.
- Close the win card, then use Send Again: it must stay closed; a new game must show its own card.
- Name a shape at the largest text in Russian: Play whole and easy to hit, the five shapes comfortable to tap.
- Group of four (three opponents across): plates, names and counts, which the render tool does not draw.
- Skip with Button Shapes on; VoiceOver on the bubbles and on the table under the win card.
- iPhone SE: the lower row of a big hand whole at the bottom edge.

**Choices made for you; say so if you want any changed**

- After a 14 the turn passes to the next player. Several published Nigerian rule sets give the 14's player another go, and Wikipedia's page says both; many Nigerian players will expect to play again.
- Star cards count their printed number when hands are counted; the common rule counts stars double. The rules page states today's choice.
- The market is turned over once, then the game ends on the count. In random play about half of games end that way (3928 of 8000), and about three in four with five players.
- Forced play: a player who can play must, and a drawn card is never played on the same turn.
- No 'last card' call is asked for. Other rule sets penalise forgetting it.
- One message for each turn that passes: a game averages about 80 messages in a two-person chat (up to 139) and 50 to 80 in a group.
- At most five seats; in a bigger chat everyone else watches.
- The menu line is still commented out (MainMenuView.swift:63); switching it on is the release.

## Yaniv

**On a device**

- Call Yaniv with five people and with two: does the panel rise under the seats cleanly, do the round line and Skip fade together, and does it feel too slow to dismiss?
- Tap beside the results panel and see whether people try that first.
- Raise two or three cards in different orders: do the number badges stay on their cards and clear of the corner index as the cards rise, at both card sizes?
- With five people, compare the size of the names in the left and right columns.
- Leave a Yaniv call unsent, close and reopen: check the yellow notice, then discard and send.
- Turn on Button Shapes with German at largest text while Skip is up.
- Use VoiceOver for a whole turn, the panel's Next button and the bubble values, including a watcher's.

**Choices made for you; say so if you want any changed**

- Game length: out above 200, call at 5 or less. The table harness averaged 500 to 727 messages a game (longest 1,054); the engine harness's sensible players averaged about 20 rounds in the earlier reviewer's run.
- A call that wins is not sent until the caller's first discard of the next round; until then the caller sees a yellow reminder and nobody else knows.
- When one call puts everyone over 200, the lowest score wins; a tie goes to the lower hand, then to the first player from the caller's left. The rules pages do not mention the tie-break.
- On an Asaf only the caller is penalised (hand plus 30); the player who beat them still scores their own hand.
- At a call only hand totals are shown; opponents' cards are never turned face up.
- Cards of a set lie in the order they were tapped, which decides the two the next player may take.
- Players who are out stay at the table and can keep watching.
