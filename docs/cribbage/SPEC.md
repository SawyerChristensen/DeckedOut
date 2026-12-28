# Cribbage for DeckedOut: Implementation Spec (v2 = v1 sections below + the binding Amendments at the end)

Repo: `/Users/sawyerchristensen/Documents/DeckedOut`. Extension sources: `DeckedOut MessagesExtension/` (EXT below).
Supporting maps (read the relevant ones before touching an area): `docs/cribbage/maps/{game-view-layer,crazy8s-animation-pipeline,transcripts,menu-integration,manager-contract,rules-and-scorer}.md`.

> **Where v1 and the Amendments disagree, the Amendments win.** The Amendments come from an adversarial design review; its raw findings are in `docs/cribbage/review-findings.md`.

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
3 (.custom("colored.rectangle.3.group"), "The Show", "Each hand scores with the starter: 2 for every 15 and every pair, plus points for runs, flushes, and a Jack matching the starter's suit. The dealer scores the crib last.")
4 (.system("crown.fill"), "How to Win", "Be the first to reach 121 points! With 4 players, partners sitting across from each other score together.")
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

### A11. Display-level result flags (§3.4, §5.7)
- Views use only `displayIsGameOver = phase == .gameEndPhase`, `displayPlayerHasWon = displayIsGameOver && mySeat != nil && displayTable.winningTeam == myTeam`, and `displayOpponentHasWon`.
- The authoritative `isGameOver` / `playerHasWon` (from `table`) exist only for MVC's send-time captions.
- **Views must never read `table`, `playerHand`, `isGameOver` or `playerHasWon`.**

### A12. Sending (§3.4)
- `sendGameState()` builds and encodes synchronously, then calls `Task { @MainActor [weak self] in self?.onTurnCompleted?(data, .cribbage) }`, as Crazy 8s does. This lets SwiftUI apply the enqueued steps before MVC's assistive-tech collapse.
- Before sending, post one VoiceOver announcement summarizing the local steps (A18).
- Record `lastMoveSummary` (A20) before sending.

### A13. Mid-turn stash (replaces §3.4 stash)
- Stash under `"midTurn_<session>"`: `struct CribbageMidTurnStash: Codable { turnNumber: Int; decisions: [CribbageDecision]; selectedForCrib: [Card]; seenStepCount: Int }`.
  - `seenStepCount` is how many steps of this turn's queue (the replay of the incoming turn plus the local steps) were already committed when stashed.
- On restore (my turn, matching `turnNumber`):
  1. Rebuild the full queue: incoming replay steps, then the steps from re-applying the stashed decisions.
  2. Set `displayTable` to the start and drop the first `seenStepCount` steps. Set `displayTable` to the `after` of the last dropped step.
  3. Filter `selectedForCrib` to cards still in hand.
- A stash whose `turnNumber` doesn't match is deleted.
- **Crib pre-selection:** seated players may toggle `selectedForCrib` while waiting in `.discarding` (not only in `.discardPhase`). It's saved in the stash, so their discard turn becomes a single confirm tap. Confirming still requires `.discardPhase`.
- Keep `selectedForCrib` intact until the local `.discarded` step commits. The view hides the flying cards' sources in the same transaction as the tap, so raised cards don't drop back into the fan first.

### A14. Sort preference (§3.4)
- `sortMode` is read from and written to `UserDefaults` key `"cribbageSortMode"`. `resetToInit` does **not** reset it.
- The sort button gets an `accessibilityValue` naming the current mode.

## UI

### A15. Height budget and sizes (replaces §5.2 and §5.7 sizing)
- The whole stack must fit the expanded extension on iPhone SE (3rd gen) and iPhone 13 mini, in 1v1 and in 4-player. Verify with simulator screenshots.
- Wrap the body in a GeometryReader and derive `tableScale = clamp(availableHeight / designHeight, 0.75, 1)`, where `designHeight` is the sum below at scale 1.
- Heights at scale 1:

  | Section | Height |
  |---|---|
  | Opponents, 1v1 | about 90pt (face-down fan at scale about 0.55) |
  | Opponents, group arc | about 120pt; `frameHeight` must include the rotated fans' extents, or use a smaller max angle than Gin (e.g. ±45°) |
  | Gauge | ≤44pt for 2 lanes, ≤60pt for 3 |
  | Table centre | about 95pt |
  | Utility row | about 44pt |
  | Hand | 130pt + 22pt raise reserved inside the frame (never `.offset` outside it) |

- Table centre layout: cards 80–90pt tall. The starter peeks from under the deck (like Golf's discard slot beside the deck). The pegging pile overlaps its cards at about 35% visible width. The crib stack is the same size as the deck.
- The discard hint goes inside the utility row with `lineLimit(1)` and `minimumScaleFactor(0.7)`.

### A16. Flying-card geometry (replaces §5.3 frame registry details)
- The root ZStack gets `.coordinateSpace(.named("cribTable"))`. Every frame is captured in that space, and the flying overlay is positioned in it. Never use `.global`.
- `FlyingCard` gains `fromRotation: Angle` and `fromScale: CGFloat`.
- The player hand reports each card's **visual** centre (layout frame + fan x/y offset + raise) and its fan angle, keyed by `card.id`.
- Opponent fans report per-slot frames, like `GinOpponentHandView.slotFrames`. A flight launches from the slot being hidden: the last slot.
- The source-hidden flag is set in the same transaction that inserts the flying card.
- **A card for the count or the crib flies as the other games' discards do** (`CardFlight.toDiscard`): 3% past its place and back, over the moment it is there again. Its step waits for the animation's own end (`untilOver`), never for a time of the same length: an animation starts late when there is a lot to draw, and a card swapped for the real one before it is back jumps the rest of the way. The slap is the step's landing, so it comes with the card still.

### A17. Interaction model (replaces §5.7 tap rules and §5.2.4 button)
- **Play is two-step.**
  - The first tap raises a playable card and makes the pile glow.
  - A second tap on the same card, or a tap on the pile, plays it.
  - Tapping another card moves the raise.
  - A tap on an unplayable card gives the error haptic.
  - Optional: a drag onto the pile also plays, matching Gin and Crazy 8s.
- **Crib confirm button** always shows its text label "Crib" next to the icon, at full opacity once `canConfirmCribDiscard` is true. The crib stack itself is also tappable to confirm.
- **Skip:**
  - Skip-all is an explicit small "Skip" capsule shown only during `.animationPhase`, with an accessibility label and action. **No bare tap-on-felt skip.**
  - While a show panel is visible it consumes taps (advance only), and the skip capsule stays available.
- Voice Control and VoiceOver actions stay single-step: play or confirm directly.

### A18. VoiceOver (extends §5)
- **Announcements.**
  - Post one announcement per replayed or local event: an `AttributedString` with `accessibilitySpeechAnnouncementPriority = .low`, so they queue rather than cut each other off. Example: "Opponent played Seven of Hearts. Count 22. Fifteen for 2."
  - Post one summary of the local turn right before sending (MVC collapses the extension for assistive-tech users).
- **Labels:**
  - pile: "Count 22. Last card: …"
  - starter: "Starter: …"
  - crib: "Your crib, 4 cards"
  - each opponent: "Left opponent, 3 cards"
  - gauge: one element, as §5.4.
- **Hand card state:** `.accessibilityAddTraits(.isSelected)` for crib picks and the raised card. Unplayable cards get `accessibilityValue` "Can't play, the count would go over 31".
- **Show panels** under VoiceOver wait for an explicit "Next" button and take accessibility focus.

### A19. Seat identity (replaces §5.4 lane labels, §5.6 titles, §5.2 crib labels)
- **Seat names relative to the viewer:**
  - 1v1: "You" / "Opponent".
  - 3 players: "Left" / "Right".
  - 4 players: "Left" / "Partner" (across) / "Right". Lanes: "Your Team" / "Opponents".
- **Localized strings are full literal keys,** never composed. Examples: "Left Opponent's Hand", "Right Opponent's Crib", "Partner's Hand", "Partner's Crib", "Your Hand", "Your Crib", "Opponent's Hand", "Opponent's Crib".
- **Non-colour marker:** each seat gets a distinct peg glyph (`circle.fill` / `square.fill` / `triangle.fill`), shown on its lane, fan marker and show title.
- **Lane colours** must stay distinguishable in grayscale against the felt.

### A20. Scoreboard gauge (replaces the §5.4 look)
- **Track:** tick marks every 5 points (no per-point dots), stronger ticks at 30/60/90, a finish line at 121, and faint skunk markers at 61 and 91.
- **Labels:** each lane's name and score sit in a pill above or beside the track, so they don't eat track width. The score uses `.monospacedDigit()`, `lineLimit(1)` and `minimumScaleFactor(0.7)`. Lane height comes from `@ScaledMetric`, capped.
- **Pegs:** the front peg is a solid glyph (A19). The back peg is a translucent gain bar from the back score to the front score, so a 1-2 point gain stays visible.
- **Score change:** flash "+N" beside the score.

### A21. Strings (replaces §5.2.4 hint, §5.5 and §5.7 win message)
- **Discard hint:** literal keys, picked by `team(ofSeat: dealer) == myTeam`, not `dealer == mySeat`:
  - "Choose 2 cards for your crib"
  - "Choose 2 cards for your opponent's crib"
  - "Choose 1 card for your crib"
  - "Choose 1 card for your partner's crib"
  - "Choose 1 card for the dealer's crib"
- **Callouts:** use one form each, with translator comments explaining the jargon: "Go", "Go for 1", "Last card for 1", "His heels for 2", "15 for 2", "31 for 2", "Pair for 2", "3 of a kind for 6", "4 of a kind for 12", "Run of %lld for %lld" (positional).
  - A play that scores several items shows **one callout per item**, stacked. Never join fragments into one localized sentence.
- **Show breakdown lines:** "Fifteens: %lld", "Pairs: %lld", "Runs: %lld", "Flush: %lld", "Nobs: %lld", "Total: %lld", "No points". Each has a translator comment.
- **Win message:**
  - Reuse the existing key "You: %lld\nBest: %lld", with the viewer's team score and the best other team score.
  - Skunk goes on a separate smaller line: add `var detail: String? = nil` to `WinScreenView` (default nil, so other games are unchanged). Strings "Skunk!" (loser ≤90) and "Double skunk!" (loser ≤60), with comments.
  - Watchers get no win screen (A10).
- **Move summaries:** add `var lastMoveSummary: String?` on `CribbageManager`. MVC's `sendGameMove` uses it as `summaryText` for `.cribbage`, falling back to the caption. Literal keys: "Played %@ of %@", "Discarded to the crib", "Scored %lld in the show".

### A22. Waiting overlay (§5.2 overlays)
- Add `var verticalOffset: CGFloat = -10` to `WaitingOverlayView`. Its current `.offset(y: -10)` becomes `.offset(y: verticalOffset)`, so other games are unchanged.
- Cribbage passes an offset that puts the pill over the hand area, so it doesn't cover the pegging pile and count.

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

### A24. Transcript hand (§6.1)
- Show face-up cards, with played cards dimmed, low enough that the caption covers their feet. On the viewer's turn a hand of four turns over to spell it on its backs, "YOUR" and then "TURN" (`DeckInviteChant.yourTurn`), and back; any other hand stays face up.
- **An opponent's face-up cards are drawn upside down** (`CardView.upsideDown`): the big suit top left, the rank bottom right with its suit over it. Each lies under the card to its left (`OpponentFanOrder`), so that corner is the part that shows. Painted fronts keep the usual order.
- `CribbageTranscriptV2` must guard a nil viewer seat: game-over icon with no win recorded, and no hand.

### A25. Game Center
Out of scope. No new achievement, and no `GameCenterManager` changes.
