# Crazy 8s turn-action animation pipeline and sort button: reference map for Cribbage

All paths are under `/Users/sawyerchristensen/Documents/DeckedOut/DeckedOut MessagesExtension/`. `C8/` means `Games/Crazy 8s/`.

| File | Role |
|---|---|
| `C8/Logic/Crazy8sManager.swift` | Records actions, encodes/decodes them, rewinds the board, commits each landed card |
| `C8/UI/Crazy8sGameView.swift` | Runs the replay (`animateOpponentsTurn`), sort button, drag-to-discard routing |
| `C8/UI/Crazy8sOpponentHandView.swift` | Watches the opponent draw/discard triggers; `RotatedHandLayout` |
| `C8/UI/Crazy8sPlayerHandView.swift` | Drag, reorder, draw-in animation, auto-discard trigger, per-card accessibility |
| `C8/UI/Crazy8sOpponentsArcView.swift` | Group-chat seat arc; the active seat's hand vs static hands |
| `Views/ViewComponents/CardView.swift` | `CardView(rotation:)` 3D flip; `CrossfadingDiscardCard` (L158) |
| `MessagesViewController.swift` L740-776 | `BasicGameState`, `V2GameState`, `GameEngine`, `GroupChatCapable` |

---

## 1. `Crazy8sTurnAction`: record, encode, decode

**Enum** (Manager L173-180). It is plain `Codable` with synthesized associated values. `Card` encodes as a single Int (`Utility/CardDef.swift` L30-33).
```swift
enum Crazy8sTurnAction: Codable {
    case draw(Card)
    case play(Card, fromIndex: Int)
    case chooseSuit(Suit)
    case forceDraw(Card)
    case counterPlay(Card, fromIndex: Int)
    case seatPlay(Card, fromIndex: Int, seat: Int)
}
```
The header comment (L167-172) says every action is described from the acting (sending) player's side. So on the receiving device, `draw`/`play` belong to the opponent, and `forceDraw`/`counterPlay` involve the local player.

**Storage**
- `private var turnActions: [Crazy8sTurnAction] = []` (L253). Built up during the local turn, including bonus plays. Memory only.
- `@Published var actionsToAnimate: [Crazy8sTurnAction] = []` (L251). The decoded script that gets replayed.

**Where actions are recorded**

| Site | Action |
|---|---|
| `drawFromDeck()` L344 | `.draw(card)` |
| `discardCard(card:)` L400-402 | `.play(card, fromIndex: index)`, with `index` taken from `firstIndex(of:)` before `remove(at:)` |
| `submitChosenSuit` L699 | `.chooseSuit(suit)` |
| `dealPenaltyCards` L530 | `.forceDraw(drawn)` |
| Switch red-jack counter L442; `resolveStackingTwos` L559 | `.counterPlay` |
| `resolveStackingTwos` L568 | `.play` (the user's auto-stacked 2) |
| `resolveStackingTwosGroup` L630 | `.seatPlay(two, fromIndex:, seat:)` |
| `dealPenaltyCardsToSelf` L684 | `.draw` |

Bonus plays (1v1 queen skip L465-470, Pesten 7 L481-492) skip the send. `turnActions` keeps growing, and the next player replays the whole sequence.

**Encode.** Both state structs carry a non-optional `let turnActions: [Crazy8sTurnAction]`: Legacy L194, V2 L212. The send functions are `sendLegacyGameState` (L1310-1337) and `sendV2GameState` (L1339-1393):
```swift
self.turnActions = []            //consumed for this outgoing turn
self.turnNumber += 1
Task { @MainActor [weak self] in
    self?.onTurnCompleted?(stateData, .crazy8s)
}
```
`createNewGameState` (L1196, L1218) and `getJoinData` (L1277) send `turnActions: []`.

**Decode.**
- `loadLegacyState` L856-857 clears both arrays.
- If `isPlayersTurn`: `playerHand = state.receiverHand`, then
  `prepareAnimation(log: state.turnActions, opponentPostTurnHand: state.senderHand, localIsPenaltyRecipient: true)` (L869).
  - Returns `true`: set `phase = .animationPhase`.
  - Returns `false`: snap straight to the final state (`activeSuitOverride`, `.mainPhase`, `checkHandPlayability()`).
- V2 does the same at L994 (`state.hands[actualPreviousPlayer]`) and at L1012 for spectators.

---

## 2. The replay

### Entry points (GameView L67-79)
```swift
.onChange(of: game.turnNumber) { lastTurn, newTurn in
    Task {
        if game.phase == .animationPhase || game.isAnimatingOpponentTurn {
            await animateOpponentsTurn()
        }
    }
}
.task { //triggers the first time the view is presented
    if !game.hasPerformedInitialLoad, hasOpponentVisualsToAnimate {
        do { try await Task.sleep(nanoseconds: 500_000_000) } catch { }  // 0.5s
    }
    await animateOpponentsTurn()
}
```
`Crazy8sRootView` L30 applies `.id(game.sessionID)`, so each new session rebuilds the subtree and `.task` runs again.

### `animateOpponentsTurn()` (GameView L351-431)
It captures `let actingSeat = game.animatingOpponentSeat`, then walks `game.actionsToAnimate` in order with `if game.isGameOver { break }`.

| Action | What it calls | Wait |
|---|---|---|
| `.draw` | `restoreActingSeatIfNeeded(actingSeat)` (+0.4s if the seat switched), then `game.opponentDrawFromDeck()` | 0.8s |
| `.play(card,_)` | same restore, then `game.opponentCardAnimatingToDiscard = card` | 0.6s |
| `.chooseSuit` | `withAnimation(.easeInOut(duration: 0.3).speed(motionSpeed)) { game.activeSuitOverride = suit }` | 0.3s |
| `.counterPlay` | `game.playerCardAnimatingToDiscard = card` | 0.6s |
| `.seatPlay` (own seat) | `commitSeatPlayWithoutAnimation(card)` | 0.3s |
| `.seatPlay` (other seat) | `beginSeatPlayAnimation(forSeat:)`, wait 0.4s, then `opponentCardAnimatingToDiscard = card` | 0.7s |
| `.forceDraw` | first one only: `deckShouldShowPlayerBack = true` + 0.4s; then `userDrawPenaltyCard()` | 0.8s |

After the loop (L412-430):
```swift
withAnimation(.easeInOut(duration: 0.3).speed(motionSpeed)) {
    game.activeSuitOverride = game.hiddenActiveSuitOverride
}
if didStartPenalty { game.deckShouldShowPlayerBack = false }
if !game.isGameOver {
    if game.isAnimatingOpponentTurn {
        game.isAnimatingOpponentTurn = false
    } else if game.phase == .animationPhase {
        game.phase = .mainPhase
        game.checkHandPlayability()
    }
}
game.actionsToAnimate = []
game.hasPerformedInitialLoad = true
```
Completion is time-based only: the loop sleeps a fixed time per action. It does not wait for a callback.

### Opponent card to discard (`Crazy8sOpponentHandView` L111-129, L161-193)
The animation uses `.offset` plus `.rotationEffect` plus the `CardView(rotation:)` flip. The flying card is the hand's own subview. There is no `matchedGeometryEffect` anywhere in Crazy 8s, and no overlay layer.
```swift
.onChange(of: game.opponentCardAnimatingToDiscard) { _, pendingCard in
    guard let card = pendingCard else { return }
    DispatchQueue.main.async {   // wait a frame for fresh slotFrames
        guard let discardedIndex = cards.firstIndex(of: card) else { return }
        let discardFrame = slotFrames[discardedIndex] ?? deckZone ?? .zero
        ...
        self.animatingCard = card
        animateDiscard(card: card, cardFrame: discardFrame, fanAngle: discardAngle)
```
`animateDiscard`:
- Starting state: `animatingRotation = -180` (face down), `animationRotationCorrection = fanAngle + .degrees(handRotation)`, scale 1.
- Animates with `.spring(response: 0.5, dampingFraction: 0.7).speed(motionSpeed)` to: rotation 0 (face up), offset `discardPileZone.mid - cardFrame.mid`, rotation correction `.zero`, shadow 0, scale `1.0 / sizeScale`.
- Cleanup:
```swift
Task { @MainActor in
    try? await Task.sleep(nanoseconds: UInt64(500_000_000.0 / motionSpeed))
    animatingCard = nil
    animationOffset = .zero
    game.opponentDiscardCard(card: card)
    game.opponentCardAnimatingToDiscard = nil
}
```

The commit happens in `opponentDiscardCard(card:)` (Manager L729-758):
1. `guard phase == .animationPhase || isAnimatingOpponentTurn`.
2. Remove the card by `firstIndex(of:)`, falling back to `removeLast()`.
3. In V2, sync `allHands[animatingOpponentSeat]`.
4. Append to `discardPile` and set `discardCrossfadeFromBack = cardBack(forSeat:)`.
5. Play the card-slap sound and haptic.
6. If the opponent's hand is now empty: `isAnimatingOpponentTurn = false`, `.gameEndPhase`, `isGameOver = true`.

The hand closes the gap through `.animation(.spring(response: 0.5, dampingFraction: 0.7), value: cards.count)`.

### Opponent draw (Manager L719-725; view L89-109, L132-159)
- The manager pops `deck` and appends to `opponentHand`, then sets `opponentCardAnimatingFromDeck = card`.
- The view sets `cardWaitingToAnimate = card` (opacity 0, which hides the pop-in). On the next frame (`DispatchQueue.main.async`) it runs `animateDraw`:
  - Starting state: offset from the deck with a `+ cardHeight/5` y fudge, face down (180), scale `1/sizeScale`.
  - Spring 0.5/0.7 back to its slot.
  - Cleanup after `500ms / motionSpeed`.
- The replay ignores the card stored in `.draw(card)`. It just pops the deck top, which works because the rewind pushed cards back in the right order.

### Local player's cards during replay (`Crazy8sPlayerHandView`)
- **`.counterPlay`:** `onChange(of: game.playerCardAnimatingToDiscard)` (L147-150) calls `animatePlayerAutoDiscard` (L155-185).
  - Uses cached `slotFrames[index]`. The offset subtracts the arc's y-offset.
  - Spring 0.4/0.75, then after `450ms / motionSpeed` it calls `game.playerAutoDiscardLanded(card:)` and nils the trigger.
  - If geometry is missing, it commits immediately.
- **`.forceDraw`:** `userDrawPenaltyCard()` (Manager L689-695) only appends. The animation comes from `.onAppear` on the new last card (L120-128), gated by `hasInitialLoadCompleted` (set 0.1s after appear). `animateDraw` (L187-212) flips 180 to 0 and springs 0.5/0.7 from `deckZone`.

**Constraint:** each hand view has a single `@State private var animatingCard: Card?`, so only one card per hand can fly at a time. The replay loop has to serialize plays.

---

## 3. Rebuilding the pre-turn board (`prepareAnimation`, Manager L1082-1153)

**On entry:** `playerHand`, `deck`, and `discardPile` already hold the authoritative post-turn state.

1. `opponentHand = opponentPostTurnHand`; `pendingPlayerPenaltyDraws = 0`; `actionsToAnimate = []`.
2. If `!localIsPenaltyRecipient` (a spectator), remove every `.forceDraw` from the script.
3. If the script is empty, return `false` (snap to final state).
4. **Safety check:** the played cards must be exactly the top of the discard pile, or a mid-turn reshuffle moved them:
```swift
guard discardPile.count >= playedOntoDiscard.count,
      Array(discardPile.suffix(playedOntoDiscard.count)) == playedOntoDiscard else {
    return false //resolve statically
}
```
5. Undo each action in reverse:
```swift
case .draw(let card):
    if let i = opponentHand.firstIndex(of: card) { opponentHand.remove(at: i); deck.append(card) }
case .play(let card, let fromIndex):
    discardPile.removeLast()
    opponentHand.insert(card, at: min(fromIndex, opponentHand.count))
case .forceDraw(let card):
    if let i = playerHand.firstIndex(of: card) { playerHand.remove(at: i); deck.append(card) }
case .counterPlay(let card, let fromIndex):
    discardPile.removeLast()
    playerHand.insert(card, at: min(fromIndex, playerHand.count))
case .seatPlay(let card, let fromIndex, let seat):
    discardPile.removeLast()
    if seat != mySeatIndex, allHands.indices.contains(seat) { allHands[seat].insert(card, at: min(fromIndex, allHands[seat].count)) }
```
6. Count `.forceDraw` actions into `pendingPlayerPenaltyDraws`. In V2, mirror `allHands[mySeatIndex] = playerHand`. Set `actionsToAnimate = actions` and return `true`.

Because every undo is exact, the forward replay ends back on the authoritative state.

**Hidden-result idiom** (L858-865, L977-981): `hiddenActiveSuitOverride = state.activeSuitOverride`. The visible `activeSuitOverride` is set right away only when `!opponentDidDiscard`; otherwise it is revealed during or after the replay. For Cribbage, the running count and peg points should follow the same idiom, revealed as each card lands.

`reshuffleDiscardIntoDeck` (L806-813) keeps the top two discard cards so the replay has a pile to start from.

---

## 4. Group chat

- **Previous player** (L987-988):
  `let actualPreviousPlayer = state.lastPlayerSeatIndex ?? ((state.currentSeatIndex - 1 + state.seats.count) % state.seats.count)`.
  - Stored in `private var previousPlayerSeatIndex` (L259).
  - `sendV2GameState` writes `lastPlayerSeatIndex: mySeatIndex` (L1371).
  - It also does `allHands[previousPlayerSeatIndex] = opponentHand` when `turnNumber > 0` (L1341-1344).
- **Active seat:**
  - `animatingOpponentSeat = actualPreviousPlayer` (L993 and L1010).
  - After sending, `animatingOpponentSeat = mySeatIndex` (L1386), so `opponentDeckCardBack` (L295-303) shows the next seat's back.
- **Spectator** (not my turn, L1002-1017):
  - `isSpectating = true`; `prepareAnimation(..., localIsPenaltyRecipient: false)`; `phase = .idlePhase`; `isAnimatingOpponentTurn = hasVisualsToAnimate`.
  - Every manager commit is guarded by `phase == .animationPhase || isAnimatingOpponentTurn`.
  - `WaitingOverlayView` stays up during a spectator replay, because the overlay condition is `phase == .idlePhase` (GameView L46).
- **Switching the active hand slot:**
  - `beginSeatPlayAnimation(forSeat:)` (L776).
  - `restoreActingSeatIfNeeded(_:) -> Bool` (`@discardableResult`, L787) writes `allHands[animatingOpponentSeat] = opponentHand` before switching.
  - `commitSeatPlayWithoutAnimation` (L799).
  - The sender side does the same swap in `dealPenaltyCards` (L507-513) and then restores (L535-538):
    `opponentHand = allHands[previousPlayerSeatIndex]` ("so sendV2GameState's previousSeat assignment is a no-op").
- **Arc view** (`Crazy8sOpponentsArcView`):
  - `opponentSeats` = `(mySeatIndex + i) % count` (L21-28); `handScale = 1/sqrt(opponentCount)` (L30).
  - `showAnimatedActive` = `.animationPhase || .mainPhase || isAnimatingOpponentTurn || .gameEndPhase` (L60-63).
  - The active seat renders a live `Crazy8sOpponentHandView(cards: game.opponentHand, sizeScale: handScale, handRotation: pos.rotation, cardBackName:)`. Other seats render `staticOpponentHand(allHands[seat])` with `.rotationEffect`. The active seat gets `.zIndex(isActive ? 1 : 0)` (L66-86).
  - `placement(for:count:)` places seats on an ellipse, ±60° for 2 opponents and ±90° for 3 or more (L103-132).
- **Where animations start and end:**
  - `RotatedHandLayout` (OpponentHandView L197-237) places each card at its rotated position, so each slot's `GeometryReader` `.global` frame is its real on-screen spot.
  - Animations correct for the hand's rotation with `fanAngle + .degrees(handRotation)` and for its size with `animatingScaleCorrection = 1.0 / sizeScale`.
  - `deckFrame` and `discardFrame` are measured in GameView (L131-143, L173-181) and passed down as `discardPileZone`/`deckZone`. `calculateProperDeckZone` shifts the frame by x −8, y −36.
- **Concurrent sends:** `isConcurrentWinner` (L896-898) decides a same-turn collision by comparing seat UUIDs joined into one string:
  `state.seats.map { $0.uuidString }.joined() > self.seats.map { $0.uuidString }.joined()`.

---

## 5. Sort button

**View state** (GameView L23): `@State private var cardSortState: Int = 0 // 0 = original order, 1 = sorted by suit then rank, 2 = sorted by rank`

**Button** (GameView L280-321):
```swift
withAnimation(.spring(response: 0.5, dampingFraction: 1)) {
    cardSortState = (cardSortState + 1) % 3
    game.sortPlayerHand(sortState: cardSortState)
}
...
Image(systemName: cardSortState == 0 ? "arrow.left.arrow.right" : (cardSortState == 1 ? "arrow.up.right" : "arrow.right"))
    .font(.system(size: rulesButtonSize))
    .contentTransition(.symbolEffect(.replace))
```
- Light `UIImpactFeedbackGenerator` on press.
- With `showButtonShapes`, it adds `Text("Sort" / "Suit/Rank" / "Rank")` with `.lineLimit(1).minimumScaleFactor(0.8)` on an `.ultraThinMaterial` rounded rectangle (radius 12). Opacity is 1.0 with button shapes, 0.5 without.
- Placed in `rulesButtonSection` next to the Rules button: `HStack(spacing: rulesButtonSize / 2)`, `@ScaledMetric(relativeTo: .largeTitle) rulesButtonSize = 36`.
- Accessibility:
```swift
.accessibilityLabel(Text("Sort hand", comment: "Voice Control label for sorting the player's hand"))
.accessibilityHint(Text("Cycles between the original order, sorted by suit and rank, and sorted by rank.", comment: "VoiceOver hint for the sort button"))
.accessibilityInputLabels([Text("Sort", ...), Text("Sort hand", ...), Text("Sort cards", ...)])
```
  There is no `accessibilityValue` for the current mode.

**Manager: `sortPlayerHand(sortState:)`** (L354-391)
- State 0 restores `originalPlayerHandOrder`, keeping only cards still in hand and appending cards not in the snapshot, then sets the snapshot to nil.
- States 1 and 2 take a snapshot the first time in a cycle (`if originalPlayerHandOrder == nil`) and sort by `suit.rawValue` then `rank.rawValue` (1) or rank then suit (2).
- All three states call `HapticManager.instance.playCardReorder()`.
- There is no phase guard, so sorting works during replay and idle.
- `private var originalPlayerHandOrder: [Card]?` (L227) is reset only in `resetToInit` (L1024, comment: "otherwise a previous game's sort snapshot blocks capturing the new hand's order").
- Gin's version matches: `GinGameView.swift` L25/L296, `GinGameManager.swift` L95/L178/L652.

**Persistence**
- `cardSortState` is view `@State`. It is lost on `.id(sessionID)` rebuilds or when the process dies.
- The hand order itself carries across turns in the payload: `senderHand: self.playerHand`. The opponent's device keeps that order through the rewind and replay, then sends it back as `receiverHand`.
- Loads never re-sort: newly drawn cards are appended unsorted, while the icon may still say "Rank".

---

## 6. Player hand interaction (`Crazy8sPlayerHandView`)

- **No tap-to-play and no selection highlight.** Playing uses `DragGesture(coordinateSpace: .global)` (L100-119): the internal `handleDragChange`/`handleDragEnd` runs, then the external `onDragChanged`/`onDragEnded` callbacks.
- **Dragging:**
  - The dragged card scales 1.1.
  - Its rotation straightens as it rises, over 250pt (`calculateDragRotation`, L316-330).
  - Neighbours shift toward `predictedDropIndex` (`calculateVisualIndex`, L253-266), with `playCardReorder` haptic per step.
  - Animations: `.animation(.spring(response: 0.3, dampingFraction: 0.7), value: predictedDropIndex)` and `(0.4, 0.75)` on `cards.count`.
- **Fan:** `angle = (visualIndex - centerOffset) * 4°`, `yOffset = abs(... * 5)`, `.zIndex(Double(visualIndex))`. Card size comes from `Crazy8sHandMetrics.metrics(count:scale:)`: full size up to 9 cards, shrinking toward a floor at 20.
- **Playability feedback** lives in GameView (L446-473):
  - `handleDragChanged` recomputes `isDraggedCardPlayable = game.isCardPlayable(card)` only when hover-over-discard changes.
  - The discard pile then glows: `.shadow(color: .white, radius: 15)` and `.scaleEffect(1.05)` (L198-201).
  - `handleDragEnded` calls `game.discardCard(card:)` if `phase == .mainPhase`; otherwise it plays `playErrorFeedback()`.
- **Disabled states are guard plus haptic only.** Cards are never dimmed.
  - `discardCard`: `guard phase == .mainPhase, isCardPlayable(card), let index = ... else { HapticManager.instance.playErrorFeedback(); return }` (L395-398).
  - `handleDeckTap` (L160-167) has the same pattern.
  - Dragging to reorder is allowed in every phase.
- **Per-card accessibility** (L92-98, L268-289):
```swift
.contentShape(Rectangle())
.accessibilityElement(children: .ignore)
.accessibilityLabel(Text(accessibilityLabel(for: card)))      // "%@ of %@" rank/suit localizedName
.accessibilityInputLabels(accessibilityInputLabels(for: card)) // [base, "the \(base)", "\(rank) \(suit)"]
.accessibilityAddTraits(.isButton)
.accessibilityAction { voiceDiscard(card: card, from: geoFrame, arcOffset: CGSize(width: xOffset, height: yOffset), fanAngle: angle) }
```
  - `voiceDiscard` (L291-314) checks the phase and playability guard, springs the card to the discard (0.4/0.75, using the `voiceDiscard*` state), then after `450ms / motionSpeed` calls `game.discardCard`.
  - The deck has label "Deck", a hint, input labels, traits `[.isImage, .isButton]`, and `.accessibilityAction` (L147-157).
  - The discard pile label is "Top card: %@ of %@." plus "Active suit: %@." (L209-226).
  - Opponent hands have no accessibility modifiers at all.

---

## 7. Mid-turn save/restore and load guards

- **Crazy 8s has no mid-turn save.** `saveMidTurnState`/`clearMidTurnState` return immediately (L815-821, "not needed in Crazy 8s").
  - Bonus-turn progress lives only in memory: `turnActions` plus the board.
  - `MessagesViewController` L146-151 reloads with `isExplicitChange: true` on every expand, which runs `resetToInit()`. So collapsing and re-expanding in the middle of a bonus turn throws that progress away and replays the opponent again.
- **Callers:** `didResignActive` calls `saveMidTurnState` (MVC L116-119); a successful `conversation.send` calls `clearMidTurnState` (L573-580). The `conversationID` parameter goes unused; keys use the session ID.
- **Pattern to copy:**
  - Gin: `MidTurnStash(turnNumber:hand:)` under `"midTurn_\(sID.uuidString)"`, guarded by `phase == .discardPhase` (`GinGameManager.swift` L350-362).
  - The untracked Cribbage WIP already stashes `selectedForCrib` the same way (`Games/Cribbage/Logic/CribbageGameManager.swift` L276-280, L304-314).
- **Legacy guard** (L834-840):
```swift
let isInitialLoad = (self.sessionID == nil)
let isSameSession = (self.sessionID == state.sessionID)
let isNewTurn = state.turnNumber > self.turnNumber
guard isInitialLoad || (isSameSession && isNewTurn) || isExplicitChange else { return }
if isExplicitChange { resetToInit() }
```
- **V2** adds `isConcurrentWinner` to that guard (L900), then:
  - **`joinWasOverwritten`** (L905-917): the user is not in `seats`, but `UserDefaults` holds `"crazy8s_joined_<sessionID>"`. The code sets `pendingJoinState`, `isJoiningPhase = true`, `joinWasOverwritten = true` and returns. `JoinGameView` L22-28 then shows "Another player joined at the same time you did."
  - **Unclaimed seats** (L935-955): if exactly one seat is left, it auto-joins with `joinGame(shouldBroadcast: false)`; otherwise it sets `.idlePhase`.
  - **Not seated after the game starts:** `isSpectating = true`, `playerHand = []` (L962-967).
- **`joinGame`** (L1225-1245):
  - Writes the join record and calls `onJoinCompleted`.
  - Re-enters `loadState(from: joinData, ...)`.
  - Sets `isSettlingAfterJoin` for 2s.
- **`getJoinData`** (L1247-1280) sends `turnNumber + 1` so everyone accepts it as a new turn.
- **`recordLocalTurn()`** (L1284-1290) keeps a per-session count in `UserDefaults`, because the manager is rebuilt from the payload every turn.

---

## 8. Pitfalls Cribbage should avoid

1. **Replay waits ignore Reduce Motion.** The loop's sleeps are fixed, but the view cleanups divide by `motionSpeed` (0.66 with Reduce Motion). A `.play` commit then lands at about 0.76s while the loop waits only 0.6s (`.seatPlay` waits 0.7s). The next trigger overwrites the single `animatingCard`, and the earlier cleanup task zeroes `animationOffset` while the new card is still flying. Pegging means many plays in a row, so scale the waits by `/ motionSpeed` or wait for the landing (for example with a continuation).
2. **One-shot draw trigger is never cleared.** `opponentCardAnimatingFromDeck` goes back to nil only in `resetToInit` (L1043). Setting the same value again will not fire `onChange`. Clear triggers once consumed, as `opponentCardAnimatingToDiscard` does (OpponentHandView L191) and `CrossfadingDiscardCard` does (L189).
3. **Silent stall when the card is missing.** In the discard handler, `guard let discardedIndex = cards.firstIndex(of: card) else { return }` (L119) never commits the card and never clears the trigger.
4. **Reordering corrupts `fromIndex`** (PlayerHandView L228-233). Dropping on the pile pushes `predictedDropIndex` to the rightmost slot. Reordering before `discardCard` would record the wrong `fromIndex`, and every replay would start from the last slot. The fix is to skip the reorder when `isDiscarding`. Separately, sorting or reordering between recorded plays shifts later slot positions (visual only).
5. **Z-index.**
   - Commit `71b9822` changed the dragged card from `.zIndex(isDragging ? 100 : ...)` to `.zIndex(Double(visualIndex))`, so the dragged card now sits between cards for precise placement.
   - Opponent cards flying out keep `.zIndex(Double(index))`, so a card leaving a low slot starts under its neighbours. Golf lifts moving cards instead: `.zIndex(isDeparting || isArriving ? 100 : 0)` (`Games/Golf/UI/GolfOpponentHandView.swift` L105).
   - Section order in GameView: `opponentsHand .zIndex(2)` > `deckAndDiscard .zIndex(1)`; `playersHand .zIndex(1)` is declared later, so it draws above the pile.
6. **The waiting overlay does not block touches.** `WaitingOverlayView` L57 has `.contentShape(Rectangle()) //<- this doesnt seem to do anything though`. The manager's phase guards are what actually block input.
7. **Any append to `playerHand` animates from the deck.** The draw animation runs from `.onAppear` of the last index (L120, "could maybe change this to an onChange modifier"). Appending for any other reason, such as returning pegged cards for the show, will fly them in from the deck.
8. **Stale frames.** Reading `slotFrames` synchronously inside `onChange` gets stale frames; wait one frame with `DispatchQueue.main.async` (comment at L114-117).
9. **`Card.id` collisions.** `Card.id = suit*13+rank`, and 6+ players use multiple decks (L1160), which produces duplicate `ForEach`/`firstIndex(of:)` ids. Single-deck cribbage is safe.
10. **Next-seat card back.** `opponentDeckCardBack` computes the next seat as `(animatingOpponentSeat + 1)` (L301), ignoring reversal and skips.
11. **`opponentHand` write-back on send.** If `opponentHand` is reused as the active seat's scratch hand, restore it before `sendV2GameState`, which writes it back into `allHands[previousPlayerSeatIndex]`.
12. **No re-entry guard.** Both `.task` and `.onChange(turnNumber)` call `animateOpponentsTurn`, and nothing stops a second run from starting while one is in progress. Add an `isReplaying` flag.