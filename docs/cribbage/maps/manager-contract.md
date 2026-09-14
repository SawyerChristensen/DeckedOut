# Game-manager contract for CribbageManager

**Files** (short names used below; all under `/Users/sawyerchristensen/Documents/DeckedOut/DeckedOut MessagesExtension/`)
- `MVC` = `MessagesViewController.swift`
- `Golf` = `Games/Golf/Logic/GolfGameManager.swift` (`GolfManager`)
- `Gin` = `Games/Gin/Logic/GinGameManager.swift` (`GinRummyManager`)
- `C8` = `Games/Crazy 8s/Logic/Crazy8sManager.swift` (`Crazy8sManager`)
- `Crib` = `Games/Cribbage/Logic/CribbageGameManager.swift` (uncommitted draft)
- `Scorer` = `Games/Cribbage/Logic/CribbageScorer.swift`
- Also read: `Utility/WinTracker.swift`, `Utility/GameCenterManager.swift`, `Utility/CardDef.swift`, `Views/JoinGameView.swift`, `Games/Golf/UI/GolfRootView.swift`, `Games/Golf/UI/GolfGameView.swift`

## 0. Protocols and where the host calls them (MVC)

**Protocols**
- `protocol GameEngine: AnyObject` (MVC:754-767)
  - Properties: `onTurnCompleted`, `playerHand`, `isGameOver`, `playerHasWon`, `discardPile`, `is1v1`, `extensionWidth { get set }`.
  - Methods: `createNewGameState(seats:) -> Data?`, `loadState(from:isPlayersTurn:localParticipantID:is1v1:conversationID:isExplicitChange:)`, `saveMidTurnState(conversationID:)`, `clearMidTurnState(conversationID:)`.
- `protocol GroupChatCapable: GameEngine` (769-776): `static var unclaimedSeat`, `isJoiningPhase`, `onJoinCompleted`, `joinWasOverwritten`, `joinGame(shouldBroadcast:)`.
- `BasicGameState` (740-745): `sessionID`, `deck`, `discardPile`, `turnNumber`. `V2GameState` (747-751) adds `seats`, `hands`, `currentSeatIndex`.

**Call sites**
- **Loading.** `loadGameStateToMemory` (687-713) picks the singleton for the `GameType`, calls `setupEngineListener()`, then calls `loadState(isPlayersTurn: !isFromMe, localParticipantID: conversation.localParticipantIdentifier, is1v1: <url flag>, ...)`. `isFromMe = !remoteParticipantIdentifiers.contains(sender)` (705).
  - `didSelect` (124) and `didReceive` (130) pass `isExplicitChange: false`.
  - `willTransition(.expanded)` passes `isExplicitChange: true` (149), so expanding a bubble always resets and reloads.
- **Mid-turn hooks.** `didResignActive` calls `saveMidTurnState` (117). A successful `conversation.send` calls `clearMidTurnState` (579).
- **Creating a game.** `createGame` (424-486) calls `createNewGameState(seats: normalizedSeats(...))` (461) and reads `activeGameEngine?.is1v1` straight after for the URL (468). It then sets `activeGameEngine = nil` (485). The creator's device never loads the invite into memory.
- **Seats.** `normalizedSeats` (644-658) returns unique participant IDs. Texting yourself returns `[localID, localID]`, which counts as a 1v1.
- **Captions.** `sendGameMove` (488-591) picks captions from `isGameOver` / `playerHasWon`. When not game over, the summary is "Discarded X of Y" built from `discardPile.last` (561-565).
- **Callbacks.** `setupEngineListener` (715-728) wires `onTurnCompleted` to `sendGameMove`. It wires `onJoinCompleted` to `sendJoinMessage` only if the engine is `as? any GroupChatCapable`.
- **Adding `case cribbage` to `GameType` (732-737)** breaks the exhaustive switches at MVC:169 (transcript), 432 (createGame), 514 and 547 (captions) and 690 (load). It also needs:
  - a branch in `presentGameView` (365-389, an if/else chain);
  - a join caption (604; has `default`);
  - checks at MainMenuView:1858/1876, RulesView:123/167 and DeckInviteChant:55 (each has a `case .golf`).

## 1. Contract checklist

1. **State types.**
   - V1 is `XGameState: Codable, BasicGameState` with `senderHand`/`receiverHand` and `senderCardBack: String?`.
   - V2 is `XV2GameState: Codable, V2GameState` with `seatCardBacks: [String]?`.
   - Fields added later are Optional "for backward compat" (Golf:22,38; Gin:40-43; C8:193,209-211).
2. **Singleton shell** (Golf:42-44, 138-142): `class XManager: ObservableObject, GameEngine, GroupChatCapable`, `static let shared`, `static let unclaimedSeat = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!`, `private init() {}`, `@Published var extensionWidth: CGFloat = 375`, `var hasPerformedInitialLoad`, `var is1v1`, and both callbacks.
3. **V1 vs V2 in `createNewGameState`** (Golf:730-799; Gin:794-865).
   - Deal, then `let myCardBack = CurrentTheme.shared.selectedName`.
   - `seats.count == 2`: build V1 with `turnNumber: 0` and `senderCardBack: myCardBack`, set `self.is1v1 = true`.
   - Otherwise build V2: `seatList = [seats[0]]` plus `unclaimedSeat` for the rest, `initialBacks[0] = myCardBack`, `currentSeatIndex: 1 % playerCount`, set `self.is1v1 = false`.
   - Gin also maps a single seat to two: `seats.count == 1 ? [creatorSeat, creatorSeat] : seats` (Gin:800).
   - In both modes the person who receives the invite moves first. `is1v1` must be set before returning, because MVC:468 reads it.
4. **Decode dispatch** (Golf:311-319):
   ```swift
   if is1v1 == false, let v2State = try? JSONDecoder().decode(GolfV2GameState.self, from: data) { loadV2State(...) }
   else if let state = try? JSONDecoder().decode(GolfGameState.self, from: data) { loadLegacyState(...) }
   else { print("Error: Failed to decode GolfGameState from data.") }
   ```
5. **Load guard** (Golf:322-330, 392-402):
   ```swift
   let isInitialLoad = (self.sessionID == nil)
   let isSameSession = (self.sessionID == state.sessionID)
   let isNewTurn = state.turnNumber > self.turnNumber
   guard isInitialLoad || (isSameSession && isNewTurn) || isExplicitChange else { return }
   if isExplicitChange { resetToInit() }
   ```
   - When a message for the open game arrives (`didReceive`), the manager reloads in place and `turnNumber` changes.
   - GolfGameView animates from `.onChange(of: game.turnNumber)` and from `.task` (113-128), then sets `hasPerformedInitialLoad = true` (449).
   - Messages from other sessions are ignored.
6. **`isConcurrentWinner` (V2 only)** (Golf:395-397): same session and same `turnNumber` (two people joined at once). Accept the incoming state if `state.seats.map{$0.uuidString}.joined() > self.seats...joined()`.
7. **V1 sender/receiver mapping** (Golf:332-388).
   - Always copy `is1v1 = true`, `sessionID`, `turnNumber`, `deck`, `discardPile`.
   - Card back: `if isPlayersTurn, let sentBack = state.senderCardBack { opponentCardBack = sentBack }`. A nil never overwrites a known back.
   - If `isPlayersTurn`: `playerHand = receiverHand`. Then either restore the mid-turn stash, or build the opponent's move visuals and choose `.animationPhase` or the first action phase.
   - Otherwise: `playerHand = senderHand`, `opponentHand = receiverHand`, then either the game-end check or `.idlePhase`.
8. **"Is there a move to animate?"**
   - Golf uses `guard state.turnNumber > 0` (574, 609).
   - Gin checks for nil move indices (680-684).
   - C8 checks for an empty `turnActions` (1096).
   - Copy Gin or C8, not Golf (see §2).
9. **Join flow.**
   - **`getJoinData`** (Golf:823-854):
     - Returns nil if the player already has a seat.
     - Fills `firstIndex(of: unclaimedSeat)`, pads the backs, then writes `updatedBacks[openIndex] = CurrentTheme.shared.selectedName`.
     - Sets `turnNumber: state.turnNumber + 1` and clears last-move metadata.
     - If the lobby is now full, `currentSeatIndex` becomes the joiner's seat, so the last joiner moves first.
   - **`joinGame(shouldBroadcast:)`** (801-821):
     - Sets `joinWasOverwritten = false` and `pendingJoinState = nil`.
     - Records the join: `UserDefaults.standard.set(joinData, forKey: "golf_joined_\(sessionID)")` (Gin uses `gin_joined_`, C8 `crazy8s_joined_`).
     - Calls `onJoinCompleted?(joinData, .golf)` if broadcasting.
     - Calls `loadState(from: joinData, isPlayersTurn: false, localParticipantID: lpID, is1v1: false, conversationID: "")`.
     - If still `isJoiningPhase`, sets `isSettlingAfterJoin = true` and clears it with a 2s `Task { @MainActor }` sleep.
   - **Join was overwritten** (Golf:404-416): the player is not in `seats` but the `_joined_` record exists.
     - Set `localParticipantID`, `pendingJoinState`, `seats`, `turnNumber`, `isJoiningPhase = true`, `joinWasOverwritten = true`.
     - Return before `sessionID` is assigned.
     - JoinGameView shows the retry message (22-28).
   - **Lobby still open** (435-456):
     - Copy the common fields and padded backs, then set `isJoiningPhase = true` and `pendingJoinState = state`.
     - If the player has a seat: set `mySeatIndex` and `playerHand`.
     - Else if exactly one seat is empty: `Task { @MainActor in self.joinGame(shouldBroadcast: false) }; return` (auto-join, no join message).
     - Otherwise: `phase = .idlePhase; return`.
   - **Root view** (GolfRootView:19-31): `if game.needsToJoin || game.isSettlingAfterJoin { JoinGameView } else { GameView().id(game.sessionID) }`. `needsToJoin` is `isJoiningPhase && !seats.contains(localParticipantID)` (94-97).
10. **Spectating.**
    - Game started and the player has no seat: `playerHand = []`, `isSpectating = true`, `.idlePhase` (Golf:462-467).
    - Seated but not on turn: `isSpectating = true` and `isAnimatingOpponentTurn = hasVisuals` (509-531).
11. **Seat math.**
    - On your turn: `playerBeforeUser = (seatIndex - 1 + count) % count`, stored in `animatingOpponentSeat` (472-473).
    - Off turn: `(currentSeatIndex - 1 + count) % count` (524-525).
    - C8 sends an explicit `lastPlayerSeatIndex` (209, 987) because skips break the "minus one" math.
    - Next seat is `(mySeatIndex + 1) % seats.count`. After sending, `animatingOpponentSeat = mySeatIndex` (923).
12. **Card backs.**
    - Helpers: `cardBack(forSeat:)` and `opponentDeckCardBack` (Golf:100-116).
    - Incoming: `state.seatCardBacks ?? Array(repeating: "cardBackRed", ...)`, padded to `seats.count` (428-432).
    - Outgoing: pad, set `outgoingBacks[mySeatIndex] = CurrentTheme.shared.selectedName`, and after encoding set `self.seatCardBacks = outgoingBacks` (892-898, 922).
    - Gin's V1 also sends `receiverCardBack`, because the receiver can win on the sender's turn (Gin:41, 946).
    - When an opponent's card lands: `discardCrossfadeFromBack = cardBack(forSeat: animatingOpponentSeat)` (Golf:265).
13. **Mid-turn stash.**
    - Key: `"midTurn_\(sessionID.uuidString)"`.
    - Save only during the interactive phase. Restore only on your turn, and undo the deck/discard side effects (Golf:344-362).
    - Gin tags the stash with a turn number and deletes it if the turn doesn't match (13-16, 402-417). C8 does nothing (815-821).
14. **Opponent-turn animation.**
    - Opponent action functions guard `phase == .animationPhase || isAnimatingOpponentTurn`.
    - They keep `allHands[animatingOpponentSeat]` in sync (Golf:255-260).
    - Off-turn viewers clear `isAnimatingOpponentTurn` after 1s with `Task { @MainActor ... }` (275-279).
15. **Reshuffle.** `if deck.count == 1 { reshuffleDiscardIntoDeck() }` before sending, keeping the top two discards (Golf:200, 289-296). Not needed for cribbage, which uses one deal per hand.
16. **Sending.**
    - Build the state with `turnNumber: self.turnNumber + 1`.
    - `guard let data = try? JSONEncoder().encode(...) else { print(...); return }`.
    - Then `self.turnNumber += 1` and `onTurnCompleted?(data, .golf)` (856-878).
    - V2 first writes `allHands[mySeatIndex] = playerHand`, and if `turnNumber > 0` also `allHands[previousSeat] = opponentHand` (881-886).
    - C8 delays the callback with `Task { @MainActor [weak self] in self?.onTurnCompleted?(...) }` (1332-1336).
17. **Game end** (Golf:668-712).
    - Set `playerHasWon` and `opponentHasWon`, call `SoundManager.instance.playGameEnd(didWin:)`, then set `phase = .gameEndPhase` and `isGameOver = true`.
    - Record the win with `WinTracker.shared.recordWinOnce(for: "Golf", sessionID:)` plus `GameCenterManager.shared.reportWin(firstWin: .firstWinGolf)` (714-717).
    - Golf's transcript views make the same two calls in `.onAppear { if playerWon {...} }` (GolfTranscriptLegacy ~69-74, GolfTranscriptV2 ~81-86). That way a winner who never opens the game still gets the win.
    - `recordWinOnce` counts once per session using the key `"<title>_wins_counted_<session>"` (WinTracker:41-46).
18. **`resetToInit` must reset every field** (Golf:534-571; Gin:640-676).
    - Board: `sessionID`, hands, deck, discard, `phase = .animationPhase`, move metadata.
    - Win and turn state: win flags, `hasPerformedInitialLoad`, `turnNumber`.
    - V2 seats: `seats`, `mySeatIndex`, `allHands`, `animatingOpponentSeat`, `isSpectating`, `isAnimatingOpponentTurn`, `is1v1 = true`.
    - Join flags: `isJoiningPhase`, `isSettlingAfterJoin`, `joinWasOverwritten`, `pendingJoinState`.
    - Card backs: `opponentCardBack = "cardBackRed"`, `seatCardBacks = []`, `discardCrossfadeFromBack = nil`.
    - Gin also resets `localParticipantID` (668).

## 2. Where the three managers differ

| Concern | Golf | Gin | C8 | Copy |
|---|---|---|---|---|
| Mid-turn stash | Untagged `Card` (298-304) | `MidTurnStash(turnNumber, hand)`; stale stashes are deleted (13-16, 402-417). Newest pattern: 4e26d4e "Fixed 12-card Gin Hand Bug" | None | **Gin** |
| Local `turnNumber` after a V1 send | `+= 1` (876) | Not incremented (934-957) | `+= 1` (1331) | **Golf / C8** |
| Deciding whether to animate | `turnNumber > 0` (574/609). Joins also bump `turnNumber` (846), so the first V2 turn after the lobby fills apparently takes the `discardPile.popLast()` path and plays a phantom deck-to-discard animation | Nil move indices (680-684) | Empty `turnActions`, plus a check that the discard pile still matches (1096-1109) | **C8** |
| Animation data | Index metadata | Index metadata | Ordered action log that `prepareAnimation` rewinds (1082-1153) | **C8**: cribbage turns can hold several plays after a "go" |
| Win counting | `recordWinOnce` in the manager and in transcripts | `incrementWins` only on the local winning discard (285, 316); a receiver's undercut win is never counted | `incrementWins` (710) | **Golf** |
| Winner info | Worked out from hands | Explicit `roundWinner: .sender/.receiver` and `roundWinType`, read back by `hydrateLegacyWinnerFlagsFromRoundResult` (473-494) | Empty hand | **Gin**: a cribbage winner can't be worked out from the final board |
| When the result is shown | Immediately on load | After the closing animation (765-773) | When the last card lands (751-757) | **Gin** |
| Send callback | Synchronous | Synchronous | Delayed with a `@MainActor` Task | **C8** |
| `is1v1` default | true | true | false (271, 1060) | true |
| Per-session counter | — | — | `"crazy8s_myturns_<session>"` (1284-1290) | Use this pattern if you need one |

## 3. Review of the uncommitted Cribbage draft

**Bugs and gaps**
1. **Doesn't compile.** `.cribbage` isn't in `GameType` (Crib:219). Adding it needs every switch site in §0.
2. **It auto-discards the other human's crib cards on the local device** (Crib:138, 148-156).
   - Both players are humans on separate devices, and there is no AI anywhere in the codebase.
   - "Single player" in `TO DO.md` means the 1v1 mode: `is1v1` replaced the old `isSinglePlayer` flag (MVC:678-682).
   - `TO DO.md:15` ("AI opponent: crib discard selection + pegging card choice", added in d7ae779) looks like a planning mistake. Confirm with the user before building an AI.
3. **The discard flags are hardcoded.** `sendGameState` sends `senderDiscardedToCrib: true, receiverDiscardedToCrib: true` (208-209). The correct order:
   - **Turn 0:** invite. The creator deals; each player has 6 cards.
   - **Turn 1:** the non-dealer (who received the invite) discards 2 and sends. Only the sender's flag is set; no starter yet.
   - **Turn 2:** the dealer discards 2. This device cuts the starter and applies heels once, then sends.
   - **Turn 3:** the non-dealer leads the pegging.
4. **Game-end phase gets overwritten.** `cutStarter → addPoints → resolveGameEnd` sets `.gameEndPhase`, then line 141 sets `.playPhase`.
5. **Wrong phase on the opponent's turn.** Line 266 (`starter == nil ? .idlePhase : .playPhase`) lets the local player peg during the opponent's turn. It must be `.idlePhase` (or the game-end phase). The "waiting on the other discard" branch (254-255) can never run when turns strictly alternate.
6. **No animation.** Loading never sets `.animationPhase`, so the opponent's discard or peg is never animated and the view's `turnNumber` hook has nothing to run.
7. **Double-counting risk for heels and points.**
   - Rule: only the device making the move changes scores, before encoding. Loading only copies scores.
   - `cutStarter()` is public and only guarded by `starter == nil` (160), so a view calling it is a hazard.
   - `lastCutScore` is never set on the receiving device. Show heels there with `CribbageScorer.heels(starter:)`, display only.
   - Pegging and the show work the same way: recompute the breakdown for display, take totals from the payload.
8. **Game end.**
   - `loadState` ends the game immediately (269-273), before any animation. It should wait, like Gin.
   - It checks the local score first, which favours the local player, and `addPoints` keeps scoring after 121.
   - Cribbage scoring order decides the winner: pegging points as they happen, then the show goes non-dealer hand → dealer hand → crib and stops at the first 121. Send explicit winner info (`.sender/.receiver`) and a `receiverCardBack`.
   - **Missing:**
     - win recording in the transcript's `.onAppear`;
     - `"Cribbage"` in `WinTracker.totalWins` (48-51) and in `syncAchievementsWithWinCounts` (216-218);
     - a menu `availableGames` title that exactly matches `"Cribbage"` (MainMenuView:1057-1062);
     - a Golf-style caption: `playerHasWon ? "I won…" : "You won…"` (MVC:532-537).
   - There is no `.firstWinCribbage` achievement, and project memory says Game Center can't work in the extension. Skipping `reportWin` is fine, but make that a deliberate choice.
9. **Mid-turn stash** (277-279, 304-309).
   - It's an untagged `[Card]`, which brings back the bug Gin fixed. It's worse here because one session goes through many discard phases.
   - The `!selectedForCrib.isEmpty` guard means clearing the selection never replaces an older stash.
   - Use a file-private `{turnNumber, selected}` struct like Gin's.
10. **Group chats.**
    - `guard seats.count == 2 else { return nil }` (81), and the manager isn't `GroupChatCapable`.
    - The menu has no per-game 1v1 gate, so in a group chat tapping Cribbage silently does nothing (MVC:461-464).
    - V2 cribbage is also capped at 3-4 seats (3 players: 5 cards, discard 1, plus 1 deck card to the crib; 4 players: partners). Golf, Gin and C8 add decks instead.
11. **Missing from the payload.**
    - Pegging sequence and running count.
    - Cards each player has played (hands must stay whole for the show).
    - "Go" / last-card state and who leads.
    - Hand counter and dealer rotation for the next deal.
    - A move log for animation, and winner info.
    - Keep `discardPile` empty, or MVC:561-565 will caption "Discarded X of Y".
12. **Minor.**
    - `opponentCardBack = state.senderCardBack ?? "cardBackRed"` (249) overwrites a known back.
    - `resetToInit` doesn't reset `is1v1 = true` and has none of the V2 or join fields.
    - `onJoinCompleted` is missing.

**Worth keeping**
- The state skeleton: sessionID, deck, `discardPile: []`, turnNumber, sender/receiver hands, crib, starter, `dealerIsSender`, scores, `senderCardBack`.
- The V1 deal: non-dealer first, and `Deck()` is already shuffled (CardDef:116). It also sets `is1v1 = true` before returning.
- `winningScore`, the clamp in `addPoints`, `toggleCribSelection` and `canConfirmCribDiscard`.
- The load guard and the swap of hands, scores and `isDealer = !dealerIsSender`.
- Encoding, then `turnNumber += 1`.
- The save/restore/clear structure (once tagged), and `resetToInit` as a starting point.

**Throw away:** `opponentDiscardToCrib`, the order of steps in `confirmCribDiscard`, the hardcoded flags, the off-turn phase mapping, and ending the game immediately on load.

## 4. Scorer API notes

- **`countingValue(_:)`** (51-53) returns `min(rank.rawValue + 1, 10)`. `Rank` starts at `ace = 0` (CardDef:71-72).
- **`scoreHand(_ hand: [Card], starter: Card, isCrib: Bool = false)`** (63-74) scores the show.
  - Fifteens, pairs, runs (one item per combination, so double runs list separately), flush and nobs.
  - A flush needs exactly 4 hand cards; the crib only scores a 5-card flush.
  - **Heels is not included.** Score it at the cut with `heels(starter:)` (77-80), which returns `.zero` unless the starter is a Jack.
- **`scorePlay(sequence:)`** (90-126) scores only the last card played. `sequence` is every card since the count last reset.
  - 15 scores 2; 31 scores 2 (never both).
  - Trailing same-rank pairs score `n*(n-1)`, so 2, 6 or 12.
  - Runs are the longest trailing group of 3+ distinct consecutive ranks.
- **The manager has to handle:**
  - keeping the total at 31 or less (add `runningTotal` and `canPlay = total + countingValue <= 31`);
  - resetting the sequence after 31 or a go;
  - 1 point for a go and 1 for the last card, but no extra point when 31 was hit;
  - the show order and stopping at 121.
- **Types.**
  - `CribbageScore { items; total; static zero; mutating append }` (32-42).
  - `CribbageScoreItem { category, points, cards }` (13-29). `Category` has `run(length:)`, `flush(length:)`, `fifteenPlay`, `thirtyOne`, `heels` and `nobs`.
  - Everything is `Equatable` but not `Codable`. Send totals and recompute the items on the receiving device; the scorer is pure, so both sides get the same result.
  - There's no "go" category, so the go and last-card lines need their own labels.