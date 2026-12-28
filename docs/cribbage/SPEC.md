# Cribbage for DeckedOut: Implementation Spec (v2 = v1 sections below + the binding Amendments at the end)

Repo: `/Users/sawyerchristensen/Documents/DeckedOut`. Extension sources: `DeckedOut MessagesExtension/` (EXT below).
Supporting maps (read the relevant ones before touching an area): `docs/cribbage/maps/{game-view-layer,crazy8s-animation-pipeline,transcripts,menu-integration,manager-contract,rules-and-scorer}.md`.

> **Where v1 and the Amendments disagree, the Amendments win.** The Amendments come from an adversarial design review; its raw findings are in `docs/cribbage/review-findings.md`.

> **Superseded in part (December 2026): the payloads and the manager.** Cribbage now uses the shared table base
> (`Utility/SeatedTable.swift`, `Utility/TableSession.swift`). One payload, `SeatedEnvelope<CribbageTable>`, serves
> two-person and group chats; V1 (§3.1), the legacy loader and transcript (§3, §6.1) and amendments A3, A4, A6 and
> A8–A12 describe code that no longer exists. A group player is caught up by the envelope's carried turns, not by a
> single replayed turn. Each hand's shuffle now mixes the seed and hand number before drawing (§2). Everything about
> the rules, scoring and the table's look still stands.

## 0. Scope and decisions

- **iMessage-only, human vs human.** There is no AI opponent anywhere in this app.
  - "Single Player" in `TO DO.md` means the 1v1 chat mode; the old flag `isSinglePlayer` was renamed to `is1v1`.
  - The "AI opponent" subtask was added by an earlier planning session by mistake and is dropped.
- **Supported tables:**
  - 1v1 chat: 2 players, using the V1 sender/receiver payload.
  - Group chat with 3 participants: three-hand cribbage.
  - Group chat with 4 or more participants: four players in two partnerships, seats 0+2 vs 1+3, sitting opposite each other.
  - The table is capped at 4 seats. Extra group members can only watch; this reuses the existing unseated path.
- **Rules:** ACC rules as summarized in `docs/cribbage/maps/rules-and-scorer.md` §1.
  - Game to 121.
  - No muggins.
  - Skunk is cosmetic only: a label on the win screen, never stored in state.
- **`CribbageScorer.swift` is verified correct** (exhaustive + fuzz). **Do not modify it.**
- **The untracked draft `Games/Cribbage/Logic/CribbageGameManager.swift` gets rewritten from scratch.** Keep only its good ideas: `winningScore`, `toggleCribSelection`, and the load-guard shape.
- **No Game Center work.** Game Center is proven not to work in the extension, and a new achievement needs App Store Connect setup. Cribbage wins go through `WinTracker` only. Call this out to the user.
- **New Swift files under EXT are picked up automatically** because the folder is a synchronized group. No pbxproj edits.
- **Match the house style.** Comment density, `//` trailing comments, naming, `withAnimation(...).speed(motionSpeed)` and sleep `/ motionSpeed` idioms, and accessibility label/inputLabels patterns all follow the existing code. Every user-facing string gets a `comment:`.

## 1. Architecture in one paragraph

A **pure, deterministic, seat-indexed engine** (`CribbageTable`) holds the whole game.

**What players decide.** Only two things: `.discard(cards)` and `.play(card)`.
- Everything else resolves automatically inside `apply(_:by:)`: the cut, his heels, go, go/last-card points, count resets, the show, and the next deal.
- `apply` returns an ordered list of `CribbageStep { event, after: CribbageTable }`.

**Shuffles are seeded.** A seed stored in the table plus the hand number determines every shuffle, so any device can re-simulate a turn exactly.

**Turns and messages.**
- A **turn** is the run of decisions one seat makes until the next decision belongs to a different seat, or the game ends.
- Only then is a message sent.
- Each message carries the authoritative post-turn `table`, the `turnStartTable`, and the ordered `turnDecisions`.

**Replay on receipt.** Receiving devices re-simulate from `turnStartTable` through `turnDecisions`.
- If the result `==` the authoritative `table`, they animate the steps.
- Otherwise they snap to `table` with no animation. This is the Crazy 8s "resolve statically" safety valve.

**Rendering.** The manager exposes `table` (authoritative) and `displayTable` (what views render). `displayTable` walks forward one step at a time as the view animates each step.

## 2. Engine: `EXT/Games/Cribbage/Logic/CribbageEngine.swift`

**Constraints.**
- `import Foundation` only. No SwiftUI, UIKit, `SoundManager` or `CurrentTheme`.
- Must compile with `swiftc CardDef.swift CribbageScorer.swift CribbageEngine.swift main.swift` for the test harness.
- No `Date`, no system randomness inside `apply`.

### 2.1 Types

```swift
/// A choice a player makes. Everything else in cribbage is automatic.
enum CribbageDecision: Codable, Equatable {
    case discard([Card])   // to the crib: 2 cards with 2 players, 1 card with 3 or 4
    case play(Card)        // during the play
}

enum CribbageRuleError: Error, Equatable {
    case wrongPhase, notYourTurn, illegalDiscard, illegalPlay
}

/// One visible thing that happened, in order. Points are already applied in the step's `after` table.
enum CribbageEvent: Equatable {
    case discarded(seat: Int, cards: [Card])
    case starterCut(Card)
    case heels(dealer: Int)                                       // dealer's team pegs 2
    case played(seat: Int, card: Card, count: Int, score: CribbageScore) // score may be .zero; count is AFTER the card
    case go(seat: Int)                                            // this seat can't play on the current count (announced once per count)
    case goPoint(seat: Int, isLastCard: Bool)                     // 1 point; isLastCard == this ended the whole play
    case countReset                                               // count back to 0, pile cleared
    case showHand(seat: Int, cards: [Card], score: CribbageScore) // cards = that seat's kept 4
    case showCrib(dealer: Int, cards: [Card], score: CribbageScore)
    case newDeal(dealer: Int)                                     // `after` holds the freshly dealt hands
    case gameWon(team: Int)
}

struct CribbageStep: Equatable {
    let event: CribbageEvent
    let after: CribbageTable
}
```

### 2.2 `CribbageTable`

```swift
struct CribbageTable: Codable, Equatable {
    enum Phase: String, Codable { case discarding, pegging, gameOver }
    static let winningScore = 121

    let playerCount: Int      // 2, 3 or 4 (4 = partnerships: seats 0+2 vs 1+3)
    let seed: UInt64          // generated at creation in 0..<(1<<53) so it's JSON-number safe
    var handNumber: Int       // 0-based; hand h is dealt from shuffledDeck(seed:hand:)
    var dealer: Int
    var phase: Phase
    var hands: [[Card]]       // cards each seat still holds (6/5 before discarding, 4 after, shrinking during the play)
    var keptHands: [[Card]]   // the 4 cards each seat kept, set when it discards; [] before; used by the show
    var crib: [Card]          // 3-player hands start with 1 card from the deck
    var starter: Card?
    var count: Int            // running count of the current play sequence
    var countCards: [Card]    // cards since the last reset, in play order (what scorePlay needs)
    var playedCards: [[Card]] // per seat, every card played this hand, in order
    var nextToPlay: Int?      // seat to play during .pegging, always one with a legal card
    var lastPlayer: Int?      // seat that laid the most recent card this hand (drives go points and who leads)
    var saidGo: [Bool]        // per seat, reset with the count; only stops repeated .go announcements
    var scores: [Int]         // per TEAM (front peg)
    var previousScores: [Int] // per TEAM (back peg): the value before that team's most recent scoring
    var winningTeam: Int?
}
```

**Derived members** (computed, not encoded):
- `deck: [Card]`: the undealt stock. It is `CribbageTable.shuffledDeck(seed:hand:)` with the dealt cards removed from the end, plus the starter if one was cut. (Dealing and cutting take from the end with `removeLast`.)
  - Implement it by recomputing: `let full = shuffledDeck(...)`, then `full.prefix(52 - dealtCount - (starter == nil ? 0 : 1))`.
  - `dealtCount = playerCount * handSize + (playerCount == 3 ? 1 : 0)`.
  - Assert in tests that this equals the full deck minus every card visible anywhere.
- `teamCount`: 2 if `playerCount == 4`, else `playerCount`.
- `team(ofSeat:)`: `seat % 2` if 4 players, else `seat`.
- `handSize`: 6 for 2 players, 5 otherwise.
- `cardsToDiscard`: 2 for 2 players, 1 otherwise.
- `discardOrder: [Int]`: `(0..<n).map { (dealer + 2 + $0) % n }`, which puts the pone (dealer+1) last. See §3.3 for why.
- `actor: Int?`:
  - `.discarding`: first seat in `discardOrder` whose `keptHands[seat].isEmpty`.
  - `.pegging`: `nextToPlay`.
  - `.gameOver`: `nil`.
- `legalPlays(forSeat:) -> [Card]`: cards in `hands[seat]` with `count + countingValue <= 31`. Empty unless `phase == .pegging`.
- `canPlay(_ seat:)`: `!legalPlays(forSeat: seat).isEmpty`.

**Construction.** `static func newGame(playerCount: Int, seed: UInt64) -> CribbageTable`
- Precondition: `playerCount` is 2...4.
- Sets `dealer = (2 * playerCount - 3) % playerCount` (2 players → 1, 3 → 0, 4 → 1). With this dealer, the first actor is always seat `playerCount - 1`; see §3.3.
- Deals hand 0: scores all 0, previousScores all 0, `phase .discarding`.

**Shuffle.** `static func shuffledDeck(seed: UInt64, hand: Int) -> [Card]`
- Start from canonical order: `for suit in Suit.allCases { for rank in Rank.allCases }`.
- Run our own Fisher–Yates with a private SplitMix64 seeded by `seed &+ UInt64(hand) &* 0x9E3779B97F4A7C15`:
  - `for i in stride(from: 51, to: 0, by: -1) { let j = Int(rng.next() % UInt64(i + 1)); swapAt(i, j) }`.
- Do **not** use `Array.shuffle(using:)`. Its algorithm isn't guaranteed stable across Swift versions, and all devices must agree.

**Deal** (private).
- Start from `shuffledDeck`. Deal one card at a time, starting left of the dealer (`(dealer+1+k) % n`) with the dealer last, `handSize` rounds, each card via `removeLast`.
- With 3 players, one more `removeLast()` goes into the crib.
- Reset: `keptHands` to all `[]`, `crib` to `[]` (or the 3-player card), `starter = nil`, `count = 0`, `countCards = []`, `playedCards` to all `[]`, `nextToPlay = nil`, `lastPlayer = nil`, `saidGo` to all false, `phase = .discarding`.

### 2.3 `mutating func apply(_ decision: CribbageDecision, by seat: Int) throws -> [CribbageStep]`

Validate fully **before** mutating anything; on error the table is unchanged. Every emitted step snapshots `self` after the event's mutation.

**Scoring helper** (private).
- `addPoints(_ points: Int, toSeat seat: Int) -> Bool`, returns true if that team won.
- If `points > 0`: `previousScores[t] = scores[t]` and `scores[t] = min(scores[t] + points, 121)`.
- If `scores[t] >= 121`: set `winningTeam = t`, `phase = .gameOver`, `nextToPlay = nil`.
- Whenever it returns true, the caller emits `.gameWon(team:)` and returns immediately. Nothing more happens after a win.

**Discard.**
1. Checks:
   - `phase == .discarding` (`wrongPhase`)
   - `actor == seat` (`notYourTurn`)
   - `cards.count == cardsToDiscard`, all distinct, all in `hands[seat]` (`illegalDiscard`)
2. Remove the cards from `hands[seat]` (keep the remaining order) and append them to `crib`. Set `keptHands[seat] = hands[seat]`. Emit `.discarded(seat:cards:)`.
3. If `actor` is still non-nil, return, because another seat still has to discard.
4. Otherwise cut: `starter = <the undealt stock's last card>`. Implement it as the card at index `52 - dealtCount - 1` of `shuffledDeck`. Emit `.starterCut(starter)`.
5. If the starter is a Jack, `addPoints(2, toSeat: dealer)` and emit `.heels(dealer:)`. On a win, emit `.gameWon` and return.
6. Start the play: `phase = .pegging`, `lastPlayer = nil`, `nextToPlay = (dealer + 1) % n` (every hand has 4 cards, so the pone can always lead). No event.

**Play.**
1. Checks:
   - `phase == .pegging` (`wrongPhase`)
   - `nextToPlay == seat` (`notYourTurn`)
   - card in `hands[seat]` and `count + value <= 31` (`illegalPlay`)
2. Remove the card from `hands[seat]`. Append it to `countCards` and `playedCards[seat]`. Add its value to `count`. Set `lastPlayer = seat` and `nextToPlay = nil`.
3. Score with `CribbageScorer.scorePlay(sequence: countCards)` and apply `addPoints(score.total, ...)`. Emit `.played(seat:card:count:score:)`. On a win, emit `.gameWon` and return.
4. If `count == 31`: `count = 0`, `countCards = []`, `saidGo` all false. Emit `.countReset`.
5. `advance()`, which may append more steps.

**`advance()`** (private), after every play.

```
if every hands[s] is empty:                                  // end of the play
    if count > 0:                                            // the final count stopped under 31
        won = addPoints(1, toSeat: lastPlayer!)
        emit .goPoint(seat: lastPlayer!, isLastCard: true); if won { emit .gameWon; return }
        count = 0; countCards = []; saidGo = all false; emit .countReset
    runShow(); return
if count > 0:                                                 // a count is in progress
    for offset in 1...n:
        s = (lastPlayer! + offset) % n
        if canPlay(s) { nextToPlay = s; return }
        if s != lastPlayer! && !hands[s].isEmpty && !saidGo[s] { saidGo[s] = true; emit .go(seat: s) }
    // nobody (including lastPlayer) can play
    won = addPoints(1, toSeat: lastPlayer!)
    emit .goPoint(seat: lastPlayer!, isLastCard: false); if won { emit .gameWon; return }
    count = 0; countCards = []; saidGo = all false; emit .countReset
// count == 0: the first seat left of lastPlayer that still holds cards leads the new count
for offset in 1...n:
    s = (lastPlayer! + offset) % n
    if !hands[s].isEmpty { nextToPlay = s; return }
```

(The last loop always finds someone, because the "all hands empty" case was handled at the top.)

**`runShow()`** (private).

```
for s in (1...n).map({ (dealer + $0) % n }):                  // left of dealer ... dealer last
    sc = CribbageScorer.scoreHand(keptHands[s], starter: starter!)
    won = addPoints(sc.total, toSeat: s); emit .showHand(seat: s, cards: keptHands[s], score: sc); if won { emit .gameWon; return }
sc = CribbageScorer.scoreHand(crib, starter: starter!, isCrib: true)
won = addPoints(sc.total, toSeat: dealer); emit .showCrib(dealer: dealer, cards: crib, score: sc); if won { emit .gameWon; return }
dealer = (dealer + 1) % n; handNumber += 1; deal(); emit .newDeal(dealer: dealer)
```

The `.showHand` and `.showCrib` steps are emitted **after** `addPoints`, so their `after` table already shows the new pegs.

**Replay helper.**

```swift
static func replay(from start: CribbageTable, decisions: [CribbageDecision], by seat: Int, expecting end: CribbageTable) -> [CribbageStep]?
```

It applies each decision to a copy. It returns nil if any decision throws, or if the final table `!= end`.

### 2.4 Invariants (enforced by the test harness)
- **Card conservation.** During `.discarding`: `deck + crib + Σhands == 52`, with no duplicates. During `.pegging` and `.gameOver`-mid-hand: `deck + crib + starter + Σ(hands[s] + playedCards[s]) == 52`. Also `keptHands[s] == playedCards[s] ∪ hands[s]` as a multiset.
- `count <= 31`, and `count == Σ values(countCards)`.
- Scores never decrease and never exceed 121. The game ends exactly when some team reaches 121, and `winningTeam` is the only team at 121.
- **Whenever `actor != nil`, that actor has at least one legal decision.**
- **Determinism.** The same seed and the same decisions give the same tables and steps. `JSONEncoder` round-trips the table exactly (`==`).
- **Termination.** Random legal play always ends. Expect roughly 6-12 hands; allow at most 40.
- The `after` of the last returned step `==` `self` after `apply`, when steps is non-empty. A discard that isn't the last one returns exactly one step.

## 3. Payloads and turn model: `EXT/Games/Cribbage/Logic/CribbageGameManager.swift`

### 3.1 V1 (1v1, sender/receiver)

```swift
// V1: 1v1 snapshot. Seat 0 is the player who created the game; seat 1 is the other player.
struct CribbageGameState: Codable, BasicGameState {
    let sessionID: UUID
    let turnNumber: Int
    let senderSeat: Int                    // seat (0 or 1) of the player who sent this message
    let table: CribbageTable               // authoritative, after the sender's turn
    let turnStartTable: CribbageTable?     // the table when the sender's turn began; nil on the invite
    let turnDecisions: [CribbageDecision]  // what the sender chose this turn, in order; [] on the invite
    let senderCardBack: String?            // the card-back the sender has equipped
    var deck: [Card] { table.deck }
    var discardPile: [Card] { [] }         // cribbage has no discard pile; keeps MVC's summary on the caption
}
```

**Local seat.**
- Loading with `isPlayersTurn` (the message came from the other player): `mySeat = 1 - senderSeat`.
- Otherwise: `mySeat = senderSeat`.

### 3.2 V2 (group chat, seats plus join)

```swift
// V2: Seat-based groupchat snapshot
struct CribbageV2GameState: Codable, V2GameState {
    let sessionID: UUID
    let turnNumber: Int
    let seats: [UUID]
    let seatCardBacks: [String]?           // parallel to seats
    let table: CribbageTable
    let turnStartTable: CribbageTable?
    let turnDecisions: [CribbageDecision]
    let lastActorSeat: Int?                // seat that made turnDecisions; nil for invite/join messages
    var deck: [Card] { table.deck }
    var discardPile: [Card] { [] }
    var hands: [[Card]] { table.hands }
    var currentSeatIndex: Int { table.actor ?? 0 }
}
```

The two structs must not decode as each other. V2 requires `seats`; V1 requires `senderSeat`. The transcript router tries V2 first.

### 3.3 Message flow and why the discard order is `dealer+2 … dealer+1`
- **The pone discards last.** In 2 players the pone is dealer+1; in general it is the seat left of the dealer. Right after the last discard come the cut and the pone's lead, so the last discarder keeps acting in the same turn and plays the first card. That saves a message every hand.
- **First actor is seat `n-1`.**
  - V1: seat 1 is the receiver, and the person who receives the invite always moves first.
  - V2: seats fill in index order, so the last joiner takes seat `n-1`, and the last joiner moves first (Golf's `getJoinData` rule).
  - `newGame`'s dealer formula guarantees this.
- **2-player example (dealer = 1):**
  1. Invite (turn 0).
  2. Seat 1 discards and sends. The actor is now seat 0.
  3. Seat 0 discards, the starter is cut, seat 0 leads a card, and it sends.
  4. Seat 1 plays and sends, and so on. A player whose opponent is "go" keeps playing without sending.
  5. The player who lays the last card sees the show and the new deal locally. If they are the first discarder of the new hand, they keep going; otherwise they send.

### 3.4 Manager: `class CribbageManager: ObservableObject, GameEngine, GroupChatCapable`

Shell, same as Golf:
- `static let shared`
- `static let unclaimedSeat = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!`
- `private init() {}`
- `@Published var extensionWidth: CGFloat = 375`
- `var onTurnCompleted`, `var onJoinCompleted`
- `var hasPerformedInitialLoad = false`, `var is1v1 = true`

Stored state:
- `@Published var sessionID: UUID?`
- `@Published var turnNumber = 0`
- `var seats: [UUID] = []`
- `@Published var mySeat: Int? = 0`: nil when watching a group game without a seat.
- `var localParticipantID: UUID?`
- `@Published var opponentCardBack = "cardBackRed"` (1v1)
- `@Published var seatCardBacks: [String] = []` (V2)
- Join state: `@Published var isJoiningPhase = false`, `@Published var isSettlingAfterJoin = false`, `@Published var joinWasOverwritten = false`, `var pendingJoinState: CribbageV2GameState?`
- `@Published private(set) var table: CribbageTable`: authoritative. Initialize with a placeholder `CribbageTable.newGame(playerCount: 2, seed: 0)`.
- `@Published private(set) var displayTable: CribbageTable`: rendered.
- `@Published private(set) var pendingSteps: [CribbageStep] = []`
- `private var turnStartTable: CribbageTable?`, `private var turnDecisions: [CribbageDecision] = []`
- `@Published var selectedForCrib: [Card] = []`
- `@Published var sortMode = 0`: 0 = dealt order, 1 = suit then rank, 2 = rank then suit. Local only.

Derived, read by views:
- `enum TurnPhase { case animationPhase, discardPhase, playPhase, idlePhase, gameEndPhase }`
- `var phase: TurnPhase`, in priority order:
  - `!pendingSteps.isEmpty` → `.animationPhase`
  - `displayTable.phase == .gameOver` → `.gameEndPhase`
  - joining, or unseated, or `displayTable.actor != mySeat` → `.idlePhase`
  - otherwise `.discardPhase` or `.playPhase` by `displayTable.phase`.
- `var viewerSeat: Int { mySeat ?? 0 }`
- `var opponentSeats: [Int]`: `(1..<n).map { (viewerSeat + $0) % n }`.
- `var displayedPlayerHand: [Card]`: `displayTable.hands[viewerSeat]` (empty if unseated), ordered by `sortMode`.
- `var playableCardIDs: Set<Int>`: legal plays for `viewerSeat` when `phase == .playPhase`, else empty.
- `var cardsToDiscard: Int { displayTable.cardsToDiscard }`
- `var canConfirmCribDiscard: Bool { phase == .discardPhase && selectedForCrib.count == cardsToDiscard }`
- `func team(ofSeat:) -> Int`, `var myTeam: Int`
- `func cardBack(forSeat:) -> String`: 1v1 uses `opponentCardBack` for the other seat and `CurrentTheme.shared.selectedName` for mine. V2 uses `seatCardBacks`, except the viewer's own seat always uses `CurrentTheme.shared.selectedName`.
- GameEngine requirements:
  - `var playerHand: [Card]`: `table.hands[viewerSeat]` if seated, else `[]`.
  - `var discardPile: [Card] { [] }`
  - `var isGameOver: Bool { table.phase == .gameOver }`: **authoritative**, because MVC reads it at send time.
  - `var playerHasWon: Bool { table.winningTeam != nil && table.winningTeam == myTeam && mySeat != nil }`
  - `var opponentHasWon: Bool { isGameOver && !playerHasWon }`
- `var needsToJoin: Bool`: same as Golf.

Actions, called by views:
- `toggleCribSelection(_ card)`
  - Guard `phase == .discardPhase`.
  - Toggles the card; allows up to `cardsToDiscard` selected.
  - Plays `HapticManager.instance.playCardReorder()`.
- `confirmCribDiscard()`
  - Guard `canConfirmCribDiscard`, else `HapticManager.instance.playErrorFeedback()`.
  - `perform(.discard(selectedForCrib))`, then `selectedForCrib = []`.
- `play(_ card)`
  - Guard `phase == .playPhase` and `playableCardIDs.contains(card.id)`, else error haptic.
  - `perform(.play(card))`.
- `cycleSortMode()`: `sortMode = (sortMode + 1) % 3`, plus `HapticManager.instance.playCardReorder()`.
- `commitNextStep()`, called by the view after animating `pendingSteps.first`:
  - Remove the first step and set `displayTable = step.after`.
  - Per-event feedback:
    - `.played` / `.discarded`: `SoundManager.instance.playCardSlap(); HapticManager.instance.playCardSlap()`
    - `.newDeal`: `SoundManager.instance.playCardDeal()`
    - `.gameWon`: `revealGameEnd()`
  - If the queue is now empty and `displayTable.phase == .gameOver` without a revealed end, call `revealGameEnd()`. This covers a load that is already over.
- `skipPendingSteps()`: `displayTable = pendingSteps.last?.after ?? displayTable`, `pendingSteps = []`, then the end check as above.

Private:
- `perform(_ decision)`:
  1. `if turnStartTable == nil { turnStartTable = table }`
  2. `var next = table; guard let steps = try? next.apply(decision, by: mySeat!) else { error haptic; return }`
  3. `table = next; turnDecisions.append(decision)`
  4. `pendingSteps.append(contentsOf: steps)`: the view animates them.
  5. If `next.actor != mySeat` (this includes game over), `sendGameState()`. Otherwise `stashMidTurn()`.
- **Why send immediately rather than after the animation:** `conversation.send` needs a recent touch, and the user might close the extension during a long show animation.
- `revealGameEnd()`: runs once per load.
  - `SoundManager.instance.playGameEnd(didWin: playerHasWon)`
  - If `playerHasWon`: `WinTracker.shared.recordWinOnce(for: "Cribbage", sessionID:)`.
- `sendGameState()`:
  - V1: `CribbageGameState(sessionID, turnNumber: turnNumber + 1, senderSeat: mySeat!, table, turnStartTable, turnDecisions, senderCardBack: CurrentTheme.shared.selectedName)`.
  - V2:
    - Pad `seatCardBacks` and set `outgoingBacks[mySeat] = CurrentTheme.shared.selectedName`.
    - `lastActorSeat: mySeat`.
  - Encode (on failure `print` and return), then:
    - `turnNumber += 1`
    - `turnStartTable = nil; turnDecisions = []`
    - Clear the stash and `seatCardBacks = outgoingBacks`.
    - `onTurnCompleted?(data, .cribbage)`.
- Mid-turn stash:
  - `private struct CribbageMidTurnStash: Codable { let turnNumber: Int; let decisions: [CribbageDecision]; let selectedForCrib: [Card] }` under `"midTurn_\(sessionID)"`.
  - Write it after each non-sending decision and in `saveMidTurnState` (so a pending selection is saved too).
  - Clear it in `clearMidTurnState`.
  - Restore it only when it's my turn and the stash `turnNumber == state.turnNumber`:
    - Re-apply the decisions silently: `turnStartTable = table`, apply each, `turnDecisions = decisions`, and set `displayTable = table` with no steps queued.
    - Filter the restored `selectedForCrib` to cards still in hand.
    - Delete any stash whose `turnNumber` doesn't match (the Gin pattern).

### 3.5 Loading
- **Decode dispatch** (Golf pattern): `if !is1v1, let v2 = decode(CribbageV2GameState)` → `loadV2State`; `else if let v1 = decode(CribbageGameState)` → `loadLegacyState`; else print.
- **Guard** (both loaders): `isInitialLoad || (isSameSession && isNewTurn) || isExplicitChange`. V2 also accepts `isConcurrentWinner`, copied from Golf.
- **`if isExplicitChange { resetToInit() }`**
- **Legacy loader:**
  - `is1v1 = true`, `sessionID`, `turnNumber`, `mySeat` (§3.1), `table = state.table`, `turnStartTable = nil; turnDecisions = []; selectedForCrib = []`.
  - If `isPlayersTurn`, `let back = state.senderCardBack`, then `opponentCardBack = back`.
  - **Replay only when `isPlayersTurn`:** if `turnStartTable != nil`, `CribbageTable.replay(...)` is non-nil and non-empty, set `displayTable = start; pendingSteps = steps`. Otherwise `displayTable = table; pendingSteps = []`.
  - Restore the mid-turn stash if applicable. (Then there is no replay: `displayTable = table`.)
- **V2 loader:** copy Golf's `loadV2State` structure:
  - Join-overwritten path (key `"cribbage_joined_\(sessionID)"`), lobby-open path (auto-join when exactly one seat is left), unseated spectator path (`mySeat = nil`).
  - Set `seats`, padded `seatCardBacks`, `table`, and `mySeat = seats.firstIndex(of: localParticipantID)`.
  - **Replay whenever `state.lastActorSeat != mySeat`**, so the next actor and the watchers all see the turn.
- **Game already over:** `displayTable` ends at `.gameOver`. `revealGameEnd()` fires from `commitNextStep` (after a replay) or immediately at the end of load if there are no steps. Guard it with a `private var hasRevealedGameEnd`.
- **`resetToInit()`** resets every stored property above:
  - `sessionID`, `turnNumber`, `seats`, `mySeat = 0`, `localParticipantID`, `is1v1 = true`
  - card backs and the join flags
  - `table` / `displayTable` placeholders, `pendingSteps`, `turnStartTable`, `turnDecisions`, `selectedForCrib`, `sortMode = 0`
  - `hasPerformedInitialLoad = false`, `hasRevealedGameEnd = false`

### 3.6 Creation and join
- **`createNewGameState(seats:)`:**
  - `seed = UInt64.random(in: 0..<(1 << 53))`.
  - `seats.count <= 2` → V1 with `playerCount: 2`, `turnNumber 0`, `senderSeat 0`, `turnStartTable nil`, `decisions []`, `senderCardBack` mine; `is1v1 = true`.
  - Otherwise → `playerCount = min(seats.count, 4)`, `seatList = [seats[0]] + unclaimed × (playerCount - 1)`, `backs[0]` mine, `lastActorSeat nil`; `is1v1 = false`.
- **`joinGame(shouldBroadcast:)` / `getJoinData`:** copy Golf.
  - Record key `"cribbage_joined_"`.
  - The join message has `turnNumber + 1`, `turnStartTable nil`, `decisions []`, `lastActorSeat nil`, and the same table.
  - `onJoinCompleted?(joinData, .cribbage)`.

## 4. MessagesViewController and other integration edits

These come from `maps/menu-integration.md` §1 and `maps/transcripts.md` §5. Required:
1. `enum GameType`: add `case cribbage`, after `golf` and before `unknown`.
2. `decideTranscriptView`: add a `case .cribbage:` block mirroring `.golf`.
   - Try `CribbageV2GameState`: invite if its seats contain `CribbageManager.unclaimedSeat`, else `CribbageTranscriptV2`.
   - Else `CribbageGameState`: `turnNumber == 0` → `CribbageTranscriptInvite(inviterCardBackOverride: senderCardBack)`, else `CribbageTranscriptLegacy(gameState:isFromMe:)`.
   - Else the error text.
3. `presentGameView`: add the `CribbageManager` / `CribbageRootView` branch.
4. `createGame`: `case .cribbage`, with `activeGameEngine = CribbageManager.shared`, image `"CribbageDefault"`, and `NSLocalizedString("Let's Play Cribbage!", comment: "Cribbage invite caption/summary")`.
5. `sendGameMove` win switch: `playerHasWon ? "I won in Cribbage!" : "You won in Cribbage!"` (comment `"Cribbage template win caption/summary"`). The turn switch uses image `"CribbageDefault"` and `"Your turn in Cribbage!"` (comment `"Cribbage template message caption"`).
6. `sendJoinMessage`: `case .cribbage`, with `"CribbageDefault"` and `NSLocalizedString("Joined Cribbage!", comment: "Cribbage join caption/summary")`.
7. `loadGameStateToMemory`: `case .cribbage: self.activeGameEngine = CribbageManager.shared`.
8. `WinTracker.totalWins`: add `"Cribbage"`.
9. `RulesView`: title `"Cribbage Rules"` and pages (§7.2).
10. `MainMenuView`: `availableGames` entry, the submenu switch, `titleTextName` (`"cribbageTitleText"`), `artName` (`"cribbageArt"`), the cribbage submenu (§7.1), the send-reminder gate, and the `backButton` reset if any new state is added.
11. `DeckInviteChant`: the `.cribbage` case and per-locale words (§6.2).
12. **No** GameCenterManager changes, and **no** `.gamekit` / `metadata.json` changes.

## 5. Game UI: `EXT/Games/Cribbage/UI/`

Expanded presentation only. Portrait iPhone is the primary target (width 375-440); on iPad, respect `extensionWidth`. Follow the header idioms (`showButtonShapes`, `reduceMotion`, `motionSpeed`, `CurrentTheme.shared`, `@ScaledMetric` button size) and the overlay order from `maps/game-view-layer.md` §2.

### 5.1 Files
- **`CribbageRootView.swift`:** a copy of GolfRootView (join gate, then `CribbageGameView().environmentObject(game).id(game.sessionID)`).
- **`CribbageGameView.swift`:** the orchestrator. Owns the layout, frame registry, flying-card overlay, callout overlay, show overlay, step driver, rules and sort buttons, and the "Crib" confirm button.
- **`CribbagePlayerHandView.swift`:** the player's fan.
  - Tap to select (discard phase) or to play (play phase).
  - Selected cards are raised 22pt with a white glow.
  - Unplayable cards in the play phase are dimmed with `.brightness(-0.25)`; they stay tappable but give error feedback.
  - Per-card accessibility, as in Gin.
- **`CribbageOpponentsView.swift`:**
  - 1v1: one face-down fan, as in Gin's opponent hand but simpler (no draw animations).
  - Group: an arc of up to 3 small face-down fans, as in `GinOpponentsArcView` placement.
  - Each opponent shows a colored peg marker (its lane color) and a small "crib" badge on the dealer.
- **`CribbageScoreBoardView.swift`:** the 121 gauge (§5.4).
- **`CribbageTableCenterView.swift`:** deck + starter slot (left), pegging pile + count (center), crib stack (right).
- **`CribbageShowOverlay.swift`:** the show breakdown panel (§5.6) plus shared score-line formatting helpers.

### 5.2 Layout, top to bottom
1. Opponents area.
2. Scoreboard gauge.
3. Table center:
   - Deck: 5-layer stack as in Golf/Gin. Its back comes from the dealer's seat back (`cardBack(forSeat: displayTable.dealer)`).
   - Starter: face-up once cut, beside or overlapping the deck.
   - Pegging pile: cards of the current count overlapping horizontally, left to right, max 8 visible, with a "Count" badge showing `displayTable.count`.
   - Crib: face-down stack of `displayTable.crib.count` cards with a label: "Your Crib", "Opponent's Crib", "Partner's Crib" (4-player teammate) or "Crib" (group opponent). The stack uses the dealer's back.
4. Utility row: rules button, sort button, and during `.discardPhase` a "Crib" confirm button.
   - Styled like Gin's knock button: appears with scale+opacity.
   - Label text shows when button shapes are on; icon `tray.and.arrow.down.fill`.
   - Enabled state follows `canConfirmCribDiscard`.
   - Also shows a hint text during `.discardPhase`, e.g. "Choose 2 cards for your crib" / "Choose 2 cards for their crib", 1-card variants in group games.
5. Player hand.

Overlays, in the Golf order:
- Felt background.
- `WaitingOverlayView` when `phase == .idlePhase`.
- `WinScreenView` when `phase == .gameEndPhase`.
- Then `.accessibilityHidden(showRules)`, then `RulesView(gameType: .cribbage, isExpanded: true, ...)`.
- The show overlay and callouts go **below** the waiting and win overlays.

### 5.3 Step driver (the heart of the UI)
- `@State private var isRunningSteps = false`.
- Entry points:
  - `.task { if !game.hasPerformedInitialLoad && !game.pendingSteps.isEmpty { sleep 0.5 }; await runSteps() }`
  - `.onChange(of: game.pendingSteps.count) { old, new in if new > old { Task { await runSteps() } } }`
- `runSteps()`:
  - Guard against re-entry.
  - `while let step = game.pendingSteps.first { await animate(step); game.commitNextStep() }`
  - Then `game.hasPerformedInitialLoad = true`.
  - Every duration is scaled `/ motionSpeed`. **Never** fire the next step before the current animation's sleep has elapsed (this avoids the Crazy 8s pitfall).
- Tap to skip: during `.animationPhase`, a tap on the table (not on the hand) calls `game.skipPendingSteps()`. The loop exits when the queue empties. Cancel any in-flight flying cards and callouts.
- Frame registry:
  - `@State private var frames: [CribbageFrameSlot: CGRect]`, where `enum CribbageFrameSlot: Hashable { case playerCard(Int), opponentHand(Int), deck, starter, pileNext, crib }`.
  - Filled by the GeometryReader `.global` capture idiom through `onFrameChange` callbacks.
  - Before reading frames inside a step, wait a frame (`DispatchQueue.main.async`) to avoid stale values.
- Flying overlay:
  - `@State private var flyingCards: [FlyingCard]`, where `FlyingCard: Identifiable { card, faceUpAtEnd, startFaceUp, from: CGRect, to: CGRect, backName }`.
  - Rendered in a top ZStack layer with `CardView(frontImage: card.imageName, backImageName:, rotation:)`.
  - Positioned at the `from` center, then animated with `.spring(response: 0.5, dampingFraction: 0.8).speed(motionSpeed)` to the `to` center, with scale matching the target height.
  - While a card flies, its source is hidden via `hiddenCardIDs: Set<Int>` (player hand) or `hiddenOpponentCardCount[seat]` (opponent fans hide from the end).
- Per event (durations before commit, in seconds, divided by `motionSpeed`):

  | Event | What happens | Duration |
  |---|---|---|
  | `.discarded` | Cards fly from the source (player card frames, or the opponent hand center) to the crib, face-down, staggered 0.08s | 0.6 |
  | `.starterCut` | Card flies from the deck top to the starter slot, flipping face-up | 0.7 |
  | `.heels` | Callout "His heels! +2" at the deck/starter | 1.1 |
  | `.played` | Card flies from its source to `pileNext`; an opponent's card flips up in flight. If `score.total > 0`, callout at the pile after landing (+1.0s) with the score line (§5.5) | 0.55 |
  | `.go` | Callout "Go" at that seat's hand | 0.8 |
  | `.goPoint` | Callout "Go +1" or "Last card +1" at that seat's hand | 1.0 |
  | `.countReset` | Pile cards fade and slide slightly toward the crib; the count badge resets | 0.45 |
  | `.showHand` / `.showCrib` | Show overlay presents that hand (§5.6). Dwell 2.6s, tap to advance: a tap sets a continuation that ends the dwell early | 2.6 |
  | `.newDeal` | Overlay dismisses; new hands appear with a staggered scale+opacity transition and the deal sound | 0.7 |
  | `.gameWon` | — | 0.2 |

- Callouts are capsules with `.ultraThinMaterial` or a dark background: white bold text, rise 20pt and fade over their duration. VoiceOver users hear the same text via `AccessibilityNotification.Announcement(text).post()`.

### 5.4 121 scoreboard gauge (`CribbageScoreBoardView`)
- **Inputs:** `scores: [Int]`, `previousScores: [Int]`, `lanes: [Lane]` where `Lane { team: Int, label: String, color: Color, isLocal: Bool }`. The GameView builds the lanes:
  - 1v1: "You" and "Opponent".
  - 3 players: "You", then each opponent labelled by color only (label empty).
  - 4 players: "Your Team" and "Opponents".
  - Local lane first.
- **Look:**
  - A compact wooden or dark rounded strip, full width minus 16pt padding, lane height about 18-22pt.
  - Each lane has a label + score number at the leading edge (monospaced digits), then a track.
  - The track has 121 positions drawn as tiny dots grouped in fives, with slightly stronger ticks every 30.
  - Faint markers at 61 and 91 (skunk lines) and a finish line at 121.
  - The front peg is a solid circle in the lane color; the back peg is the same color at 50% opacity.
  - Pegs animate with `.spring(response: 0.6, dampingFraction: 0.8).speed(motionSpeed)` when values change.
- **Lane colors, by team index relative to the viewer:** local = `Color(red: 0.86, green: 0.2, blue: 0.2)`, then blue `(0.2, 0.45, 0.9)`, then green `(0.2, 0.7, 0.35)`. Opponent fan markers use the same colors.
- **Accessibility:** one element with label e.g. "Score. You: 45. Opponent: 38." (localized format pieces) and trait `.updatesFrequently`.

### 5.5 Score line text (shared helper, localized)
- A pegging score breakdown is joined into one line. Examples: "15 for 2", "Pair for 2", "3 of a kind for 6", "4 of a kind for 12", "Run of 4 for 4", "31 for 2", "15 for 2 · Pair for 2".
- Show-item grouping, summed by category: "Fifteens: 8", "Pairs: 4", "Runs: 6", "Flush: 4", "Nobs: 1"; total "Total: 14".
- Heels: "His heels for 2". Go: "Go". Go point: "Go for 1". Last card: "Last card for 1".
- Use `String(localized:comment:)` with interpolated `%lld`. Keep keys short and composable.

### 5.6 Show overlay
- A rounded `.ultraThinMaterial` panel in the middle of the table area.
- **Title:**
  - `.showHand`: "Your Hand", "Opponent's Hand", "Partner's Hand", or "Player's Hand" for other group seats (with a colored peg dot).
  - `.showCrib`: "Your Crib" / "Opponent's Crib" / "Partner's Crib" / "Crib".
- **Body:**
  - The 4 cards plus the starter (starter slightly separated, labelled "Starter"), small, about 70pt tall.
  - Then the breakdown lines (§5.5) and a big total.
  - "Nineteen" hands (0 points) show "No points".
- Transitions: scale 0.9 + opacity. Only the current show step is shown.

### 5.7 Interaction rules
- **Tap guards live in the manager.** In any disallowed phase the view gives error feedback (Golf pattern).
- **No dragging** in v1, except hand reorder is also not needed (the sort button covers it).
- **Hand fan geometry:** Gin fan math (`angle = (i - center) * 4`, `yOffset = abs(i - center) * 5`). Card height 150; 6 cards overlap with spacing -60 (cards are 105 wide). Scale down on narrow widths if the hand exceeds the available width.
- **Win glow on the player hand:** reuse Gin's `winYellow` shadow idiom when `playerHasWon`.
- **Win screen:** `WinScreenView(playerHasWon:, winMessage:)`.
  - The message is the final scores line `"\(winnerScore) to \(bestOtherScore)"` (comment "Cribbage win screen score line").
  - Add "Skunk!" when the loser has ≤90, or "Double skunk!" when ≤60, on a second line.

## 6. Transcripts: `EXT/Games/Cribbage/TranscriptViews/`

### 6.1 Views
Follow `maps/transcripts.md` §5 exactly.
- **`CribbageTranscriptInvite(gameState: CribbageV2GameState? = nil, inviterCardBackOverride: String? = nil, onHeightChange:)`**
  - Copy Golf.
  - Caption `"Let's Play Cribbage!"`.
  - Accessibility labels: "Cribbage", "Cribbage game", "Cribbage Invite", "Cribbage Game Invite", "Cribbage card game", plus the shared ones.
- **`CribbageTranscriptInviteHand(cardBackName:)`:** `DeckInviteChant.words(for: .cribbage)`.
- **`CribbageTranscriptLegacy(gameState: CribbageGameState, isFromMe: Bool, onHeightChange:)`**
  - `viewerSeat = isFromMe ? senderSeat : 1 - senderSeat`.
  - Game over: `GameOverTranscriptView(playerWon: winningTeam == viewerSeat)`. Caption in the sender's voice: `winningTeam == senderSeat ? "I won in Cribbage!" : "You won in Cribbage!"`.
  - Otherwise: the viewer's cards via `CribbageTranscriptPlayerHand`. Caption `"Your turn in Cribbage!"` with `isWaiting: isFromMe`.
    - Discarding: `hands[viewer]` if not yet discarded, else `keptHands`.
    - Pegging: `keptHands[viewer]`, with already-played cards passed as dimmed.
  - A small score line under the hand (optional; skip if it harms height): "You 45 · Opponent 38".
  - `.onAppear` records the win (`WinTracker.shared.recordWinOnce(for: "Cribbage", sessionID:)`) if the viewer won. No Game Center.
- **`CribbageTranscriptV2(gameState:localParticipantID:onHeightChange:)`**
  - `viewerSeat = seats.firstIndex(of: localParticipantID)`.
  - Game over: `GameOverTranscriptView(playerWon: team(viewer) == winningTeam)`, caption in the sender's voice whoever is looking (like Golf V2): `"I won in Cribbage!"` if the sender's team won, else `"You won in Cribbage!"` head to head and `"Game over!"` in a group.
  - Otherwise: hand as in Legacy, `isWaiting: table.actor != viewerSeat`.
- **`CribbageTranscriptPlayerHand(cards: [Card], dimmedCardIDs: Set<Int> = [])`:** copy `Crazy8sTranscriptPlayerHand` for any count. Dimmed cards get `.brightness(-0.3)`.

### 6.2 Invite chant

In `DeckInviteChant`, add `case cribbage` to `DeckInviteChantGame` and a matching branch in `words(for:)`. Also add a `ChantForm` field `var cribbage = [" CRIB", " BAGE"]`, declared **last** so the existing memberwise calls still compile. The 5-wide leads use that default; es's lead is 4,5, and the default fits it too.

Per-locale overrides:

| Locales | Lead widths | `cribbage:` value |
|---|---|---|
| en, da, tr | 4,4 | `["CRIB", "BAGE"]` |
| ru | 5,5 | `[" КРИБ", " БИДЖ"]` (spells Криббидж, matching the owner's ru title art) |
| ja | 4,4 | `["クリベッジ"]` (5 characters) |
| ko | 2,3 | `["크리", "비지"]` |
| zh-Hans, zh-Hant | 3,3 | `["克里比奇"]` (4 characters) |

Every page must be within one character of the lead width.

### 6.3 Localized game names (fixed by the owner's title art)

| Locale | Name |
|---|---|
| zh (both scripts) | 克里比奇牌 |
| ko | 크리비지 |
| ru | Криббидж |
| ja | クリベッジ |
| hi | क्रिबेज |
| vi | Bài Cribbage |
| everything else | Cribbage |

## 7. Menu, rules, assets

### 7.1 MainMenuView
- `availableGames`: append `MenuGame(type: .cribbage, title: "Cribbage")`.
- **Submenu:** reuse Design 1, the deck stack (`deckSection`), like Crazy 8s but without the -10° rotation. There's no hand-size picker; use `.hidden()` to reserve its space in compact, as Crazy 8s does.
- Add `.cribbage` to the send-reminder gate (line ~1501) and anywhere else Crazy 8s is gated.

### 7.2 RulesView cribbage pages
```
title: "Cribbage Rules"
1 (.custom("colored.rectangle.stack.3d.up"), "The Deal", "Each player is dealt 6 cards (5 with 3 or 4 players) and discards to the crib, a bonus hand for the dealer. A starter card is then cut. If it's a Jack, the dealer scores 2.")
2 (.system("15.circle.fill"), "The Play", "Take turns playing cards without letting the count go over 31. Score 2 for making 15 or 31, plus points for pairs and runs. If you can't play, it's a Go and the last player to play scores 1.")
3 (.custom("colored.rectangle.3.group"), "The Show", "Each hand scores with the starter: 2 for every 15 and every pair, plus points for runs, flushes, and a Jack matching the starter's suit. The dealer scores the crib last. In the crib, a flush only counts with all 5 cards.")
4 (.system("crown.fill"), "How to Win", "Be the first to reach 121 points! With 4 players, partners sitting across from each other score together. The 1st and 3rd players to join play against the 2nd and 4th.")
```

### 7.3 Assets (PROVIDED BY THE PROJECT OWNER; do not modify, regenerate or rename)
- `gameCardArtElements/cribbageTitleText.imageset`: English (default), `zh`, `ko` and `ru` variants, `localizable: true`. Reference it as `"cribbageTitleText"`.
- `gameCardArtElements/cribbageArt.imageset` (`cribbageArtOverlay.png`). Reference it as `"cribbageArt"`.
- `transcript/CribbageDefault.imageset` (`CribbageDefault.png`, 1080×720). Reference it as `"CribbageDefault"`.

## 8. Localization
- New keys get added to `Localizable.xcstrings` with all 21 non-English localizations (state `translated`).
- Manual keys (`extractionState: manual`): the menu title "Cribbage", and transcript captions passed through the `CaptionTextView` `String` parameter ("Your turn in Cribbage!", "I won in Cribbage!", "You won in Cribbage!"). "Let's Play Cribbage!" gets extracted because MVC uses `NSLocalizedString`, but add it anyway.
- A script extracts keys from the new Swift code; translation agents return JSON; a merge script writes the catalog.
- Translations must keep format specifiers (`%lld`, `%@`) and positional forms exactly.

## 9. Verification
- Engine harness (swiftc): unit scenarios + fuzz invariants (§2.4) + a JSON round trip + payload size check. A 2-player V1 base64 payload must stay under 3000 characters.
- `xcodebuild` (Debug, iphonesimulator, `CODE_SIGNING_ALLOWED=NO`, derived data in scratchpad) must succeed with no new warnings from our files.
- Simulator run in Messages: invite → discard → play → show → win screenshots, where feasible.

---

# Amendments (binding; they override v1 above)

Each amendment names the v1 section it changes. "Views" means anything under `Games/Cribbage/UI/`.

## Engine and payload

### A1. Cut card is stored at deal time (§2.2, §2.3)
- `CribbageTable.cutCard` holds the stock's top card, dealt right after the hands. On the final discard, `starter = cutCard`. **Never** recompute the shuffle on another device to find the starter.
- The draft `CribbageEngine.swift` already does this.
- `deck` is derived: the canonical 52 minus every visible card, excluding `cutCard` until it's turned. It only exists for `BasicGameState`.

### A2. The last step's `after` equals the final table (§2.3)
Who plays next is bookkeeping with no event. `apply` replaces the last step's `after` with the final table. The draft engine does this. The v1 invariant "last step `after` == self" holds.

### A3. Payload versioning and tolerance (§3.1, §3.2)
- Both `CribbageGameState` and `CribbageV2GameState` carry `let schemaVersion: Int` (currently 1).
- Custom `init(from:)` on both decodes `turnDecisions` as `(try? c.decode([CribbageDecision].self, forKey:)) ?? []` and `turnStartTable` as optional. If decisions fail to decode, there is simply no animation.
- Rule: any field added to `CribbageTable` or the states later must be Optional.
- A receiver whose own `schemaVersion` is lower than the payload's shows the static table and a small "Update the app to keep playing" note instead of accepting input.

### A4. V1 also carries the receiver's card back (§3.1)
- Add `let receiverCardBack: String?`. The sender sets it to its known `opponentCardBack`.
- On load with `!isPlayersTurn`: `if let back = state.receiverCardBack { opponentCardBack = back }`. Never overwrite a known back with nil.

### A5. Payload size check (§9)
Build the real URL the way MVC does (`URLComponents` with `is1v1`, `gameType`, `gameState`) for:
- a worst-case V1: two full tables plus 8 decisions;
- a 4-seat V2: two tables, 4 seats, 4 back names of 19 characters, 8 decisions.

Assert `url.absoluteString.count < 4000`. Apple's hard limit is 5000 (`MSMessageErrorCode.urlExceedsMaxSize`). The review measured about 1,620 for V1 and about 2,185 for 4-seat V2.

## Manager, loading and lifecycle

### A6. Step queue identity (CRITICAL; replaces §3.4 `commitNextStep`/`skipPendingSteps` and §5.3 driver mechanics)
- The manager publishes `pendingSteps: [PendingStep]`, where `struct PendingStep: Identifiable, Equatable { let id: Int; let step: CribbageStep }`. The id comes from a manager counter.
- The manager publishes `stepsGeneration: Int`. Bump it on **every** append, replace, skip and `resetToInit`.
- `commitStep(id:)` does nothing unless `pendingSteps.first?.id == id`. It then sets `displayTable = step.after` and plays that event's sound/haptic. Never use `removeFirst()` unguarded.
- `skipPendingSteps()`:
  1. `displayTable = table` (or the last pending `after`), `pendingSteps = []`, bump the generation.
  2. No per-step sounds.
  3. Run the game-end reveal if it now applies.
- The view owns **one** loop Task in `@State private var stepTask: Task<Void, Never>?`:
  - Start or restart it in `.task` and in `.onChange(of: game.stepsGeneration)`, cancelling any previous one first.
  - Cancel it in `.onDisappear` and when skipping.
  - The loop uses `try await Task.sleep(...)` (not `try?`). On `CancellationError` it exits **without committing**.
  - Each iteration re-reads `game.pendingSteps.first` and passes that element's `id` to `commitStep`.
- When the loaders get a new message while steps are still pending:
  - If `state.turnStartTable == self.table`, the new turn continues the one being shown, so **append** the new steps.
  - Otherwise replace (`displayTable = start`, new steps) and bump the generation.

### A7. Animate → commit → dwell (replaces the §5.3 duration table)
Commit at the moment the state change becomes visible, so pegs, count and sounds never lag the picture.

| Event | Animate (before commit) | Commit | Dwell (after commit) |
|---|---|---|---|
| `.discarded` | cards fly to crib, `CardFlight.discard` (0.59s) each | on landing, the last card's | 0.1s |
| `.starterCut` | card flies and flips, 0.6s | on landing | 0.2s |
| `.played` | card flies to pile, `CardFlight.discard` (0.59s) | on landing (slap sound, count, pegs) | callout 1.0s if score > 0, else 0.15s |
| `.go` | — | immediately | "Go" callout 0.8s |
| `.goPoint` / `.heels` | — | immediately (pegs move while the callout shows) | callout 1.0s |
| `.countReset` | — | immediately | pile fade 0.45s |
| `.showHand` / `.showCrib` | — | immediately (panel appears; pegs move under it) | panel dwell: 2.6s, or until the panel is tapped; under VoiceOver, until "Next" |
| `.newDeal` | — | immediately (deal sound) | staggered hand entrance 0.7s |
| `.gameWon` | — | immediately | 0.2s |

All durations are divided by `motionSpeed`.

**A show's panel is owed from the moment its step lands until it has had its time, and it has it once.** A step that has landed never comes round again, whoever's turn it belongs to and whichever message is opened next (`TableSession` writes how far this device has watched after every step, under `"<gameType>_watched_<session>"`). So the game keeps its own record of a panel that is still owed:
- `didCommit` puts the counted hand (hand number, seat, cards, starter) in `unshownCount` and under `cribbage_count_<session>`. The points land with the step; only the panel is owed.
- The view's step loop asks for `owedCount` before it takes the next step, so the panel goes up straight after its step, and after a reopen before anything newer. It is nil while the same step is still in the queue.
- `countWasShown()` clears both when the dwell ends, the panel is tapped, or "Next" or Skip is pressed. A panel that was up when the extension closed is therefore shown again from the start of its dwell on the next open, once, and one that was closed or timed out never is.
- A panel waits while a shared notice or the rules cover the table, and one that gets covered while it is up has its whole dwell again.
- The record is one hand's. It is dropped once a later hand than the next one is on the table: only a watcher or a second device can be that far behind.

The seat that lays a hand's last card can be the first to discard for the next hand, so its turn runs on through the show and the deal. If the extension closes before that discard has landed (it closes on every send for assistive-tech users), the next open shows the owed panel first, if there is one, and then the steps this device had not shown.

### A8. Replay conditions spelled out (fixes §3.5)
V1:

```swift
if isPlayersTurn, let start = state.turnStartTable,
   let steps = CribbageTable.replay(from: start, decisions: state.turnDecisions, by: state.senderSeat, expecting: state.table),
   !steps.isEmpty { displayTable = start; enqueue(steps) } else { displayTable = state.table }
```

V2:

```swift
if let actor = state.lastActorSeat, actor != mySeat, let start = state.turnStartTable,
   let steps = CribbageTable.replay(from: start, decisions: state.turnDecisions, by: actor, expecting: state.table),
   !steps.isEmpty { ... }
```

Invite and join messages (`lastActorSeat == nil`) never replay.

### A9. Group-chat loading fixes (§3.5, §3.6)
- `self.is1v1 = false` is the **first** line of `loadV2State`, before any early return. Golf sets it after its join-overwritten return, which sends joins with `is1v1=true`; don't copy that.
- `mySeat` defaults to `nil`, and `resetToInit` sets it to `nil`. `loadV2State` assigns `mySeat = state.seats.firstIndex(of: localParticipantID)` before any early return.
- If both decodes fail in `loadState`, call `resetToInit()` so a stale session never renders.
- Join-overwritten path: if the lobby is already full (`!state.seats.contains(unclaimedSeat)`), delete `cribbage_joined_<session>` and fall through to the watcher path. Otherwise JoinGameView sits on "Joining…" forever.
- `joinGame`: call `loadState(...)` before `onJoinCompleted`, so `is1v1` is already false when MVC reads it.

### A10. Watchers: group members without a seat (§3.4)
- `phase` order: `mySeat == nil` gives `.idlePhase` first, then pending steps give `.animationPhase`, then `displayTable.phase == .gameOver` gives `.gameEndPhase`, then actor checks.
- Watchers never get `WinScreenView`'s loss copy or the loss sound. `revealGameEnd` skips its sound and win recording when `mySeat == nil`.
- Watcher layout anchors on seat 0 but uses seat-neutral labels ("Player 1" … "Player 4"), never "You"/"Your".
- The "Watching" badge sits above seat 0's fan at the bottom of the table, in the room that smaller fan leaves in the hand's place, and stays there when the game is over. It covers nobody's cards.
- At the end a watcher reads who won on the felt under the pile (`watcherResult`), with the scores on the board.
- A watcher's bubble shows the starter and the cards on the count over the scores, or the scores alone while the crib is being filled: never bare felt.
- In a group the bubble's caption names the seat waited for, in the waiting pill's own words (`CribbageManager.waitingStatus`).

### A11. Display-level result flags (§3.4, §5.7)
- Views use only `displayIsGameOver = phase == .gameEndPhase`, `displayPlayerHasWon = displayIsGameOver && mySeat != nil && displayTable.winningTeam == myTeam`, and `displayOpponentHasWon`.
- The authoritative `isGameOver` / `playerHasWon` (from `table`) exist only for MVC's send-time captions.
- **Views must never read `table`, `playerHand`, `isGameOver` or `playerHasWon`.**

### A12. Sending (§3.4)
- `sendGameState()` builds and encodes synchronously, then calls `Task { @MainActor [weak self] in self?.onTurnCompleted?(data, .cribbage) }`, as Crazy 8s does. This lets SwiftUI apply the enqueued steps before MVC's assistive-tech collapse.
- Before sending, post one VoiceOver announcement of the local steps that have not landed yet (A18).
- Record `lastMoveSummary` (A20) before sending.

### A13. Mid-turn stash (replaces §3.4 stash)
- The stash is the shared base's (`TableSession`, key `"midTurn_<session>"`): the turn's number, the decisions made so far, how many of those decisions' steps this device had shown, and the game's own `extra`. How far the catch-up on earlier turns got is not in it: that is the session's own record (A7).
  - On an open with a stash for the same turn the base applies the stashed decisions again and queues those of their steps that had not been shown, behind whatever is left of the catch-up.
  - A stash from an older turn is deleted.
- Cribbage's `extra` is `TurnNotes` (`stashExtra()` / `restoreStashExtra(_:)`): the points of a show counted earlier in a turn that is still open (the message summary needs them), the card raised to be played (A17), and the crib pick.
  - `stashExtra()` lists **everything the player holds that is not played yet**. The table harness reads it before a close and after the reopen (LOST INPUT), so a kind of held input that is missing from it is not checked.
  - Each entry is listed only while it can still be used: a raised card while the local seat could lay it, a crib pick while that hand's discard is still owed by the local seat (`validPick`, judged on the authoritative table, so a pick whose discard has been confirmed is no longer listed although its cards stay raised until the step lands).
- **Crib pre-selection:** seated players may toggle their crib pick while waiting in `.discarding` (not only in `.discardPhase`), so their discard turn becomes a single confirm tap. Confirming still requires `.discardPhase`.
  - The pick is kept in a record of its own, `cribbage_cribPick_<session>`, with its hand number, written at every tap: the message that brings the turn carries a new turn number, and a stash is one turn's. `didLoad` brings it back from there when a bubble is opened, and `restoreStashExtra` reads it once more after the stash's decisions have been played again: the seat that lays a hand's last card can be the first to discard, and then the pick is for a hand that the message's own table has not dealt yet. The stash lists the pick but is not where it is read from (one store; a stash is written less often than the record and could bring back a card the player has put down again). The record is removed when the discard is performed.
- Keep `selectedForCrib` intact until the local `.discarded` step commits. The view hides the flying cards' sources in the same transaction as the tap, so raised cards don't drop back into the fan first.

### A14. Sort preference (§3.4)
- `sortMode` is read from and written to `UserDefaults` key `"cribbageSortMode"`. `resetToInit` does **not** reset it.
- The sort button gets an `accessibilityValue` naming the current mode.

## UI

### A15. Height budget and sizes (replaces §5.2 and §5.7 sizing)
- The whole stack must fit the expanded extension on iPhone SE (3rd gen) and iPhone 13 mini, in 1v1 and in 4-player. Verify with simulator screenshots.
- Wrap the body in a GeometryReader and derive `tableScale = clamp(availableHeight / designHeight, 0.75, 1)`, where `designHeight` is the sum below at scale 1.
- **Every card has one size,** worked out from the table's width (`CribbageTableCenterView.cardHeight(across:)`): the largest at which a count of five lies between the deck and the crib, over neither, with every rank showing. That is 126pt on a 375pt table, 136pt at 402 and 146pt at 430; from about 440 on it is `HandMetrics.fullHeight` (105 x 150pt), the size in Gin and Crazy 8s, and never more. It is the size of the player's hand, the deck and starter, the count, the crib, the cards of a hand being counted, and in 1v1 the opponent's hand. Only the fans of a group, and of the two seats someone watching a 1v1 sees, have sizes of their own, to fit side by side: as large as the width allows (`CribbageOpponentsView.Sizes`), up to 0.7 of 150pt for one or two seats across and 0.6 for three.
- **A group's played cards can be read.** Each covered card of such a fan shows 40% of its width, the fan's cards that lie face up use the large-letter faces whatever the player's card size is (`CardView.alwaysEnlarged`), and they are hardly dimmed. Cards still held stay face down.
- **An opponent's face-up cards are drawn upside down** (`CardView.upsideDown`): the big suit top left, the rank bottom right with its suit over it. Each lies under the card to its left (`OpponentFanOrder`), so that corner is the part that shows. Painted fronts keep the usual order.
- Heights at scale 1:

  | Section | Height |
  |---|---|
  | Opponent, 1v1 | the card, plus 22pt (at full size) over it for the turned cards (`CribbageOpponentsView.Sizes`) |
  | Opponents, group | the scaled fan with its turned cards, one line for the partner's name, and 12pt more with three across (the outer two hang lower) |
  | Gap | at least 36pt |
  | Score board | lanes of 27pt, growing with the text up to 32pt (`CribbageScoreBoardView.height`) |
  | Gap | at least 36pt: the count hangs in it (`CribbageTableCenterView.roomForCount`) |
  | Table centre | the card, and 6pt for the starter on the deck |
  | Gap | at least 44pt: the crib's caption hangs in it (`roomForCaption`) |
  | Crib, Play or who is waited for | 44pt, and 18pt under it (`actionRow`, `actionGap`) |
  | Icon row | about 44pt |
  | Hand | the card, the raise (reserved inside the frame, never `.offset` outside it), 18pt under it |

- `designHeight` counts the parts that carry text at the size the text has (up to the table's limit, A17).
- **Three equal gaps** share the height that is left: hands to score board, score board to cards, cards to the viewer's own part. Each is measured between what the eye sees, so the count and the crib's caption hang in a gap and take no height of their own.
- **The viewer's own part is one block,** anchored at the bottom: the action row, the icons and the hand. Spare height never opens between the Crib button and the icons under it.
- The score board is as wide as the deck, the count and the crib together. It is drawn in the lobby too, at 0.
- **Both hands are fanned alike in 1v1** (`CribbageFan`): 54% of each covered card shows, or as much as fits the width, and each card turns 4 degrees from the next.
- Table centre layout: the deck on the left, the crib on the right, the count between them. The starter lies face up on the deck, one layer over its top card. The crib's caption may be wider than the crib, over the felt.
- **The pegging pile stays between the deck and the crib and never lies over either** (`CribbageTableCenterView.slotX`), centred, so that every rank on it can be read: the runs and pairs being scored are made of the covered ones. Each covered card shows 42% of its width, or as much as fits. What it has to show is its corner: 21% of a painted card, 30% of an enlarged one. A count too long for that is drawn smaller until it does (`pileScale`): from six painted cards on (90%, then 81% and 75% for eight), from four enlarged ones. `nextAnchor` carries the size as well as the place, so a card lands as large as it stays. The count over the pile is drawn only while a card is on it.
- Text that doesn't fit its place gets more room before it shrinks, and shrinks before it is cut: the waiting pill takes a second line at larger text sizes, and a lane's name has a column measured for the longest one (A20). A score is never the part that gives way.
- The discard hint stands between the deck and the crib, where the count will be, level with the middle of the cards.
- The count floats clear of its cards, nearer to them than to the score board.
- **Text at the default size:** the hint `headline`, the Crib and Play buttons `title2`, the waiting pill `title3`, the count panel's lines `body`, Skip and callouts `headline`, the partner's name `subheadline`, the crib's caption 15pt (up to 19pt, with a third line then), the count 22pt.

### A16. Flying-card geometry (replaces §5.3 frame registry details)
- The root ZStack gets `.coordinateSpace(.named("cribTable"))`. Every frame is captured in that space, and the flying overlay is positioned in it. Never use `.global`.
- `FlyingCard` gains `fromRotation: Angle` and `fromScale: CGFloat`.
- The player hand reports each card's **visual** centre (layout frame + fan x/y offset + raise) and its fan angle, keyed by `card.id`.
- Opponent fans report per-slot frames, like `GinOpponentHandView.slotFrames`. A flight launches from the slot being hidden: the last slot.
- The source-hidden flag is set in the same transaction that inserts the flying card.
- **`pileNext` is the place the flying card will have once it is one of the pile's**, not the end of the row as it lies: the row is laid out for its number of cards (A15). The ones already there move over **while the card is in the air**, in the same motion (`cardsComing`), so it lands beside the last one with every rank already showing, and nothing moves once it is down. Moving them at the landing made the card look as if it fell on the last one and pushed the pile apart.
- **Every flight ends exactly on its place, and at rest, before its step lands.** A card for the count or the crib flies as the other games' discards do (`CardFlight.toDiscard`): 3% past its place and back, over the moment it is there again. Its step waits for the animation's own end (`untilOver`), never for a time of the same length: an animation starts late when there is a lot to draw, and a card swapped for the real one before it is back jumps the rest of the way. The slap is the step's landing, so it comes with the card still. The starter only turns over where it lies and goes past nothing. The flying card's shadow comes down to the lying card's on the way. A card for the crib flies to the layer it will be (`cribLayer`), on top of the ones already there.
- An outer seat of a group hangs lower than its partner's by one offset on the whole seat, outside its accessibility element: the fan, its glow, the crib's mark and the outline VoiceOver draws all move by it, and the anchors its views report are of where they are drawn.
- **No flight ends in a hand or a fan.** Cards only leave them (to the pile, to the crib); the starter turns over on the deck. The pile's cards, the crib's backs and the starter are created under the landing card with `.transition(.identity)` and no entrance. So every card that appears in a fan was either dealt there or is one of the count's cards coming back to its seat's fan, spent, as the pile fades at `.countReset`, and `CribbageDealEntrance` keeps its default (`isDealing: true`) in the player's hand, the face-down fans and the show panel.
- **Deal key.** Both fans (`CribbagePlayerHandView`, `CribbageFaceDownFan`) are built under `.id(dealKey)` (`CribbageManager.dealKey`, the hand number on screen). The cards a seat played lie in its fan until `.newDeal` lands, and a card's id is its suit and rank, so the next hand can hold one of them again: going by the id alone that card kept its view, did not grow in with the rest, and in an opponent's fan turned face down where it lay, which showed the table that the seat had been dealt it.

### A17. Interaction model (replaces §5.7 tap rules and §5.2.4 button)
- **Play is two-step.**
  - The first tap raises a playable card and makes the pile glow.
  - A second tap on the same card, or a tap on the pile, plays it.
  - Tapping another card moves the raise.
  - The raised card belongs to the manager (`raise(_:)`, `playRaisedCard()`, `raisedCardID`, `canPlayRaisedCard`), not the view: it is kept in the mid-turn stash, so it survives a collapse to the menu, and it comes down when its card lands or its flight is skipped.
  - A tap on an unplayable card gives the error haptic.
  - A card's tap area is the card as it is drawn: it is set before the fan turns, drops or raises the card. A spent card takes its own taps and does nothing with them.
  - Optional: a drag onto the pile also plays, matching Gin and Crazy 8s.
- **Crib confirm button** always shows its text label "Crib" next to the icon, at full opacity once `canConfirmCribDiscard` is true. Its word and its symbol are one font (rounded, semibold), so they have one size and stroke; the Play button's are the same. The crib stack itself is also tappable to confirm.
- **One place for what the viewer can do** (`actionRow`), a row above the icons, centred: Crib while discarding, Play while pegging, the waiting pill on somebody else's turn (A22), and who won for a watcher (A10). Only one is there at a time. It is empty while the table moves, and then holds what the viewer says (A21).
- **Skip:**
  - Skip-all is an explicit small "Skip" capsule shown only during `.animationPhase`, with an accessibility label and action. **No bare tap-on-felt skip.**
  - Where the row has no room for the word (a long translation, larger text), the capsule shows its symbol alone. The Crib and Play buttons likewise drop their symbol before their word shrinks.
  - While a show panel is visible it consumes taps (advance only), and carries a Skip of its own.
- **Tap targets are 44pt or more:** every button of the row and of the show panel answers beyond what is drawn (the padding is inside the button's label and taken back outside it, so nothing moves). The card size switch is the shared `CardSizeButton`.
- **Text size:** the table's text, the waiting pill and the win card over it stop growing at `accessibility1` (as Hearts' do), and the row's buttons stop at 46pt, so the row, the show panel and the callouts keep fitting the width. Labels in narrow places stop sooner: seat names at `xxxLarge`, the waiting pill at `xxLarge`, the crib's caption at 19pt.
- Voice Control and VoiceOver actions stay single-step: play or confirm directly.

### A18. VoiceOver (extends §5)
- **Announcements.**
  - Post one announcement per replayed or local event: an `AttributedString` with `accessibilitySpeechAnnouncementPriority = .low`, so they queue rather than cut each other off. Example: "Opponent played Seven of Hearts. Count 22. Fifteen for 2."
  - Each step is said once, as it lands (`didCommit`). Right before sending, the steps of the local turn that are still waiting to land are said in one announcement, a line each (MVC collapses the extension for assistive-tech users before they can animate). Steps of earlier decisions of the same turn have landed and been said by then (a decision needs an empty queue), so they are not repeated; and a step said at the send is not said again if the extension stays open and it lands after all (`spokenAtSend`).
  - When a turn is played back on a later open, its steps are said as they land. The viewer's own last turn is played back from the first step this device had not shown (A7): a step it showed before closing is neither shown nor said again, and one that was said at the send but never landed is said once more, as it lands (`spokenAtSend` is emptied when a bubble is opened). The sentences are relative to the viewer's seat ("You played…", "Your Hand: Total: 8", "Partner's Crib…"), whoever's turn is being shown.
  - The game's end is announced with who won (`winnerText(forTeam:)`, also the score board's value once the game is over), and "Your turn!" (with the discard hint, when it is a discard) when the turn comes to the local seat: after the last step lands, after Skip, and when the game view comes up with nothing left to show (`announceTurnOnOpening()`, called from the view's `.task`).
- **Labels:**
  - pile: "Count 22. Last card: …"
  - starter: "Starter: …"
  - crib: "Your crib, 4 cards"
  - each opponent: "Left opponent, 3 cards"
  - gauge: one element, as §5.4.
- **Hand card state:** `.accessibilityAddTraits(.isSelected)` for crib picks and the raised card. Unplayable cards get `accessibilityValue` "Can't play, the count would go over 31".
- **Show panels** under VoiceOver wait for an explicit "Next" button, take accessibility focus and are modal: the table under them can't be reached. A shared notice over a panel (a move that wasn't sent) takes it out of reach in turn. A panel that comes back after a close (A7) is not announced again; the focus on its title says whose hand it is.

### A19. Seat identity (replaces §5.4 lane labels, §5.6 titles, §5.2 crib labels)
- **Seat names relative to the viewer:**
  - 1v1: "You" / "Opponent".
  - 3 players: "Left" / "Right".
  - 4 players: "Left" / "Partner" (across) / "Right". Lanes: "Your Team" / "Opponents".
- **Localized strings are full literal keys,** never composed. Examples: "Left Opponent's Hand", "Right Opponent's Crib", "Partner's Hand", "Partner's Crib", "Your Hand", "Your Crib", "Opponent's Hand", "Opponent's Crib".
- **Non-colour marker:** each seat gets a distinct peg glyph (`circle.fill` / `square.fill` / `triangle.fill`), shown on its lane and show title, and beside its name where it has one.
- **Who has a name at the table** (`CribbageManager.isNamed`): in a group only the partner; an opponent's hand carries none, in 1v1 neither. Someone watching has no side, so every seat they see is named. VoiceOver still says every seat.
- **The dealer in a group** is marked under that seat's fan: a crib tray after the name where there is one, the tray and the word "Crib" where there is none. In 1v1 the crib's caption says it.
- **The seat to act in a group** has a white glow around its fan.
- **Lane colours** must stay distinguishable in grayscale against the felt.

### A20. Scoreboard gauge (replaces the §5.4 look)
- **Order:** the other sides on top, the viewer's own at the bottom, as they sit at the table. A watcher sees Team 2 over Team 1, as Team 1's seat 0 is on their side.
- **Track:** a solid bar that fills up to the score, marks at 30 and at the two skunk lines (61 and 91), and a chequered flag at 121. No ticks between them: they can't be read at this height.
- **Labels:** each lane's name and score stand before the track. The score uses `.monospacedDigit()`, a fixed size and a column wide enough for three digits, so the track never moves. The names' column is measured for the longest name, and all names have one size, up to 215pt with the score and (once there is one) the winner's crown, and up to 245pt rather than draw the names under four fifths of their size. A name shrinks for the score, never the other way round. Lane height comes from `@ScaledMetric`, capped at 32pt.
- **Pegs:** the front peg is the lane's glyph (A19) at the end of its bar. The points of the last score are the brighter end of the bar, so a gain of 1 or 2 stays visible.
- **Score change:** flash "+N" just left of the score, in the lane's own label column (where the winner's crown goes): never over the track, another lane or the board's edge. The column is measured with room for it, so it moves nothing.

### A21. Strings (replaces §5.2.4 hint, §5.5 and §5.7 win message)
- **Discard hint:** literal keys, picked by `team(ofSeat: dealer) == myTeam`, not `dealer == mySeat`:
  - "Choose 2 cards for your crib"
  - "Choose 2 cards for your opponent's crib"
  - "Choose 1 card for your crib"
  - "Choose 1 card for your partner's crib"
  - "Choose 1 card for the dealer's crib"
- **Callouts:** use one form each, with translator comments explaining the jargon: "Go", "Go for 1", "Last card for 1", "His heels for 2", "15 for 2", "31 for 2", "Pair for 2", "3 of a kind for 6", "4 of a kind for 12", "Run of %lld for %lld" (positional).
  - A callout for a card on the pile lies on the lower half of the pile's cards (`pileCalloutPoint`), under their ranks and the new count, which explain it. Over the count there is no room for it: it would cover the score board.
  - What a seat says ("Go", "Go for 1", "Last card for 1") is in a speech bubble that points at its hand (`say`), with a gold rim only when it scores. It hangs under a hand across the table, where the seat's label makes way for it. The viewer's own stands in the action row: right over the hand it would cover Skip.
  - A play that scores several items shows **one callout per item**, stacked. Never join fragments into one localized sentence.
- **Show breakdown lines:** "Fifteens: %lld", "Pairs: %lld", "Runs: %lld", "Flush: %lld", "Nobs: %lld", "Total: %lld", "No points". Each has a translator comment.
- **Win message:**
  - Reuse the existing key "You: %lld\nBest: %lld", with the viewer's team score and the best other team score.
  - Skunk goes on a separate smaller line: add `var detail: String? = nil` to `WinScreenView` (default nil, so other games are unchanged). Strings "Skunk!" (loser ≤90) and "Double skunk!" (loser ≤60), with comments.
  - Watchers get no win screen (A10).
- **Move summaries:** add `var lastMoveSummary: String?` on `CribbageManager`. MVC's `sendGameMove` uses it as `summaryText` for `.cribbage`, falling back to the caption. Literal keys: "Played %@ of %@", "Discarded to the crib", "Scored %lld in the show".

### A22. Waiting overlay (§5.2 overlays)
- **What:** `CribbageWaitingPill`, in the shape of the buttons it stands in for, saying who the table waits for (`CribbageManager.waitingNote`), and in the lobby how many have joined.
- **When:** in the lobby, and on anybody else's turn. The table is dimmed under it in the lobby and in 1v1. A group that has sat down is never dimmed for a turn: the seat waited for glows instead.
- **Where:** in the action row, where Crib and Play are (A17). It covers no cards.
- The shared `WaitingOverlayView` is not used here; its `var verticalOffset: CGFloat = -10` is for games that only shift it.

### A23. Tests the rules critic would have demanded (§9; the rules/engine review lens did not run)
T1 must add explicit scenario tests. Build each table with `newGame` and override its `var` fields.
- 2p: the opponent is go, the player plays two more cards, then the go point.
- 2p: last card for 1; a 31 on the last card gives no extra point.
- 2p: 31 made by a player whose left neighbour has no cards (the next leader skips them).
- 3p: two seats go, the third plays out, then who leads the next count.
- 3p: the extra crib card is dealt, and the crib holds 4 after 3 discards.
- 4p: partnership points go to team `seat % 2`; show order is left, partner, right, dealer, crib.
- Heels wins the game at the cut: phase `.gameOver`, no pegging.
- Pegging win mid-count stops immediately.
- The pone wins in the show before the dealer counts.
- The crib wins the game.
- Discard order and first actor are `n-1` for n = 2, 3, 4.
- Fuzz (at least 2000 games per n): card conservation, count ≤31, scores monotonic and ≤121, the actor always has a legal decision, determinism (same seed and decisions give equal steps), JSON round trip, and `replay` of every turn equals the table.
- Malformed tables (`tests/Payload.swift`): `CribbageTable.isWellFormed` passes every table the fuzz games send and refuses each doctored one. Besides sizes and ranges it holds that: a team has 121 exactly when it is the winner, and there is a winner exactly when the game is over; no more hands have been finished than points pegged; every card is in one place (a hand, a seat's played cards, the crib, or the cut, which the starter must equal); a seat that has discarded kept four cards and they are the ones it holds and has played; the crib's size follows from who has discarded; the count is the total of its cards, which were all played this hand, the newest by the last seat to play. It does not tie the cards to the seed's shuffle: a hand-made table that is consistent still loads.
- Table harness (`docs/testing/table-harness/run.sh cribbage`, `Logic/CribbageTableSim.swift`): the self-play taps through the functions the views call. One call in three it first makes the taps the game has to refuse (the pile with nothing playable raised, Crib before the pick is complete or out of turn, an unplayable or out-of-turn card raised or played, a crib pick by a seat that has discarded), and after a tap that was taken it taps again as a double tap would; anything taken is answered with a line starting `BUG: `, which fails the game. A seat that is waiting during the discard also makes and changes its crib pick (A13), silently, since the testers read any answer from a seat the game isn't waiting on as acting out of turn.

### A24. Transcript hand (§6.1)
- Show face-up cards, with played cards dimmed, low enough that the caption covers their feet. On the viewer's turn a hand of four turns over to spell it on its backs, "YOUR" and then "TURN" (`DeckInviteChant.yourTurn`), and back; any other hand stays face up.
- `CribbageTranscriptV2` must guard a nil viewer seat: game-over icon with no win recorded, and no hand.

### A25. Game Center
Out of scope. No new achievement, and no `GameCenterManager` changes.
