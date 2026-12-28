# Can the 1v1 / group-chat split be unified?

Scope: the three released games (Gin Rummy, Crazy 8s, Golf), with Hearts, Yaniv and Cribbage read as examples of the newer managers. Everything below was traced by reading code. Nothing was built, run, or tested on a device or simulator (this step was read-only), so each behaviour described is "what the code does when read", not an observed result.

Line numbers are as of HEAD `848b92f` on `auto-dev`. The manager files were unmodified in the working tree when read. `MessagesViewController.swift` is being edited by another session right now (TableSim wiring; the engine protocols moved to `Utility/GameProtocols.swift`), so its working-tree line numbers are about 30 higher than the HEAD numbers quoted here.

Paths are relative to `/Users/sawyerchristensen/Documents/DeckedOut/DeckedOut MessagesExtension/` unless they start with `/`.

---

## 1. Short answer

**Yes in memory, no on the wire.**

- The two wire formats cannot be merged for Gin, Crazy 8s and Golf. Released clients decide which decoder to run from the `is1v1` URL flag, they run group rules on anything that arrives as V2, and a 2-seat V2 table is a path no released build has ever created. Traced against the 3.6.4 release commit, a 2-seat V2 Crazy 8s game duplicates a card after a skip card, Gin loses knocking, and with the flag set to true the game does not load at all (section 4).
- "V1 decode-only" is not achievable either: in a 1v1 chat a 3.x peer can only read V1, and a session cannot be converted mid-game because a seat is claimed with a device-scoped ID that only the seat's owner can write.
- What can be unified is the code behind the wire: one seat-based model and one loader per game, with V1 reduced to an encode/decode adapter. That removes roughly 590 lines from the three released games (estimate, section 5).
- The larger duplication is not the V1/V2 split at all. It is the shell that was copied into each of the eight unreleased managers: 327 meaningful lines are identical in all seven V2-only managers, and the shell functions total 3,220 raw lines across the eight. Those games have no released wire format yet, so this is the one place where unification is free, and only until the first of them ships.

**Status, added after the analysis below was written: step (1) is done.** The eight unreleased managers now sit
on one base, `Utility/TableSession.swift` (984 lines) with `Utility/SeatedTable.swift` (247): one envelope, one
loader, one lobby, one step queue, one mid-turn stash. The eight manager files went from 5,069 lines to 2,774,
so with the base that is 4,005 lines doing more than the 5,069 did (lost-send recovery, playback of your own
turn, a seat taken only by a deliberate tap in group chats). Section 6 describes it as a proposal; what was built
differs in two ways. A two-person chat has no lobby and no join at all: the seat is known from who sent the
message, which removes the device-scoped seat problem there. And the eight use new wire names (`hearts2`,
`cribbage2`, ...), so a build that still has the old managers shows its update notice. Steps (2) and (3), which
touch Gin, Crazy 8s and Golf, were not done: see released-games.md.

Recommended order: (1) extract the shared base for the eight unreleased managers before any of them ships; (2) a small hardening pass on the three released managers; (3) fold V1 into an adapter one released game per release, Golf first, behind recorded-payload tests. Do not do Option A.

---

## 2. How the split works today

| Piece | V1 ("legacy", 1v1) | V2 (seats, group) |
|---|---|---|
| Payload | `senderHand` / `receiverHand`, `senderCardBack` | `seats: [UUID]`, `hands`, `currentSeatIndex`, `seatCardBacks` |
| Who am I | Authorship: `isFromMe = !remoteParticipantIdentifiers.contains(message.senderParticipantIdentifier)` (MVC 97, 1352-1353), `isPlayersTurn = !isFromMe` | UUID claim: each device writes its own `localParticipantIdentifier` into a seat through the join lobby |
| Start | No lobby; the receiver simply plays | Lobby; a silent auto-join when exactly one seat is open (e.g. Crazy 8s 948-954) |
| Chosen when | `createNewGameState` sees 2 seats: Golf 757, Gin 827 (`normalizedSeats.count == 2`), Crazy 8s 1188, Cribbage 702 (`<= 2`) | 3 or more seats |
| Chosen on load | URL flag `is1v1` true or absent (absent defaults to true, MVC 1313-1314) | URL flag `is1v1=false` **and** the V2 decode succeeds (Golf 312, Gin 366, Crazy 8s 828) |

The URL carries exactly three items: `is1v1`, `gameType`, `gameState` (MVC 1006-1008, 1031-1033, 1204-1206). There is no version item. The Gin, Crazy 8s and Golf payloads carry no version field either (the eight newer payloads have `schemaVersion`).

Two facts drive most of the conclusions:

1. **Participant IDs are device-scoped.** The SDK header (`Messages.framework/Headers/MSConversation.h`) says `localParticipantIdentifier` identifies the participant "on this device" and changes if the extension is disabled and re-enabled or the app is reinstalled; `remoteParticipantIdentifiers` are "scoped to this device". So a creator cannot write the opponent's ID into a seat ("both seats pre-claimed" is impossible as literally stated), and a seat claimed on one device is not recognisable from the same person's other device or after a reinstall. V1's authorship test has neither limitation. (Inference from the header text; not tested across devices.)
2. **A 2-seat V2 table for Gin, Crazy 8s or Golf has never existed in production.** All three create V1 whenever there are 2 seats, so the 2-seat branches of the V2 code in released builds are unexercised.

`is1v1` currently means four different things (120 occurrences): the wire-format selector in the URL; an in-memory mode flag; a rules selector (2-player rules in Crazy 8s 419, 438, 469, 479; Gin knock 218); and UI (menu knock rules `MainMenuView` 284, the waiting label `WaitingOverlayView` 24, the single-opponent layout in the three opponent views).

---

## 3. Measured duplication

Scripts used (scratch only, nothing in the repo): `/private/tmp/claude-501/s/612126696182/scratchpad/work/unification/` `funcs.py` (brace-matched spans), `twins.py` (V1/V2 twins), `sim.py` and `sim2.py` (similarity after replacing each game's own name), `shell.py` and `rawshell.py` (per-function comparison).

### 3.1 V1/V2 twins in the managers

"raw" = lines as written; "code" = non-blank, non-comment lines; "shared" = code lines that appear verbatim in both twins.

**Golf** (`Games/Golf/Logic/GolfGameManager.swift`, 927 lines)

| V1 | V2 | shared |
|---|---|---|
| `GolfGameState` 11-23 (13 raw) | `GolfV2GameState` 26-39 (14) | |
| `loadLegacyState` 321-389 (69 raw / 50 code) | `loadV2State` 391-532 (142 / 107) | 24 |
| `applyOpponentTurnVisuals` 573-606 (34 / 22) | `applyOpponentTurnVisualsV2` 608-636 (29 / 22) | 16 |
| `resolveGameEnd` 668-683 (16 / 14) | `resolveGameEndV2` 685-712 (28 / 21) | 9 |
| `sendLegacyGameState` 856-878 (23 / 18) | `sendV2GameState` 880-925 (46 / 33) | 8 |
| inline `is1v1` branches: `cardBack(forSeat:)` 100-103, `opponentDeckCardBack` 108-116, `endTurn` 202-208, `opponentReplaceCard` 255-260 and 269-286, `createNewGameState` 757-771 | | |

**Gin** (`Games/Gin/Logic/GinGameManager.swift`, 1002 lines)

| V1 | V2 | shared |
|---|---|---|
| `GinRummyGameState` 30-44 (15) | `GinRummyV2GameState` 47-59 (13) | |
| `loadLegacyState` 376-471 (96 / 65) | `loadV2State` 497-638 (142 / 101) | 38 |
| `hydrateLegacyWinnerFlagsFromRoundResult` 473-494 (22) | none | |
| `prepareOpponentTurnVisuals` 679-702 (24 / 18) | `prepareOpponentTurnVisualsV2` 704-727 (24 / 18) | 12 |
| `sendLegacyGameState` 934-957 (24 / 19) | `sendV2GameState` 959-1001 (43 / 30) | 7 |
| `sendGameStateSwitch` 924-932, `createNewGameState` V1 branch 827-843 | | |

Knocking exists only in V1: comment at 86, `canPlayerKnock` 217-233 starts with `guard is1v1 else { return false }`, `resolveKnockRoundForLegacySender` 299-323, and `GinRummyV2GameState` (47-59) has no round-result fields.

**Crazy 8s** (`Games/Crazy 8s/Logic/Crazy8sManager.swift`, 1405 lines)

| V1 | V2 | shared |
|---|---|---|
| `Crazy8sLegacyGameState` 187-199 (13) | `Crazy8sV2GameState` 202-217 (16) | |
| `loadLegacyState` 837-893 (57 / 44) | `loadV2State` 895-1022 (128 / 94) | 32 |
| `sendLegacyGameState` 1314-1341 (28 / 20) | `sendV2GameState` 1343-1397 (55 / 38) | 12 |
| `sendGameStateSwitch` 1296-1312, `createNewGameState` V1 branch 1188-1203 | | |
| rules, not payload: `resolveStackingTwos` 554-607 (54) | `resolveStackingTwosGroup` 618-670 (53) | 15 |

Crazy 8s is the most unified of the three: `prepareAnimation` (1086-1157) already serves both formats.

**Cribbage** (`Games/Cribbage/Logic/CribbageGameManager.swift`, 791 lines; unreleased): `loadLegacyState` 508-556 (49 / 39) vs `loadV2State` 558-649 (92 / 69), 23 shared; `sendGameState` 305-365 branches on `is1v1` only for the envelope.

**Totals for the three released managers.** V1-only twin code: Golf about 172 raw lines, Gin about 183, Crazy 8s about 101, together about 456 of 3,334 manager lines (14%). Code that literally exists twice (verbatim in both twins): Golf 57 lines, Gin 57, Crazy 8s 44, together 158. The rest of each V1 twin does the same job in a different shape.

The twins have already drifted (found while reading, not searched for exhaustively):

- Gin: the V1 off-turn branch sets `isGameOver` when the local player has won (456-461); the V2 off-turn branch (624-637) sets `playerHasWon` and `.gameEndPhase` without it.
- Gin: `sendLegacyGameState` (934-957) does not increment the local `turnNumber`; `sendV2GameState` does (996).
- Golf: `loadState` (311-319), like Gin's (365-373) and Crazy 8s's (827-835), only prints on a decode failure; the newer managers call `resetToInit()` (Hearts 374-381, Yaniv 403-410).
- Crazy 8s `resetToInit` defaults `is1v1 = false` (1064); Gin and Golf default it to true.

### 3.2 Transcript (bubble) views

| Game | Legacy view (lines) | V2 view (lines) |
|---|---|---|
| Golf | `GolfTranscriptLegacy.swift` 98 | `GolfTranscriptV2.swift` 110 |
| Gin | 88 | 81 |
| Crazy 8s | 69 | 81 |
| Cribbage | 73 | 80 |

Each legacy / V2 pair shares 49-59 identical non-blank lines.

`decideTranscriptView` (MVC 195-620, 426 lines) has one case per game. Each of the four dual-format games spends about 53 lines on a V2 branch plus a legacy branch (Gin 199-251, Crazy 8s 254-307, Golf 310-362, Cribbage 364-415); the seven V2-only games spend about 28 lines each (416-611). Every case tries the V2 decode first and V1 second, and never reads the URL flag.

### 3.3 The copy that is growing: the shell of the newer managers

| Measure | Result |
|---|---|
| Meaningful lines identical in all 7 V2-only managers | **327** (Spades 327 of 368, Hearts 327 of 378, Whot 327 of 387, Yaniv 327 of 394, Scopa 327 of 396, Euchre 327 of 402, Idiot 327 of 405) |
| Same, including Cribbage | 305 in all 8 (Cribbage 305 of 526) |
| Pairwise ordered match | 83-96% (e.g. Spades vs Hearts 433 of 454 / 468; Hearts vs Yaniv 417 of 468 / 489) |
| Raw lines in the shell functions | 383-390 per manager (61-67% of each file), 521 in Cribbage; **3,220 across the 8** |
| The 7 `XV2GameState` envelope files | 51-56 lines each, identical apart from names, comments and the `deck` / `hands` shims; same `CodingKeys` |
| Root views | 2-4 differing lines against Golf's |
| `TranscriptInviteHand` / `TranscriptInvite` | 8-34 differing of about 107; 4-14 differing of about 70 |

Per function, code lines per manager and how many are identical in all eight (an undercount: a line that differs only by a string key counts as different):

| Function | per manager | identical in all 8 |
|---|---|---|
| `loadV2State` | 64-69 | 60 |
| `sendGameState` | 28 (Cribbage 50) | 25 |
| `restoreMidTurnStash` | 25 (Cribbage 30) | 25 |
| `resetToInit` | 23-27 | 22 |
| `getJoinData` | 20 | 19 |
| `joinGame` | 15 | 15 |
| `perform` | 14-15 | 13 |
| `commitStep` | 13-15 | 10 |
| `presentTurn` | 9 | 9 |
| `createNewGameState` | 16-17 (Cribbage 36) | 9 |
| `replaceQueue`, `enqueue`, `skipPendingSteps`, `revealGameEndIfNeeded`, `stashMidTurn` | 7-11 each | 8, 7, 7, 7, 7 |
| `phase`, `needsToJoin`, `cardBack`, `clearMidTurnState`, `saveMidTurnState` | 2-10 each | 4, 3, 3, 3, 2 |

What differs between Hearts and Yaniv is exactly what should differ: display accessors, the player's actions, per-event sounds, the seat-count check and the `newGame` call.

For comparison, Gin, Crazy 8s and Golf share 301 identical meaningful lines (Golf 48%, Gin 46%, Crazy 8s 34% of each file): `loadV2State` 107 / 101 / 94 code lines with 64 identical in all three, `createNewGameState` 32, `resetToInit` 23, `sendV2GameState` 21, `loadLegacyState` 21, `getJoinData` 20, `joinGame` 14, `sendLegacyGameState` 11. All eleven managers share only 103.

### 3.4 Dead surface found along the way

- `conversationID` is a parameter of `loadState`, `saveMidTurnState` and `clearMidTurnState` in all 11 managers and is only ever passed along; no manager reads it (the stash key is `midTurn_<sessionID>`). Its value is the local participant ID string (MVC 1359), not a conversation ID.
- `isPlayersTurn` and `is1v1` are ignored by all 7 V2-only managers' `loadState`.
- `isSpectating` (Golf 85, Gin 111, Crazy 8s 276) is assigned 14 times and never read anywhere in the extension.

---

## 4. Option A traced: 1v1 as a 2-seat V2 table

Released behaviour was read at commit `1193235` ("3.6.4 Release"). The Golf and Gin managers are byte-identical between that commit and HEAD; Crazy 8s differs by 4 inserted lines; the `loadState` dispatch is unchanged from 3.4.0 (`a2487f2`) through 3.6.4, 3.7.0 (`f5c2cd5`) and HEAD; the 3.6.4 `MessagesViewController` has the same V2-first transcript dispatch and the same load path.

### 4.1 A released client receives a 2-seat V2 payload with `is1v1=true` (or no flag)

The manager skips the V2 decode because of the flag, the V1 decode fails (the V1 structs require `senderHand` / `receiverHand`), and the function prints an error and returns (Golf 311-319, Gin 365-373, Crazy 8s 827-835). `loadGameStateToMemory` has already set `activeGameEngine` to the singleton (MVC 1322-1348) and the game view is presented from whatever the singleton holds: an empty table on a cold start, or the previously opened game. A move made on that stale board is sent into the new bubble's session, because `sendGameMove` takes the session from `conversation.selectedMessage`. The bubble itself still draws correctly (the transcript path tries V2 first). **Never send this combination.**

### 4.2 A released client receives a 2-seat V2 payload with `is1v1=false`

It loads as a group table. With one open seat the receiver is joined silently (`joinGame(shouldBroadcast: false)`), `getJoinData` makes the joiner the current seat and adds 1 to `turnNumber`, and the game proceeds **under group rules**:

**Crazy 8s: state corruption.** In the group branch a skip card sets `skipNextSeat` (476; line 472 in 3.6.4). On send (1352-1354):

```swift
let advancement = (skipNextSeat ? 2 : 1) * step
let nextSeat = overrideNextSeat ?? ((mySeatIndex + advancement) % seats.count + seats.count) % seats.count
```

With 2 seats, `(me + 2) % 2 == me`: the message says it is the sender's own turn. The sender's device has gone idle and the other device sees "not my turn", so both wait until the sender reopens the bubble. On reopen, `loadV2State` sets `previousPlayerSeatIndex = lastPlayerSeatIndex`, which is the sender's own seat (991-992), and `prepareAnimation` puts the sender's own post-move hand into `opponentHand` (1092). On the next send (1344-1348):

```swift
allHands[mySeatIndex] = playerHand
if turnNumber > 0 {
    allHands[previousPlayerSeatIndex] = opponentHand
}
```

the second assignment overwrites the sender's new hand with the hand from before the move. The card just played is now both in that hand and on the discard pile; a drawn card would instead vanish from both deck and hand. The draw-two code guards against the turn wrapping back to the mover (654-663, the turn stays local and nothing is sent); the skip code does not, because 2-seat V2 never arises today. Also at 2 seats under group rules: draw-twos cascade through `resolveStackingTwosGroup` instead of the 1v1 back-and-forth, and the Switch red-jack cancel is unavailable (438 requires `is1v1`).

**Gin: playable, minus knocking.** `canPlayerKnock` returns false on a V2 table and the V2 payload has no round-result fields. If a new client added knocking to V2 with new optional fields, a released client would decode the message, ignore the unknown keys and never see the round end. So 1v1 Gin would have to drop knock and undercut for any table a 3.x client might sit at.

**Golf: playable, with wrong presentation.** Reopening your own sent move takes the off-turn branch (509-531): `lastPlayerSeat` is the local seat, `applyOpponentTurnVisualsV2(previousSeat:)` loads the local hand as the opponent's, and the 2-seat branch of `GolfOpponentsSectionView` (61-70) draws `game.opponentHand`, so the player sees their own hand in the opponent's place with their own move replayed as the opponent's. Gin and Crazy 8s have the same 2-seat branch (`GinOpponentsArcView` 40-48, `Crazy8sOpponentsArcView` 41-49). Separately, `applyOpponentTurnVisualsV2` guards on `turnNumber > 0` (609), but joining already raised `turnNumber`, so the first real turn animates a previous move that never happened. That second point should apply to today's group games as well and is worth a look by whoever reviews group chats.

### 4.3 A new client receives V1 from a 3.x client

Works for as long as the new client keeps V1 **load and send**. The session has to stay V1 to the end: the new client cannot write the peer's seat ID (device-scoped), and switching format through an open seat plus the silent auto-join discards the last-move description (`getJoinData` clears `turnActions`, Crazy 8s 1275-1281) and lands the 3.x client on the 2-seat V2 path of 4.2.

### 4.4 Direction, transition, and knowing the peer's version

- **Direction that breaks:** new to old, when the new client creates the game. Old to new is safe.
- **How a client could know the peer's version:** only from a message that peer has already sent. `MSConversation` exposes participant IDs and nothing else. It would need a new URL item (for example `v=`) written by every new client and a per-remote-participant cache. The creator sends the invitation before the peer has sent anything in that game, so the knowledge can only come from an earlier game in the same chat, and it is wrong whenever the peer also plays from a second device on an older build.
- **Transition period:** at least two releases (advertise first, switch later), and V1 creation must remain the fallback for every peer not known to be new. There is no server and no forced update, and a released client shows nothing when it cannot decode (it prints to the console), so there is no way to tell a 3.x user to update. The V1 code therefore stays, with a third creation mode added on top.

Precedent that version skew already fails silently: the Crazy 8s V1 struct gained a required `turnActions` at commit `44483e1` (2026-07-08) and dropped `cardsOpponentDrew`, which the 3.4.0 struct (`a2487f2`) requires. By code reading, a 1v1 Crazy 8s game between a build up to 3.4.0 and any later build cannot be decoded in either direction, and the only symptom is the stale or empty board of 4.1.

### 4.5 What V1 does that V2 does not

- No join step and no turn-number bump before the first move.
- Seat identity survives a second device and a reinstall (by the SDK header, section 2).
- A self-chat is treated as a 2-seat 1v1 table (MVC 1284-1287, comment at 1267-1270; I did not trace self-chat play itself). On V2 the second seat could never be claimed there, because `getJoinData` refuses an ID that is already seated (Crazy 8s 1252).

---

## 5. The three options

### Option A: 1v1 becomes a 2-seat V2 table, V1 decode-only

| | |
|---|---|
| Lines removed | In theory Option B's total plus about 125-150 (the three `sendLegacyGameState` functions, 75 lines, and the V1 branches of `createNewGameState`, 48). In practice none of that can be deleted while a 3.x peer may exist, and a capability item, a peer cache and fixes for the 2-seat V2 defects are added. Net: more code, not less, for the foreseeable future. |
| Risk | High. Card duplication in Crazy 8s against every released client, knock removed from 1v1 Gin, games that do not open if the flag is wrong, seats lost on a second device or after reinstall, and no channel to tell old clients to update. |
| Migration steps | 1. Ship capability advertisement (`v=` in the URL) and a visible "update needed" state. 2. Fix the 2-seat V2 defects in the new client (they cannot be fixed in released ones). 3. Add round results to the Gin V2 payload. 4. Releases later, create V2 only for peers cached as new. 5. Keep V1 creation, load and send as the fallback indefinitely. |
| Must be tested | Every pairing of new and released builds, both creation directions, all three games and each Crazy 8s variant, on real devices (simulators cannot send iMessages); second device; reinstall mid-game; self-chat. |

### Option B: both payloads stay on the wire, one seat-based model and one loader behind them

Design:

- In memory every game is a seat table: `seats`, `hands[seat]`, `currentSeat`, `lastActorSeat`, `seatCardBacks`. `is1v1` disappears from the model.
- **Seat resolver** with two strategies. *Authorship* (V1 sessions): seat numbers are local to the device, so on decode put the local player at seat 0: `hands = isFromMe ? [senderHand, receiverHand] : [receiverHand, senderHand]`, `lastActorSeat = isFromMe ? 0 : 1`, `currentSeat = isFromMe ? 1 : 0`; on encode `senderHand = hands[mySeat]`, `receiverHand = hands[1 - mySeat]`. Cribbage's V1 already does a version of this (`let seat = isPlayersTurn ? 1 - state.senderSeat : state.senderSeat`, manager 531). *UUID claim* (V2 sessions): unchanged.
- **V1 adapter** per game: the V1 struct stays byte-for-byte as it is, plus `toSeated(isFromMe:)` and `init(seated:mySeat:)`, roughly 45-60 lines per game.
- **One loader** (today's `loadV2State`), with one new rule that V1 needs and V2 at 2 seats lacks: when the last mover is the local player, do not replay, and set `opponentHand` to the other seat's hand. That rule is also what removes the Golf and Crazy 8s defects in 4.2 for any future 2-seat V2 table.
- The session remembers its wire format in a private value (`.authorship` or `.seats`) used only to pick the encoder and to write the URL flag. Rules and UI read `seats.count`.

Per game: Golf's V1 and V2 are equivalent at 2 seats (same go-out rule, same tie rule in `resolveGameEnd` 668-683 and `resolveGameEndV2` 685-712), so it is the simplest. Crazy 8s already shares its animation; its `is1v1` rule branches become `seats.count == 2`, which changes nothing for any table that can exist today (V1 is created exactly when there are 2 seats). Gin needs the round winner held as a seat in memory, mapped to and from V1's sender / receiver.

| | |
|---|---|
| Lines removed (estimate) | Manager V1 twins about 456 (Golf 172, Gin 183, Crazy 8s 101); legacy transcript views 255 (98 + 88 + 69); legacy branches in `decideTranscriptView` about 69. Gross about 780. Added back: adapters about 150 and a shared resolver and load gate about 40. **Net about 590.** Cribbage adds about 115 more (49 + 73 + 23, less its adapter). |
| Risk | Medium. No wire change, so a released peer cannot tell the difference if the adapter is exact; the danger is a regression in three shipped games that share no server-side rollback. Contained by doing one game per release behind recorded payloads. |
| Migration steps | 1. Hardening pass (section 7), shippable alone. 2. Record a payload corpus per game from the current build: invitation, every move type, win, each Crazy 8s variant, Gin knock / undercut / gin, with and without the optional fields. 3. Add the seated model and the V1 adapter beside the existing code and assert decode, adapt, encode gives an equal struct for every corpus entry. 4. Route V1 loads through the adapter into the single loader; delete `loadLegacyState` and the V1 visuals and game-end twins. 5. Turn `sendLegacyGameState` into the adapter's encode. 6. Re-key rule and UI branches from `is1v1` to `seats.count == 2`. 7. Map V1 to seats once in `decideTranscriptView`, delete the legacy transcript view. 8. Order: Golf, then Crazy 8s, then Gin. |
| Must be tested | Corpus round trip (compare decoded structs, since `JSONEncoder` key order is not stable). New build against the 3.6.4 manager source through payloads only, both directions. Mid-turn stash written by the old build and restored by the new one (`midTurn_<session>`). Reopening one's own sent bubble. Card backs. Bubble rendering for both formats. Group games unchanged. The table harness another session is adding under `/Users/sawyerchristensen/Documents/DeckedOut/docs/testing/table-harness/` drives real managers on the Mac by payload, but its `run.sh` lists only the eight unreleased games today; Gin, Crazy 8s and Golf would each need a `TableSimPlayable` extension first. I did not run it. |

### Option C: leave it

| | |
|---|---|
| Lines removed | 0 |
| Risk | None new. The cost is ongoing: every 1v1 fix in the three released games has to be made in two loaders, and they have already drifted (section 3.1). |
| Note | The split is frozen rather than growing: 7 of the 8 newer games are V2-only. Leaving it is a defensible choice for the released three provided the hardening pass is done anyway. |

---

## 6. The shared base for the newer managers

*This section is the proposal as written before the work. It has since been built: see the status note in
section 1, and shared-code-review.md for what reviewing it found.*

All eight newer engines have the same shape: a value type `XTable: Codable, Equatable` with `var actor: Int?`, a `Phase` that includes `.gameOver`, `mutating func apply(_:by:) throws -> [XStep]`, `static func replay(from:decisions:by:expecting:) -> [XStep]?`, and `XStep` carrying `after`. The envelope is the same in all of them (`schemaVersion`, `sessionID`, `turnNumber`, `seats`, `seatCardBacks`, `table`, `turnStartTable`, `turnDecisions`, `lastActorSeat`). The outcome accessor is the one inconsistency: `winningSeat` in Hearts, Whot and Yaniv, `winningTeam` in Cribbage, Spades, Euchre and Scopa.

Proposed shape:

```swift
protocol TableEngine: Codable, Equatable {
    associatedtype Decision: Codable
    associatedtype Step                       // exposes `after: Self`
    var actor: Int? { get }
    var isOver: Bool { get }
    mutating func apply(_ decision: Decision, by seat: Int) throws -> [Step]
    static func replay(from: Self, decisions: [Decision], by seat: Int, expecting: Self) -> [Step]?
}

struct SeatedEnvelope<Table: TableEngine>: Codable { /* today's keys, unchanged */ }

class TableSession<Table: TableEngine>: ObservableObject, GameEngine, GroupChatCapable {
    // load guard, concurrent-join winner, join-overwritten record, lobby and silent auto-join,
    // card-back padding, step queue, newest-sent guard, requiresUpdate, mid-turn stash, send
    // per-game hooks: gameType, storage prefix, seat-count rule, newTable(seatCount:), sound(for:), outcome
}

final class HeartsManager: TableSession<HeartsTable> { static let shared = HeartsManager() /* accessors, tap handlers */ }
```

Why a generic base class and not protocol extensions: the shared code is stateful (`sessionID`, `turnNumber`, `seats`, the step queue) and published to SwiftUI. Protocol extensions cannot hold stored or `@Published` properties, so each manager would still declare about 25 of them. Swift does not allow static stored properties in generic types, so `shared` stays on each concrete subclass, which also keeps the existing `as? HeartsManager` casts in `presentGameView` working.

Estimated effect: about 340 of each manager's roughly 385 shell lines move into a base of about 450 lines, a net of roughly 2,200-2,500 lines; the seven envelope files (about 370 lines) become one (about 300 saved); the seven V2-only cases of `decideTranscriptView` (196 lines) become one generic helper (about 150 saved). The new `TableSimPlayable` conformance would also shrink: 5 of its 9 members are generic in the Hearts conformance (`simSeats`, `simActors`, `simIsGameOver`, `simSkipAnimations`, `simCommitNextStep`).

*(Since decided otherwise: 4.1.0 rebuilds these three on the base, beside the old managers. See `docs/engines-4.1/README.md`.)* Gin, Crazy 8s and Golf should **not** join this base. They are imperative, with no table value or replay, so it would be a rewrite of three shipped games. They can share small stateless helpers with it (card-back padding with `"cardBackRed"`, which each of them writes three times; the load-gate test including the concurrent-join comparison; the join-record key), worth perhaps 40-60 lines each.

Timing matters more than size. These eight games have no released wire format, so the envelope, the seat model and the 1v1 behaviour can still be chosen freely. The moment one ships, they are frozen the way V1 is. Two decisions to make before that:

- **1v1 seat identity.** In a 1v1 chat a V2-only game today is a 2-seat table whose second seat is filled by the silent auto-join, so the "2-seat table with no lobby" of Option A already exists there, and is fine because no released client has to cope with it. Its one weakness is the device-scoped seat. The envelope already carries `lastActorSeat`, so a 2-seat table in a 1v1 chat could resolve the local seat by authorship instead, with no join at all. This is a design option to validate, not something I traced as working.
- **Seat count for the UI.** `is1v1` is the constant `false` in these managers (Hearts 38, Yaniv 38) and their game views pass `is1v1: false` literally (for example `YanivGameView` 242), so a 2-seat table shows the plural waiting label. Reading the seat count fixes it.

The extraction should follow, not race, the per-game audits other sessions are running on these managers.

---

## 7. Hardening for the released three (independent of the option chosen)

1. **Decode by shape, not by flag.** Try V2, then V1, as the transcript path already does. The structs are mutually exclusive on their required keys. This also brings back the group games from the 3.0-3.4 window that the flag rename orphaned (MVC 1310-1312).
2. **Keep writing `is1v1` exactly as now.** Released clients gate their V2 decode on it.
3. **Reset and say so on an undecodable payload.** Call `resetToInit()` and show an "update needed" state, as the newer managers do with `requiresUpdate`, instead of leaving the previous game on screen (4.1).
4. **Start writing a version item in the URL now.** It costs one query item, released clients ignore unknown items, and without it no later build can ever learn what a peer supports.
5. **Close the 2-seat V2 holes in the new code**: the skip that hands the turn back to the mover, and the replay of one's own move. Released builds cannot be fixed, but later builds become safe.

---

## 8. The TO DO items

Line numbers are those of the working-tree `/Users/sawyerchristensen/Documents/DeckedOut/TO DO.md` (another session has edited it; at HEAD the same items are at 117, 119 and 121).

**"Replace `is1v1` flag with seat count?"** (line 123). Yes for rules and UI, where it is already equivalent for every table that can be created (2 seats creates V1 in all four dual-format managers). No as the wire-format selector: once 2-seat V2 tables exist (they already do for the newer games in 1v1 chats) seat count no longer implies the format, so the format must be an explicit private property of the session, and the URL flag must still be written. `MenuViewModel.is1v1` (`MainMenuView` 2533) is a third thing, the size of the chat, and would read better as `isOneOnOneChat`.

**"Is `isFromMe` needed in transcripts?"** (125). Yes, for V1 payloads only: it is the only way to tell which of `senderHand` / `receiverHand` is the viewer's (`GolfTranscriptLegacy` 15-18, 42, 50, 66; `GinTranscriptLegacy` 15-19, 28, 59; `Crazy8sTranscriptLegacy` 15-16, 43; `CribbageTranscriptLegacy` 16, 42). The V2 views use `localParticipantID` and do not need it. Under Option B it shrinks to one adapter call per game in `decideTranscriptView` and the four legacy views (328 lines) go.

**"GameManager cleanup"** (127). The cleanup with real size is the shared base of section 6. Smaller items: drop the unused `conversationID`, `isPlayersTurn` and `is1v1` parameters where nothing reads them, delete `isSpectating`, and replace the 11-way chains in `presentGameView` (MVC 642-697) and `loadGameStateToMemory` (MVC 1322-1348) with one table keyed by `GameType`.

---

## 9. What I would not do

1. Create V2 tables in 1v1 chats for Gin, Crazy 8s or Golf.
2. Delete V1 encode, or call V1 "decode-only".
3. Convert a session from V1 to V2 mid-game.
4. Send V2 with `is1v1=true`, or stop writing the flag, or rename it again.
5. Derive the wire format from the seat count.
6. Move Gin, Crazy 8s or Golf onto the generic base.
7. Refactor a released manager without a recorded-payload corpus and a check against the 3.6.4 source, or more than one game per release.
8. Change the name or optionality of any field in a released payload struct.
9. Make a device-scoped UUID the only seat identity in 1v1 chats for the games that have not shipped yet.

---

## 10. Limits of this analysis

- Nothing was built or run. Device behaviour (IDs across a user's devices, self-chat) comes from the SDK header text and code comments.
- "Released" means commit `1193235`, titled "3.6.4 Release"; there are no git tags, and which builds reached the App Store is inferred from commit titles. 3.7.0 and 3.8.0 were checked only for the `loadState` dispatch.
- Line-removal figures for Options A and B and for the shared base are estimates built from the measured spans in section 3; the spans and identical-line counts themselves are measured.
- Golf's first-turn animation and the multi-seat arc's handling of "the animating seat is my own" were read only far enough to flag them.
- The eight unreleased games were read for structure only, as asked; their rules and readiness are being reviewed elsewhere.
