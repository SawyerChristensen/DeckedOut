# Yaniv for DeckedOut: Implementation Spec (v1)

Repo: `/Users/sawyerchristensen/Documents/DeckedOut`. Extension sources: `DeckedOut MessagesExtension/` (EXT below).

**Yaniv is the Israeli draw-and-discard game where the goal is to keep your hand's point total low, then call "Yaniv" when you believe you have the lowest hand.** Rules researched from Pagat (`https://www.pagat.com/draw/yaniv.html`) and Wikipedia's *Yaniv (card game)* article; both agree on every rule below except where noted. Unlike every shedding game built so far (Idiot, Whot), Yaniv is **multi-round with a running score and mid-game elimination** — closest in *app shape* to Scopa (`docs/scopa/SPEC.md`): V2-only, identity-tagged step queue, per-round results panel, a target/threshold that ends the game. This spec says "same as Idiot §N" / "same as Scopa §N" where the mechanism is identical and spells out only what differs. General maps: `docs/cribbage/maps/{game-view-layer,crazy8s-animation-pipeline,transcripts,menu-integration,manager-contract}.md`.

Single-pass v1, like Spades'/Hearts'/Idiot's/Scopa's/Whot's. If a later task finds a bad call, fix this file directly.

**Read §10 first.** The game was reworked for release on the shared table base; §10 says what changed, and wins wherever it and an earlier section disagree.

## 0. Scope and decisions

- **iMessage-only, human vs human.** No AI opponent.
- **2 to 5 players, everyone for themselves.** No partnerships. `playerCount = clamp(seats.count, 2, 5)` from the conversation's participants (`normalizedSeats`, as Idiot §0); extra group members spectate via the existing unseated path. A two-person chat has two fixed seats and no lobby (§10). Real Yaniv is comfortably playable up to 8; capped at 5 for the same reason Whot/Idiot were — it reuses the proven opponent-layout components (1-3 in a row, 4 in a 2×2 grid) instead of designing a sixth-seat layout.
- **One payload, no V1.** The payload, the lobby and the seating are the shared base's (§10): no V1 state type, no menu group-chat gate; the manager reports `.idlePhase` / `waitingForPlayers` until `lobbyIsFull`.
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
  - **Discard combos**: a single card; **two or more cards of the same rank**; or **three or more cards of one suit in consecutive rank order** (Ace counts low only — no King-Ace-2 wraparound). **A joker is wild** in both (this app's choice: Pagat gives jokers a role in runs only; jokers in sets is an owner decision, §10): in a same-rank set it stands in for a matching copy of whatever rank the set's real cards share; in a run it fills a gap or extends either end within the suit's real rank range. A combo needs **at least one non-joker card** to anchor what it represents — two jokers alone (or a joker with nothing else) are never a valid *combo*, though a single joker alone is always a valid *single-card* discard (worth 0). Precisely:
    - **Set:** valid iff every non-joker card shares one rank and there is ≥1 non-joker card. (2 real cards of a rank + up to 2 jokers = size 2-4; all four suits of a rank + both jokers maxes at 6.)
    - **Run:** valid iff every non-joker card shares one suit, all non-joker ranks are distinct, and — letting `span = highestRank - lowestRank + 1` and `total = the combo's card count` — `span <= total` **and** some placement of that `span`-or-wider window fits inside ranks `0...12` (Ace=0 low) covering every non-joker's rank. (A joker can extend a run past either visible end, but never past Ace on the low side or King on the high side — e.g. `Ace + 2 jokers` can only mean Ace-2-3, never behind the Ace.) The chosen placement's left-to-right rank order is the combo's fixed order (needed for "first/last" pickup below); for a same-rank **set**, the discarding player's own chosen selection order is the fixed order (there's no inherent rank order to fall back on). The engine lays a run in that order itself (`YanivTable.laidOrder(of:)`), whatever order the decision lists the cards in.
  - **Picking up from the previous play:** the receiving player may take only the literal first or last card of that fixed order — for a single-card discard, "first" and "last" are the same one card.
  - **Stock exhaustion.** As soon as a draw takes the stock's last card, every discarded card **except the current top-of-pile combo** (the one the next player can still take from) is shuffled back into the stock (Fisher-Yates, `YanivSplitMix64`), so the table never rests on an empty stock. A table that does arrive with one is reshuffled the same way when its draw is needed. With 54 cards and ≤5 active players this should never come up short, but the engine must not crash if it does (draw as many as exist).
- **Calling Yaniv.** Legal only when the caller's current hand totals **5 or fewer points** (`YanivRules.callLimit`; the table carries its rules, §10). Ending the round compares every active seat's hand total at that instant:
  - **Success** (caller's total is *strictly* lower than every other active seat's): the caller scores **0** for the round; every other active seat scores its own hand total.
  - **"Asaf"** (some other active seat's total is *equal to or lower than* the caller's — a tie does **not** count as success): the caller scores **their own hand total + 30**; every other active seat — including whichever one(s) beat or tied the caller — scores its own hand total, same as the success case. This is the literal Pagat wording ("the caller scores 30 penalty points plus whatever they had in their hand, **and the other players score whatever they had in their hands as points**") rather than the popular paraphrase that the beating player scores 0 — **nobody but the caller gets a special 0 in an Asaf**; adopted here because it's the more precise source and the simpler rule to implement (no extra "who gets Asaf credit" bookkeeping — it falls out of the point comparison alone).
  - **Next round's starter:** Pagat — "the player with the lowest total starts the next round; if two or more tie for lowest, the starter is the first of them clockwise from the caller's left." This governs the deal order of the next round (there is no other rotating "dealer" role in this engine — see §2.3). If the would-be starter is eliminated by this same round's scoring (rare — see next bullet), fall back to the next still-active seat clockwise from the caller.
- **Cumulative scoring and elimination**, applied per active seat right after a round's deltas are added, **only for a seat that took points this round**: if the seat's new total is **exactly 100**, it becomes **50**; else if **exactly 200**, it becomes **100** (`YanivRules.halvingScores`). A seat that scored 0 is left alone, so a score resting on 100 after 200 became 100 is not halved a second time. A total **over 200** **eliminates** the seat (removed from all future rounds; its score is frozen). When only one active seat remains, the game ends and that seat wins. When one failed call puts every remaining seat over 200 at once (possible with two seats left or more; measured at about 1 game in 100), the lowest of those scores wins (then the lower hand, then the first clockwise from the caller's left), so every game has a winner (`YanivRules.lowestBustWins`, on in the standard rules; off, such a game ends with `winningSeat = nil`. Owner decision, §10).
- **No independent "dealer" rotation.** Round 0 deals starting at seat 0 with seat 1 as the first actor (Idiot/Whot's usual "dealer 0, first actor dealer+1" convention, since there's no prior call to derive a starter from). Every later round's first actor is the "next round's starter" computed above; the deal simply proceeds in seat order beginning there. A seat eliminated between rounds is skipped by every "next active seat" helper (`activeSeats: [Bool]`) but its plate stays visible and dimmed with an "Eliminated" badge, rather than being removed from the fixed opponent layout — same treatment Euchre gives a seat sitting out an alone hand.
- **Out of v1:** more than 5 players (real Yaniv scales to 8), a game-length choice in the menu (the call limit and the elimination score are fields of `YanivRules.standard`, one line to change), "Slap down" / quick-play house variants, an AI opponent.
- **Win/loss for tracking:** a seat has won when the game is over and it is `winningSeat` (`seatWon`); the base records the win once per session. `WinTracker` key `"Yaniv"`.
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
- **`YanivModeBarView.swift`** (the hints are on a line above the row now, `YanivPromptLine` in the same file: §10) — utility-row bar: nothing selected → "Pick cards to discard" hint plus a "Yaniv!" button (enabled only when `canCallYanivForViewer`); a valid combo selected → a draw-source picker (Stock / Take first `<card>` / Take last `<card>`, whichever `pickupChoices` actually offers) then a Play button; an invalid selection → a rejection hint, no Play button; not the viewer's turn → "Waiting for %@…".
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

## 10. Release port onto the shared table base (supersedes the sections named)

Yaniv runs on `Utility/TableSession.swift` and `Utility/SeatedTable.swift`, like Hearts and the other table games. Where this section and an earlier one disagree, this one is right.

- **§0, §3 (payload, lobby, loading, sending).** `YanivManager: TableSession<YanivTable>`; the payload is `SeatedEnvelope<YanivTable>` (`typealias YanivV2GameState`), and `GameType.yaniv`'s wire name is `"yaniv2"`, so builds that carry the first, unreleased manager show "New game! Update your app to play!" instead of running it. The lobby, joins, seating, lost sends and "Send again", newer-version notices, multi-turn catch-up and record pruning are the base's. A two-person chat has two fixed seats and no lobby (the person invited moves first); a chat with yourself plays both seats. A group makes a lobby of one seat per person up to five (`seatCount(forChatOf:)`), filled only by the Join button, in an order that seats the round's first actor last; in a chat of six or more the first five to join play and the rest watch. Nothing starts a game short-handed.
- **§2 (engine).** The table carries its rules: `YanivRules(callLimit: 5, eliminationScore: 200, lowestBustWins: true)` is `YanivRules.standard`, the only place the game's length and the ending of a round that takes everyone over the limit are decided; the rules pages read the same values. A run is laid in rank order by the engine (`laidOrder(of:)`: jokers fill the gaps, any left over go above the highest card, or below the lowest once the run has reached the King); a set lies in the order its cards were picked; a discard that is both (one card and jokers) is a set. Halving needs points taken this round (§0). Each round's deck is shuffled from `roundSeed`, the game seed and the round number put through a mixer, so rounds are independent of each other. The stock is refilled the moment it empties (§0). `YanivRoundResult.halved` lists the seats whose score was cut in half; `YanivTable.lastPlaySeat` is who laid the play on the pile. An eliminated seat is dealt no cards. `YanivTable.isWellFormed` (`YanivGameState.swift`) refuses any table the engine could not have left between two decisions: 54 distinct cards across hands, stock and pile, hands of five at most, seat numbers in range, a round number and scores within bounds, rules within `callLimitRange` and `eliminationScoreRange`, active and eliminated seats that agree with their scores and hands, and a finished game with one seat left that won it (or, under rules without `lowestBustWins`, nobody left and no winner).
- **§3.3 (what is sent, and when).** A turn is sent when it passes to another seat. A failed call, and the call that ends the game, are sent at once. A **successful call is not**: the caller holds the lowest hand, so the caller starts the next round, and call and first discard are one turn and one message. Until that discard the caller sees a yellow note in the results panel and a banner on the table ("Your Yaniv isn't sent yet. Discard to start the next round."), VoiceOver is told the same, and the message that then goes out is summarised "Called Yaniv with N and won the round" and carries a "called Yaniv!" line on its bubble. Sending the round result on its own would need a hook in the base's `perform` and one more message a round (owner decision). Every message has a move summary (`willSend`): the discard by name, or the call and how it went. Measured length with sensible play: about 300 to 600 messages and 21 to 25 rounds a game at the standard rules; the largest message URL the table harness has produced is about 2,900 characters.
- **§3.2 (manager).** Input is `toggleSelection`, `chooseDrawSource`, `confirmDiscard`, `callYaniv`, `cancelSelection`. `selectionState` tells a finished discard from an unfinished run from cards that can never go together; `dimmedCardIDs` dims only cards that can't join the raised ones in any discard the hand allows (`canComplete`, at most 32 subsets). A draw choice is dropped when the raised cards stop being a discard. Raised cards, the draw choice and the turn's call results go through `stashExtra`/`restoreStashExtra`, so they survive closing the extension. **A round's results are owed until their panel has had its time**, on every device that sees the round scored: the caller's, the other players', a watcher's. The base writes down each step as it lands and never queues it again, so once the step that scored a round has landed, an extension closed before the panel or under it has nothing else left to bring the panel back. `didCommit(.roundScored)` therefore puts the round on file per session (`unshownRound`: the round's number and its results), and it comes off only when the view reports the panel shown (`roundResultWasShown(_:)`: after its dwell with nothing over it, or on Skip while it is up). Skip past a round that was not on screen yet keeps the last one skipped; Skip to the end of the game, and the end of the game itself, forget it, since the last screen has every score. `roundResultToShow` is what the view still owes: nil while the very step that scored the round waits in the queue (the extension closed before it landed, and the panel goes up once it does), once the game is over on screen, and when what is **on screen** is neither that round's end nor the round after it with the same scores (`ScoredRound.led(to:)`). It is judged against the table on screen and not the newest one, so a later message that has scored the next round as well shows this round's panel first and the next one's after it. Only someone with no turns to take (a watcher, a player who is out) can come back so much later that the message no longer reaches the round after the one they left; those results are not shown over a table that has moved on. A call that won is part of a turn that isn't over, so it lives in the mid-turn stash, which counts the steps shown: `noteProgress` writes the count down as they go by, so that a process ended without warning doesn't play them, and the panel, again. `isEliminated` is a seated player who is out of a game that goes on without them: the call that ends the game puts its losers over the limit one step before the game is over (the round's results are shown in between), and they are not "out", their cards stay where they are until the end screen; a seat that was out already stays out while those results are up.
- **§5 (game UI).** Top to bottom: opponents (one to four plates; four sit in two rows of two), the table (deck with its count, the play on the pile fanned so both ends show), a note line (round, score, the player's own hand total, tinted when it allows a call; or the unsent-call banner), the prompt on a line of its own, the utility row (rules, the Yaniv! or Play button in the middle, skip, card size), the hand. The prompt line (`YanivPromptLine`) has the table's whole width because beside a button its text was cut at the largest table text, and in German and Russian at the default size. It is as tall as the longest prompt needs at that width, text size and language, measured, so nothing moves from one prompt to the next; on a short phone the cards shrink for it down to 0.7 of their size, and after that the prompt and the unsent-call banner shrink as well (`YanivGameView.layout`), whole all the same. **The table is the draw control**: once the raised cards make a discard, a tap on the deck or on the first or last card of the pile's play chooses the draw (outlined, with a check mark at the corner of what shows of the card; middle cards dim), and Play sends it. The cards of a play lie at least 44 pt apart where the pile's room allows, because the first one is covered by the next; where the cards are too small for that, the first and the last one take taps in the empty felt on their free side as well, and where five cards leave no felt, the near edge of the second counts for the first. Every tap area is on the card before its tilt and rise, so a tap lands on what is drawn there; the row's icons and buttons take a tap over 44 pt. Raised cards of a set of three or more carry 1-2-3 badges, because their order decides which two the next player may take: under the corner index (the enlarged one too), by the edge that no neighbour covers. The results panel stands under the other seats' plates, over the button row and the hand if it needs them (`YanivPanelPlacement`; only one that is still too tall at its smallest text covers the plates), and while it is up Skip and the round's line are put away. It is laid out in the app's own language's direction, as are the unsent-call banner and the round's line, unlike the table. It names the caller, says "Asaf!" on a failed call, tags rows "+30 Asaf", "Halved" and "Eliminated", stays longer the more rows it has, waits for "Next" under VoiceOver and keeps VoiceOver to itself while it is up. Its numbers are always whole; seat names wrap, tags take their own line where they don't fit beside the hand's worth, and at the accessibility sizes the name has the panel's width. The waiting pill is for the lobby and for the other player's turn head to head: it stands in the open felt between the pile and the utility row (`YanivWaitingPlacement`), growing down over the row's empty middle if its text needs it, off the pile and the hand, and makes way for a results panel. In a group that is under way there is no pill and no dimming: the prompt line names the seat being waited on and its plate has a ring. An eliminated player keeps the table with a note where the hand was; someone without a seat sees a "Watching" badge in the middle of the utility row, where a player's button is, and a neutral end panel with the standings, under the plates like a round's results, which is not modal: it can't be put away, and the rules stay in reach. At the end the deck, the pile and the round's line are gone, so that nothing looks out from behind the win card. A deck of no cards has no count. The end screen names the winner by seat over every seat's score, and says so when the winner is over the limit too ("Everyone left went over 200, so the lowest score wins."). Seats are named by where they sit from the viewer (Left, Top Left, Top Right, Right Opponent at five seats), never by number. A card taken from the pile keeps its player's deck art until it lands. `YanivNarration.swift` holds the wording and posts a VoiceOver announcement as each step lands: another seat's discard and draw under that seat's name, the card the player drew from the deck, a call and whether it held, the new round, the winner; the player's own discard and pickup are not announced (they chose them), live or played back. `YanivText.swift` builds the results panel's content.
  - **Deals and arrivals.** Each hand, fan of backs and the pile's play sits in a `YanivDealt(deal:)` keyed by the round number: the cards there when a deal appears (the first one, and each `.roundBegan`) grow in one after another through `CribbageDealEntrance`, and a new round builds every card afresh, so a card that turns up in the same hand two rounds running is dealt in again. A card that arrives any other way (a draw into the hand or a fan, a discard onto the pile) gets `isDealing: false`: its flight covers its place until it lands, and it is simply there when the flight is taken away. A watcher's own-seat fan at the bottom hides its in-flight card and reports its slots like the opponents' fans.
  - **A turn picked up past its first step.** The step driver never assumes a queue starts at a turn's first step or belongs to another seat: the player's own turn is played back from the first step they hadn't been shown, and anyone's turn can resume at its draw when they left after its discard. A pickup that starts there has no anchor for where the card lay, so it leaves from that end of the pile as it lies now, in the deck it lands in.
  - **When a results panel goes up.** One place puts it up: the top of the step driver's loop (`runSteps`), which asks the manager for `roundResultToShow` before every step, the end of the game included. The step that scored the round only lands. Under a table notice ("Your move wasn't sent." and the others) the driver stops there, so neither the next deal nor the win screen passes a panel that hasn't been up, and it is started again when the notice goes. A notice, or the rules page, opened over a panel that is up stops its clock, and the panel has its whole dwell once they are gone. A message that arrives under a panel whose round is still owed leaves it where it is (`clearTransientState`): the restarted driver takes it over, so it doesn't go away and come back.
- **§6 (bubbles).** `YanivTranscript` picks the invite or the game bubble and shows a notice on the felt for a message that can't be read. The game bubble shows the viewer's hand (the pile's last play for a watcher or an eliminated player), the scores (text at two seats, coloured seat glyphs with numbers at three to five) and a line when the turn it reports ended a round with a call (`roundCaller`, in `YanivGameState.swift`: a seat that is not at the table is no caller, and `relativeSeat`/`seatName` take any Int without overflowing; the envelope's own check now refuses a recorded turn or a sender seat outside the table as well, and these bounds stay). The invite's "Joined" line stays one line above the cards at every text size, and VoiceOver reads the invitation and the count as the bubble's value. The scores stop growing at `.xxLarge`, past which three of them are wider than the bubble. The hand fan and the pile's row are pinned left to right like every fan in the app (in a right-to-left language a mirrored fan would cover each card's corner index with the next card); the scores line is text and follows the language. Captions: the winner "I won in Yaniv!", the loser of a two-seat game "You won in Yaniv!", everyone else "Game over!" (and everyone, for a game played to rules that left it without a winner); "Watching" and "Eliminated" for those who aren't playing. The finished game's mark is the shared `SeatedGameOverMark`.
- **§7.2 (rules).** Five pages: The Deal, Your Turn, Special Cards, Calling Yaniv, How to Win. They state the card values, the three kinds of discard and their minimum sizes, the order a discard lies in, jokers, aces low, the reshuffle, Asaf and what everyone scores, who starts the next round, halving, elimination and how a round that takes everyone left over the limit is settled. The call limit, the halving scores and the elimination score are read from `YanivRules.standard`, and the last page picks its final sentence by `lowestBustWins`.
- **§8 (strings).** New keys are written to a fragment and merged by `scripts/merge_strings.py`; nothing edits the catalog directly. "Yaniv" and "Asaf" stay as they are except in Hebrew and Thai.
- **§9 (verification).** `docs/yaniv/tools/engine-harness/run.sh [--games N]` (compiles the real `CardDef`, `SeatedTable`, engine and state files; scenarios, `WellFormed` malformed-table tests, fuzz in two styles, payload size), `docs/testing/table-harness/run.sh yaniv` (whole games through the real manager for chats of 1 to 6, with lost sends and lost devices; `YanivTableSim.swift` is its player: it builds runs as well as sets, lowers cards again, takes the draw back or moves it, changes the discard after choosing the draw and closes a results panel it was owed. Now and then it first makes a tap the game must refuse, through the functions the views call: a card, the deck, the pile, Play or Yaniv! while the table waits on someone else, is showing a move or is over; the deck or the pile before the raised cards make a discard; Play with no draw chosen; Yaniv! with a hand too high; either button a second time. If anything at all changes, its answer starts "BUG:", which fails the game; a refused tap is followed by a real one in the same call. In debug builds `postAnnouncement` also notes what it was handed in `YanivManager.simSpoken`, so a tester can read what VoiceOver would have said), `docs/yaniv/tools/manager-checks/run.sh` (the real manager at the moments the two harnesses don't look at: seat names for any seat number and a message doctored to name a caller that isn't at the table, who is "out" step by step through the last round of a game, every tap of a player who changes their mind, that a round's results have their time exactly once, before the next deal or the end of the game, on every device (the caller's after a call that won or was beaten; another seat's, whether or not it is next; a watcher's) wherever the extension closed (before the call was shown, under the panel, after it, after the new deal, after Skip, with the send failed, with the process ended unsaved) and whatever is opened next (the same message, a later one, one that brings the next round's end too, one that arrives under the panel), and that the player's own turn is played back from the first step they hadn't seen with each step said once; it builds with the table harness's stand-ins) and `docs/testing/typecheck.sh Yaniv` (and `--release`).

**Owner decisions, each a small change to reverse:** the game's length (`YanivRules.standard`: call at 5, out above 200; out above 100 roughly halves a game); the lowest score winning a round that takes everyone over the limit (`lowestBustWins`; the first version ended such a game with no winner, which the table harness refuses: it holds that a finished game has a winner); jokers in sets (`isValidSet`); the next round starting with the lowest hand, which is why a successful call waits for the caller's first discard; a set lying in tap order; Asaf costing only the caller; eliminated players staying to watch.
