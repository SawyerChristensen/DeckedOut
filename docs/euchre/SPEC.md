# Euchre for DeckedOut: Implementation Spec (v1)

Repo: `/Users/sawyerchristensen/Documents/DeckedOut`. Extension sources: `DeckedOut MessagesExtension/` (EXT below).

**Euchre is Spades with a different rules core.** Spades (`docs/spades/SPEC.md`, code under `EXT/Games/Spades/`) and Hearts (`docs/hearts/SPEC.md`, `EXT/Games/Hearts/`) already ship in the same shape: V2-only, exactly 4 seats, trick-taking, identity-tagged step queue, per-seat frame registry, hand-results panel, 21-language l10n. Euchre is the partnership sibling, so it copies **Spades** first (2 teams, seat % 2, partner across) and borrows Hearts' "one seat decides at a time before play" pass-phase machinery for its bidding/discard phases. This spec says "same as Spades §N" wherever the mechanism is identical and spells out only what differs. Read the Spades SPEC first, then this. General maps: `docs/cribbage/maps/{game-view-layer,crazy8s-animation-pipeline,transcripts,menu-integration,manager-contract}.md` (`rules-and-scorer.md` is Cribbage-only; ignore it). There is no `docs/euchre/maps/`.

Single-pass v1. If a later task finds a bad call, fix this file directly. **§10 at the end amends §2, §3, §5, §6, §7 and §9**: the game now runs on the shared table base, and where the two disagree §10 is right.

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

## 10. On the shared table base (amends §2, §3, §5, §6, §7, §9)

Euchre no longer carries its own copy of the turn machinery. `EuchreManager` is a `TableSession<EuchreTable>` (`EXT/Utility/TableSession.swift`) and its payload is `SeatedEnvelope<EuchreTable>` (`EXT/Utility/SeatedTable.swift`): loading, replay, catch-up over several turns, the lobby, resend, the mid-turn stash, watchers and the "update needed" and "can't be read" notices all live there and are the same for every table game. Hearts is the reference port. What is left in `Games/Euchre/Logic/`:

- **`EuchreEngine.swift`**: the rules, unchanged, plus three things that travel in the table:
  - `targetScore` (default `EuchreTable.winningScore`, 10). The score a game is played to belongs to the game, not the app, so a shorter game is `newGame(seed:targetScore:)` and nothing else; every device plays to what the table says.
  - `pickedUp: Card?`: the up-card the dealer took, kept for the rest of the hand (reset by `deal()`). Everyone saw it go, so a player who opens the game three turns later can still see it (the chip at the trick's top right).
  - The shuffle seed is now mixed before use: `EuchreSplitMix64(seed ^ (hand &* 0xD1B5_4A32_D192_ED03))`, one draw of which seeds the generator that shuffles. The old `seed &+ hand &* γ` made hand `n` of seed `s` the same deal as hand 0 of seed `s + nγ`.
  - `handNumber` only feeds the shuffle, and it starts over at `EuchreTable.handLimit` (100,000; a real game has a few dozen hands). `isWellFormed` refuses a hand number from there up, so every table the engine deals is one a message may carry: a doctored message at hand 99,999 used to deal a hand 100,000 that every device then refused.
- **`EuchreGameState.swift`**: `typealias EuchreV2GameState = SeatedEnvelope<EuchreTable>` and `EuchreTable.isWellFormed`, the shape check every received table passes before anything reads it (array lengths, seats and counts in range, no card twice, no card under a 9, the phase's own shape, a finished game's scores). A table that passes it can be played to the end without a trap: the engine harness mutates real tables and proves it.
- **`EuchreGameManager.swift`**: `seatCount(forChatOf:)` is 4 for a chat of four or more and `nil` below that (Euchre can't be started in a smaller chat), `newTable`, `seatWon` (the seat's team), the win record, sounds, haptics and VoiceOver announcements per step (`didCommit`), the bid/discard input the stash keeps (`pendingAlone`, `pendingDiscard`), the message summary (`lastMoveSummary`), and the actions.
- **`EuchreText.swift`** (moved here from `UI/`, Foundation and UIKit only, so the table harness compiles it): seat and team names, the status line, the bid prompt, the message summary, the announcements.
- **`EuchreTableSim.swift`** (DEBUG): `TableSimPlayable`, one tap per call, for `docs/testing/table-harness`.

**Seats and teams.** The base hands seats out with `SeatedLobby.claimOrder(seatCount: 4, firstActor: 1)` = `[2, 3, 0, 1]`: whoever starts the game sits in seat 2, and the fourth person in takes seat 1 and bids first, so the game begins the moment the table fills. Teams are still `seat % 2`, which makes the **1st and 3rd people in partners against the 2nd and 4th**. The rules page, the invite bubble and the join screen all say so, and a harness scenario (`joinOrderMakesTeams`) fails if the claim order ever stops alternating teams. Nothing may assume the creator is seat 0.

**What the table shows now (§5).** No waiting pill or dimming once the game is on: the utility row names who the table is waiting for ("Waiting for Left Opponent…", "Dealer is discarding…", "Your partner is going alone. You sit this hand out.") and the to-act plate is ringed (the ring goes round the whole seat: the side seats move down with it, `EuchreOpponentsView.seatView`). The pill remains for the lobby only, on the bare felt between the kitty and the button row; on a phone too short for that it lies over the row, never over the kitty or the player's cards (`waitingPillOffset`). While bidding, the utility row is Pass plus the call buttons ("Pick it up" for the dealer), with the prompt ("Make Hearts trump?") and the "Go alone" toggle on a line above it; the card-size button steps aside. The trump badge and the picked-up chip sit beside the trick, not under the partner's card. The turned-down card stays face up, darkened and slid aside. A finished trick is held 0.8 s; the hand results stay 4 s, or until "Next" under VoiceOver and when the viewer bids first on the next deal; that time stands still under a notice and behind the rules. The viewer's own deal is marked beside their hand. The win screen speaks for the team ("Your team won!", "Your opponents won!", "7 to 10"); a watcher gets "Team 1 won!" and no win or loss.

The dealer's prompt ("Choose a card to discard") is a line of its own along the trick's near edge, where the bid's prompt lies; the utility row under it holds only the Discard button, which is disabled until a card is raised. With Button Shapes on, the rules and card-size buttons stay icons in their shapes (as Golf's), so the row's middle keeps its width.

**Tap targets (§5).** Everything Euchre draws to be tapped answers in 44 points at least: `EuchreButton` pads what is drawn, takes the tap there, and gives the room back outside the button, so rows look and measure the same. Neighbours in the bid bar share the gap between them; the "Go alone" toggle takes its extra room above, over the empty table. (The card-size button is shared, `CardSizeButton`, and is drawn at the row's icon size.) A card in the hand takes its tap on the card itself, before it is turned, dropped or raised, so the card under the finger is the one that answers. The results panel is modal for VoiceOver while it is up.

**Text size.** The table stops growing at `accessibility1` (`EuchreGameView.tableTextLimit`), and a few parts sooner because of the room they have: the seat captions and the two marks beside the trick (trump and who named it, the card the dealer took) at `xLarge`, the status line, the two prompts and the lobby's pill at `xxLarge`, the bid and discard bars at `xxxLarge`. Whatever is capped shows in the large content viewer. `layoutScale` takes the score board, the seat captions and the button row at their scaled heights (each clamped), so the cards give way to larger text, down to 0.6 of their design size. In a language where an opponent's name would have to shrink by more than a fifth to fit its third of the table ("Adversaire de gauche"), the two side seats' names take two lines, and the sum counts the third line (`EuchreSeatCaption.wraps`). Where large text on a small phone makes the "Go alone" toggle taller than the felt under the kitty, the kitty moves up by the difference.

**Someone watching** sits "in" seat 0. Where a player's hand would be they see that seat as the other three are shown: face-down cards under its caption (name, dealer mark, "Pass", trump named), ringed on its turn, with cards flying from it and VoiceOver reading its count and state. The "Watching" badge stands above that seat, in the room a player's hand would have needed: it covers nobody's cards. The utility row tells them who the table is waiting for, by seat number ("Waiting for Player 2…").

**What VoiceOver hears.** Each step says what happened as it lands (`EuchreManager.announcements(for:justTapped:)`, posted from `didCommit`): "Left Opponent: Pass", "Partner: Trump Spades, alone", "Up-card: Turned down", "Left Opponent: Picked up Jack of Hearts", "Right Opponent: King of Clubs", "Partner took the trick", "Dealer: You" with the new up-card, and as the game ends "Your team won!" / "Your opponents won!" ("Team 1 won!" for someone watching). A scored hand is read from its panel, which takes the focus and waits for "Next".

A pass, call or card the viewer has just tapped is not read back to them. The same step **played back** is: the base shows a player what was left of their own last turn whenever the extension closed before it had played out, and it closes on every send for anyone with VoiceOver, Switch Control, AssistiveTouch, Speak Screen or Speak Selection on. So their next open begins "You: Queen of Hearts", then what the others did. The manager tells the two apart by keeping the steps its own taps queued (`tappedSteps`, dropped whenever the queue is replaced or skipped). Nothing else in the views needs to: a played-back card flies from the viewer's own hand like any card of theirs.

**A step that has landed never comes back.** The base writes down how far this device has watched, as (turn, step), each time a step lands, whoever's turn it is; the next open, on the same message or a later one, starts at the first step it has not shown. So the queue can open on any step of any turn: a trick to sweep, a hand to score, a deal, the dealer's pickup. (Euchre's longest turn is two decisions and six steps: the hand's last card, `played`, `trickWon`, `handScored`, `newDeal`; then the same seat bids first on the new deal and orders up, `called`, `pickedUp`.) Nothing in the manager or the views looks for a turn's first decision, and each of those tables is one the step driver already draws between two steps. What a step leaves on screen after it has landed is the game's own to remember: Euchre has two such things, the results panel and the "Everyone passed" banner.

**The results panel has its time exactly once.** It stays up long after `handScored` has landed, so the manager keeps the result as owed from the moment that step lands (`unshownHandResult`, on file under `euchre_handResult_<session>`) until the view says the panel has been up for its time or was sent away (`handResultWasShown(_:)`). Whoever closes with the panel up, on anybody's turn and watchers included, gets it back first thing on the next open, whichever message that is; whoever closed before the step landed still has the step queued, and its panel with it. The step driver has one place that shows a panel (`runSteps`: anything owed goes up before the next step is taken), so there is no second way in. `owedHandResult` is the result only while it is still the last hand: every scored hand changes the score, so a record whose `scoresAfter` isn't the score on the table is out of date (a newer hand was scored more turns ago than a message carries, and its result is on the score board), and a finished game has its win screen. A bid or a card played ends the claim too. A message that arrives with the panel up replaces the queue and leaves the panel where it is, with the time it had. Under a notice ("Your move wasn't sent.") the panel is taken down, and goes up again with its whole time once the notice is gone.

The "Everyone passed" banner is all there is to see of `thrownIn`, so that step lands when the banner goes, not when it comes: closing on it leaves the step queued, and the banner is shown again.

**"Your turn!"** is said as the step that hands the viewer the turn lands. When no step lands (the table opens with nothing left to replay, or Skip jumps past them all) the step driver says it instead, once, or who won if the game is over (`announceStanding()`). A driver that was cancelled before it ran (Skip bumps both queue generations, and SwiftUI may start a driver for the first before the second restarts it) says nothing and takes nothing.

**Skip** jumps past a hand's results panel with everything else, but the last hand scored among the skipped steps is owed its panel like any other (`skipPendingSteps()` keeps it), and it goes up once the table has settled: until it is tapped, the player acts, or 4 s pass; under VoiceOver until "Next". Skipping while a panel is up counts as having seen that one. A skipped end of the game has the win screen instead.

**Cards that reach a fan (§5).** `CribbageDealEntrance` grows a card in, one after another, at the moment its view is made. That is a deal. Each fan (`EuchrePlayerHandView`, `EuchreFaceDownFan`) takes `EuchreManager.dealKey` (the hand number, with the seat the table is seen from) as its identity, so every new hand makes every card view afresh and deals it in, whatever the seat held before: `Card.id` is the card itself, a seat that sat a lone hand out still holds its five when the next deal comes, and so does everyone after a hand that was thrown in. The fan remembers which deal it has dealt in (`dealtKey`, set in the pass after the fan appears), and a card that joins that deal later is given `isDealing: false` and no insertion transition: it is simply there. One step does that, `pickedUp`: the up-card the dealer takes. Its flight ends where the fan is about to open a place for it (`pickupTarget`: where it sorts in the viewer's hand, which `placeInDisplayedHand(of:)` gives, between the two cards that will be its neighbours; the new slot past the end of another seat's fan), the step commits as the flight is removed, and the card is in the hand. Before this it landed on the hand's right end, vanished, and grew in again up to 0.3 s late at the place it sorts to, which for a trump card is on the left. A card played to the trick has always landed this way (`EuchreTrickView`, `.transition(.identity)`); the discard goes to the kitty, which has no entrance and leaves the table with the same step. A table that jumps with no step (Skip, or a message more turns ahead than it carries) is not a deal either: within the deal on screen the cards are just where they now are, and across deals the key has changed.

**Bubbles (§6).** The caption is worded for whoever is looking: "I won in Euchre!" for the winners, "Game over!" for everyone else in a finished game, "Your turn in Euchre!", "Waiting for Partner…", or "Watching". The invite shows who has joined and the team rule. While the game is on, the bubble shows the viewer's own hand; someone with no cards to play (watching, sitting out while their partner goes alone, or done with their last card) sees what is on the table instead, and there is always something (`EuchreTranscriptV2.felt`): the up-card while trump is being decided (darkened once it is turned down), the trick in the order it was played, the trick just taken until the next is led, and before the first lead a sitting-out player's own five cards, darkened as on the table, or for a watcher the card the dealer took, or the trump that was named. The score line under it is on a dark capsule as in Hearts, on two lines with a team on each where one is too narrow, so a team's points are never what is cut off. A finished game shows `SeatedGameOverMark` (trophy, loss mark, or the flag for someone who only watched) with the final score under it. A message that can't be read is a felt bubble of the usual size saying so ("Update the app to keep playing" when a newer version wrote it), as in Hearts and Spades.

**Rules pages (§7.2)** are now five: The Deal (with how teams form), Choosing Trump (order left of the dealer, the dealer's pickup and discard, the redeal after two rounds of passes), Going Alone (a lone sweep scores 4), The Play (who leads, the left bower is a trump), How to Win. The text in `RulesView` is the source; keep it equal to the engine.

**Verification (§9).**
- `docs/euchre/tools/engine-harness/run.sh [--games N]`: scenarios, the fuzz to 10 and to a target of 5, and `tests/Payloads.swift` (named malformed tables are refused; mutated real tables that still pass `isWellFormed` are played on with every derived value read).
- `docs/testing/table-harness/run.sh euchre --games 40 --players 2,3,4,5,6 --seed N`: whole games through the real manager across simulated devices, with lost sends, lost devices and multi-turn catch-ups. Chats of 2 and 3 report `notCreatable`. The simulated player (`EuchreTableSim.swift`) also makes taps the game has to refuse, through the functions the views call: a card the trick doesn't allow (which must put the follow-suit hint up, on the status line and to VoiceOver), a card tapped during the bidding, out of turn or after the end, Discard with nothing picked, the same button a second time, and a second card while the first is on its way (whoever takes the trick leads the next, so the engine alone would take it). If any of them changes the table, the queue, the turn or what is picked, or puts the follow-suit hint up where it doesn't apply, or a turn is sent with no summary, it answers `BUG: …` and the game fails. A refused tap is followed by a real one in the same call.
- `docs/testing/session-walk/run.sh euchre --people 4`: the base's own check that no step is shown twice or never, two devices a person included.
- What neither can see is which panels go up: they are the view's. A probe has to drive the manager as `runSteps` does (`owedHandResult`, else the next step, then `handResultWasShown`), close with the panel up, before it and after Skip, and count. `EuchreManager.simSpoken` holds the last lines handed to VoiceOver in debug builds. The harness itself fails a game with `SEEN STEPS SHOWN AGAIN` / `STEPS NOT SHOWN` when the count queued is wrong, and with `LOST INPUT` when `stashExtra()` (the "Go alone" toggle, the picked discard) reads differently after a close and reopen.
- `docs/testing/typecheck.sh Euchre`.

**Left for the owner.** Game length (10, a constant and a table field), whether a forced card should play itself, "stick the dealer", choosing partners instead of taking them from the join order, and "We won" wording on the bubble.
