# Spades for DeckedOut: Implementation Spec (v1)

Repo: `/Users/sawyerchristensen/Documents/DeckedOut`. Extension sources: `DeckedOut MessagesExtension/` (EXT below).
Supporting maps (general to any game, not Cribbage-specific; read the relevant one before touching an area):
`docs/cribbage/maps/{game-view-layer,crazy8s-animation-pipeline,transcripts,menu-integration,manager-contract}.md`.
There is no `docs/spades/maps/` — reuse the Cribbage maps. `docs/cribbage/maps/rules-and-scorer.md` is Cribbage-only; ignore it.

This is a v1 spec written in one pass, not an adversarial-reviewed spec like Cribbage's (which grew Amendments A1-A25 after a review round). §0 states every rule decision explicitly so implementers never have to guess. If a later task finds a bug or bad call here, fix this file directly rather than bolting on an amendments section — there's no existing review process this needs to slot into.

## 0. Scope and decisions

- **iMessage-only, human vs human.** There is no AI opponent anywhere in this app and none should be built.
- **Exactly 4 players, fixed partnerships.** Seats 0+2 vs 1+3, sitting opposite each other. Unlike Cribbage, Spades has no 2-player or 3-player variant — the ROADMAP line is literally "Spades (4 players)". Don't build a variable-seat-count table.
- **No V1 (1v1) payload at all.** Spades cannot be played by 2 people. The manager is **V2-only**: `createNewGameState` always builds a 4-seat lobby (seat 0 = creator, seats 1-3 = `unclaimedSeat`), **regardless of how many participants are currently in the conversation** — even a 1v1 chat can start a Spades lobby that fills later as people join, exactly like Golf/Gin/Crazy 8s/Cribbage already let a lobby fill after the invite is sent. `is1v1` is always `false` (matches Crazy 8s's default, see `manager-contract.md` §2). There is no `SpadesGameState` (V1) struct, no sender/receiver anything, and no `decideTranscriptView` branch that tries a non-V2 decode.
  - This means the menu does **not** need a "requires a group chat" gate — the existing lobby/join/spectate machinery (see `manager-contract.md` §1.9-10) already handles "not enough people yet." A 5th+ group member who never gets a seat spectates, same as Cribbage's 4-player cap.
- **Rules: standard 4-player "American" partnership Spades**, spelled out precisely below because "standard" has real house-rule variance. This is the one true ruleset for DeckedOut; don't consult outside sources for a different variant.
  - Deck: standard 52, no jokers. 13 cards to each of the 4 seats.
  - **Bidding**, once per hand, in turn starting left of the dealer: each player bids the number of tricks (1-13) they think their side will take, or **Nil** (declares they'll take zero tricks; scored individually, see below). No blind nil in v1 (see Notes for a possible later QOL addition — it needs no engine changes, just a bid-before-seeing-hand UI variant).
  - **Team bid** = sum of the two partners' numeric bids. A partner who bid Nil contributes **0** to the team bid target (their nil is scored separately and doesn't inflate or shrink the team's numeric target).
  - **Play**: left of dealer leads the first trick. Must follow the led suit if able; if void in the led suit, may play anything, including a spade. **Spades can't be led** until "broken" (a spade has been played to an earlier trick, in a follow or a void-suit discard) — **except** a player whose entire remaining hand is spades may lead one. Highest card of the led suit wins the trick unless a spade was played to it, in which case the highest spade wins. The trick winner leads the next trick.
  - **Scoring, per hand, per team**, in this order:
    1. `teamTricks` = sum of both partners' tricks actually taken this hand (a nil bidder's tricks, if any, are included here).
    2. If `teamTricks >= teamBid` (contract made): score `+10 * teamBid`, then `bags = teamTricks - teamBid` added to the running per-team bag counter, and `+1` point per bag this hand.
    3. If `teamTricks < teamBid` (contract broken, "set" / "bagged out" the other way): score `-10 * teamBid`. No bag points either way; the running bag counter does **not** change on a set hand.
       - Special case `teamBid == 0` (both partners bid Nil): the team's numeric contract is vacuously "made" at 0 tricks for scoring purposes (there's nothing to set); every trick either partner takes becomes a bag (`teamTricks - 0`). This still only applies the `+10*0 = 0` base plus bag points — it never counts as "broken."
    4. **Nil**, independently of the team-bid math above, resolved per nil-bidding player: if that player took exactly 0 tricks, `+100` to their team; if they took 1 or more, `-100` to their team. Both partners can bid Nil independently in the same hand; apply this step once per nil bidder (so a hand can score up to ±200 from nil alone, on top of the team-bid score).
    5. **Sandbag penalty.** After adding this hand's bags to a team's running bag counter, if the counter is `>= 10`: subtract `100` points and subtract `10` from the counter (i.e. `bags -= 10`, not reset to 0 — if a single hand somehow pushes bags to 13+, still only subtract 10 and let the remainder carry, mirroring how the real penalty works when it isn't checked every single hand).
  - **Winning score**: first team to reach `500` wins, checked **after** a full hand's scoring resolves (mid-hand tricks never end the game). If both teams cross 500 in the same hand (possible: one team's bag points or nil bonus lands after the other team's contract score in the same evaluation), the **higher score wins**; if exactly tied, play one more hand (no engine-level "sudden death" flag needed — `winningTeam` simply stays `nil` and dealing continues).
  - There's no rule against a team going *below* zero mid-game and no "losing score" cutoff in v1; games only end by reaching 500.
- **`CribbageScorer`-style dedicated, separately-verified scorer module is not needed.** Trick-winner determination and hand scoring are simple enough (few lines each, no combinatorics) to live directly in the engine and be covered by the same engine harness, unlike Cribbage's 15s/pairs/runs/flush combinatorics. Don't build a `SpadesScorer.swift`.
- **New Swift files under EXT are picked up automatically** (synchronized folder). Don't edit `project.pbxproj`.
- **Match the house style.** `motionSpeed`, accessibility label/input-label patterns, `comment:` on every string, `withAnimation(...).speed(motionSpeed)` idioms — see `maps/game-view-layer.md`.
- **No Game Center work in this spec's scope**, same reasoning as Cribbage (`docs/cribbage/README.md`'s "Known risks" and the `game-center-imessage-extension-unsupported` project memory): it's proven impossible inside the extension. Wins go through `WinTracker` only; wire the `GameCenterManager.Achievement` case and `reportWin` call for consistency (per `menu-integration.md` §16-18) but expect it to queue and never send until Apple ships support.

## 1. Architecture in one paragraph

Same shape as Cribbage (`docs/cribbage/SPEC.md` §1), reused here rather than re-derived: a **pure, deterministic, seat-indexed engine** (`SpadesTable`) holds the whole game. Players decide only two things — `.bid(SpadesBid)` and `.play(Card)` — and everything else (trick resolution, scoring, dealing the next hand) resolves automatically inside `apply(_:by:)`, which returns an ordered `[SpadesStep]`. Shuffles are seeded (seed + hand number) so any device can re-simulate a hand exactly. A **turn** is the run of decisions one seat makes until the turn passes to a different seat or the game ends; only then is a message sent, carrying `table`, `turnStartTable`, and `turnDecisions`. Receivers replay from `turnStartTable` through `turnDecisions` and animate on a match, or snap to `table` with no animation otherwise (the Crazy 8s safety valve). The manager exposes `table` (authoritative) and `displayTable` (walks forward as the view animates each step).

## 2. Engine: `EXT/Games/Spades/Logic/SpadesEngine.swift`

**Constraints.** `import Foundation` only. No SwiftUI/UIKit/SoundManager/CurrentTheme. Must compile standalone with `swiftc CardDef.swift SpadesEngine.swift main.swift` for the test harness. No `Date`, no system randomness inside `apply`.

**Card ranking note:** `Rank`'s `rawValue` treats Ace as *low* (`CardDef.swift`: `ace, two, three, ... king`, ace = 0), which is correct for Cribbage but wrong for Spades. Define a private `spadesStrength(_ rank: Rank) -> Int` = `rank == .ace ? 14 : rank.rawValue + 1` (two→2, three→3, ..., king→13, ace→14) and use it for every trick-winner comparison. Never compare `Rank.rawValue` directly for trick strength.

### 2.1 Types

```swift
enum SpadesBid: Codable, Equatable {
    case nilBid              // "going nil": bids to take exactly 0 tricks
    case tricks(Int)         // 1...13
}

enum SpadesDecision: Codable, Equatable {
    case bid(SpadesBid)
    case play(Card)
}

enum SpadesRuleError: Error, Equatable {
    case wrongPhase, notYourTurn, illegalBid, illegalPlay
}

enum SpadesEvent: Equatable {
    case bid(seat: Int, bid: SpadesBid)
    case played(seat: Int, card: Card)
    case trickWon(seat: Int, cards: [Card?])        // 4 cards in seat order (index = seat); the trick just completed
    case handScored(teamResults: [SpadesHandResult]) // index 0 = team 0 (seats 0+2), index 1 = team 1 (seats 1+3)
    case newDeal(dealer: Int)
    case gameWon(team: Int)
}

struct SpadesHandResult: Equatable {
    let teamBid: Int
    let teamTricks: Int
    let contractPoints: Int   // +10*bid, -10*bid, or 0 for a 0-bid team
    let bagPoints: Int        // 0 unless the contract was made with overtricks
    let nilPoints: Int        // sum of any nil bonuses/penalties this team earned this hand (can be 0, ±100, or ±200)
    let bagsAfter: Int        // this team's running bag counter after this hand (post sandbag-penalty deduction)
}

struct SpadesStep: Equatable {
    let event: SpadesEvent
    let after: SpadesTable
}
```

### 2.2 `SpadesTable`

```swift
struct SpadesTable: Codable, Equatable {
    enum Phase: String, Codable { case bidding, playing, gameOver }
    static let winningScore = 500

    let seed: UInt64
    var handNumber: Int
    var dealer: Int
    var phase: Phase
    var hands: [[Card]]          // 4 seats, 13 cards at deal, shrinking during play
    var bids: [SpadesBid?]       // 4 seats; nil until that seat bids this hand
    var tricksWon: [Int]         // 4 seats; tricks won so far this hand
    var currentTrick: [Card?]    // 4 seats; nil until that seat plays to the current trick
    var trickLeader: Int         // seat that led the current (or most recently completed) trick
    var spadesBroken: Bool
    var scores: [Int]            // per TEAM (index 0 = seats 0+2, index 1 = seats 1+3)
    var bags: [Int]              // per TEAM, cumulative across hands
    var winningTeam: Int?
}
```

**Derived members** (computed, not encoded):
- `team(ofSeat:)`: `seat % 2`.
- `biddingOrder: [Int]`: `(0..<4).map { (dealer + 1 + $0) % 4 }` — left of dealer first, dealer last.
- `actor: Int?`:
  - `.bidding`: first seat in `biddingOrder` whose `bids[seat] == nil`.
  - `.playing`: first seat in `(0..<4).map { (trickLeader + $0) % 4 }` whose `currentTrick[seat] == nil` — i.e. the next seat around from the leader that hasn't played to this trick yet.
  - `.gameOver`: `nil`.
- `ledSuit: Suit?`: the suit of `currentTrick[trickLeader]`, if that seat has played.
- `legalPlays(forSeat:) -> [Card]`:
  - If `ledSuit == nil` (this seat is leading): every card in hand **except** spades, **unless** `spadesBroken` or the hand is entirely spades — in which case every card is legal.
  - Else: cards in `hands[seat]` matching `ledSuit`, if any exist; otherwise every card in `hands[seat]`.
- `canBid(_ seat:)`: `phase == .bidding && actor == seat`.

**Construction.** `static func newGame(seed: UInt64) -> SpadesTable`
- `dealer = 0` for the first hand (no rule reason it matters who deals first; keep it deterministic and simple).
- Deals hand 0, `phase = .bidding`, `scores = [0, 0]`, `bags = [0, 0]`, `spadesBroken = false`, `trickLeader = (dealer + 1) % 4` (left of dealer, matching who bids and leads first — see §0).

**Shuffle.** `static func shuffledDeck(seed: UInt64, hand: Int) -> [Card]` — copy Cribbage's exact approach (`docs/cribbage/SPEC.md` §2.2): canonical 52-card order, a private SplitMix64 seeded by `seed &+ UInt64(hand) &* 0x9E3779B97F4A7C15`, our own Fisher-Yates (never `Array.shuffle(using:)`).

**Deal** (private). Start from `shuffledDeck`, deal one card at a time starting left of the dealer, 13 rounds, each via `removeLast`. Reset `bids` to `[nil, nil, nil, nil]`, `tricksWon` to `[0,0,0,0]`, `currentTrick` to `[nil,nil,nil,nil]`, `spadesBroken = false`, `phase = .bidding`. Does **not** reset `scores` or `bags` (those persist across hands).

### 2.3 `mutating func apply(_ decision: SpadesDecision, by seat: Int) throws -> [SpadesStep]`

Validate fully before mutating; on error the table is unchanged. Every emitted step snapshots `self` after the event's mutation.

**Bid.**
1. Checks: `phase == .bidding` (`wrongPhase`), `actor == seat` (`notYourTurn`), bid is `.nilBid` or `.tricks(1...13)` (`illegalBid`).
2. `bids[seat] = bid`. Emit `.bid(seat:bid:)`.
3. If `actor` is still non-nil, return (another seat still has to bid).
4. Otherwise: `phase = .playing`. No event (the next `.played` step's `after` already reflects `.playing`).

**Play.**
1. Checks: `phase == .playing` (`wrongPhase`), `actor == seat` (`notYourTurn`), card is in `hands[seat]` and in `legalPlays(forSeat: seat)` (`illegalPlay`).
2. Remove the card from `hands[seat]`. Set `currentTrick[seat] = card`. If `card.suit == .spades`, `spadesBroken = true`. Emit `.played(seat:card:)`.
3. If any `currentTrick[s] == nil`, return (trick isn't complete).
4. **Resolve the trick:**
   - `winner` = the seat whose card has the highest `spadesStrength` among cards of `ledSuit`, unless any spade was played, in which case the seat with the highest-`spadesStrength` spade wins.
   - `tricksWon[winner] += 1`; `trickLeader = winner`; emit `.trickWon(seat: winner, cards: currentTrick)`; then `currentTrick = [nil,nil,nil,nil]`.
5. If every `hands[s]` is now empty (13 tricks played), score the hand (below) and return; the caller doesn't call `advance()` again this turn.
6. Otherwise return (the next actor is derived from the new `trickLeader`, no extra event needed).

**Hand scoring** (private, called at the end of step 5 above).
```
for team in 0, 1:
    partners = seats where team(ofSeat:) == team               // e.g. [0, 2]
    teamBid = partners.map { bids[$0] }.reduce(0) { sum, b in
        if case .tricks(let n) = b { sum + n } else { sum }     // nilBid contributes 0
    }
    teamTricks = partners.map { tricksWon[$0] }.reduce(0, +)
    if teamTricks >= teamBid:
        contractPoints = 10 * teamBid
        newBags = teamTricks - teamBid
    else:
        contractPoints = -10 * teamBid
        newBags = 0
    nilPoints = sum over partners where bids[p] == .nilBid of (tricksWon[p] == 0 ? 100 : -100)
    bags[team] += newBags
    bagPoints = newBags
    if bags[team] >= 10:
        contractPoints_or_separate -100          // see below
        bags[team] -= 10
    scores[team] += contractPoints + bagPoints + nilPoints (+ the -100 sandbag penalty if it fired)
    record SpadesHandResult(teamBid, teamTricks, contractPoints, bagPoints, nilPoints, bags[team])
emit .handScored(teamResults: [result0, result1])
if scores[0] >= 500 || scores[1] >= 500:
    winningTeam = scores[0] == scores[1] ? nil : (scores[0] > scores[1] ? 0 : 1)
    if winningTeam != nil:
        phase = .gameOver
        emit .gameWon(team: winningTeam!)
        return
dealer = (dealer + 1) % 4
handNumber += 1
deal()
trickLeader = (dealer + 1) % 4
emit .newDeal(dealer: dealer)
```
Compute both teams' results **before** mutating `scores`/`bags` so team 1's sandbag check never depends on team 0's hand-in-progress state (they're independent; this is just an ordering discipline, not a correctness requirement, since the two teams' bags/scores arrays are already independent).

**Replay helper.** `static func replay(from start: SpadesTable, decisions: [SpadesDecision], by seat: Int, expecting end: SpadesTable) -> [SpadesStep]?` — copy Cribbage's exact shape (§2.3): applies each decision to a copy, returns nil on any thrown error or a final mismatch.

### 2.4 Invariants (enforced by the test harness)
- **Card conservation.** `Σ hands[s].count + Σ currentTrick non-nil count == (cards not yet dealt into a completed trick this hand)`; every card dealt this hand appears in exactly one of `hands`, `currentTrick`, or a `.trickWon` event already emitted this hand, never more than once.
- `tricksWon` sums to the number of tricks completed so far this hand; never exceeds 13 combined.
- Bids: exactly one bid per seat per hand, each `.nilBid` or `1...13`.
- `spadesBroken` only ever goes `false → true`, never back.
- Scores can go negative (no floor) but the game only ends when a team's score is `>= 500` after a hand fully resolves — never mid-hand.
- **Whenever `actor != nil`, that actor has at least one legal decision** (`legalPlays` is never empty when it's a seat's turn to play — true by construction: a seat with cards remaining always has *something* legal, since "any card" is always legal when void in the led suit or leading with spades broken).
- **Determinism.** Same seed + same decisions → same tables and steps. `JSONEncoder` round-trips `SpadesTable` exactly (`==`).
- **Termination.** Random legal bidding/play always ends (each hand is exactly 13 tricks; the game ends once some team crosses 500). Expect roughly 8-20 hands to 500; allow at most 60 in the fuzz harness.
- The `after` of the last returned step `==` `self` after `apply`, when steps is non-empty.

## 3. Payloads and turn model: `EXT/Games/Spades/Logic/SpadesGameManager.swift`

### 3.1 V2 state (the only state type — see §0)

```swift
// V2: seat-based groupchat snapshot. Spades has no 1v1 mode, so there is no V1 struct.
struct SpadesV2GameState: Codable, V2GameState {
    static let currentSchemaVersion = 1
    let schemaVersion: Int                 // tolerant decode defaults to 1; a newer payload sets the manager's requiresUpdate
    let sessionID: UUID
    let turnNumber: Int
    let seats: [UUID]                      // always 4 slots; unfilled ones are SpadesManager.unclaimedSeat
    let seatCardBacks: [String]?           // parallel to seats
    let table: SpadesTable
    let turnStartTable: SpadesTable?
    let turnDecisions: [SpadesDecision]
    let lastActorSeat: Int?                // seat that made turnDecisions; nil for invite/join messages
    var deck: [Card] { [] }                // BasicGameState requires this; Spades has no visible undealt stock to show
    var discardPile: [Card] { [] }         // keeps MVC's generic summary-caption fallback path (menu-integration.md §4.5)
    var hands: [[Card]] { table.hands }
    var currentSeatIndex: Int { table.actor ?? 0 }
}
```

### 3.2 Manager: `class SpadesManager: ObservableObject, GameEngine, GroupChatCapable`

Shell, same as Cribbage/Golf (`manager-contract.md` §1.2):
- `static let shared`, `static let unclaimedSeat = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!`, `private init() {}`.
- `@Published var extensionWidth: CGFloat = 375`.
- `var onTurnCompleted`, `var onJoinCompleted`.
- `var hasPerformedInitialLoad = false`, `let is1v1 = false` (always — see §0; still a `var` if the protocol requires mutability, but never actually flips).

Stored state:
- `@Published var sessionID: UUID?`, `@Published var turnNumber = 0`.
- `var seats: [UUID] = []`, `@Published var mySeat: Int? = 0` (nil when spectating).
- `var localParticipantID: UUID?`.
- `@Published var seatCardBacks: [String] = []`.
- Join state, identical shape to Cribbage §3.4: `isJoiningPhase`, `isSettlingAfterJoin`, `joinWasOverwritten`, `pendingJoinState: SpadesV2GameState?`.
- `@Published private(set) var table: SpadesTable` — placeholder `SpadesTable.newGame(seed: 0)`.
- `@Published private(set) var displayTable: SpadesTable`.
- `@Published private(set) var pendingSteps: [PendingStep] = []` where `struct PendingStep: Identifiable, Equatable { let id: Int; let step: SpadesStep }` — copy Cribbage Amendment A6's identity-tagged queue (`docs/cribbage/SPEC.md` §"A6. Step queue identity") rather than a bare array; it's the correct pattern, not an optional nicety.
- `@Published var stepsGeneration: Int = 0`, bumped on every append/replace/skip/`resetToInit`, same reasoning as A6.
- `private var turnStartTable: SpadesTable?`, `private var turnDecisions: [SpadesDecision] = []`.
- `@Published var pendingBid: SpadesBid? = nil` — the bid the local player is currently dialing in on the bid sheet, before confirming (local UI state, not sent until confirmed).

Derived, read by views:
- `enum TurnPhase { case animationPhase, biddingPhase, playPhase, idlePhase, gameEndPhase }`, priority order matching Cribbage §3.4.
- `var viewerSeat: Int { mySeat ?? 0 }`.
- `var myTeam: Int { viewerSeat % 2 }`.
- `var partnerSeat: Int { (viewerSeat + 2) % 4 }`.
- `var leftOpponentSeat / rightOpponentSeat: Int { (viewerSeat + 1) % 4 }` / `{ (viewerSeat + 3) % 4 }`.
- `var displayedPlayerHand: [Card]`: `displayTable.hands[viewerSeat]`, sorted (fixed suit-then-rank sort; Spades hands are always shown sorted, unlike Cribbage/Gin which offer a sort-mode toggle — there's no "dealt order" reason to want in Spades since you never reorder mid-trick).
- `var playableCardIDs: Set<Int>`: `displayTable.legalPlays(forSeat: viewerSeat)` mapped to ids, when `phase == .playPhase`, else empty.
- `var canBid(_ bid: SpadesBid) -> Bool`: `phase == .biddingPhase`.
- GameEngine requirements: `playerHand`, `discardPile { [] }`, `isGameOver { table.phase == .gameOver }` (authoritative), `playerHasWon { table.winningTeam == myTeam && mySeat != nil }`, `opponentHasWon { isGameOver && !playerHasWon }`.
- `var needsToJoin: Bool`: same as Golf/Cribbage.

Actions, called by views:
- `selectPendingBid(_ bid: SpadesBid)`: guard `phase == .biddingPhase`; `pendingBid = bid`; haptic `playCardReorder()`.
- `confirmBid()`: guard `pendingBid != nil`; `perform(.bid(pendingBid!))`; `pendingBid = nil`.
- `play(_ card: Card)`: guard `phase == .playPhase && playableCardIDs.contains(card.id)`, else `HapticManager.instance.playErrorFeedback()`; `perform(.play(card))`.
- `commitStep(id:)` / `skipPendingSteps()`: copy Cribbage Amendment A6 verbatim (`docs/cribbage/SPEC.md`, the "A6. Step queue identity" section) — same guard-by-id, same generation bump, same "no removeFirst() unguarded" rule.

Private:
- `perform(_ decision:)`: same shape as Cribbage §3.4's `perform` — stash `turnStartTable` on first decision this turn, apply to a copy, commit on success (else error haptic), append steps, then `if next.actor != mySeat { sendGameState() } else { stashMidTurn() }`.
- `revealGameEnd()`: `SoundManager.instance.playGameEnd(didWin: playerHasWon)`; if `playerHasWon`, `WinTracker.shared.recordWinOnce(for: "Spades", sessionID:)`.
- `sendGameState()`: build `SpadesV2GameState` (pad `seatCardBacks`, set `outgoingBacks[mySeat] = CurrentTheme.shared.selectedName`, `lastActorSeat: mySeat`), encode, then `turnNumber += 1`, clear `turnStartTable`/`turnDecisions`/stash, `seatCardBacks = outgoingBacks`, `onTurnCompleted?(data, .spades)`.
- Mid-turn stash: `private struct SpadesMidTurnStash: Codable { let turnNumber: Int; let decisions: [SpadesDecision] }` under `"midTurn_\(sessionID)"` — same restore-only-on-your-turn-with-matching-turnNumber rule as Cribbage/Gin (`manager-contract.md` §1.13).

### 3.3 Message flow and turn batching

- **Bidding order is left of dealer, same as who leads the first trick** (§0/§2.2), so the first bidder's turn continues straight into leading the first trick once all 4 have bid — no, wait: all 4 seats bid before anyone plays, and bids come from 4 *different* seats in order, so bidding **cannot** be batched into one seat's turn the way Cribbage batches "last discarder cuts and leads." Each bid is its own message. This is inherent to Spades (everyone must see the others' bids before playing), not a batching miss — **don't try to compress the 4 bids into fewer messages.**
- **Within the play phase, one seat's turn is exactly the sequence of tricks where they're the only actor until the turn passes**, i.e. almost always exactly one card per message, **except**: when a seat's card wins a trick and they also lead (and if applicable win again immediately with a void-suit forced play — not possible in Spades since winning always requires actually playing a card each time), turn passing is 1:1 with tricks played by that seat consecutively. In practice: a seat's "turn" in the play phase is normally a single `.play` decision, because trick resolution always hands the next play to the *winner*, who is by definition a different seat than whoever just committed the losing plays — except when the same seat wins two tricks in a row (they lead trick N+1 right after winning trick N with no one else acting in between only if all other 3 seats already played *within* trick N... no: a trick always involves all 4 seats playing once, so the winner of trick N necessarily just played themselves, and they immediately lead trick N+1 with no other seat's action in between). **So: whenever a seat wins a trick, their turn continues into leading the next trick, batching into the same outgoing message.** Turn ends only when a seat plays a card that does *not* win the trick, or that completes a hand ending in a deal transition they don't get to act on. This mirrors Cribbage's "the last discarder keeps acting" rule (§0/§3.3 there) — implement it as: after each successful `.play`, check `next.actor == mySeat` in `perform()`'s existing send-vs-stash branch; no special-casing needed beyond what §3.2's `perform` already does, since `actor` naturally reflects "the trick winner leads next."
- **Message volume estimate:** a full hand is 4 bids + up to 13 tricks' worth of plays, batched down to roughly 4 + (a mix of single-card and multi-card turns, since each trick's winner keeps their own turn going) — expect on the order of 10-16 messages per hand, and a game to 500 runs roughly 8-20 hands. This is comparable to or lighter than Cribbage's 70-90 messages per full game; call this out as a non-issue, not a risk to flag.

### 3.4 Loading
- **Decode:** always try `SpadesV2GameState` (never a non-V2 fallback — there is no other shape). `else { print(...) }`.
- **Load guard, `isConcurrentWinner`, join-overwritten / lobby-open / spectator paths:** copy Cribbage §3.5 / `manager-contract.md` §1.5-1.10 verbatim, substituting `Spades`/`spades_joined_` for `Cribbage`/`cribbage_joined_`.
- **Replay whenever `state.lastActorSeat != mySeat`**, same as Cribbage.
- **Game already over:** `revealGameEnd()` fires from `commitStep` after a replay, or immediately at load end if there are no steps, guarded by `private var hasRevealedGameEnd`.
- **`resetToInit()`** resets every stored property listed in §3.2 (board, win/turn state, seats, join flags, card backs) — same checklist shape as `manager-contract.md` §1.18. `is1v1` never needs resetting since it's always `false`.

### 3.5 Creation and join
- **`createNewGameState(seats:)`:** always builds V2 (§0) — `seed = UInt64.random(in: 0..<(1 << 53))`, `seatList = [seats[0]] + [unclaimedSeat, unclaimedSeat, unclaimedSeat]` (cap at 4 regardless of how many `seats` were passed in; extra participants beyond the first are ignored here and pick up a seat later via join, same as everyone else), `backs[0]` mine, `lastActorSeat: nil`, `turnNumber: 0`.
- **`joinGame(shouldBroadcast:)` / `getJoinData`:** copy Cribbage §3.6 exactly, key `"spades_joined_"`.
- **A lobby only starts (leaves `.bidding` un-actionable... no** — actually bidding *can* start with an empty seat, which would be wrong.** Do not let bidding begin until all 4 seats are filled.** Add this as an explicit engine-adjacent rule: the manager must not allow `perform(.bid(...))` (or expose the bid sheet) while any `seats[i] == SpadesManager.unclaimedSeat`. This isn't an engine invariant (the engine doesn't know about seat *identity*, only seat *index*) — it's a manager-level gate, e.g. `var lobbyIsFull: Bool { !seats.contains(SpadesManager.unclaimedSeat) }`, and `TurnPhase` should report `.idlePhase` (with a distinct "waiting for players" sub-state the view can show, e.g. `var waitingForPlayers: Bool { !lobbyIsFull }`) instead of `.biddingPhase` until it's full, even if `mySeat == 0` and the raw `table.actor == 0`.

## 4. MessagesViewController and other integration edits

Follow `docs/cribbage/maps/menu-integration.md` as the general checklist (it documents every site by name/line and is not Cribbage-specific in structure, only in the substituted strings). Spades-specific values:

1. `enum GameType`: add `case spades`, after `cribbage` and before `unknown`. Raw value `"spades"` is permanent once shipped.
2. `decideTranscriptView`: add `case .spades:` — **V2-only**, no legacy/V1 branch at all (unlike every other game). Try `SpadesV2GameState`; if `seats.contains(SpadesManager.unclaimedSeat)` show `SpadesTranscriptInvite`, else `SpadesTranscriptV2`. Else the generic error text.
3. `presentGameView`: `SpadesManager` / `SpadesRootView(game:)` branch.
4. `createGame`: `case .spades`, `activeGameEngine = SpadesManager.shared`, image `"SpadesDefault"`, caption `NSLocalizedString("Let's Play Spades!", comment: "Spades invite caption/summary")`. **No `!viewModel.is1v1` gate needed** — see §0/§3.5, Spades always creates a V2 lobby even from a 1v1 chat.
5. `sendGameMove`: win switch `"I won in Spades!"` / `"You won in Spades!"` (comment `"Spades template win caption/summary"`); turn switch image `"SpadesDefault"`, `"Your turn in Spades!"` (comment `"Spades template message caption"`). `discardPile` stays `[]` so the generic caption fallback applies (no per-trick summary text needed).
6. `sendJoinMessage`: `case .spades`, `"SpadesDefault"`, `NSLocalizedString("Joined Spades!", comment: "Spades join caption/summary")`.
7. `loadGameStateToMemory`: `case .spades: self.activeGameEngine = SpadesManager.shared`.
8. `WinTracker.totalWins`: add `"Spades"`.
9. `GameCenterManager.Achievement`: add `case firstWinSpades = "deckedout.first_win.spades"`. `syncAchievementsWithWinCounts()`: add the Spades sum, per `menu-integration.md` §18. (See §0: this can't actually report from the extension; wire it anyway for consistency, same as Cribbage.)
10. `RulesView`: title `"Spades Rules"`, pages per §7.2 below.
11. `MainMenuView`: `availableGames` entry `MenuGame(type: .spades, title: "Spades")`, submenu switch case, `titleTextName` → `"spadesTitleText"`, `artName` → `"spadesArt"`, the submenu itself (§7.1), the send-reminder gate and any other Crazy-8s-style `.spades` gates.
12. `DeckInviteChant`: `.spades` case and per-locale words (§6.2).
13. **No** other GameCenterManager/`.gamekit`/`metadata.json` changes beyond the achievement case above (App Store Connect side is a HUMAN task, same pattern as Cribbage).

## 5. Game UI: `EXT/Games/Spades/UI/`

Portrait iPhone primary target (width 375-440); respect `extensionWidth` on iPad. Follow `maps/game-view-layer.md` idioms (`showButtonShapes`, `reduceMotion`, `motionSpeed`, `CurrentTheme.shared`, `@ScaledMetric`, the overlay order).

### 5.1 Files
- **`SpadesRootView.swift`:** join gate (including the §3.5 "waiting for players" sub-state — show a distinct lobby-waiting view, not just the generic `JoinGameView`, once seated but before all 4 seats fill), then `SpadesGameView().environmentObject(game).id(game.sessionID)`.
- **`SpadesGameView.swift`:** orchestrator — layout, frame registry, flying-card overlay, callout overlay (trick-won flash, bag/sandbag callouts), step driver, rules button, bid sheet.
- **`SpadesPlayerHandView.swift`:** the player's 13-card fan (shrinks as the hand plays out). Tap to play when `phase == .playPlaying`; illegal cards dimmed (`.brightness(-0.25)`), tappable but give error feedback, same as Cribbage's unplayable-card treatment.
- **`SpadesOpponentsView.swift`:** 3 face-down fans around the table (left opponent, partner across, right opponent), shrinking card counts as tricks are played. Partner's position should read as "across the table," not just "another opponent" — visually distinguish the partner seat (e.g. a subtle team-color tint matching the scoreboard lane color) so 4-way team structure is legible at a glance.
- **`SpadesTrickView.swift`:** the current trick — up to 4 cards laid out around a small center area in seat-relative position (viewer's card at the bottom, partner top, left/right opponents to the sides), replacing Cribbage's linear pegging pile since Spades tricks are inherently 4-way, not a growing count.
- **`SpadesScoreBoardView.swift`:** 2-lane (not 4) scoreboard to 500, showing each team's score and current bag count — simpler than Cribbage's 121 gauge (no fixed-length track makes sense at a 500-point scale; use a numeric score readout per lane plus a small bag-count badge, not a dot track).
- **`SpadesBidSheetView.swift`:** the bidding UI — a picker for 1-13 plus a distinct "Nil" option, shown during `.biddingPhase`, with a confirm button gated on `pendingBid != nil`.

### 5.2 Layout, top to bottom
1. Opponents area (left opponent, partner, right opponent — arced or in a fixed 3-slot row, partner visually distinguished per §5.1).
2. Scoreboard (2 lanes + bag badges).
3. Trick center (`SpadesTrickView`) — the 4-slot trick-in-progress area.
4. Utility row: rules button; during `.biddingPhase`, the bid sheet trigger/summary instead of a persistent picker (open a sheet or inline expandable picker, following the Crib "Crib" confirm-button styling precedent — scale+opacity entrance, `comment:`ed accessibility label, enabled state tied to `pendingBid != nil`).
5. Player hand.

Overlays, in the established order (`maps/game-view-layer.md` §2 / Cribbage §5.2): felt background, `WaitingOverlayView` (including the lobby-waiting sub-state), `WinScreenView`, then `RulesView`, with any hand-result/trick-won callouts below the waiting/win overlays.

### 5.3 Step driver
Copy Cribbage's driver mechanics wholesale (`docs/cribbage/SPEC.md` §5.3 plus Amendment A6, already folded into §3.2 above): one `@State private var stepTask: Task<Void, Never>?` owned by the view, restarted on `stepsGeneration` change, cancelled on disappear/skip, `try await Task.sleep` (never `try?`) so cancellation never silently commits. Frame registry keyed by `enum SpadesFrameSlot: Hashable { case playerCard(Int), opponentSlot(Int), trickSlot(Int) }`.

Per-event durations (seconds, divided by `motionSpeed`):

| Event | What happens | Duration |
|---|---|---|
| `.bid` | Opponent's bid appears as a small label/badge near their seat (own bids don't animate, they were just confirmed) | 0.5 |
| `.played` | Card flies from its source to the trick's seat-relative slot, flipping face-up if from an opponent | 0.5 |
| `.trickWon` | Brief highlight/glow on the winning card, then all 4 trick cards fly to the winning team's small trick-count pile (near their scoreboard lane) and fade | 0.7 |
| `.handScored` | A results panel (§5.4) appears summarizing both teams' bid/tricks/points | 2.6, tap to advance |
| `.newDeal` | Panel dismisses; new hands deal in with the staggered scale+opacity idiom and the deal sound | 0.7 |
| `.gameWon` | — | 0.2 |

### 5.4 Hand-results panel
Reuses the show-overlay idiom from Cribbage §5.6 (rounded `.ultraThinMaterial` panel, scale+opacity transition): for each team, show `bid`, `tricks taken`, the contract line ("Made 5, +50" / "Set, -60"), bag points if any ("+2 bags"), nil results if any ("Nil made, +100" / "Nil broken, -100"), and the resulting bag count with a sandbag-penalty line ("Bags reset, -100") when it fired. Use `String(localized:comment:)` composable score-line helpers, same pattern as Cribbage §5.5.

### 5.5 Win screen
`WinScreenView(playerHasWon:, winMessage:)` with the final score line `"\(winnerScore) to \(loserScore)"` (comment "Spades win screen score line").

## 6. Transcripts: `EXT/Games/Spades/TranscriptViews/`

Follow `maps/transcripts.md` §5, V2-only shape (no Legacy view — there's no V1):
- **`SpadesTranscriptInvite(gameState: SpadesV2GameState? = nil, onHeightChange:)`** — caption `"Let's Play Spades!"`; accessibility labels "Spades", "Spades game", "Spades Invite", "Spades Game Invite", "Spades card game", plus the shared ones.
- **`SpadesTranscriptInviteHand(cardBackName:)`** — `DeckInviteChant.words(for: .spades)`.
- **`SpadesTranscriptV2(gameState:localParticipantID:onHeightChange:)`**
  - `viewerSeat = seats.firstIndex(of: localParticipantID)`.
  - Game over: `GameOverTranscriptView(playerWon: team(viewerSeat) == winningTeam)`, caption `"I won in Spades!"` if the viewer's team won else `"You won in Spades!"` (viewer voice, matching Golf/Cribbage V2).
  - Otherwise: the viewer's remaining hand via a `SpadesTranscriptPlayerHand(cards:)` (copy `Crazy8sTranscriptPlayerHand`), caption `"Your turn in Spades!"` with `isWaiting: table.actor != viewerSeat`.
  - A compact score line under the hand: "Your Team 210 · Opponents 180" (comment "Spades transcript score line").
  - `.onAppear` records the win (`WinTracker.shared.recordWinOnce(for: "Spades", sessionID:)`) if the viewer's team won. No Game Center.

### 6.2 Invite chant
`DeckInviteChant`: add `case spades` to `DeckInviteChantGame`, a matching `words(for:)` branch, and `var spades = ["SPADE", "S!"]` as the default `ChantForm` field, appended last so existing memberwise calls keep compiling (Cribbage's A/precedent, `menu-integration.md` §19 / Cribbage §6.2). "SPADES" is 6 letters — fits a single default 5-wide-or-less split as `["SPADE", "S!"]` or, if leads must stay strictly within 1 character of each other's width, `["SPA", "DES!"]`; pick whichever the chant renderer's width-matching constraint (`menu-integration.md` §19's "every page within one character of the lead's width") actually accepts once implemented, and note the final choice back in this file.

Per-locale overrides: leave as an open task for T-equivalent localization work (§8) — don't guess translations here. At minimum confirm each locale's translated game name (§6.3) splits into 2 roughly-equal chant pages within the width-matching constraint; fall back to the English glyphs only if a language has no reasonable split (same fallback Cribbage allowed itself for none of its cases, but Spades' name is a plain word in most languages so this should rarely be needed).

### 6.3 Localized game name
"Spades" is a common word across most target languages (it's also a card suit name, already localized per-suit in `CardDef.swift`'s `Suit.localizedName`, though the *game* name isn't always the same word as the suit name in every language). Use each language's actual card-game name for Spades, not a literal suit translation, where they differ. Confirm/translate during §8 (localization task), same process as Cribbage T7.

## 7. Menu, rules, assets

### 7.1 MainMenuView
- `availableGames`: append `MenuGame(type: .spades, title: "Spades")`.
- **Submenu:** Design 1, the deck stack (`deckSection`), same as Gin/Crazy 8s/Cribbage. No hand-size picker (fixed at 4 players/13 cards) — reserve its space with `.hidden()`, matching Cribbage's choice.
- Add `.spades` to the send-reminder gate and any other Crazy-8s-style gates (`menu-integration.md` §12).

### 7.2 RulesView spades pages
```
title: "Spades Rules"
1 (.custom("colored.suit.spade.stack"), "The Deal", "Each of the 4 players is dealt 13 cards. You and the player across from you are partners.")
2 (.system("hand.raised.fill"), "Bidding", "Each player bids how many tricks they'll take, or bids Nil to try for zero. Your team's bid is the sum of you and your partner's numbered bids.")
3 (.system("suit.spade.fill"), "The Play", "Follow the suit that was led if you can. Highest card of that suit wins the trick, unless a spade was played, then the highest spade wins. Spades can't be led until one has been played.")
4 (.crown.fill, "How to Win", "Make your bid for 10 points per trick bid, plus 1 for every extra trick. Miss your bid and lose 10 points per trick bid. Making Nil is worth 100 points; breaking it costs 100. First team to 500 wins!")
```
(Use whatever real asset name exists for a spade-suit icon; `colored.custom` names are placeholders pending art, per §7.3.)

### 7.3 Assets (placeholders needed; final art is a HUMAN task, see `TO DO_human.md`)
- `gameCardArtElements/spadesTitleText.imageset/spadesTitleTextEnglish.png`: 682×1023 RGBA, blackletter "Spades" stacked top-left plus a 180°-rotated copy bottom-right, matching the Golf/Cribbage title-text convention (`menu-integration.md` §2).
- `gameCardArtElements/spadesArt.imageset/spadesArtOverlay.png`: 682×1023 RGBA, centered illustration (e.g. a vintage bridge/card-table motif) with clear edge strips, ~80% transparent like Golf's.
- `transcript/SpadesDefault.imageset/SpadesDefault.png`: 1080×720 RGB no alpha, following the existing per-game transcript template look (e.g. 4 fanned backs in a cross/partnership arrangement, echoing GolfDefault's grid / GinDefault's fan).
- **Build with an obvious placeholder** (e.g. reuse `blankCard.png` composited with plain text, or a flat-color card-back grid) so the app compiles and is visually complete-but-unfinished, not broken. Add a HUMAN task to replace each.

## 8. Localization
- New keys added to `Localizable.xcstrings`, all 21 non-English localizations.
- Manual keys (compiler can't extract): the menu title "Spades", and every `CaptionTextView` string ("Your turn in Spades!", "I won in Spades!", "You won in Spades!", "Joined Spades!"). "Let's Play Spades!" gets extracted via `NSLocalizedString` but add it to the manual pass anyway, matching Cribbage T7's process (`docs/cribbage/README.md` §T7 / `menu-integration.md` §4).
- New vocabulary with no existing in-catalog precedent to reuse: "Bid", "Nil", "Trick(s)", "Bag(s)", "Partner", "Made"/"Set" (contract outcomes), "Sandbag"/whatever the penalty callout says. Follow Cribbage's established method (`docs/cribbage/README.md` T7 notes): reuse real card-game vocabulary per language where it exists (many languages have a standard trick-taking-game term for "bid" and "trick" from Bridge/Whist, which Spades descends from — prefer borrowing those over coining new terms), translate jargon for *meaning* rather than transliterating (same choice Cribbage made for "Go"/"His heels"/"Skunk"), and flag anything coined fresh for a later native-speaker pass.
- Use `docs/cribbage/tools/l10n/extract_new_keys.py` / `merge_strings.py` as-is (they're general-purpose, not Cribbage-specific) — no new tooling needed under `docs/spades/tools/l10n/`.

## 9. Verification
- Engine harness (swiftc, under `docs/spades/tools/engine-harness/`, modeled directly on `docs/cribbage/tools/engine-harness/`): named scenarios (a hand where a team makes its bid, one where it's set, a nil made, a nil broken, a hand that crosses 10 bags and eats the -100 penalty, a game-ending hand, a spades-can't-lead-until-broken edge case, an all-spades-hand forced lead), a fuzz of 2000+ full games with all §2.4 invariants, determinism, JSON round trip, and replay equality for every turn.
- Payload size check, same method as Cribbage A5 (`docs/cribbage/SPEC.md`): build the real URL for a worst-case 4-seat V2 (two full tables, 4 seats, 4 back names, a full hand's worth of decisions) and assert `url.absoluteString.count < 4000`.
- `xcodebuild` (Debug, iphonesimulator, `CODE_SIGNING_ALLOWED=NO`) green, no new warnings.
- Simulator play-through: invite → 4 joins → bid ×4 → play a full hand → hand-results panel → next deal → (fast-forward or directly construct, since reaching 500 by hand in the simulator isn't practical) a win screen, screenshots where feasible.

## Notes / possible later amendments
- **Blind nil** (bidding nil before seeing your hand, worth ±200 instead of ±100 in many house rules) is deliberately out of v1 scope. It needs no engine changes beyond accepting the bid decision before the deal-viewing point in the UI flow — flag it as a QOL idea if wanted later, don't build it speculatively now.
- **The exact bag-badge/callout visual language** in §5 is a first pass; treat it as adjustable during T-equivalent UI implementation, same latitude Cribbage's UI tasks had over its spec's visual prose.
- **Tie-at-500-in-the-same-hand** (§0) just continues dealing rather than adding a distinct "overtime" mode — confirm this reads fine in the win-screen copy once built; it's a rare edge case (two teams landing on the exact same score past 500 in the same hand) not worth a bespoke UI state.
