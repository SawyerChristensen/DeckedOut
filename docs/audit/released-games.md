# Released games (Gin Rummy, Crazy 8s, Golf): verified findings

Skeptic pass over the three reviewers' reports. Written 2026-12-24, branch `auto-dev`, read-only.

## Status, 27 December 2026: the 20 safe fixes are in the working tree for 4.0.0

Not committed, and not yet seen on a phone. Everything below this section describes the code before them.

- **Made:** the whole "Safe to fix now" list, items 1 to 20. No payload changed.
- **Made besides it,** because the list's own tests needed them or found them:
  - C4 (a), as narrow as described there: an empty hand at the start of one's own turn is a win, counted once.
  - C3 for the penalty stacks too: the sender's own waits are longer with Reduce Motion.
  - G5, the restore half: a hand holding the twin of the stock's top card took the wrong card off when the player came back mid-turn.
  - **Not in this audit:** going out on a draw-two. The next player could answer it, so the sender drew the stack and played on, while the other
    phone had already shown them winning. Going out now wins at once, and a phone with the fix isn't fooled by a released one that plays on.
  - C5, F6 and G2 (c), a move that arrives while the last one is still being shown: it now waits its turn (`Utility/TurnQueue.swift`, up to 30 s).
    G2's fix from the list needed this: without it the turn did begin, but on a wrong discard pile.
- **Not made:** C8, F4 (glow), F7, F8, F10, G1 (what five seats do about 10 cards), G5 (going gin with twins, the views), G6, G7 (watching), G8, S3, S4, and the layouts. S4 has nothing in its way any more: Golf's stash is safe to save in one more place. For new games, 4.1.0's engines settle most of these: `docs/engines-4.1/README.md`.
- **Tested** with `docs/testing/released-harness/run.sh` ([how](../testing/README.md)), which runs the released managers beside these: each fix has a
  check that fails on the released version and passes now, except C7, G7 and F9, which are in views it doesn't compile. Whole games at 2 to 6
  players, with moves arriving on top of each other: Crazy 8s 1,250 of 1,250 right, Golf 1,250 of 1,250, Gin 125 of 125 (16 of those were stopped
  after 600 turns, as the bots don't play to win). In chats where some have the fixes and some the released version, every problem was on a
  released device. Golf was also seen on a simulator, with two moves arriving at once.

## How to read this

- **Confirmed** means I traced the path in the code myself. I did not re-run the reviewers' harnesses. Nothing was built, and nothing was run on a simulator or device.
- Paths are relative to `DeckedOut MessagesExtension/`. Line numbers in the Gin, Crazy 8s and Golf folders, `Views/` and `Utility/CardDef.swift` are exact: those files have no uncommitted changes.
- **Is it in the released app?** The three manager files are identical on `main` (3.6.5) apart from four title-letter lines in Crazy 8s. For the view and bubble findings I checked that the cited lines also exist on `main`. Every finding below is in the released app unless it says otherwise.
- **The host file moved while I worked.** `MessagesViewController.swift` has uncommitted edits from another session, and it changed between my first read (1501 lines) and my last (1401 lines, 21:41). Host line numbers are given as `main:` for the released file and `wc:` for the working copy at 21:41. The working copy already holds three fixes that are not committed and not released: joins are sent with `is1v1: false` (`wc:1315-1320`), `sendGameMove` uses the engine of the game being sent instead of `activeGameEngine` (`wc:891`), and its three force unwraps are now guards (`wc:902-923`). I read those edits; I did not review or test them.
- One thing I measured rather than read: the Crazy 8s empty-deck dead end. I wrote my own simulation from the manager's rules (`/private/tmp/claude-501/s/612126696182/scratchpad/work/released-skeptic/c8_deck_sim.py`, 4,000 bot games per table size and policy). It agrees with the reviewer's numbers.
- Fix classes: **safe now** = local to the device that has the fix, same payload, no change for a game in flight that is behaving correctly. **needs care** = local, but touches live replay or win counting and wants a TableSim or device test first. **needs the owner** = a rule, design, wording or shared-host decision.
- Host-wide items are written up in `/private/tmp/claude-501/s/612126696182/scratchpad/audit/host.md`; I cite them instead of repeating them.

## Verdict

My judgement of the released app, not a measurement:

| Game | 1v1 | Group chat | What decides it |
|---|---|---|---|
| Gin Rummy | 8.5 / 10 | 5 / 10 | Group: unreadable join after an ordinary re-open (S1 + S2), five seats with 10 cards (G1). 1v1: undercut wins never counted (G3). |
| Crazy 8s | 6 / 10 | 3 / 10 | Empty-deck dead end (C1), Reduce Motion drops the opponent's play (C3), stacked +2 overwrites a hand in groups (C2). |
| Golf | 8 / 10 | 5 / 10 | Group: S1 + S2, phantom flight showing the stock card (F1), blank seat at game end (F4). Both: mid-turn stash (F2, F3). |

Most of it is fixable with small local changes. The "safe to fix now" list at the end has 20 items; none changes a payload.

---

## Shared by more than one game

### S1. BLOCKER (Gin, Golf; group chats): a join retry is sent flagged `is1v1=true`, and no device can open it

- **Where:** `Games/Gin/Logic/GinGameManager.swift:510-522` (the join-overwritten branch returns at 520, before `self.is1v1 = false` at 525); the reset sets `is1v1 = true` at 666; the default is `true` at 84; `joinGame` calls `onJoinCompleted` at 877 before its own `loadState` at 879. Golf: `Games/Golf/Logic/GolfGameManager.swift:404-416`, 419, 562, 68, 810, 812. The host reads the flag at that moment (`main:787`, `is1v1: groupEngine.is1v1`). Receivers try the group decode only when the flag is false (`GinGameManager.swift:366-372`, `GolfGameManager.swift:312-318`); the 1v1 decode of a group payload fails and nothing loads.
- **Evidence:** every bubble open ends in an explicit load (`main:154`, `wc:163-165`), which runs `resetToInit()` first. On the join-overwritten path the manager still says `is1v1 = true` when the Join button fires the send. The bubble router ignores the flag and tries the group shape first (`wc:205-207`, `wc:316-318`), so the bubble looks normal.
- **Impact:** the newest bubble of the session cannot be opened. A failed decode does not reset the singleton, so the table that appears is whatever that manager last held, possibly another chat's game. In a three-person chat the game recovers only if the re-joiner moves before their extension process is killed (their own device loaded the join correctly at 879). In a lobby of four or more, the remaining members cannot join.
- **Trigger:** S2 below (no race needed), or a real join race whose loser taps Join Game again.
- **Not affected:** Crazy 8s. Its default and its reset are both `false` (`Games/Crazy 8s/Logic/Crazy8sManager.swift:275`, `:1064`).
- **Fix:** (a) `self.is1v1 = false` as the first statement of `loadV2State` after the guard and reset, in Gin and Golf. (b) In `loadState` of all three games, fall back to the group decode when the 1v1 decode fails; the two JSON shapes share no required keys. Cribbage already does this (`Games/Cribbage/Logic/CribbageGameManager.swift:477-486`). (c) Send joins with `is1v1: false`.
- **Status:** (c) is already in the uncommitted working copy (`wc:1320`); it is not released. (a) and (b) are not done. (b) is the part that lets an updated phone open the broken bubbles that phones on 3.6.x will keep sending.
- **Fix risk:** none. No payload change. A phone on an old version still cannot open a bubble sent by another old phone. **Safe now.**

### S2. MAJOR (all three; group chats): the last joiner is told "Another player joined at the same time you did" after their own silent join

- **Where:** silent last-seat join: Gin `:551-556`, Golf `:445-451`, Crazy 8s `:948-953`. The join record is written whether or not the join is sent: Gin `:875`, Golf `:808`, Crazy 8s `:1236`. The record plus "I am not in this bubble's seats" is read as an overwritten join: Gin `:510-522`, Golf `:404-416`, Crazy 8s `:909-921`. Message: `Views/JoinGameView.swift:22-27`.
- **Evidence:** the last player is seated in memory only; the bubble in the chat still lacks them. If they collapse the sheet without playing and tap the bubble again, `didSelect` is ignored (the bubble is an older turn) and `willTransition(.expanded)` reloads the bubble explicitly, which resets and takes the overwritten branch. A killed process reaches the same branch on its first load.
- **Impact:** the last player to join any group game, who is also the first to move, sees a false error and must tap Join Game if they look at their hand and come back later. In Crazy 8s that retry works. In Gin and Golf on 3.6.x it sends the unreadable join of S1.
- **Trigger:** three-person chat. A creates, B joins. C taps the bubble, swipes the sheet down without playing, taps the bubble again.
- **Fix:** write the join record only when the join is broadcast (`shouldBroadcast == true`). A silent joiner who re-opens is then silently seated again. In the overwritten branch, when the bubble has no open seat, delete the record and fall through to the watcher path (this also removes the dead end in S5).
- **Fix risk:** none; local. Records already written by old versions still produce the false prompt once, and with S1 fixed the retry works. **Safe now.**

### S3. MAJOR, design (all three): a group game cannot start until every member of the chat joins, and seats are not capped

- **Where:** one seat per participant: host `normalizedSeats` (`main:522`; `wc:852`, `wc:1194-1211`). The lobby holds while any seat is unclaimed: Gin `:542-562`, Golf `:435-456`, Crazy 8s `:939-959`. The only start transition is the last join (Gin `:897-898`, Golf `:830-831`, Crazy 8s `:1258-1259`). No start control exists in `Views/JoinGameView.swift` or the game views.
- **Impact:** one member who never opens the game blocks it for everyone. Large chats also deal tables the layouts were not built for (two decks from six seats; see G5, C8, F7).
- **Fix:** a "start with who is here" action that sends an ordinary group state trimmed to the claimed seats, plus a seat cap at creation.
- **Fix risk:** medium. The trimmed state is a payload old versions already understand, but it changes who is seated, needs new controls and strings, and a join sent at the same moment as the start needs a device test. **Needs the owner.**

### S4. MINOR (all three): collapsing mid-turn and tapping the bubble again restarts the turn

- **Where:** only `didResignActive` saves the mid-turn stash (`main:121`, `wc:128-131`); `willTransition(.compact)` just shows the menu (`main:161`, `wc:170-172`); the next expand reloads the bubble with `isExplicitChange: true`, which resets (Gin `:383-385`, `:508`; Golf `:328-330`, `:402`). Unchanged in the working copy.
- **Evidence:** tapping the bubble re-selects it, so this path does not depend on what Messages does with `selectedMessage`.
- **Impact:** Gin and Golf: draw from the stock, see the card, collapse, tap the bubble, take the discard instead. Crazy 8s has no hidden choice to redo.
- **Fix:** save the stash in `willTransition(.compact)` as well. Do F2 and F3 first: Golf's stash loses `drewFromDeck` and is not tagged with its turn, so saving it in one more place would make those two bugs more frequent.
- **Fix risk:** local; shared host path for every game. **Needs care** (order matters).

### S5. MINOR (all three): "Joining…" never ends when the lobby is already full

- **Where:** `Views/JoinGameView.swift:64-66` sets `isJoining = true`; it is cleared only when `needsToJoin` changes to true (`:50-52`). `joinGame` returns at its guard when no seat is open (Gin `:869-871` with `:891-892`; Golf `:802-804`, `:824-825`; Crazy 8s `:1230-1232`, `:1252-1253`).
- **Evidence:** confirmed in code. Reaching it needs a join record and a full lobby without this device, which today takes a second device or a changed participant id (D6).
- **Fix:** after `joinGame` returns with `needsToJoin` still true, clear `isJoining`; plus the watcher fall-through from S2.
- **Fix risk:** none. **Safe now.**

### S6. MINOR (all three; group chats): re-opening your own last move rewinds the discard pile on screen

Found while checking the Golf reviewer's finding 5; the Gin and Crazy 8s reviewers did not report it.

- **Where:** the off-turn branch replays "the last player's move" even when the last player is the viewer: Gin `:631-635`, Crazy 8s `:1014-1019`, Golf `:524-529`. The replay lands through the active opponent hand view, and no opponent view exists for your own seat (`Games/Gin/UI/GinOpponentsArcView.swift:20-27`, `Games/Crazy 8s/UI/Crazy8sOpponentsArcView.swift:21-28`, `Games/Golf/UI/GolfOpponentsSectionView.swift:19-26`).
- **Impact:** after you tap your own latest bubble, the discard pile shows the card from before your move (Crazy 8s: the wrong card to match is on top) until the next move arrives. Display only in Gin and Crazy 8s. In Golf it can also stall your next turn (F5).
- **Fix:** in each off-turn branch, when the last player's seat is your own, skip the rewind and leave `isAnimatingOpponentTurn` false.
- **Fix risk:** none; local display state. **Safe now.**

### S7. MINOR (Gin, Crazy 8s; six or more seats): sorting with two identical cards changes the hand

The Gin reviewer did not list this; it is the same code as Crazy 8s.

- **Where:** `GinGameManager.swift:183-187`, `Crazy8sManager.swift:363-367`. Restoring the unsorted order filters by sets of `Card.id`, and `id` is suit x 13 + rank (`Utility/CardDef.swift:6`). Six or more seats deal two decks (Gin `:804`, Crazy 8s `:1164`). The snapshot survives a new turn while the table stays open; only a re-open clears it (Gin `:652`, Crazy 8s `:1028`).
- **Evidence:** saved order K♠ 7♥ 7♥ 3♣, play one 7♥, cycle the sort back to "original": the filter keeps both 7♥ and the hand has four cards again. The reverse case (draw a twin of a card in the snapshot) drops the drawn card.
- **Impact:** a played card returns to the hand, or a drawn card vanishes, and that hand is what gets sent. Needs six or more people to all join, so it is rare today.
- **Fix:** restore by matching one occurrence at a time.
- **Fix risk:** none; local. **Safe now.**

### S8. Host items (see host.md)

All three are in the released app. Two are already addressed in the uncommitted working copy.

- **Another game's message swaps the engine** (Gin reviewer 11, Crazy 8s 6, Golf 15). Released: any received message re-points `activeGameEngine` (`main:749-754`), and `sendGameMove` reads the `is1v1` flag, game-over flag, summary card and stash from it (`main:555`, `:573`, `:623`, `:641`). Working copy: `sendGameMove` now resolves the engine from the move's game type (`wc:891`). What remains there: `loadGameState` still re-points `activeGameEngine` (`wc:1272`), so `didResignActive` (`wc:129`) can stash the wrong game's turn.
- **Force unwraps in `sendGameMove`** (Crazy 8s 11, Golf 16). Released: `main:560`, `:562`, `:564`. Working copy: guards, and the session is looked up from the game's own messages (`wc:902-923`, `wc:1259-1265`). When a guard fails, the three released managers are not told, so their turn has already advanced locally; re-opening the bubble replays it.
- **Collapse and expand without tapping reloads `selectedMessage`** (`main:154`, `wc:163-165`). Unchanged. host.md finding 11; device check D2.

---

## Gin Rummy

### G1. BLOCKER for that configuration: five players with 10-card hands leaves a one-card stock

- **Where:** `GinGameManager.swift:804` (one deck up to five seats), `:925` (reshuffle only when `deck.count == 1`), `:341-348` (three force-unwrapped pops), `:159` (an empty stock returns silently). The menu offers 10 cards in any chat: `Views/MainMenuView.swift:2239-2250`.
- **Evidence:** 5 x 10 = 50 dealt, 1 turned up, 1 left. (a) The first mover takes the discard and discards: `deck.count == 1`, the discard pile holds one card, the second `popLast()!` at 344 traps. (b) The first mover draws the last stock card and discards: the state goes out with an empty stock, and the reshuffle never fires because the count is never exactly 1 again. I checked the totals: only 5 x 10 leaves two cards after the deal; 10 x 10 leaves four and works.
- **Impact:** a crash on the first turn, or a game where everyone can only take the previous discard.
- **Trigger:** five-person chat, hand size 10, all five join.
- **Fix:** guard the reshuffle (`deck.count <= 1`, and only when the discard pile has at least three cards). At creation, do not deal 5 x 10 from one deck: fall back to 7 cards for five seats.
- **Fix risk:** the guard is local and removes the crash for games in flight. **Safe now.** The creation rule only affects new games, but the menu would still show 10; whether to hide the option or use 7 silently is **the owner's** call. Do not use a second deck here (see G5).

### G2. MAJOR (group, timing): a move arriving while the previous one is still animating leaves the on-turn player stuck, and in a narrow window sends a corrupted hand

- **Where:** `GinGameManager.swift:609-622` (the my-turn branch never clears `isAnimatingOpponentTurn`), `:635` (set), `:783-790` (the spectator branch is tested before `phase = .drawPhase`). Callbacks not tied to a turn: `Games/Gin/UI/GinOpponentHandView.swift:139` (reads `game.indexDiscardedFrom` live), `:188-191`, `:217-222`. Write-back of the local copy: `GinGameManager.swift:962-964`. Double start: `Games/Gin/UI/GinGameView.swift:72-84`.
- **Evidence:** a spectated move lands about 1.2 s after it starts (0.7 s draw, 0.5 s discard) and the flag clears 1 s later. If the move that makes it my turn arrives in that time, its own landing still sees the flag and never sets `.drawPhase`. If it arrives while the first animation's tasks are pending, the stale task calls `opponentDiscardCard` on the new board: it removes a card from the new previous player's hand at the new index and appends the old card to the discard pile again. When the phase does reach `.drawPhase`, line 963 writes that short hand into the outgoing state.
- **Impact:** three or more players. Turn locked until the table is closed and re-opened; rarely, a previous player's hand goes out one card short with a duplicate on the discard pile.
- **Trigger:** open the table to watch (the last move replays after a 0.5 s delay) and the next player's move, which makes it your turn, arrives within about 1.5 s. Not reproduced; see D7.
- **Fix:** (a) clear `isAnimatingOpponentTurn` at the top of `loadV2State`, after the guard. (b) Delete the write-back at 962-964: in Gin nothing changes another seat's hand, and `allHands` already holds the loaded value, so the write is redundant in every correct flow. (c) Pass the turn number into the animation callbacks and ignore stale ones; make `.task` and `onChange` single-flight.
- **Fix risk:** (a) and (b) are local and leave the outgoing payload identical in every correct flow. **Safe now.** (c) changes live replay code. **Needs care.** Do not copy (b) to the other games: Crazy 8s needs its write-back for turns that end with draws (`Crazy8sManager.swift:723-729` does not sync `allHands`), and Golf needs it for face-up indices.

### G3. MAJOR (1v1): a win by undercut is never counted

- **Where:** wins are recorded only at `GinGameManager.swift:285` (gin) and `:316` (knock). Undercut: `:306-310`. The receiver learns it won in `:473-494`, which records nothing. No Gin bubble records wins (Golf's do: `Games/Golf/TranscriptViews/GolfTranscriptV2.swift:81-86`).
- **Impact:** the winner of every undercut game gets no win, whether or not they open the game.
- **Trigger:** A knocks; B's deadwood after layoffs ties or beats A's.
- **Fix:** in `loadLegacyState`'s my-turn branch, after hydrating the result, call `WinTracker.shared.recordWinOnce(for: "Gin Rummy", sessionID:)` when the local player is the winner. Do the same in `GinTranscriptLegacy` when `!isFromMe && roundWinner == .receiver`. Switch 285 and 316 to `recordWinOnce` so a replayed winning discard cannot count twice.
- **Fix risk:** local. Only the receiver-side undercut is new, and those wins were never counted, so nothing can double. Do not add recording to the path where a winner re-opens their own winning bubble: old gin and knock wins carry no per-game flag. **Safe now.**

### G4. MINOR (group): a winning discard made after a mid-turn restore never ends the game for the other watchers

- **Where:** the restore (`:597-607`) does not rebuild `drawnCard` or `indexDrawnTo`, which the reset cleared (`:647-650`); `discardCard` sets the draw index only when `drawnCard` exists (`:266-268`). The move goes out with `lastPlayerIndexDrewTo` nil. For a viewer who is not next, `prepareOpponentTurnVisualsV2` returns false (`:705-709`) and the off-turn branch (`:624-636`) checks only the viewer's own hand.
- **Impact:** three or more players. If the winner left Messages between drawing and discarding, every seat except the next one keeps "Waiting for opponents..." on the table. The bubble does show the win.
- **Fix:** in the off-turn branch, when there is nothing to animate, check `canMeldAllCards(state.hands[lastPlayerSeat])` and end the game. Optionally rebuild the draw data on restore.
- **Fix risk:** none; local. It also covers moves from old versions. **Safe now.**

### G5. MINOR (six or more seats): two decks break win detection and the restore

- **Where:** `Games/Gin/Logic/MeldValidator.swift:59-67` marks each card with `= 1` while asking to meld `hand.count` cards; base case at `:353-355`. Restore: `GinGameManager.swift:601-606` decides stock or discard by whether the stock's top id is in the hand. Views key cards by id (`Games/Gin/UI/GinPlayerHandView.swift:60-64`, `GinOpponentHandView.swift:67-69`).
- **Evidence:** with a twin the grid holds one fewer mark than the number of cards to meld, so the recursion can never reach zero. A hand with a twin of the stock's top card makes the restore remove the wrong pile's card.
- **Impact:** a player holding two copies of a card cannot go gin; twins share position and drag state.
- **Fix:** avoid two decks for Gin (cap seats at five, which S3 makes practical), or count cards in the grid and key views by position.
- **Fix risk:** do not give second-deck cards new ids: `Card`'s decoder rejects anything outside 0 to 51 (`Utility/CardDef.swift:17-28`), so old versions could not open the game. **Needs the owner** (a seat cap is a design choice).

### G6. MINOR, rule: a player can take the top discard and put the same card straight back

- **Where:** `GinGameManager.swift:168-176`, `:258-271`. Nothing compares the discard with the card just taken.
- **Impact:** a free pass in 1v1 and groups, which standard Gin forbids.
- **Fix:** reject that discard with the error haptic.
- **Fix risk:** a rule change in a live game; old versions can still do it. **Needs the owner.**

### G7. MINOR: a chat member without a seat gets a broken view and a false caption

- **Where:** `GinGameManager.swift:569-574` leaves `mySeatIndex` at 0, so the arc never draws seat 0 (`GinOpponentsArcView.swift:20-27`) and nothing checks for a win. Bubble: `Games/Gin/TranscriptViews/GinTranscriptV2.swift:25`, `:46-52`.
- **Correction to the reviewer:** the caption is wrong on every bubble, not only at the end. An unseated viewer's hand is empty, `canMeldAllCards([])` returns true (`MeldValidator.swift:59-67`, `:353-355`), so `playerWon` is true and the caption reads "I won in Gin!" throughout the game.
- **Impact:** someone added to the chat later sees a table missing one player, a permanent waiting overlay, and "I won in Gin!" on every bubble. Rare today; it becomes the normal view for non-players if S3 is built.
- **Fix:** make `playerWon` in the bubble require a seat (display only, existing strings). A real watcher mode is new UI.
- **Fix risk:** bubble change: **safe now.** Watcher mode: **needs the owner.**

### G8. POLISH: the waiting overlay blocks hand rearranging and the Rules, Sort and card-size buttons

- **Where:** `Games/Gin/UI/GinGameView.swift:46-54`; `Views/ViewComponents/WaitingOverlayView.swift:29-31`, `:58`. Same overlay in Crazy 8s and Golf.
- **Evidence:** the full-screen `Color.black.opacity(0.3)` is hit-testable and has no gesture, so it absorbs touches (SwiftUI's rule; not run). This is the owner's "Rearrange your hand during the opponent's turn" item.
- **Fix:** `.allowsHitTesting(false)`; the tap handlers already check the phase (`GinGameView.swift:391-409`). A rearrangement made while waiting is lost at the next load unless it is re-applied.
- **Fix risk:** view-only, but it changes how a live table responds to touch. **Needs the owner.**

Also applies to Gin: S1 to S8.

---

## Crazy 8s

### C1. BLOCKER (1v1 and group): the game dead-ends when the stock reaches zero

- **Where:** `Crazy8sManager.swift:345` (`drawFromDeck` returns on an empty stock), `:352-355` (the only pass is a third unplayable draw), `:1297` (reshuffle only when `deck.count == 1` at send), `:521-526` and `:679-684` (reshuffle inside penalties only). The deck view always draws five backs (`Games/Crazy 8s/UI/Crazy8sGameView.swift:120`) and the tap plays the deal sound regardless (`:160-163`).
- **Evidence:** a turn that takes the last two or three cards, or a penalty that ends on zero, sends an empty stock with no reshuffle. The next player with no playable card cannot draw, cannot play and cannot pass. With two cards left and nothing playable, the player draws both and is stuck inside their own turn, since the pass needs a third draw. Re-opening the bubble replays the same stock.
- **Measured:** my simulation of these rules, two simple bot policies, 4,000 games each. Share of games that end in this dead end: 2 players 8.9 to 13.0 %; 3 players 11.5 to 15.2 %; 4 players 14.6 to 20.0 %; 5 players 20.7 to 27.4 %; 6 players 3.0 to 4.2 %; 8 players 4.1 to 7.4 %; 10 players 8.2 to 11.8 %. Bots are not people, so read it as an order of magnitude. It matches the reviewer's independent run.
- **Impact:** the game is stuck for everyone with no winner, and the stuck player sees a full-looking deck that makes a sound and gives nothing.
- **Fix:** in `drawFromDeck`, when the stock is empty, move the discard pile (keeping its top two cards, as `:810-817` does) into the stock first; if nothing can be moved, pass the turn. Change `:1297` to `deck.count <= 1` with safe unwrapping.
- **Fix risk:** payload format unchanged. I traced the receiver: `prepareAnimation` (`:1086-1157`) puts drawn cards back on top of the stock it received and still finds the played cards on top of the discard, so old and new versions can replay a turn that reshuffled between two draws. Penalties already reshuffle mid-turn today. A stuck game is rescued once the stuck player updates. **Safe now**, with one TableSim run of such a turn.

### C2. BLOCKER (group): a stacked +2 overwrites the hand of the player who started the stack

- **Where:** `Crazy8sManager.swift:780-784` (the replay points `opponentHand` and `animatingOpponentSeat` at the stacking seat), `Games/Crazy 8s/UI/Crazy8sGameView.swift:359-432` (nothing points them back; `restoreActingSeatIfNeeded` is only called before a `.draw` or `.play`, `:363`, `:370`), `Crazy8sManager.swift:1345-1348` (`allHands[previousPlayerSeatIndex] = opponentHand`), `:1375` (the sender is the "last player").
- **Evidence:** seats 0 to 3. Seat 0 plays a 2, seat 1 auto-stacks, seat 2 draws four. On seat 2's device the replay ends with `opponentHand` holding seat 1's hand and `previousPlayerSeatIndex` equal to 0. Seat 2's next ordinary play or pass writes seat 1's hand into seat 0's slot and sends it. Seat 0's own payload was correct (`:541` restores the hand after a penalty).
- **Impact:** the player who started the stack loses their cards and gets a copy of another player's; duplicates are then in play for everyone. It needs the next seat to hold a draw-two, which the game plays automatically; my estimate is about a third of five-card hands. This is the owner's untested "+2 stacking in Crazy 8s group chats" item.
- **Trigger:** three or more players. A plays a 2 while B holds one and C does not. C watches the replay and plays any card. A opens the game.
- **Fix:** at send time, write the previous seat's hand back only when the active slot is that seat: `if turnNumber > 0, animatingOpponentSeat == previousPlayerSeatIndex { ... }`. I checked each flow: ordinary replays still write back (needed for turns that end with draws); after a stack replay, a penalty or a wrap-around the active slot is another seat, and the previous seat's stored hand was already synced (`:514`, `:631`, `:745-747`). Optionally also call `game.restoreActingSeatIfNeeded(actingSeat)` right after the replay loop, before the phase changes.
- **Fix risk:** local; payload unchanged; identical output in every flow that is correct today. Hands already overwritten stay wrong, and a member on an old version still corrupts the game when they are the penalised seat. **Safe now**, with a TableSim run of a stack, a wrap-around stack and a queen skip.

### C3. BLOCKER for players with Reduce Motion: the opponent's last played card is never applied

- **Where:** the replay waits a fixed 600 ms after a play (`Crazy8sGameView.swift:373-374`) and then hands control back (`:422-429`). The card moves in the model only when the hand view's timer fires, one run-loop hop plus `500 ms / motionSpeed` (`Games/Crazy 8s/UI/Crazy8sOpponentHandView.swift:125`, `:193-198`); `motionSpeed` is 0.66 with Reduce Motion (`:13`), which gives 758 ms. `opponentDiscardCard` then fails its guard (`Crazy8sManager.swift:734`). It is the only place the card is committed.
- **Evidence:** 600 ms against 758 ms is deterministic, not a race. When an ordinary play is the last step of the turn, the discard top stays the old card and the opponent keeps the played card locally. The next send returns that card to them (`:1320`, `:1347`). If it was their last card, `opponentHasWon` is never set. A play followed by a suit choice (900 ms in total) or by forced draws is applied. Both the fixed waits and the motion-scaled landing are on `main`.
- **Impact:** for a Reduce Motion player most opponent turns are undone on their device and then for everyone; a finished game continues, and the winner can win again and be counted twice (`:714` is not per game). With normal motion the margin is under 100 ms, so a stalled frame could occasionally do the same. "Reduce Motion support" is unchecked in `TO DO.md`.
- **Not affected:** Gin and Golf, where the landing callback owns the phase change (`GinGameManager.swift:783-790`, `GolfGameManager.swift:269-286`).
- **Fix:** minimum: divide the replay waits that cover a landing by `motionSpeed` (`Crazy8sGameView.swift:374`, `:384`, `:397`). The manager's own 800 ms waits (`Crazy8sManager.swift:452`, `:566`, `:637`) clear the landing by about 30 ms under Reduce Motion; scale them as well. Better: have the replay await the landing.
- **Fix risk:** the scaling is local timing and changes nothing with normal motion. **Safe now.** Awaiting the landing changes the pace of every replay. **Needs care.** Not run; see D9.

### C4. MAJOR: a player who goes out on a forced card does not get the win

- **Where and evidence:**
  - (a) 1v1 stack: the opponent's last card is the draw-two that answers mine. `Crazy8sManager.swift:582-586` sends. On the winner's device the my-turn branch (`:871-880`) has no empty-hand check, `playerAutoDiscardLanded` (`:767-775`) has no win check, and the replay ends in `.mainPhase` with an empty hand; a deck tap draws a card and the game continues. The sender's caption is "I won in …!" because the host picks it from `isGameOver` alone (`main:573`, `:593`; `wc:930`, `:950`).
  - (b) Switch, 1v1: a black jack against an opponent whose only card is a red jack. `:438-457` ends the game locally when the counter lands, and the task then only acts `if phase == .animationPhase`, so nothing is sent.
  - (c) Group: `:641-647` sends early. The winner's device shows the win screen (`:1008-1012`) but only `completeTurn` records a win (`:714`). That same send runs `:1347` with `opponentHand` holding the winner's empty hand, so the seat that played before the sender is sent an empty hand as well and is also shown as a winner.
- **Impact:** the real winner is not told or credited; in Switch the result never leaves the loser's phone; in groups a second player is shown winning.
- **Trigger:** the next player holds exactly one card and it is a draw-two (or a red jack in Switch); play a draw-two (or a black jack).
- **Fix:** (c) is fixed by C2's send-time condition. (b) send the state when the counter ends the game. (a) at the end of a replay, an empty local hand is a win: set the win state and call `recordWinOnce`. On a group load, record only when `lastPlayerSeatIndex` is not my seat. Pick the caption from who won.
- **Fix risk:** (b) and (c): **safe now.** (a) touches win counting: limit it to wins where the local player was not the last to act, or old ordinary wins are counted again when their bubble is re-opened. **Needs care.** A caption for "the sender lost" is a wording choice; the working copy adds a "Game over!" string for Golf (`wc:957`) that could be reused. **Needs the owner.**

### C5. MAJOR (group, timing): replays can overlap when two moves arrive close together

- **Where:** `Crazy8sGameView.swift:67-79` starts each replay in a new task; nothing cancels or tags them, and the loop iterates the list it captured (`:359`). A newer turn replaces the board without a reset (`Crazy8sManager.swift:904-907`). Stale steps then act on the new board: `:723-729` (draw), `:738-742` (a card not in the hand falls to `removeLast()`), and the tail at `Crazy8sGameView.swift:422-429` re-enables the turn early.
- **Impact:** wrong cards in the previous player's hand or missing from the discard pile, then sent to everyone.
- **Trigger:** group table open when two players' moves arrive within one replay (a replay lasts 0.6 s to several seconds), most likely when the table is opened just before the next move lands. Not reproduced; see D7.
- **Fix:** a replay generation number raised on every load and checked at each step and in the tail; replace the `removeLast()` fallback with "ignore"; set the board to the loaded payload when a replay ends or is abandoned.
- **Fix risk:** local, but it restructures live replay code. **Needs care.**

### C6. MINOR: a penalty turn keeps running after another game is loaded

- **Where:** `Crazy8sManager.swift:423-425`, `:430-432`, `:461-464` start tasks that sleep 0.8 s per penalty card (`:536`) and then send (`:596`, `:668`, `:463`) without checking the session or turn.
- **Evidence:** an explicit load during that time resets the singleton (`:844`, `:907`); the task then deals from the new board and sends a state for it.
- **Impact:** re-opening a bubble within 1.6 to 4 s of playing a draw-two sends a bogus move (into a second game, or into the same game with the 2 back in hand and the penalty still dealt).
- **Fix:** capture `sessionID` and `turnNumber` when the task starts and stop if either changed.
- **Fix risk:** none; local. **Safe now.**

### C7. MINOR: bubble and summary errors

- **Where and evidence:**
  - Unseated viewer: `Games/Crazy 8s/TranscriptViews/Crazy8sTranscriptV2.swift:16-19`, `:25`, `:41-42`. `playerWon` is "my hand is empty", and an unseated viewer's hand is empty, so every bubble shows the trophy and "I won".
  - Pass turns: the host builds "Discarded …" from `discardPile.last` (`main:623-624`, `wc:1069-1070`) even when the sender drew three and passed, naming the previous player's card.
  - Unseated table view: `Crazy8sManager.swift:966-971` returns before any win check, so the waiting overlay stays after the game ends.
- **Fix:** require a seat for `playerWon`. For a pass, use the existing caption as the summary when the sender did not discard (no new string).
- **Fix risk:** display only. **Safe now** (the summary line is in the host file another session is editing).

### C8. MINOR (six or more seats): identical cards share one identity in the views

- **Where:** `Games/Crazy 8s/UI/Crazy8sPlayerHandView.swift:61-65`; the opponent hand view uses the same `ForEach(cards)` pattern. The sort part is S7.
- **Impact:** two identical cards move together when one is dragged or animated.
- **Fix:** a view-only identity (position in hand) for `ForEach`. Keep it out of the encoded `Card`.
- **Fix risk:** changes which card animates on insert and remove. **Needs care.**

### C9. POLISH: known issues, causes confirmed

- **"Selected" text under the opponent hand:** the label is inside the discard pile's stack, shifted up 100 pt (`Crazy8sGameView.swift:183-193`, `:25`), in a row at zIndex 1 (`:107`), under the whole arc at zIndex 2 (`:87`). Layering confirmed; the reviewer's overlap distances were not re-computed (D8).
- **Suit label stays up during +2 draws:** on load the visible label is kept when the opponent discarded (`Crazy8sManager.swift:866-869`, `:982-985`); the replay reconciles it only after the whole loop (`Crazy8sGameView.swift:412-416`). Fix: clear it when a non-wild play lands. **Safe now.**

Also applies to Crazy 8s: S2 (the retry works here, so it is a false prompt only), S3, S5, S6, S7, S8.

---

## Golf

### F1. MAJOR (group): the first turn of every game plays a phantom flight that shows the top card of the stock

- **Where:** `GolfGameManager.swift:608-636`. The "is there a move to replay" test is `state.turnNumber > 0` (609), but every join raises `turnNumber` (846), so the lobby-full state arrives with turn 2 or more, no replaced index and `lastPlayerDrewFromDeck == false`. Lines 622-632 pop and re-push the starting discard, and the function returns true. `Games/Golf/UI/GolfGameView.swift:443-445` then takes the "drew from the stock and discarded" branch and flies `game.deck.last` face up (`:456-484`).
- **Evidence:** in that state `deck.last` is the real top of the stock. The commit (`GolfGameView.swift:478`, `GolfGameManager.swift:225-286`) pops and re-pushes the discard, leaves both piles unchanged and sets `.drawPhase`.
- **Impact:** the first mover (the last player to join) sees the card they would draw before choosing between stock and discard, in every group game. It also looks broken: a card flies, lands and vanishes.
- **Fix:** `guard state.turnNumber > 0, state.lastPlayerIndexReplaced != nil || state.lastPlayerDrewFromDeck else { opponentHand = state.hands[previousSeat]; return false }`. A real move always has one of the two (`:186-189` forbids discarding a card taken from the discard pile).
- **Fix risk:** receiver-side only. **Safe now.**

### F2. MAJOR (1v1 and group): after leaving mid-turn with a card drawn from the stock, the card can no longer be discarded

- **Where:** `GolfGameManager.swift:298-304` stores only the hovering card. Both restores (`:344-361`, `:475-492`) work out that it came from the stock but never set `drewFromDeck`, which the reset cleared (`:541`). `discardDrawnCard` requires it (`:186-189`), as does the tap (`GolfGameView.swift:287`).
- **Impact:** draw from the stock, switch apps, come back: only swapping works, which flips a card the player may not have wanted to flip. The move is also sent as "drew from the discard pile", so the opponent's replay shows the wrong source.
- **Fix:** set `drewFromDeck` in both restore branches (true when the stash matches the stock's top card).
- **Fix risk:** none; local. **Safe now.** Do it together with F3.

### F3. MAJOR (1v1 and group): a stale mid-turn stash is applied to a later turn and duplicates a card

- **Where:** the stash is a bare `Card` under `midTurn_<session>` with no turn number (`:298-304`). Any later turn of mine that finds it restores it (`:344-361`, `:475-492`), before the game-over logic. It is cleared only in the send completion handler (`main:635-641`, `wc:1090-1100`).
- **Evidence:** Gin had this exact problem and fixed it by tagging the stash with its turn; its own comment names the cause, a process killed before the completion handler ran (`GinGameManager.swift:10-16`, `:404-417`). Golf never got the fix. A stale restore makes the old card the hovering card and removes the top of the discard pile (the opponent's last discard) or of the stock.
- **Impact:** the shared state gains a card that exists twice and loses the opponent's last discard. A matching pair in a column scores zero, so it can decide the game. This is the mechanism behind the owner's "Clear stale mid-turn cloud save from another device" item (the stash is local, not in iCloud).
- **Trigger:** draw, leave Messages, come back and finish the turn, and the completion handler does not run; or finish that turn on another device.
- **Fix:** store a small struct (turn number, card, `drewFromDeck`) as Gin does; delete it when the turn differs.
- **Fix risk:** local storage only. An old-format stash fails to decode and is dropped, so a player who was mid-turn across the update draws again. **Safe now.**

### F4. MAJOR (group): the final board on losers' devices shows an empty slot for the seat before theirs

- **Where:** `Games/Golf/UI/GolfOpponentsSectionView.swift:129-146` draws the seat equal to `animatingOpponentSeat` from `game.opponentHand` whenever `phase == .gameEndPhase && opponentHasWon`. The off-turn game-over path (`GolfGameManager.swift:509-522`) calls `resolveGameEndV2()` without setting `opponentHand`; a re-open has emptied it (`:537`), and `animatingOpponentSeat` is the seat before the viewer (`:472-473`).
- **Evidence:** every loser who is not on turn takes this path when they tap the final bubble. With the table open at the end, `opponentHand` still holds whichever seat animated last, so that slot can show another seat's cards. The red glow (`Games/Golf/UI/GolfOpponentHandView.swift:76-77`) follows that slot, not the winner.
- **Impact:** after a group game a loser sees no cards where one opponent's hand should be, and the "winner" glow marks the wrong seat.
- **Fix:** set `self.opponentHand = state.hands[playerBeforeUser]` before `resolveGameEndV2()` at 522. Putting the glow on the real winner is a separate display change.
- **Fix risk:** the hand fix is display only. **Safe now.** The glow: **needs the owner** (small).

### F5. MAJOR (group): re-opening your own last swap rewinds the table and can lock your next turn

- **Where:** S6 for the rewind (`GolfGameManager.swift:524-529`). The commit lives in `GolfOpponentHandView.swift:129-194` and no such view exists for your own seat, so `opponentReplaceCard()` is never called: `isAnimatingOpponentTurn` stays true and `opponentDepartingFromIndex` stays set (`Games/Golf/UI/GolfGameView.swift:440-442`); the only place it is cleared is after a commit (`GolfOpponentHandView.swift:177-178`).
- **Evidence:** if the next swap at the table uses the same grid slot, the `onChange` on that index does not fire and that move never commits. When the turn comes back to me, `opponentReplaceCard` takes the spectator branch (`GolfGameManager.swift:275-279`) and the phase never reaches `.drawPhase`. A swap on a different slot clears it. There are six slots, so roughly one time in six (my estimate).
- **Impact:** the discard pile shows the wrong card every time; sometimes the next turn is locked until the table is closed and re-opened.
- **Fix:** S6, plus clear `isAnimatingOpponentTurn` and `opponentDepartingFromIndex` at the top of `loadV2State`.
- **Fix risk:** local. **Safe now.**

### F6. MINOR (group, timing): two moves arriving back to back leave your own turn stuck

- **Where:** `GolfGameManager.swift:275-286` (the spectator branch is tested before the turn check); the my-turn branches (`:475-507`) never clear the flag. Double start: `GolfGameView.swift:113-128`.
- **Evidence:** same structure as G2. Golf's swap lands after 0.55 s, and the flag clears 1 s later.
- **Fix:** the clear from F5 covers the stuck case. Ignoring a commit whose turn has changed is the complete fix.
- **Fix risk:** the clear is **safe now**; turn-tagged commits **need care**. Not reproduced; see D7.

### F7. MAJOR (large groups): no cap on seats, and the opponents grid outgrows the table

- **Where:** `GolfOpponentsSectionView.swift:46-57` (fixed height growing with rows), `:28-37` (scale floors at 0.2), against the 375 x 790 design size the host fits tables to (`wc:604`). Own grid: `Games/Golf/UI/GolfPlayerHandView.swift:48-51`, `:137`.
- **Evidence:** I re-derived the opponents' height from the formula: 196 pt with two opponents, 379 with three or four, 427 with five or six, 530 with nine or ten. The rest of the table is 130 (deck row) + 272 (own grid) + 20 (padding) = 422. Total: 801 pt at four or five players, 849 at six or seven, about 950 at ten or eleven, against 790. Arithmetic only: how SwiftUI spreads the overflow was not rendered (D8).
- **Impact:** from four players the table is over its design height; from six it is over by about 60 pt.
- **Fix:** cap seats at creation; derive the scale from the available height.
- **Fix risk:** **needs the owner** (ties into S3).

### F8. MINOR (group): the game-over caption contradicts the icon

- **Where:** `Games/Golf/TranscriptViews/GolfTranscriptV2.swift:60-62` picks "I won" or "You won" from the viewer's result with no notion of who sent the bubble. Template caption and summary: `main:595-599`.
- **Impact:** a loser reads "You won in Golf!" under the red X; a winner reads "I won in Golf!" on someone else's bubble. The owner's proposed `isFromMe == playerWon` is still wrong when neither the sender nor the viewer won.
- **Status:** the working copy changes the template caption for a group game the sender did not win to a new "Game over!" string (`wc:952-958`). The live bubble (`GolfTranscriptV2.swift:60-62`) is unchanged.
- **Fix:** pass `isFromMe` into the bubble; when neither the viewer nor the sender won, show the neutral caption.
- **Fix risk:** text only, but the wording and its translations are a choice. **Needs the owner.**

### F9. MINOR (six or more seats): dragging a grid card to the discard pile swaps the wrong slot when the hand holds twins

- **Where:** `Games/Golf/UI/GolfGameView.swift:504-509` resolves the slot with `firstIndex(of: card)`; drag state is keyed on the card (`Games/Golf/UI/GolfPlayerHandView.swift:62`). Two decks from six seats (`GolfGameManager.swift:734`). Tapping a slot uses the index and is correct.
- **Fix:** pass the slot index through `onDragEnded`.
- **Fix risk:** view only. **Safe now.**

### F10. POLISH: cards flying from an upper opponent row pass under the rows below

- **Where:** `GolfOpponentsSectionView.swift:154` raises the active hand only inside its own row; the rows are siblings in a `VStack`.
- **Fix:** raise the row that holds the active seat. View only. Not rendered (D8).

Also applies to Golf: S1 to S6, S8.

---

## Needs a device or simulator check

Each item is confirmed as code but depends on something I could not observe.

| # | Reviewer finding | The exact check |
|---|---|---|
| D1 | False "Another player joined" on the very first open (Gin 2, Golf 1) | Three-device lobby with one seat left. Does the last joiner see the message on the first tap? It depends on whether the silent-join task runs between `willBecomeActive` and `willTransition`. The re-open case (S2) does not depend on this. |
| D2 | Redo of a turn already sent (Golf 14, Crazy 8s 16, host.md 11) | Make a move, swipe the sheet to compact, swipe up without tapping a bubble. Log `conversation.selectedMessage` in `willTransition`. If it is still the opponent's older message, the turn can be played again. |
| D3 | Crash on a move with no selected message (Crazy 8s 11, Golf 16, host.md 2) | On 3.6.x: open the app from the drawer with no bubble tapped, have the opponent move, pull the menu up. Does a table appear, and does the first move crash? Then repeat on a build with the working-copy host to confirm the move is sent in the right bubble. |
| D4 | Another game's message swaps the engine (Gin 11, Crazy 8s 6, Golf 15, host.md 5) | On 3.6.x: a group chat with Gin and Golf in progress, and a 1v1 Golf game last opened in another chat. Sit mid-turn in Gin, receive a Golf move, discard. Read the sent URL's `is1v1` and the summary. Also shows whether singleton managers survive between conversations. Repeat on the working-copy host. |
| D5 | Join tiebreak disagrees with the surviving bubble (Gin 16, Golf 11) | Two devices tap Join within a second; one keeps the table open, the other closes at once. Compare each table with the bubble every device shows. |
| D6 | Second device or reinstall (Gin 7, Golf 12, Crazy 8s 8.3) | Join on an iPhone, open the same bubble on an iPad signed in to the same account. Is the iPad a stranger, and with one seat left is it seated silently? The code facts hold (seats are `localParticipantIdentifier`, `wc:1246`); the per-device scope is Apple's documentation, not something in this repo. |
| D7 | Timing races (G2, C5, F6) | TableSim: deliver a spectated move, then the move that makes it the viewer's turn 0.3, 0.8 and 1.1 s later. Check the phase and the next outgoing hand sizes. |
| D8 | Layout arithmetic (Gin 12, Crazy 8s 13, F7, F10) | Render on a 375-wide simulator: Gin with 3 and 4 seats and 10-card hands; Crazy 8s with 4 seats and a 9-card side hand while a suit is selected; Golf with 4, 6 and 8 seats. |
| D9 | Reduce Motion (C3) | Simulator, Settings, Accessibility, Motion, Reduce Motion on. Open a Crazy 8s bubble after an ordinary play. Expected from the code: the card flies, snaps back, and the discard pile is unchanged. |
| D10 | Gin yellow win glow "not animating" | The colour switches outside any animation (`Games/Gin/UI/GinGameView.swift:228`; `GinOpponentHandView.swift:83`); only the radius animates. Needs a look on a device. |

## Dropped or corrected

- **"Yellow win shadows in Crazy 8s" (Crazy 8s reviewer, polish):** dropped as a defect. There is no yellow shadow in Crazy 8s to animate; the hand shadow is fixed black, with a comment saying why (`Crazy8sGameView.swift:338`). Remove Crazy 8s from that `TO DO.md` line.
- **"Delete the write-back" as a general remedy:** correct for Gin only (G2). In Crazy 8s it would lose cards drawn after a play in the same turn; in Golf it would lose the previous seat's face-up index after a restore.
- **Gin unseated caption (Gin reviewer 13):** evidence corrected. The caption is "I won in Gin!" on every bubble, not only once a hand is complete (G7).
- **Severity of the `is1v1` join (Gin reviewer: major; Golf reviewer: blocker):** same bug, now one rating. Blocker for group chats in the released app, because S2 reaches it without a race.
- **"Collapsing and expanding undoes the draw" (Gin 9, Golf 14):** the reviewers hedged on whether Messages keeps the selection. The collapse-then-tap-the-bubble path is certain (S4); only the expand-without-tapping path needs D2.
- **Host findings (Gin 11, Crazy 8s 6 and 11, Golf 15 and 16):** true of the released app; two of the three are already changed in the uncommitted host file (S8).
- **Nothing else was refuted.** Every remaining claim I traced held, including the two I expected to fail: the Reduce Motion timing (C3) and the empty-deck frequency (C1).

---

## Safe to fix now

Local, payload unchanged, no change for a correctly behaving game in flight. Ordered by value.

1. **C1** Crazy 8s: refill the stock when it is empty at draw time; `<= 1` at send; pass when nothing is left. `Crazy8sManager.swift:345`, `:1297`.
2. **C2** Crazy 8s: write the previous seat's hand back only when the active slot is that seat. `Crazy8sManager.swift:1345-1348`. Also fixes C4 (c).
3. **C3** Crazy 8s: scale the landing waits by `1 / motionSpeed`. `Crazy8sGameView.swift:374`, `:384`, `:397`; `Crazy8sManager.swift:452`, `:566`, `:637`.
4. **S1** Gin, Golf: `is1v1 = false` first in `loadV2State`; all three: decode by shape in `loadState`. (The host half is already in the working copy.)
5. **S2 + S5** all three: join record only for broadcast joins; no open seat falls through to watching; clear `isJoining` on a failed join.
6. **F1** Golf: no replay when the state carries no move. `GolfGameManager.swift:609`.
7. **F2 + F3** Golf: turn-tagged stash that carries `drewFromDeck`. `GolfGameManager.swift:298-304`, `:344-361`, `:475-492`.
8. **F4** Golf: set `opponentHand` before the off-turn game end. `GolfGameManager.swift:521-522`.
9. **S6 + F5** all three: no rewind of your own move; Golf also clears the two animation fields at the top of `loadV2State`.
10. **G1 (guard only)** Gin: safe reshuffle. `GinGameManager.swift:341-348`, `:925`.
11. **G2 (a) and (b)** Gin: clear the flag at the top of `loadV2State`; delete `:962-964`.
12. **G3** Gin: record undercut wins once on the receiver and in `GinTranscriptLegacy`; `recordWinOnce` at `:285`, `:316`.
13. **G4** Gin: end the game for off-turn viewers when a winning move has no animation data.
14. **C4 (b)** Crazy 8s Switch: send when the red-jack counter ends the game. `Crazy8sManager.swift:449-457`.
15. **C6** Crazy 8s: session and turn check in the penalty tasks.
16. **C7** Crazy 8s bubble: `playerWon` requires a seat; pass turns use the caption as the summary.
17. **G7 (bubble only)** Gin: `playerWon` requires a seat. `GinTranscriptV2.swift:25`.
18. **S7** Gin, Crazy 8s: sort restore by occurrence.
19. **F9** Golf: pass the slot index on drag.
20. **C9** Crazy 8s: clear the suit label when a non-wild play lands.

Items 1 to 3 want one TableSim pass each before shipping (cases named in the findings).

## Needs care (local, but test first)

- **C4 (a)** forced-win detection and recording on the winner's device (win counting).
- **C5, G2 (c), F6** turn-tagged or generation-tagged replays.
- **C3 (full)** replay awaits the landing instead of sleeping.
- **C8** view identity for twin cards.
- **S4** stash on collapse (after F2 and F3; shared host path).
- **S8** host: the uncommitted fixes need their own test before release; what is left is the stale `selectedMessage` reload and `activeGameEngine` being re-pointed by any received message. Coordinate with host.md and the session editing `MessagesViewController.swift`.

## Needs the owner

- **S3** start with the players who joined; seat caps per game (also settles G5 and F7).
- **G1** what five-seat Gin does about the 10-card option (hide it, or deal 7).
- **G6** forbid re-discarding the card just taken from the discard pile (rule change).
- **G8** let touches through the waiting overlay (the owner's QOL item).
- **F8, C4 caption** neutral game-over wording when the sender lost, and its translations.
- **F4 glow** which seat glows at the end of a group game.
- **G7** a real watcher mode.
- **Per-user seat identity** across devices (D6), if wanted.
- **Layouts** after D8: Gin arc with 10-card hands, Crazy 8s suit label, Golf grid.
