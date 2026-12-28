# Euchre for DeckedOut: Implementation Spec (v1)

Repo: `/Users/sawyerchristensen/Documents/DeckedOut`. Extension sources: `DeckedOut MessagesExtension/` (EXT below).

**Euchre is Spades with a different rules core.** Spades (`docs/spades/SPEC.md`, code under `EXT/Games/Spades/`) and Hearts (`docs/hearts/SPEC.md`, `EXT/Games/Hearts/`) already ship in the same shape: V2-only, exactly 4 seats, trick-taking, identity-tagged step queue, per-seat frame registry, hand-results panel, 21-language l10n. Euchre is the partnership sibling, so it copies **Spades** first (2 teams, seat % 2, partner across) and borrows Hearts' "one seat decides at a time before play" pass-phase machinery for its bidding/discard phases. This spec says "same as Spades §N" wherever the mechanism is identical and spells out only what differs. Read the Spades SPEC first, then this. General maps: `docs/cribbage/maps/{game-view-layer,crazy8s-animation-pipeline,transcripts,menu-integration,manager-contract}.md` (`rules-and-scorer.md` is Cribbage-only; ignore it). There is no `docs/euchre/maps/`.

Single-pass v1. If a later task finds a bad call, fix this file directly.

## 0. Scope and decisions

- **iMessage-only, human vs human.** No AI opponent.
- **Exactly 4 players, fixed partnerships** (seats 0+2 vs 1+3, partners sit across). No 2/3/5/6-player variants. The ROADMAP line is "Euchre (4 players)".
- **V2-only, no V1 payload**, same reasoning as Spades §0: `createNewGameState` always builds a 4-seat lobby (seat 0 creator, seats 1-3 `unclaimedSeat`); `is1v1` is always `false`; no `EuchreGameState` (V1). No menu group-chat gate. The manager refuses to act (reports `.idlePhase`, `waitingForPlayers`) until `lobbyIsFull`.
- **Rules: standard 4-player Euchre**, spelled out here so nothing is guessed. No house-rule toggles in v1.
  - **Deck:** the 24 cards 9, 10, J, Q, K, A of each suit (drop 2-8). Ace is high. `Rank.rawValue` treats ace as low, so define `euchreStrength(_ rank:)`: `9 → 9, 10 → 10, jack → 11, queen → 12, king → 13, ace → 14` and never compare `rawValue`.
  - **Deal:** each seat gets 5 cards (`removeLast` from the shuffled 24, one at a time starting left of the dealer). The remaining 4 cards: the top one is the **up-card** (turned face up, public), the other 3 are the **kitty** (hidden, dead). The first dealer is seat 0; the dealer rotates left (`+1`) every hand, including a thrown-in hand.
  - **Bowers and trump.** Once trump `T` is named: the J of `T` is the **right bower** (highest trump), the J of the *same-colour* suit (hearts↔diamonds, spades↔clubs) is the **left bower** (second highest) **and counts as a trump card, not as its printed suit**. Trump order high→low: right bower, left bower, A, K, Q, 10, 9. Non-trump suits rank A K Q J 10 9 (a non-bower jack is a normal jack).
    - `effectiveSuit(of card:)` = `T` for the left bower, else `card.suit`. Every follow-suit and lead-suit comparison uses the effective suit (the left bower led is a trump lead; a player holding only the left bower as their trump must follow a trump lead with it).
  - **Bidding round 1 ("order up").** Starting left of the dealer, in turn, each seat either **passes** or **calls** the up-card's suit as trump (`.call(suit: upCard.suit, alone:)`); whoever calls becomes the **maker** and the round ends. If all four pass, the up-card is **turned down** and round 2 begins.
    - A round-1 call makes the dealer **pick up** the up-card (public — everyone sees it go into the dealer's hand) and then **discard** one card face-down (any of their 6 cards, including the one just picked up). Exception: if the dealer's partner is the maker **and goes alone**, the dealer sits out, so no pickup/discard happens and the up-card is dead.
  - **Bidding round 2 ("name trump").** Starting left of the dealer again, each seat either passes or calls **any suit except the turned-down suit** as trump. The dealer is **not** forced ("stick the dealer" is out of v1; see Notes): if all four pass a second time the hand is **thrown in** — no score, dealer rotates, redeal (a fresh seeded shuffle for `handNumber + 1`).
  - **Going alone.** Any call may carry `alone: true`: the maker plays without their partner, whose hand is set aside face-down (`sitOut = (maker + 2) % 4`). Tricks then have 3 cards. Defenders always play as 2 (defending alone isn't a v1 option).
  - **Play.** The seat left of the dealer leads the first trick (if that seat is `sitOut`, the next seat clockwise leads). Must follow the **effective** led suit if able; otherwise any card. Highest trump wins if any trump was played; otherwise the highest card of the led suit wins. The winner leads the next trick. Five tricks per hand; a `sitOut` seat is skipped in turn order.
  - **Scoring** (only one team scores per hand). `makerTricks` = tricks won by the maker's team:
    - `3` or `4` tricks → makers score **1**.
    - all `5` → makers score **2**, or **4** if the maker went alone (a "lone march"). (Going alone and taking only 3 or 4 tricks is still 1.)
    - `0`-`2` tricks → makers are **euchred**: defenders score **2**.
  - **Game end:** the first team to reach `winningScore = 10` wins, checked after the hand scores. Only one team can score in a hand, so there is never a tie. No "must win by calling" rule.
- **No separate scorer module** (same call as Spades). Trick resolution and hand scoring are a few lines each and live in the engine.
- **Game Center:** same as Spades §0 — wire `GameCenterManager.Achievement.firstWinEuchre` (`deckedout.first_win.euchre`) and `reportWin`; expect it to queue forever; the HUMAN side is App Store Connect.
- New `.swift` files and imagesets under EXT are picked up automatically. Don't edit `project.pbxproj`. Match house style (`motionSpeed`, `comment:` on every string, `withAnimation(...).speed(motionSpeed)`).

## 1. Architecture in one paragraph

Identical to Spades §1: a pure, deterministic, seat-indexed engine (`EuchreTable`) holds the whole game; players decide only `.pass`, `.call(suit:alone:)`, `.discard(Card)` and `.play(Card)`; everything else (pickup, trick resolution, scoring, next deal, throw-in) resolves inside `apply(_:by:)`, returning an ordered `[EuchreStep]`. Seeded shuffles (seed + hand number). A turn is the run of decisions one seat makes until the turn passes to a different seat; only then is a message sent carrying `table`, `turnStartTable`, `turnDecisions`. Receivers replay from `turnStartTable` and animate on a match, else snap to `table`.

## 2. Engine: `EXT/Games/Euchre/Logic/EuchreEngine.swift`

**Constraints** (same as Spades §2): `import Foundation` only; compiles standalone with `swiftc CardDef.swift EuchreEngine.swift main.swift`; no `Date`, no system randomness. Name the PRNG `EuchreSplitMix64`; prefix every file-level helper type with `Euchre` (top-level redeclarations collide across files even when `private`). Build the 24-card deck by filtering `CardDef`'s standard 52 (ranks `nine…ace`), not by editing `CardDef.swift`.

### 2.1 Types

```swift
enum EuchreDecision: Codable, Equatable {
    case pass
    case call(suit: Suit, alone: Bool)   // round 1: must be upCard.suit; round 2: must differ
    case discard(Card)                   // the dealer's post-pickup discard
    case play(Card)
}

enum EuchreRuleError: Error, Equatable {
    case wrongPhase, notYourTurn, illegalCall, illegalDiscard, illegalPlay
}

enum EuchreEvent: Equatable {
    case passed(seat: Int)
    case called(seat: Int, suit: Suit, alone: Bool, round: Int)   // round 1 or 2
    case upCardTurnedDown                                          // 4th pass of round 1
    case pickedUp(seat: Int, card: Card)                           // dealer takes the up-card (public)
    case discarded(seat: Int)                                      // hidden
    case thrownIn                                                  // 4th pass of round 2
    case played(seat: Int, card: Card)
    case trickWon(seat: Int, cards: [Card?])                       // 4 slots in seat order (the sitOut slot is nil)
    case handScored(result: EuchreHandResult)
    case newDeal(dealer: Int)
    case gameWon(team: Int)
}

struct EuchreHandResult: Equatable {
    let maker: Int
    let alone: Bool
    let trump: Suit
    let makerTricks: Int        // tricks won by the maker's team
    let defenderTricks: Int
    let scoringTeam: Int        // team that got points
    let points: Int             // 1, 2 or 4
    let euchred: Bool           // makerTricks < 3
    let scoresAfter: [Int]      // per team
}

struct EuchreStep: Equatable { let event: EuchreEvent; let after: EuchreTable }
```

### 2.2 `EuchreTable`

```swift
struct EuchreTable: Codable, Equatable {
    enum Phase: String, Codable { case biddingRound1, biddingRound2, dealerDiscard, playing, gameOver }
    static let winningScore = 10

    let seed: UInt64
    var handNumber: Int
    var dealer: Int
    var phase: Phase
    var hands: [[Card]]         // 4 seats, 5 at deal (dealer has 6 in .dealerDiscard)
    var upCard: Card?           // public; nil once the dealer has picked it up
    var kitty: [Card]           // 3 dead cards at deal; the dealer's discard is appended
    var passesThisRound: Int    // 0...3 within the current bidding round
    var trump: Suit?
    var maker: Int?
    var alone: Bool
    var currentTrick: [Card?]   // 4 slots
    var trickLeader: Int
    var tricksWon: [Int]        // per seat, this hand
    var scores: [Int]           // per team (index = seat % 2)
    var winningTeam: Int?
}
```

**Derived** (computed, not encoded):
- `team(of seat) = seat % 2`; `partner(of seat) = (seat + 2) % 4`.
- `sitOut: Int?` = `alone ? (maker! + 2) % 4 : nil`.
- `actor: Int?`: bidding phases → `(dealer + 1 + passesThisRound) % 4`; `.dealerDiscard` → `dealer`; `.playing` → first seat in `(trickLeader + i) % 4` that is not `sitOut` and has `currentTrick[seat] == nil`; `.gameOver` → `nil`.
- `trickSize = alone ? 3 : 4`; `trickNumber` = tricks completed this hand = `tricksWon.reduce(0, +)`.
- `effectiveSuit(of card) -> Suit` (needs `trump`), `ledSuit: Suit?` = effective suit of `currentTrick[trickLeader]`.
- `legalPlays(forSeat:) -> [Card]`: leading → every card; following → cards whose `effectiveSuit == ledSuit` if any, else every card. (The dealer's post-pickup 6-card hand is never played from.)
- `legalCalls(forSeat:) -> [Suit]`: round 1 → `[upCard.suit]`; round 2 → the three suits ≠ `upCard.suit` (the up-card is still stored while turned down, exactly so this works).
- `trickStrength(_ card, ...)`: right bower 100, left bower 99, other trump `euchreStrength` + 50, led-suit non-trump `euchreStrength`, anything else 0.

**Construction/shuffle.** `static func newGame(seed:)`: `dealer = 0`, `handNumber = 0`, `scores = [0, 0]`, deal hand 0. Shuffle as Spades §2.2: canonical deck order, `EuchreSplitMix64` seeded `seed &+ UInt64(hand) &* 0x9E3779B97F4A7C15`, own Fisher-Yates. `deal()` resets `hands` (5 each), `upCard`, `kitty`, `passesThisRound = 0`, `trump/maker = nil`, `alone = false`, `currentTrick`, `tricksWon = [0 ×4]`, `phase = .biddingRound1`; leaves `scores` alone.

### 2.3 `mutating func apply(_ decision: EuchreDecision, by seat: Int) throws -> [EuchreStep]`

Validate fully before mutating; on error the table is unchanged. Each step snapshots `self` after its mutation.

**Pass** (`.biddingRound1/2` only, `actor == seat`): `passesThisRound += 1`, emit `.passed`. On the 4th pass: round 1 → `phase = .biddingRound2`, `passesThisRound = 0`, emit `.upCardTurnedDown`; round 2 → emit `.thrownIn`, then `dealer = (dealer+1)%4`, `handNumber += 1`, `deal()`, emit `.newDeal`.

**Call** (bidding phases, `actor == seat`, suit in `legalCalls`): set `trump`, `maker = seat`, `alone`; emit `.called`. Then, round 1 and `sitOut != dealer`: append `upCard` to `hands[dealer]`, `upCard = nil`, `phase = .dealerDiscard`, emit `.pickedUp`. Otherwise (round 2, or round 1 with the dealer sitting out) → `beginPlay()`: `phase = .playing`, `trickLeader = (dealer+1)%4` advanced past `sitOut` if it lands there.

**Discard** (`.dealerDiscard`, `seat == dealer`, card in hand → else `illegalDiscard`): move the card to `kitty`, emit `.discarded`, `beginPlay()`.

**Play:** checks `phase == .playing`, `actor == seat`, card in hand and in `legalPlays`. Remove it, set `currentTrick[seat]`, emit `.played`. When `currentTrick` holds `trickSize` cards: winner = highest `trickStrength` (ties are impossible: the 24 cards are distinct); `tricksWon[winner] += 1`, `trickLeader = winner`, emit `.trickWon` (with the four slots), clear `currentTrick`. When `trickNumber == 5`, score the hand.

**Hand scoring.** `makerTricks = tricksWon[maker] + tricksWon[partner(maker)]`; apply §0's table; `scores[scoringTeam] += points`; emit `.handScored`. If `scores[scoringTeam] >= 10`: `winningTeam = scoringTeam`, `phase = .gameOver`, emit `.gameWon`. Else `dealer = (dealer+1)%4`, `handNumber += 1`, `deal()`, emit `.newDeal`.

**Replay helper.** `static func replay(from:decisions:by:expecting:) -> [EuchreStep]?` — copy `SpadesTable.replay`.

### 2.4 Invariants (enforced by the harness)
- **Card conservation:** the 24 cards appear exactly once across `hands`, `upCard`, `kitty`, `currentTrick`, and already-emitted `.trickWon` events (kitty grows to 4 only after a discard; the dealer's hand is 6 only in `.dealerDiscard`).
- Whenever `actor != nil` in `.playing`, `legalPlays` is non-empty. In bidding, `legalCalls` is non-empty.
- `sitOut` never acts and never holds a card in `currentTrick`; alone tricks resolve at 3 cards; the hand always resolves after 5 tricks.
- The left bower follows/leads as trump (scenario: trump hearts, J♦ led → hearts must be followed; a player with J♦ and no other hearts must play it; a player with J♦ and diamonds may **not** treat J♦ as a diamond to follow a diamond lead).
- Scores only increase, one team per hand; exactly one of `{1, 2, 4}` (makers) or `2` (defenders) is awarded.
- Determinism, JSON round-trip equality, replay equality for every turn, last step's `after == self`.
- Termination: random legal play ends; fuzz allows up to 80 hands (10 points, ~1-2 per hand). The fuzz must include forced throw-ins (all pass twice) and alone hands.

Named harness scenarios: round-1 call → dealer pickup + discard → play; round-1 call by the dealer's partner alone (no pickup); all-pass round 1 → round 2 call (turned-down suit rejected); all-pass twice → throw-in and dealer rotation, scores unchanged; right vs left bower vs ace of trump; left bower as led trump; lone march (4); march (2); euchre (defenders +2); made-with-3 (1); a game-ending hand.

## 3. Payloads and turn model: `EXT/Games/Euchre/Logic/EuchreGameManager.swift` + `EuchreGameState.swift`

Same as Spades §3 with these substitutions. Model the file on `SpadesGameManager.swift`: identity-tagged `PendingStep` nested in the manager, `stepsGeneration`, `newestSent` guard, mid-turn stash `"midTurn_\(sessionID)"` tagged by `turnNumber`, join keys `"euchre_joined_"`, `unclaimedSeat`, `lobbyIsFull`/`waitingForPlayers`.

### 3.1 V2 state
`EuchreV2GameState: Codable, V2GameState` — the same fields as `SpadesV2GameState` (`schemaVersion`, `sessionID`, `turnNumber`, `seats: [UUID]`, `seatCardBacks`, `table: EuchreTable`, `turnStartTable`, `turnDecisions: [EuchreDecision]`, `lastActorSeat`), with `deck`/`discardPile` reporting `[]` (keeps MVC's generic caption fallback), `hands { table.hands }`, `currentSeatIndex { table.actor ?? 0 }`.

### 3.2 Manager surface differences
- `TurnPhase`: `animationPhase, biddingPhase, discardPhase, playPhase, idlePhase, gameEndPhase` (priority as Spades; `biddingPhase` covers both rounds; `discardPhase` is only the dealer's own turn, and only when the viewer is the dealer).
- Local UI state (not sent): `@Published var pendingAlone = false` (the "Go alone" toggle on the bid bar) and `@Published var pendingDiscard: Card?`. Actions: `pass()` (guard `biddingPhase`), `call(_ suit:)` (guard `biddingPhase && legalCalls.contains(suit)`, sends `pendingAlone`, then clears it), `selectDiscard(_:)` (guard `discardPhase`; toggles `pendingDiscard`; haptic `playCardReorder()`), `confirmDiscard()` (guard non-nil → `perform(.discard(...))`, clear), `play(_:)` (guard `playPhase && playableCardIDs.contains(card.id)`, else `playErrorFeedback()`).
- Derived: `viewerSeat`, `myTeam`, `partnerSeat`, left/right opponent seats, `displayedPlayerHand` (fixed suit-then-rank sort; **trump-aware once trump is named**: the left bower sorts with the trump suit and the trump suit goes first, so the hand reads the way it plays; before that ace-high), `playableCardIDs`, `isDealer`, `viewerIsSittingOut`, `teamScores`, `myTeamScore`, `trumpSuit`, `makerSeat`.
- `GameEngine`: `isGameOver`, `playerHasWon { table.winningTeam == myTeam && mySeat != nil }`, `opponentHasWon`. `revealGameEnd()` records `WinTracker.shared.recordWinOnce(for: "Euchre", sessionID:)` only when `playerHasWon`.
- Send gate in `perform` is the shared `if next.actor != mySeat { sendGameState() } else { stashMidTurn() }`. A round-1 call by seat X followed by the dealer's pickup/discard is two different actors (unless X is the dealer), so the call is one message and the dealer's discard + first lead is the next. A sitting-out viewer has no decisions: their device only replays.

### 3.3 Message flow and volume
- Bidding: 1-8 single-decision messages (one per pass/call), then the dealer's discard. Play: as Spades (a trick winner keeps acting into the next trick). Roughly 10-16 messages a hand; a 10-point game runs ~6-12 hands, so **~100-200 messages per game**, between Spades and Hearts. `EuchreTable.winningScore` is one constant if a shorter game is wanted.
- Payload size: assert `url.absoluteString.count < 4000` for a worst-case state (same method as Spades §9). The table is smaller than Spades' (24 cards).

### 3.4 Loading, creation, join
Copy Spades §3.4/§3.5 with Euchre names: V2-only decode, replay whenever `lastActorSeat != mySeat`, game-over `revealGameEnd` guard, `resetToInit()` checklist (add `pendingAlone = false`, `pendingDiscard = nil`), `createNewGameState(seats:)` always 4 seats with seat 0 creator, `joinGame`/`getJoinData` with `"euchre_joined_"`, all decisions gated on `lobbyIsFull`.

## 4. MessagesViewController and other integration edits

Follow `docs/cribbage/maps/menu-integration.md` and mirror the Hearts commits (H3/H4a/H4b are the exact site list). Euchre values:
1. `GameType.euchre` after `hearts`, before `unknown`; raw value `"euchre"`.
2. `decideTranscriptView`: `case .euchre` V2-only — `EuchreV2GameState`; `seats.contains(EuchreManager.unclaimedSeat)` → `EuchreTranscriptInvite`, else `EuchreTranscriptV2`; else the generic error.
3. `presentGameView`: `EuchreManager` / `EuchreRootView(game:)`.
4. `createGame`: `.euchre`, `activeGameEngine = EuchreManager.shared`, image `"EuchreDefault"`, caption `NSLocalizedString("Let's Play Euchre!", comment: "Euchre invite caption/summary")`. No `is1v1` gate.
5. `sendGameMove`: win `"I won in Euchre!"` / `"You won in Euchre!"`; turn `"Your turn in Euchre!"`, image `"EuchreDefault"`.
6. `sendJoinMessage`: `"Joined Euchre!"`, `"EuchreDefault"`.
7. `loadGameStateToMemory`: `case .euchre`.
8. `WinTracker.totalWins`: add `"Euchre"`.
9. `GameCenterManager.Achievement`: `firstWinEuchre = "deckedout.first_win.euchre"` plus `syncAchievementsWithWinCounts()`.
10. `RulesView`: title `"Euchre Rules"`, pages §7.2.
11. `MainMenuView`: `availableGames` `MenuGame(type: .euchre, title: "Euchre")`, submenu case (`cribbageSubmenuView` with the hand-size picker hidden, as Spades/Hearts), `titleTextName` `"euchreTitleText"`, `artName` `"euchreArt"`, send-reminder / `cardsAnimatedAway` / pulse gates learn `.euchre`.
12. `DeckInviteChant`: `.euchre` case.

## 5. Game UI: `EXT/Games/Euchre/UI/`

Portrait iPhone (width 375-440), respect `extensionWidth`. Start each file from its Spades sibling; differences only:

- **`EuchreRootView.swift`** — copy `SpadesRootView`.
- **`EuchreGameView.swift`** — orchestrator (layout, frame registry keyed by `EuchreFrameSlot`, flying cards, step driver, rules button). Step driver mechanics as Spades §5.3 (`stepTask` restarted on `stepsGeneration`, per-event dwell ÷ `motionSpeed`).
- **`EuchreOpponentsView.swift`** — 3 face-down fans of 5 (left, across = partner, right); partner tinted like Spades. A **trump/maker badge** on the maker's plate (suit glyph, "Alone" when applicable) and a dealer chip on the dealer's plate; to-act ring as Spades; a sitting-out seat's fan is dimmed/empty.
- **`EuchreTrickView.swift`** — copy `SpadesTrickView` (seat-relative slots; the sit-out slot stays empty).
- **`EuchrePlayerHandView.swift`** — 5-card fan (6 for the dealer while discarding). Two modes: `.discardPhase` a tap selects (raised, `pendingDiscard`); play phase a tap plays if legal, illegal cards dimmed (Spades treatment). A viewer sitting out sees their hand dimmed.
- **`EuchreBidBarView.swift`** — replaces `SpadesBidSheetView` in the utility row during `.biddingPhase` when it's the viewer's turn: round 1 → "Pass" and "Order up" (naming the up-card's suit glyph); round 2 → "Pass" and three suit buttons (turned-down suit absent); a "Go alone" toggle bound to `pendingAlone` beside the call buttons. Scale+opacity entrance as Spades' bid bar. When it isn't the viewer's turn, the waiting overlay/utility row shows whose turn it is.
- **`EuchreDiscardBarView.swift`** — for the dealer after pickup: "Discard" confirm button enabled once a card is selected (mirrors Hearts' pass bar). Non-dealers see "Dealer is discarding…".
- **`EuchreUpCardView.swift`** — center-table dressing during bidding: the kitty as a small face-down stack with the up-card face-up on top; on turn-down it flips face-down and shifts aside; after a call it flies to the dealer (pickup) or fades. Persistent **trump badge** (suit glyph + maker seat) in the trick area once trump is set.
- **`EuchreScoreBoardView.swift`** — 2 lanes (viewer's team first) with the score out of 10, tricks won this hand, and a "target 10" progress fill (model on `SpadesScoreBoardView`; no bag badge).
- **`EuchreHandResultsOverlay.swift`** — copy `SpadesHandResultsOverlay`: headline by kind (`Made it`, `March!`, `Alone march!`, `Euchred!`), points awarded and to whom, new totals; tap/`Next`, 2.6s dwell. A throw-in shows a brief "Everyone passed" banner instead (no panel).
- **`EuchreText.swift`** — string helpers (`String(localized:comment:)`), suit names, seat naming, `handResultsContent`.
- **`EuchreViewComponents.swift`** — `EuchreFrameSlot`: `playerCard(Int)`, `opponentSlot(seat:index:)`, `trickSlot(seat:)`, `kittySlot`, `upCard`, `teamLane(relativeTeam:)`. Reuse `CribbageCardAnchor`, `reportsCribbageAnchor`, `CribbageSpace`, `CribbageDealEntrance`, `RotatedHandLayout`, `CribbageSeatStyle` (team 0 red/circle, team 1 blue/square) as Spades did.

Layout, top to bottom: opponents; scoreboard; table center (trick, or kitty + up-card during bidding; trump badge); utility row (rules button + bid/discard bar); hand.

Step durations (÷ `motionSpeed`):

| Event | What happens | Duration |
|---|---|---|
| `.passed` | The seat's badge shows a brief "Pass" pill | 0.4 |
| `.called` | Badge pops on the maker: trump suit glyph (+ "Alone"); the sit-out partner's fan slides away | 0.7 |
| `.upCardTurnedDown` | Up-card flips face-down | 0.5 |
| `.pickedUp` | Up-card flies to the dealer's fan | 0.6 |
| `.discarded` | One face-down card leaves the dealer's fan for the kitty | 0.4 |
| `.thrownIn` | "Everyone passed" banner; cards sweep in | 0.8 |
| `.played` | Card flies to the trick slot, flips face-up if from an opponent | 0.5 |
| `.trickWon` | Glow on the winning card; the cards sweep to the winning team's lane | 0.7 |
| `.handScored` | Results panel, tap to advance | 2.6 |
| `.newDeal` | Panel dismisses, staggered deal-in + deal sound | 0.7 |
| `.gameWon` | — | 0.2 |

Win screen: the Spades `WinScreenView` usage with the score line `"%lld to %lld"` (winning team first) — same string as Spades' if it exists, else new with a comment.

## 6. Transcripts: `EXT/Games/Euchre/TranscriptViews/`

Mirror Spades §6 (V2-only): `EuchreTranscriptInvite`, `EuchreTranscriptInviteHand`, `EuchreTranscriptV2`, `EuchreTranscriptPlayerHand` (copy `SpadesTranscript*`). Differences: game over uses `winningTeam == viewerTeam` (`"I won in Euchre!"` vs `"You won in Euchre!"`); otherwise the viewer's remaining hand (a sit-out viewer or watcher sees none), caption `"Your turn in Euchre!"`, `isWaiting: table.actor != viewerSeat`, and a compact score line `"Your Team %lld · Opponents %lld"` (reuse Spades' key if it exists). The trump suit, once named, shows as a small glyph next to the score line.

**Invite chant:** `DeckInviteChantGame.euchre` with `var euchre = ["EUCHRE"]` (6 wide, fits the 5-wide-lead Latin locales; the 4-wide leads en/da/tr need a 4,4 split e.g. `[" EUC", "HRE!"]`, same width rules as Spades'/Hearts' chants in `menu-integration.md` §19). "Euchre" is an untranslated proper name in nearly every language, so per-locale forms mostly keep the Latin glyphs; only ja/ko/zh/ru need a transliteration or the English fallback (as hi/vi did for Spades/Hearts).

## 7. Menu, rules, assets

### 7.1 MainMenuView
`availableGames` append `MenuGame(type: .euchre, title: "Euchre")`. Submenu is the deck stack (`cribbageSubmenuView`), hand-size picker hidden (fixed 4 players/5 cards). Gates as §4.11.

### 7.2 RulesView euchre pages
```
title: "Euchre Rules"
1 (.custom("colored.rectangle.stack.3d.up"), "The Deal", "Four players in two teams play with a 24-card deck (9 through Ace). Each player gets 5 cards and one card is turned face up.")
2 (.system("suit.spade.fill"), "Choosing Trump", "Each player may order up the turned card's suit as trump or pass. If all pass, they may name a different suit. You can go alone without your partner for extra points.")
3 (.system("suit.club.fill"), "The Play", "Follow suit if you can. Trump beats everything, and the Jack of trump (the right bower) and the other Jack of the same color (the left bower) are the two highest trump.")
4 (.crown.fill, "How to Win", "The team that picks trump needs 3 of the 5 tricks: 1 point, or 2 for all 5. If they fall short they're 'euchred' and the other team gets 2. First to 10 points wins!")
```
`The Deal`, `The Play`, `How to Win` already exist as titles; the descriptions and `Choosing Trump` are new strings.

### 7.3 Assets (placeholders; final art is a HUMAN task)
- `gameCardArtElements/euchreTitleText.imageset` — 682×1023 RGBA, stacked bold-serif "Euchre" top-left plus 180°-rotated copy (like `heartsTitleText`; English only).
- `gameCardArtElements/euchreArt.imageset` — 682×1023 RGBA, a single dark "J" jack glyph, mostly transparent.
- `transcript/EuchreDefault.imageset/EuchreDefault.png` — 1080×720 RGB no alpha, four white cards (with a J) on felt.
Build them with PIL as Spades/Hearts did.

## 8. Localization
Same process and tooling as Spades §8 (`docs/cribbage/tools/l10n/extract_new_keys.py` / `merge_strings.py`; entries under `docs/euchre/l10n/` as `eNx_build.py`; rebuild after each merge). The game name "Euchre" stays as-is in every language (no translated name exists; note the chant caveat in §6). New vocabulary:
- Captions (manual keys): `Let's Play Euchre!`, `Your turn in Euchre!`, `I won in Euchre!`, `You won in Euchre!`, `Joined Euchre!`; Voice Control labels `Euchre game`, `Euchre card game`, `Euchre Invite`, `Euchre Game Invite`.
- Bidding: `Pass` (existing Hearts key — reuse only if the sense matches; Hearts' is "hand cards over", this is "decline", so coin a separate key), `Order up`, `Go alone`, `Alone`, `Trump: %@`, `Waiting for %@ to call…`, `Dealer is discarding…`, `Discard`, `Confirm discard`, `Everyone passed`, suit names (reuse existing suit keys).
- Results: `Made it`, `March!`, `Alone march!`, `Euchred!`, `+%lld`, `Euchre Rules`, `Choosing Trump`, the four rules descriptions, score-line strings reused from Spades where the text matches.
- Method as Spades/Cribbage: real card-game vocabulary per language ("trump" = each language's word already used in Crazy 8s/other keys where one exists; "euchre" as a verb has no translation, so render it as "beaten/set" for meaning; flag coinages for native-speaker review).

## 9. Verification
- Engine harness at `docs/euchre/tools/engine-harness/` (`run.sh`, `tests/{Support,Scenarios,Fuzz,main}.swift`) modeled on Spades'. Named scenarios and invariants per §2.4; fuzz ≥2000 games; random-legal calls (a hand-strength heuristic so games converge, as Spades' fuzz bidding), discards and plays.
- Payload size check `< 4000` (§3.3).
- `xcodebuild` Debug/iphonesimulator, `CODE_SIGNING_ALLOWED=NO`, green with no warnings.
- Simulator play-through (E9) — blocked on the iMessage-send HUMAN task: invite → 4 joins → round-1 pass/order-up → dealer discard → a full hand → results panel → next deal → an alone hand and a throw-in (construct directly if they don't occur) → win screen (construct directly, 10 points isn't reachable by hand).

## Notes / possible later amendments
- "Stick the dealer" (dealer must name trump in round 2), defending alone, "no-trump"/loner variants, 32-card (7-8 included) decks, 5/6-player Euchre and "bid 3/4 for 2/4 points" scoring are all deliberately out of v1.
- Dealer sitting out (partner alone after an order-up) skips the pickup so the up-card is dead: confirm that reads fine once built.
- Bidding is one seat per message because iMessage state can't be extended by two devices at once.
