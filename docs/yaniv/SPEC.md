# Yaniv for DeckedOut: Implementation Spec (v1)

Repo: `/Users/sawyerchristensen/Documents/DeckedOut`. Extension sources: `DeckedOut MessagesExtension/` (EXT below).

**Yaniv is the Israeli draw-and-discard game where the goal is to keep your hand's point total low, then call "Yaniv" when you believe you have the lowest hand.** Rules researched from Pagat (`https://www.pagat.com/draw/yaniv.html`) and Wikipedia's *Yaniv (card game)* article; both agree on every rule below except where noted. Unlike every shedding game built so far (Idiot, Whot), Yaniv is **multi-round with a running score and mid-game elimination** — closest in *app shape* to Scopa (`docs/scopa/SPEC.md`): V2-only, identity-tagged step queue, per-round results panel, a target/threshold that ends the game. This spec says "same as Idiot §N" / "same as Scopa §N" where the mechanism is identical and spells out only what differs. General maps: `docs/cribbage/maps/{game-view-layer,crazy8s-animation-pipeline,transcripts,menu-integration,manager-contract}.md`.

Single-pass v1, like Spades'/Hearts'/Idiot's/Scopa's/Whot's. If a later task finds a bad call, fix this file directly.

## 0. Scope and decisions

- **iMessage-only, human vs human.** No AI opponent.
- **2 to 5 players, everyone for themselves.** No partnerships. `playerCount = clamp(seats.count, 2, 5)` from the conversation's participants (`normalizedSeats`, as Idiot §0); extra group members spectate via the existing unseated path. A 1v1 chat makes a 2-seat lobby. Real Yaniv is comfortably playable up to 8; capped at 5 for the same reason Whot/Idiot were — it reuses the proven opponent-layout components (1-3 in a row, 4 in a 2×2 grid) instead of designing a sixth-seat layout.
- **V2-only, no V1 payload**, even for 2 players (Idiot §0, Whot §0): `createNewGameState` builds a `playerCount`-seat lobby (seat 0 creator, the rest `YanivManager.unclaimedSeat`); `is1v1` is always `false`; no V1 state type, no menu group-chat gate; the manager reports `.idlePhase` / `waitingForPlayers` until `lobbyIsFull`.
- **The deck: 54 cards — the standard 52 plus 2 jokers.** Card model reuses the shared `Card`/`Suit`/`Rank` (`Utility/CardDef.swift`) for all 52 non-joker cards (Yaniv needs no non-standard suits or ranks, unlike Whot), and adds exactly two joker cards. New type in `Games/Yaniv/Logic/YanivCardDef.swift`:
  ```swift
  struct YanivCard: Equatable, Identifiable, Codable {
      let id: Int   // 0...51 = Card(suit: id/13, rank: id%13) (the shared Card's own id formula); 52, 53 = the two jokers
      var isJoker: Bool { id >= 52 }
      var card: Card? { isJoker ? nil : Card(suit: Suit(rawValue: id / 13)!, rank: Rank(rawValue: id % 13)!) }
      var pointValue: Int { isJoker ? 0 : min(card!.rank.rawValue + 1, 10) }   // A=1, 2-10 face, J/Q/K=10 (Rank is 0-indexed: ace=0→1, ten=9→10, jack=10→10 via the min)
      var imageName: String { isJoker ? (id == 52 ? "jokerRed" : "jokerBlack") : card!.imageName }
  }
  ```
  `YanivCard.canonicalDeck: [YanivCard]` is the 54-element `(0..<54).map(YanivCard.init(id:))`. Compact `Codable` (single-value container encoding just `id`, decode via `canonicalDeck[id]`) exactly like `Card`'s own scheme.
  - **No new card-face art is needed at all** — every non-joker card already has full themed artwork via the shared `Card`/`CardView` pipeline, and the joker imagesets (`Assets.xcassets/jokerCards/{jokerRed,jokerBlack}.imageset` plus `jokerRedAmerica`/`jokerBlackAmerica`/`jokerRedEnchanted`/`jokerBlackEnchanted`) already exist — added for the America/Enchanted themes' "only the jokers & ace of spades is themed" partial front-theming (`DeckTheme.swift`), never yet used by any game's logic. `CurrentTheme.themedFrontName(for:)` already falls back to the un-themed base name when a theme defines no joker variant, so every other theme (Ocean, Purple, Sunset, Koi, Web, the country backs, …) renders the plain `jokerRed`/`jokerBlack` automatically — no placeholder work, no HUMAN follow-up.
- **Card values:** Ace = 1, 2-10 = face value, Jack/Queen/King = 10, Joker = 0 (`YanivCard.pointValue` above). `handValue(_ hand: [YanivCard]) -> Int` sums it.
- **The deal.** Each active seat gets 5 cards face down. The next card off the top becomes the lone starting entry of the discard pile (this is *not* a player's turn — Pagat: "remaining cards form draw pile with top card starting the discard pile"). Everything else is the stock.
- **A turn is exactly one of:**
  1. **Discard-and-draw:** discard a combo from your hand (below), then draw exactly one card — either the top of the stock, or the *first or last card of the combo the previous player just discarded* (not any older discard, and not a card from the middle of a multi-card combo).
  2. **Call Yaniv:** end the round immediately with no discard and no draw (below).
  - **Discard combos** (Pagat + Wikipedia, identical on this): a single card; **two or more cards of the same rank**; or **three or more cards of one suit in consecutive rank order** (Ace counts low only — no King-Ace-2 wraparound). **A joker is wild**: in a same-rank set it stands in for a matching copy of whatever rank the set's real cards share; in a run it fills a gap or extends either end within the suit's real rank range. A combo needs **at least one non-joker card** to anchor what it represents — two jokers alone (or a joker with nothing else) are never a valid *combo*, though a single joker alone is always a valid *single-card* discard (worth 0). Precisely:
    - **Set:** valid iff every non-joker card shares one rank and there is ≥1 non-joker card. (2 real cards of a rank + up to 2 jokers = size 2-4; all four suits of a rank + both jokers maxes at 6.)
    - **Run:** valid iff every non-joker card shares one suit, all non-joker ranks are distinct, and — letting `span = highestRank - lowestRank + 1` and `total = the combo's card count` — `span <= total` **and** some placement of that `span`-or-wider window fits inside ranks `0...12` (Ace=0 low) covering every non-joker's rank. (A joker can extend a run past either visible end, but never past Ace on the low side or King on the high side — e.g. `Ace + 2 jokers` can only mean Ace-2-3, never behind the Ace.) The chosen placement's left-to-right rank order is the combo's fixed order (needed for "first/last" pickup below); for a same-rank **set**, the discarding player's own chosen selection order is the fixed order (there's no inherent rank order to fall back on).
  - **Picking up from the previous play:** the receiving player may take only the literal first or last card of that fixed order — for a single-card discard, "first" and "last" are the same one card.
  - **Stock exhaustion.** If the stock is empty when a draw is needed, reshuffle every discarded card **except the current top-of-pile combo** (the one the acting player can still be answering) back into the stock (Fisher-Yates, `YanivSplitMix64`), then draw. With 54 cards and ≤5 active players this should never come up short, but the engine must not crash if it does (draw as many as exist).
- **Calling Yaniv.** Legal only when the caller's current hand totals **5 or fewer points** (both sources agree on the threshold; it is not house-rule-configurable in v1). Ending the round compares every active seat's hand total at that instant:
  - **Success** (caller's total is *strictly* lower than every other active seat's): the caller scores **0** for the round; every other active seat scores its own hand total.
  - **"Asaf"** (some other active seat's total is *equal to or lower than* the caller's — a tie does **not** count as success): the caller scores **their own hand total + 30**; every other active seat — including whichever one(s) beat or tied the caller — scores its own hand total, same as the success case. This is the literal Pagat wording ("the caller scores 30 penalty points plus whatever they had in their hand, **and the other players score whatever they had in their hands as points**") rather than the popular paraphrase that the beating player scores 0 — **nobody but the caller gets a special 0 in an Asaf**; adopted here because it's the more precise source and the simpler rule to implement (no extra "who gets Asaf credit" bookkeeping — it falls out of the point comparison alone).
  - **Next round's starter:** Pagat — "the player with the lowest total starts the next round; if two or more tie for lowest, the starter is the first of them clockwise from the caller's left." This governs the deal order of the next round (there is no other rotating "dealer" role in this engine — see §2.3). If the would-be starter is eliminated by this same round's scoring (rare — see next bullet), fall back to the next still-active seat clockwise from the caller.
- **Cumulative scoring and elimination**, applied per active seat right after a round's deltas are added, **in this order**: if the seat's new total is **exactly 100**, it becomes **50**; else if **exactly 200**, it becomes **100**; else if **over 200**, the seat is **eliminated** (removed from all future rounds; its score is frozen). (Pagat states the halving checks as exact-value triggers, not thresholds — a score can't be both 100 and 200 in the same check, so the order doesn't matter in practice, but check 100 before 200 for determinism.) When only one active seat remains, the game ends and that seat wins. In the vanishingly rare case where a round's scoring eliminates every remaining active seat at once (only possible with 2 seats left), the game ends with no winner (`winningSeat = nil`) rather than crash — flag it for the harness, not expected in real play.
- **No independent "dealer" rotation.** Round 0 deals starting at seat 0 with seat 1 as the first actor (Idiot/Whot's usual "dealer 0, first actor dealer+1" convention, since there's no prior call to derive a starter from). Every later round's first actor is the "next round's starter" computed above; the deal simply proceeds in seat order beginning there. A seat eliminated between rounds is skipped by every "next active seat" helper (`activeSeats: [Bool]`) but its plate stays visible and dimmed with an "Eliminated" badge, rather than being removed from the fixed opponent layout — same treatment Euchre gives a seat sitting out an alone hand.
- **Out of v1:** more than 5 players (real Yaniv scales to 8), a configurable Yaniv-call threshold or elimination target (both are hardcoded single constants a HUMAN can retune later, same pattern as Scopa's `scopaTargetScore`/Hearts' `winningScore`), "Slap down" / quick-play house variants, an AI opponent.
- **Win/loss for tracking:** `playerHasWon` = game over and the viewer is `winningSeat`; `opponentHasWon` = game over and someone else is (or nobody is, in the no-winner edge case — `opponentHasWon` stays the catch-all so the UI always has a defined state). `WinTracker` key `"Yaniv"`.
- **No separate scorer module.** Combo validation and round scoring are enforced directly in the engine and covered by the harness, like every prior game except Cribbage.
- **Game Center:** as every prior game §0: `GameCenterManager.Achievement.firstWinYaniv` (`deckedout.first_win.yaniv`) and `reportWin`; expect it to queue forever; the App Store Connect side is a HUMAN task.
- New `.swift` files and imagesets under EXT are picked up automatically. Don't edit `project.pbxproj`. Match house style (`motionSpeed`, `comment:` on every string, `withAnimation(...).speed(motionSpeed)`).

## 1. Architecture in one paragraph

A pure, deterministic engine (`YanivTable`) holds the whole game; a player's only decisions are `YanivDecision.discardAndDraw(discard:source:)` and `YanivDecision.callYaniv`; everything else (dealing each round, reshuffles, scoring, elimination, the next round, game end) resolves inside `apply(_:by:)`, returning an ordered `[YanivStep]` of events, each carrying the full table snapshot *after* the event so the UI can animate step by step and always land on the true state. The manager (`YanivManager`) wraps it exactly as `ScopaManager`/`IdiotManager` do; the game view is a step driver over the steps.

## 2. Engine: `EXT/Games/Yaniv/Logic/YanivCardDef.swift` + `YanivEngine.swift`

**Constraints** (as Idiot §2): `import Foundation` only; compiles standalone with `swiftc CardDef.swift YanivCardDef.swift YanivEngine.swift main.swift` (needs the shared `CardDef.swift` too, unlike Whot — Yaniv's non-joker cards *are* `Card`); no `Date`, no system randomness. PRNG named `YanivSplitMix64`; prefix every file-level helper type `Yaniv`.

### 2.1 `YanivCardDef.swift`
`YanivCard` and `YanivCard.canonicalDeck` per §0.

### 2.2 Types (`YanivEngine.swift`)
```swift
enum YanivDrawSource: Codable, Equatable { case stock, pickupFirst, pickupLast }

struct YanivDecision: Codable, Equatable {
    // .discardAndDraw: discard.count >= 1, source as above. .callYaniv: discard == [], source is ignored/unused.
    let discard: [YanivCard]
    let source: YanivDrawSource?
    let isYanivCall: Bool
}

enum YanivRuleError: Error, Equatable { case wrongPhase, notYourTurn, notActiveSeat, cardsNotInHand, invalidCombo, pickupUnavailable, notLowEnoughToCall }

struct YanivRoundResult: Codable, Equatable {
    let callerSeat: Int
    let isAsaf: Bool
    let handTotals: [Int?]      // per seat, nil if inactive entering this round
    let deltas: [Int?]          // per seat, nil if inactive
    let scoresAfter: [Int]      // cumulative, per seat (frozen once eliminated)
    let newlyEliminated: [Int]  // seats crossing 200 this round, seat order
    let nextStarter: Int?       // nil only if the game just ended
}

enum YanivEvent: Equatable {
    case roundBegan(roundNumber: Int, startingSeat: Int)   // hands + starting discard dealt; snapshot has them
    case discarded(seat: Int, cards: [YanivCard])
    case drew(seat: Int, source: YanivDrawSource, card: YanivCard)
    case stockReshuffled
    case roundScored(YanivRoundResult)
    case gameOver(winningSeat: Int?)
}
struct YanivStep: Equatable { let event: YanivEvent; let after: YanivTable }
```
A single decision can produce several steps — a Yaniv call alone emits `.roundScored` then either `.roundBegan` (game continues) or `.gameOver`; an ordinary turn emits `.discarded`, optionally `.stockReshuffled`, then `.drew`.

### 2.3 `YanivTable`
```swift
struct YanivTable: Codable, Equatable {
    enum Phase: String, Codable { case playing, gameOver }

    let seed: UInt64
    let playerCount: Int          // 2...5
    var activeSeats: [Bool]       // size playerCount; false once eliminated
    var scores: [Int]             // cumulative per seat; frozen once eliminated
    var roundNumber: Int
    var phase: Phase
    var hands: [[YanivCard]]      // per seat; [] for an eliminated seat
    var stock: [YanivCard]
    var discardPile: [YanivCard]  // full chronological history; the tail is always the most recent play
    var lastPlayCount: Int        // how many trailing elements of discardPile are this round's most recent, still-pickable play
    var currentSeat: Int
    var winningSeat: Int?
}
```
**Derived:** `actor: Int?` (`.playing` → `currentSeat`, else `nil`), `lastPlay: [YanivCard]` (`discardPile.suffix(lastPlayCount)`), `handValue(forSeat:)`, `canCallYaniv(forSeat:) -> Bool` (`handValue <= 5`), `legalCombos(forSeat:) -> [[YanivCard]]` or at least `isValidCombo(_:)` per §0's set/run algorithm (used both by the engine's own validation and by the UI to highlight selectable cards), `next(after seat: Int) -> Int` (wraps modulo `playerCount`, skipping seats where `activeSeats[seat] == false`).

**Construction.** `static func newGame(playerCount:seed:) -> YanivTable`: shuffle `YanivCard.canonicalDeck` with `YanivSplitMix64(seed)` (Fisher-Yates, as every prior game); deal 5 to each active seat in seat order starting at seat 0, then one more card starts `discardPile` (`lastPlayCount = 1`); `currentSeat = next(after: 0)` for round 0 specifically emits `startingSeat = next(after: -1)`-style seat 1 (see §0 — "no independent dealer", round 0 starts at seat 1). Later rounds are built by a `newRound(from: YanivTable, startingSeat:) -> YanivTable` that reshuffles a fresh 54-card deck, deals only to `activeSeats`, and sets `currentSeat = startingSeat`.

### 2.4 `mutating func apply(_ decision: YanivDecision, by seat: Int) throws -> [YanivStep]`

Validate fully before mutating (`wrongPhase`, `notYourTurn`, `notActiveSeat`; for a call, `notLowEnoughToCall` if `!canCallYaniv(forSeat:)`; for a discard, `cardsNotInHand`, `invalidCombo` if `!isValidCombo(discard)`, `pickupUnavailable` if `source` is `.pickupFirst`/`.pickupLast` but `lastPlay` can't supply that end — it always can once the game has started, this is really only a defensive check). Every step snapshots `self`.

**`.callYaniv` (`isYanivCall == true`):**
1. Snapshot each active seat's `handValue`. Determine `isAsaf`/`deltas` per §0's literal-Pagat rule.
2. Add deltas to `scores`; apply the 100→50 / 200→100 / >200-eliminates check per active seat, in seat order, collecting `newlyEliminated`.
3. Build `YanivRoundResult`; emit `.roundScored`.
4. If `activeSeats.count(where: { $0 }) <= 1`: `phase = .gameOver`, `winningSeat` = the sole survivor or `nil`; emit `.gameOver`.
5. Else: compute `nextStarter` (§0's tie-break, falling back past any newly-eliminated candidate); build the next round via `newRound(from:startingSeat:)`; `roundNumber += 1`; emit `.roundBegan`.

**`.discardAndDraw` (`isYanivCall == false`):**
1. `previousPlay = self.lastPlay` (captured *before* any mutation — this is what the draw may pick from, not what's about to be discarded).
2. Remove `discard`'s cards from `hands[seat]`; append them to `discardPile`; `lastPlayCount = discard.count`. Emit `.discarded(seat:, cards: discard)`.
3. Resolve the draw:
   - `.stock`: if `stock.isEmpty`, reshuffle every `discardPile` element **except** the just-appended `lastPlayCount` cards (i.e. except this seat's own new play) into a fresh `stock` (`YanivSplitMix64`), leaving `discardPile` holding just that play (`lastPlayCount` unchanged); emit `.stockReshuffled`. Pop the last `stock` card into `hands[seat]`.
   - `.pickupFirst` / `.pickupLast`: take the first or last element of `previousPlay`; splice that exact card out of `discardPile` (it sits among the elements *before* the `lastPlayCount` just appended in step 2) into `hands[seat]`. The rest of `previousPlay` stays buried in `discardPile` history, no longer pickable by anyone.
   - Emit `.drew(seat:, source:, card:)`.
4. `currentSeat = next(after: seat)`.

`next(after:)` wraps modulo `playerCount`, skipping inactive seats (§2.3).

**Replay helper.** `static func replay(from:decisions:by:expecting:) -> [YanivStep]?` — copy the shape every prior engine's `replay` uses.

### 2.5 Invariants (enforced by the harness)
- **Card conservation:** hands + stock + discardPile always total exactly 54 distinct ids in `0...53`, checked after every step, for the lifetime of one round *and* across a round boundary (a fresh 54-card shuffle each round, per §0).
- `phase == .playing` implies `activeSeats[currentSeat] == true` and the actor has a well-defined legal move set (at least one valid combo+source pair exists, or a legal Yaniv call — a hand can always at minimum discard its single lowest-value card, so a legal discard always exists; only the call is conditional).
- `lastPlayCount` is always `>= 1` and `<= discardPile.count` once the game has started (round 0's starting card already sets it to 1).
- A combo's validity check (`isValidCombo`) rejects: fewer than 1 non-joker card, mismatched ranks in a claimed set, mismatched suits or duplicate ranks in a claimed run, a run whose required span can't fit in `0...12` even with every joker used as an extension.
- Round scoring: exactly one of "success" (caller strictly lowest) or "Asaf" (someone ties or beats the caller) holds every time `.roundScored` fires; the non-caller deltas always equal their own hand totals in both cases (§0 — no non-caller ever scores a special 0 except by virtue of a hand total of 0, e.g. an empty… actually hands are never empty in Yaniv, call this out as a non-issue); the 100/200/elimination check is idempotent in the sense that a score can't simultaneously match two of the three branches.
- Card conservation across an elimination: an eliminated seat's cards, if any remain in `hands` at the moment of elimination, are irrelevant to future rounds (they get reshuffled into the next fresh 54-card deck along with everyone else's) — assert `hands[eliminatedSeat] == []` once `newRound` runs.
- Determinism, JSON round-trip equality, replay equality for every turn, and the last step's `after == self`.
- Termination: fuzz games with random-legal discards (favoring low-value combos so calls actually happen) terminate within a generous cap — account for the possibility of a very long climb to 200-point elimination across many rounds, similar in spirit to Hearts' multi-hand fuzz but with an added elimination axis.

Named harness scenarios: a plain single-card discard and draw from stock; a same-rank set of 2, 3, and all 4 suits of a rank; a same-rank set completed with 1 and with 2 jokers; a 3-card run and a longer run in one suit; a run completed with a joker filling an interior gap; a run extended by a joker past one visible end but never past Ace/King; an illegal combo (mixed suits claimed as a run, mismatched ranks claimed as a set, two jokers alone); picking up the first vs. the last card of a multi-card previous play; a single-card previous play (first == last); a stock-exhaustion reshuffle that correctly excludes the current top play; a successful Yaniv call (unique lowest); an Asaf call with exactly one beater; an Asaf call with a 3-way tie for lowest (confirms every one of them scores their own total, not 0); the next-round starter tie-break (clockwise from the caller's left) both when the natural pick is eliminated and when it isn't; a score landing on exactly 100, exactly 200, and one that crosses 200 (eliminates); the last-two-seats-eliminated-simultaneously no-winner edge case (constructed directly, not expected from fuzz); 2, 3, 4, and 5 active players through at least one full round each.

## 3. Payloads and turn model: `EXT/Games/Yaniv/Logic/YanivGameManager.swift` + `YanivGameState.swift`

Same as Scopa §3 (round-based, which is Idiot §3 / Hearts §3 / Spades §3 underneath) with these substitutions; model the file on `ScopaGameManager.swift`: identity-tagged nested `PendingStep`, `stepsGeneration`, `newestSent` guard, mid-turn stash tagged by `turnNumber`, join key `"yaniv_joined_"`, `unclaimedSeat`, `lobbyIsFull`/`waitingForPlayers`.

### 3.1 V2 state
```swift
struct YanivV2GameState: Codable, V2GameState {
    static let currentSchemaVersion = 1
    let schemaVersion: Int
    let sessionID: UUID
    let turnNumber: Int
    let seats: [UUID]                    // 2...5; unfilled = YanivManager.unclaimedSeat
    let seatCardBacks: [String]?
    let table: YanivTable
    let turnStartTable: YanivTable?
    let turnDecisions: [YanivDecision]
    let lastActorSeat: Int?
    var deck: [Card] { [] }              // YanivTable's stock isn't [Card] (it's [YanivCard]) — same workaround as Whot §3.1
    var discardPile: [Card] { [] }
    var hands: [[Card]] { [] }
    var currentSeatIndex: Int { table.actor ?? 0 }
}
```
Resolve the exact `V2GameState` protocol requirement for real at Y3 (Whot §3.1 already had to; check whether it's typed against `Card` specifically or is generic).

### 3.2 Manager surface differences
- `TurnPhase`: `animationPhase, playPhase, idlePhase, gameEndPhase`.
- Local UI state (not sent): `@Published var selectedCardIDs: [Int]` (the combo being built for this turn's discard), `@Published var pendingSource: YanivDrawSource?`. Actions: `toggleSelection(_:)` (adds/removes a card from `selectedCardIDs`; the manager, not the view, decides whether the current selection is a valid combo via `table.isValidCombo`), `chooseDrawSource(_:)` (stock, pickup-first, pickup-last — only the ends the current `lastPlay` actually offers are enabled), `confirmDiscard()` → `perform(.discardAndDraw(discard:, source:))`, `callYaniv()` → `perform(.callYaniv)` (only enabled when `table.canCallYaniv(forSeat: mySeat)`), `cancelSelection()`.
- Derived: `viewerSeat`, `playerCount`, `activeOpponentSeats`/`eliminatedOpponentSeats` (clockwise from the viewer, both needed since an eliminated seat's plate stays visible per §0), `displayTable`, `displayedHand` (suit then rank, jokers last, fixed sort — mirrors Idiot/Whot's `displayedHand` shape), `isSelectionValidCombo`, `pickupChoices` (which of first/last, if either, the current `lastPlay` actually offers — a single-card play only offers one distinct choice even though both cases exist), `myHandValue`, `canCallYanivForViewer`.
- `GameEngine`: `isGameOver { table.phase == .gameOver }`, `playerHasWon` / `opponentHasWon` per §0. `revealGameEnd()` records the win only once, on the step that sets `phase = .gameOver`.
- Send gate in `perform`: same `if next.actor != mySeat { sendGameState() } else { stashMidTurn() }` shape as every prior game — a Yaniv call always changes the actor (a new round's starter is never the caller in the Asaf case, and even in the success case the caller isn't guaranteed to be dealt back into `currentSeat` immediately — check `next.actor` normally, no special-casing needed).

### 3.3 Message flow and volume
- One message per decision (a discard-and-draw, or a Yaniv call). Unlike every single-round game so far, Yaniv is **multi-round with elimination**, closer to Hearts' "many hands until a score threshold" shape than to Idiot/Whot/Scopa's fixed target — except Yaniv's threshold (200, crossed) can take a genuinely large number of rounds since a successful caller scores 0 and typical rounds only add small amounts to the losers. **Measure real message volume with Y2's fuzz harness before committing to anything** — if it comes back very high (plausibly higher than Hearts' ~600), flag a lower elimination target (e.g. 100) as a HUMAN tuning decision, same pattern as Hearts'/Scopa's/Euchre's length dials.
- Payload size: assert `url.absoluteString.count < 4000`. `YanivCard` encodes as a single Int like `Card`/`WhotCard`; worst case is early-round with large hands and a long `discardPile` history — measure in Y3.

### 3.4 Loading, creation, join
Copy Scopa §3.4 substituting Yaniv names; `resetToInit()` adds `selectedCardIDs = []`, `pendingSource = nil`.

## 4. MessagesViewController and other integration edits

Follow `docs/cribbage/maps/menu-integration.md` and mirror the Scopa/Whot commits (same site list as Scopa §4 / Whot §4). Yaniv values:
1. `GameType.yaniv` after the most-recently-added game, before `unknown`; raw value `"yaniv"`.
2. `decideTranscriptView`: `case .yaniv` V2-only — `YanivV2GameState`; `seats.contains(YanivManager.unclaimedSeat)` → `YanivTranscriptInvite`, else `YanivTranscriptV2`.
3. `presentGameView`: `YanivManager` / `YanivRootView(game:)`.
4. `createGame`: `.yaniv`, `YanivManager.shared`, image `"YanivDefault"`, caption `"Let's Play Yaniv!"`. No `is1v1` gate.
5. `sendGameMove`: win `"I won in Yaniv!"` / `"You won in Yaniv!"`; turn `"Your turn in Yaniv!"`.
6. `sendJoinMessage`: `"Joined Yaniv!"`, `"YanivDefault"`.
7. `loadGameStateToMemory`: `case .yaniv`.
8. `WinTracker.totalWins`: add `"Yaniv"`.
9. `GameCenterManager.Achievement`: `firstWinYaniv = "deckedout.first_win.yaniv"` plus `syncAchievementsWithWinCounts()`.
10. `RulesView`: title `"Yaniv Rules"`, pages §7.2.
11. `MainMenuView`: `availableGames` `MenuGame(type: .yaniv, title: "Yaniv")`, submenu case (reuses `cribbageSubmenuView` with the hand-size picker hidden — the seat count comes from the chat), `titleTextName` `"yanivTitleText"`, `artName` `"yanivArt"`, send-reminder / `cardsAnimatedAway` / pulse gates learn `.yaniv`.
12. `DeckInviteChant`: `.yaniv` case.

## 5. Game UI: `EXT/Games/Yaniv/UI/`

Portrait iPhone (width 375-440), respect `extensionWidth`. Copy structure from Scopa's siblings for the manager-driven shell (root view, waiting/update/win overlays, rules/skip buttons, step driver, results overlay) — Yaniv's card rendering is the existing shared `CardView` (no new card-face view, unlike Whot), just fed `YanivCard.imageName` instead of `Card.imageName`. **Layout, top to bottom:** opponents row (1-4 seats, Idiot's layout rules verbatim, each plate showing a name, a hand-count badge, a running score, and — once eliminated — a dimmed "Eliminated" badge per §0), the stock + discard pile in the middle (the discard shows the *whole* current `lastPlay` fanned slightly, not just its top card, since both ends matter for pickup), the utility row (rules, skip, mode bar), the viewer's hand fan with multi-select.

- **`YanivRootView.swift`** — copy `ScopaRootView`/`IdiotRootView`.
- **`YanivGameView.swift`** — orchestrator (layout, frame registry keyed by `YanivFrameSlot`, flying cards, step driver, rules button); driver mechanics as Scopa §5a/§5c.
- **`YanivOpponentsView.swift`** — copy `IdiotOpponentsView`'s 1-4-seat layout; add the score + eliminated-badge plate elements.
- **`YanivPlayerHandView.swift`** — fanned hand of `CardView`s (reuse `RotatedHandLayout`), multi-select via `toggleSelection(_:)` (raised cards, like Idiot's face-up multi-select), illegal-to-add cards dim once the current selection plus that card would no longer form a valid combo.
- **`YanivDiscardView.swift`** — the fanned `lastPlay` (so both ends are visible and tappable for pickup) plus the stock's count badge.
- **`YanivModeBarView.swift`** — utility-row bar: nothing selected → "Pick cards to discard" hint plus a "Yaniv!" button (enabled only when `canCallYanivForViewer`); a valid combo selected → a draw-source picker (Stock / Take first `<card>` / Take last `<card>`, whichever `pickupChoices` actually offers) then a Play button; an invalid selection → a rejection hint, no Play button; not the viewer's turn → "Waiting for %@…".
- **`YanivResultsOverlay.swift`** — per-round results: one row per active-going-into-the-round seat (viewer's first), showing their hand total, the delta, their new cumulative score, and a "+30 Asaf" or "Eliminated" tag where relevant. Same interaction shape as every prior results panel: tap / 2.6s dwell / VoiceOver `Next`, cleared by the following `.roundBegan` commit (or faded by `presentResults` before `.gameOver`). `YanivManager.roundResultsContent(id:result:)` lives in `YanivText.swift`.
- **`YanivText.swift`** — seat naming (copy Idiot's `IdiotText.seatName` for 2-5 seats verbatim), plus `cardName`/`labeled` helpers for `YanivCard` (reuse `Card.localizedName`-style composition for non-jokers; a fixed `Joker` string for the two joker ids).
- **`YanivViewComponents.swift`** — `YanivFrameSlot`: `handCard(id)`, `discardCard(id)` (one per card currently in `lastPlay`, not just a single pile slot), `stock`, `opponentSlot(seat:index:)`. Reuse `CribbageCardAnchor`, `reportsCribbageAnchor`, `CribbageSpace`, `CribbageDealEntrance`, `RotatedHandLayout` as every prior game does.

Step durations (÷ `motionSpeed`), modeled on Scopa's table:

| Event | What happens | Duration |
|---|---|---|
| `.roundBegan` | Hands + the single starting discard card deal in, staggered | 0.9 |
| `.discarded` | The combo's cards fly from hand to the discard fan, landing in their fixed order | 0.4 + 0.1 per extra card |
| `.drew` (stock) | One card flies stock → hand | 0.4 |
| `.drew` (pickup) | The picked-up end card flies from the discard fan → hand; the rest of that fan's cards fade out (buried in history, no longer shown) | 0.4 |
| `.stockReshuffled` | The discard fan (minus the surviving play) shrinks/shuffles into the stock, a quick shimmer on the stock badge | 0.4 |
| `.roundScored` | Scoreboard ticks, results panel presents (see `YanivResultsOverlay`) | 2.6 (panel dwell) |
| `.gameOver` | — | 0.2 |

Win screen: the final elimination winner's `WinScreenView`, plain form (You won! / Your opponent won! / a generic "The game has ended" line for the no-winner edge case) — no extra results beyond the last round's panel, which already showed the final scores.

## 6. Transcripts: `EXT/Games/Yaniv/TranscriptViews/`

Mirror Scopa §6 (round-based, V2-only): `YanivTranscriptInvite`, `YanivTranscriptInviteHand`, `YanivTranscriptV2`, `YanivTranscriptPlayerHand`. The in-game bubble shows the viewer's hand (fan, capped at 8 with a `+N` badge like Idiot's), the current `lastPlay` fan (capped similarly), and a compact score line built the way `ScopaTranscriptV2` composes its multi-seat line (`"\(seatName) \(score)"` joined with " · ", scaling down to fit 2-5 seats). Game over: the winner (if any) gets the trophy and `"I won in Yaniv!"`, everyone else `"You won in Yaniv!"`; the no-winner edge case reuses a neutral existing "match ended" style line if one exists, else a new short one.

**Invite chant:** `DeckInviteChantGame.yaniv` with `var yaniv = ["YANIV"]` (5 wide, matches the common Latin lead width); size the non-Latin locales at Y8 per `menu-integration.md`'s lead-width table, following Scopa/Idiot precedent (verify the exact widths while building rather than assuming here).

## 7. Menu, rules, assets

### 7.1 MainMenuView
`availableGames` append `MenuGame(type: .yaniv, title: "Yaniv")`. Submenu is the deck stack (`cribbageSubmenuView`), hand-size picker hidden. Gates as §4.11.

### 7.2 RulesView yaniv pages
```
title: "Yaniv Rules"
1 (.custom("colored.rectangle.stack.3d.up"), "The Deal", "Everyone gets 5 cards from a 54-card deck (a standard deck plus 2 jokers). Aces count 1, face cards count 10, jokers count 0 — keep your hand's total low.")
2 (.system("hand.point.up.left.fill"), "Your Turn", "Discard a single card, a group of matching cards, or a run of consecutive cards in one suit — jokers count as any card you need — then draw one card from the deck or take the first or last card the previous player just discarded.")
3 (.custom("suit.spade.fill"), "Calling Yaniv", "Once your hand totals 5 points or less, you may call Yaniv instead of taking a turn. If nobody else has an equal or lower total, you score 0 and everyone else scores their hand. If someone ties or beats you, you score your hand plus a 30-point penalty instead.")
4 (.system("trophy.fill"), "How to Win", "Scores add up across rounds. Landing on exactly 100 or 200 cuts your score in half; going over 200 eliminates you. The last player left wins.")
```
Check the catalog before coining new strings — `The Deal`/`How to Win` almost certainly already exist as page titles; `Your Turn`, `Calling Yaniv`, `Yaniv Rules`, and the four descriptions are new. Final SF Symbols chosen at Y7 (page 3's placeholder reuses `suit.spade.fill` the same way Whot's spec did, pending a better icon).

### 7.3 Assets (placeholders; final art is a HUMAN decision)
- **No new card-face art at all** — see §0. This is the first game here that needs zero raster card assets *and* zero programmatic card-face view; it's a pure win from reusing the shared deck.
- `gameCardArtElements/yanivTitleText.imageset` — 682×1023 RGBA, stacked bold-serif "Yaniv" top-left plus 180°-rotated copy (like `scopaTitleText`/`idiotTitleText`; English only).
- `gameCardArtElements/yanivArt.imageset` — 682×1023 RGBA, a single large dark glyph (e.g. a stylized joker or an exclamation mark echoing the "Yaniv!" call), mostly transparent.
- `transcript/YanivDefault.imageset/YanivDefault.png` — 1080×720 RGB no alpha, a small fanned hand plus a joker on felt (like `ScopaDefault`; build with PIL over an existing game's placeholder as precedent).

## 8. Localization
Same process and tooling as Scopa §8 / Idiot §8 (`docs/cribbage/tools/l10n/extract_new_keys.py` / `merge_strings.py`; entries under `docs/yaniv/l10n/` as `yNx_build.py`; rebuild after each merge). The game name "Yaniv" stays untranslated everywhere (proper noun, no established equivalent in most languages, same treatment as "Euchre"/"Scopa"/"Whot"). New vocabulary:
- Captions (manual keys): `Let's Play Yaniv!`, `Your turn in Yaniv!`, `I won in Yaniv!`, `You won in Yaniv!`, `Joined Yaniv!`; Voice Control labels `Yaniv game`, `Yaniv card game`, `Yaniv Invite`, `Yaniv Game Invite`.
- Game terms: `Yaniv!` (the call button/banner), `Asaf!` (or the source's alternate spelling "Assaf" — pick one and note the choice), `Joker` (check the catalog — Gin's "Joker win screen" QOL item and `MainMenuView.swift`'s existing `Joker` string may already cover this), `Eliminated`, `Take %@` (pickup button, card name interpolated), `Draw a card`, `Score: %lld`, `Round %lld`, the four rules-page descriptions plus `Your Turn`/`Calling Yaniv`/`Yaniv Rules`.
- Method as every prior game: real Yaniv vocabulary where a Hebrew-derived or already-international term exists (the call words "Yaniv"/"Asaf" are themselves Hebrew and typically kept as-is even in non-English rule sets found while researching), otherwise translate for meaning. Flag coinages for native-speaker review, same standing caveat as every prior game — especially the call words, since unlike "Euchre"/"Scopa" (which are just untranslated game names) "Yaniv!"/"Asaf!" are shouted *in play* and some languages may have or want a localized exclamation instead of a bare loanword.

## 9. Verification
- Engine harness at `docs/yaniv/tools/engine-harness/` (`run.sh`, `tests/{Support,Scenarios,Fuzz,main}.swift`) modeled on Scopa's/Idiot's, compiling `CardDef.swift` + `YanivCardDef.swift` + `YanivEngine.swift`. Named scenarios and invariants per §2.5; fuzz ≥ 2000 games per player count 2-5, biased toward low-value discards often enough that Yaniv calls (and therefore eliminations) actually occur, not just endless discard-and-draw.
- Payload size check `< 4000` (§3.3); real message-volume measurement before deciding whether the elimination target needs a HUMAN-tunable shorter default (§3.3).
- `xcodebuild` Debug/iphonesimulator, `CODE_SIGNING_ALLOWED=NO`, green with no warnings.
- Simulator play-through (Y9) — blocked on the iMessage-send HUMAN task (same blocker as every prior game): invite → 2-5 joins → an ordinary discard-and-draw from stock, a discard-and-draw picking up an opponent's play, a set with a joker, a run with a joker, a stock reshuffle, a successful Yaniv call, an Asaf call, a score landing on exactly 100 and exactly 200, an elimination, and a full game down to one winner.

## Notes / possible later amendments
- The Asaf scoring rule (§0 — nobody but the caller gets a special 0) is the one place this spec picked the more literal source reading over the more commonly repeated paraphrase; if actual play feels wrong, this is the first thing to revisit, and it's a small, isolated change (just the `.callYaniv` branch in `apply`).
- Message volume is a real open question (§3.3) — measure before building the UI's assumptions about game length, and flag a shorter elimination target to the owner if the fuzz numbers come back large.
- Player count is capped at 5 purely to reuse existing opponent-layout components (§0); real Yaniv scales further if a future task wants to lift the cap.
