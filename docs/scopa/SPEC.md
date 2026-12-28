# Scopa for DeckedOut: Implementation Spec (v1)

Repo: `/Users/sawyerchristensen/Documents/DeckedOut`. Extension sources: `DeckedOut MessagesExtension/` (EXT below).

**Scopa is the Italian fishing/capture game: play a card from your hand to take table cards of the same rank or that add up to it; sweep the table for a bonus.** It is not trick-taking, but the *app shape* is the same as Idiot/Hearts/Euchre (`docs/idiot/SPEC.md`, `docs/hearts/SPEC.md`, `docs/spades/SPEC.md`): V2-only, identity-tagged step queue, frame registry, results panel, 21-language l10n. This spec says "same as Idiot §N" where the mechanism is identical and spells out only what differs. General maps: `docs/cribbage/maps/{game-view-layer,crazy8s-animation-pipeline,transcripts,menu-integration,manager-contract}.md`.

Single-pass v1, like Spades'/Hearts'/Idiot's. If a later task finds a bad call, fix this file directly.

## 0. Scope and decisions

- **iMessage-only, human vs human.** No AI opponent.
- **2 to 4 players.** `playerCount = clamp(seats.count, 2, 4)` from the conversation's participants (`normalizedSeats`, as Idiot §0); extra group members spectate via the existing unseated path. A 1v1 chat makes a 2-seat lobby.
  - **2 and 3 players: everyone for themselves.** **4 players: partnerships**, seat *s* and seat *s+2* are a team (same as Spades/Euchre seating). `teamCount = playerCount == 4 ? 2 : playerCount`; `team(of seat) = playerCount == 4 ? seat % 2 : seat`. All scoring is per team; the "team" of a 2/3-player seat is that seat alone.
- **V2-only, no V1 payload**, even for 2 players (Idiot §0): `createNewGameState` builds a `playerCount`-seat lobby (seat 0 creator, the rest `ScopaManager.unclaimedSeat`); `is1v1` is always `false`; no V1 state type, no menu group-chat gate; the manager reports `.idlePhase` / `waitingForPlayers` until `lobbyIsFull`.
- **Deck: the 40-card Italian deck built from a standard 52.** Remove every 8, 9 and 10; the jack, queen and king stand in for the Italian *fante*, *cavallo* and *re*. The French suits stand in for the Italian ones, and the mapping matters for scoring:
  - **♦ Diamonds = Denari (coins)**, ♥ Hearts = Coppe (cups), ♠ Spades = Spade (swords), ♣ Clubs = Bastoni (clubs).
  - Regional card art (Piacentine/Napoletane, etc.) is out of scope and is a HUMAN idea (the Customization Shop's "Regional card front layouts" line). With French art, the rules page must say which suit is the coin suit.
  - **Values (for capturing):** A=1, 2..7 = face value, **J=8, Q=9, K=10**. Define `scopaValue(_ card:)`; `Rank.rawValue` is 0-indexed and useless here.
  - **Primiera values (scoring only):** 7→21, 6→18, A→16, 5→15, 4→14, 3→13, 2→12, J/Q/K→10. Define `scopaPrimieraValue(_ card:)`.
  - `scopaDeck()`: the 40 `Card`s in canonical order (suit raw value, then rank raw value, skipping .eight/.nine/.ten). `Card.id` stays the 52-deck id, so nothing about `Card`'s Codable changes.
- **The deal.** A round is a *mano*. Cards are dealt 3 at a time to each seat, in seat order starting with the seat left of the dealer (`dealer + 1`). At the very start of a round, **4 cards are dealt face-up to the table** (after the first 3-card hands; the physical order is immaterial to the engine, only the result). If the 4 table cards include **three or more kings**, the round is reshuffled and redealt (deterministically: reshuffle with the next value from the same `ScopaSplitMix64` stream). When every hand is empty and the stock isn't, the next 3 cards are dealt to each seat and play resumes from the same seat order (no new table cards). Card counts: 2p → 6 deals of 3 (18 plays each after the 4 table cards); 3p → 4 deals; 4p → 3 deals.
  - `dealer` rotates each round (`dealer + 1`); round 0's dealer is seat 0. The first actor of a round is `dealer + 1`.
- **Playing.** On your turn play exactly one card from your hand. Then:
  1. **If any table card has the same value as the card played** (`scopaValue` equal), the player **must capture exactly one such card** (not a combination, even if a combination is also available). If several table cards match, the player chooses which one.
  2. **Otherwise, if some non-empty subset of table cards sums to the card's value**, the player **must capture one such subset** (any subset; the player chooses among them).
  3. **Otherwise the card is trailed:** it is left face-up on the table.
  - Captured cards (the played card plus the taken cards) go to the seat's `captured` pile, face-down (its contents are public information only in the sense that a player could count; the UI doesn't reveal them).
  - **Scopa (sweep):** if a capture leaves the table empty, the seat scores one *scopa* (`scope[seat] += 1`), **except on the very last play of the round** (the last card of the last deal), which never scores a scopa. A scopa is recorded on the seat but counts for its team. (The physical convention of leaving the sweeping card face-up is cosmetic; not modelled.)
  - **End of round:** after the last play, **the last seat that made a capture takes every card still on the table** (no scopa for it). If nobody captured all round (impossible with normal play, but the engine must not crash), the cards are left unassigned and discarded.
- **Round scoring** (per team; `teamCards` = the union of its seats' `captured`):
  - **Carte:** 1 point for the team with **strictly more** captured cards than every other team. Tie for most → nobody.
  - **Denari:** 1 point for the strictly most ♦ cards. Tie → nobody.
  - **Settebello:** 1 point for the team that captured the **7♦**.
  - **Primiera:** each team's primiera = the sum, over the four suits, of its highest `scopaPrimieraValue` card in that suit. A team missing any suit has no primiera. 1 point for the strictly highest primiera among teams that have one. Tie for highest, or nobody with all four suits → nobody.
  - **Scope:** 1 point per scopa (`scopeTeam = sum of scope[seat]` over the team's seats).
  - `ScopaRoundResult` records, per team, the five components and the round total, plus the captured-card counts, so the results panel can show every line without recomputing.
- **Game end:** after a round's scoring, if any team's running total is **≥ `scopaTargetScore` (11)**, the game ends; the winner is the team with the strictly highest total. If the top total is tied between teams, `winningTeam` stays `nil` and another round is dealt. `scopaTargetScore` is one constant (11 is the common target; a shorter/longer game is a HUMAN decision).
- **Out of v1:** *Scopa d'Assi* (aces capture everything), *Scopone* (the 10-card partnership variant), *napola* / *re bello* bonuses, "no scopa if only matched by trailing" refinements, 6-seat play, regional decks, an AI opponent.
- **Win/loss for tracking:** `playerHasWon` = game over and the viewer's team is `winningTeam`; `opponentHasWon` = game over and it isn't. `WinTracker` key `"Scopa"`.
- **No separate scorer module.** Capture legality and round scoring are a few dozen lines and live in the engine (as Spades/Idiot).
- **Game Center:** as Idiot §0: `GameCenterManager.Achievement.firstWinScopa` (`deckedout.first_win.scopa`) and `reportWin`; expect it to queue forever; the App Store Connect side is a HUMAN task.
- New `.swift` files and imagesets under EXT are picked up automatically. Don't edit `project.pbxproj`. Match house style (`motionSpeed`, `comment:` on every string, `withAnimation(...).speed(motionSpeed)`).

## 1. Architecture in one paragraph

A pure, deterministic engine (`ScopaTable`) holds the whole game; a player's only decision is `ScopaDecision.play(card:, captures:)`; everything else (deals, the round-end sweep, scoring, the next round, game end) resolves inside `apply(_:by:)`, returning an ordered `[ScopaStep]` of events, each carrying the full table snapshot *after* the event so the UI can animate step by step and always land on the true state. The manager (`ScopaManager`) wraps it exactly as `IdiotManager` does; the game view is a step driver over the steps.

## 2. Engine: `EXT/Games/Scopa/Logic/ScopaEngine.swift`

**Constraints** (as Idiot §2): `import Foundation` only; compiles standalone with `swiftc CardDef.swift ScopaEngine.swift main.swift`; no `Date`, no system randomness. PRNG named `ScopaSplitMix64`; prefix every file-level helper type `Scopa`.

### 2.1 Types

```swift
struct ScopaDecision: Codable, Equatable {
    let card: Card            // from the actor's hand
    let captures: [Card]      // table cards taken; empty = trail. Order irrelevant (compared as a set)
}

enum ScopaRuleError: Error, Equatable { case wrongPhase, notYourTurn, cardNotInHand, illegalCapture }

struct ScopaTeamRound: Codable, Equatable {
    var cards: Int; var coins: Int; var hasSettebello: Bool
    var primiera: Int?        // nil = missing a suit
    var scope: Int
    var carte: Int; var denari: Int; var settebello: Int; var primieraPoint: Int   // 0 or 1 each
    var total: Int            // carte + denari + settebello + primieraPoint + scope
}
struct ScopaRoundResult: Codable, Equatable { var teams: [ScopaTeamRound] }   // index = team

enum ScopaEvent: Equatable {
    case roundBegan(dealer: Int, roundNumber: Int)               // table + first hands dealt; snapshot has them
    case trailed(seat: Int, card: Card)
    case captured(seat: Int, card: Card, taken: [Card], scopa: Bool)
    case dealt                                                   // 3 more cards to every seat
    case sweptRemaining(seat: Int, cards: [Card])                // last capturer takes the leftovers
    case roundScored(ScopaRoundResult)
    case gameOver(winningTeam: Int)
}
struct ScopaStep: Equatable { let event: ScopaEvent; let after: ScopaTable }
```

### 2.2 `ScopaTable`

```swift
struct ScopaTable: Codable, Equatable {
    enum Phase: String, Codable { case playing, roundOver, gameOver }   // .roundOver only ever appears mid-step; a resting table is .playing or .gameOver

    let seed: UInt64
    let playerCount: Int             // 2...4
    var phase: Phase
    var roundNumber: Int
    var dealer: Int
    var hands: [[Card]]              // per seat
    var tableCards: [Card]           // face-up on the table, in arrival order
    var stock: [Card]                // draw from the end
    var captured: [[Card]]           // per seat
    var scope: [Int]                 // per seat, this round
    var lastCapturer: Int?           // this round
    var currentSeat: Int             // seat to act while .playing
    var scores: [Int]                // per team, running total across rounds
    var lastRound: ScopaRoundResult? // most recent round's scoring, for the panel/transcript
    var winningTeam: Int?
}
```

**Derived:** `teamCount`, `team(of:)`, `actor: Int?` (`.playing` → `currentSeat`, else `nil`), `captureOptions(for card: Card) -> [[Card]]` (the legal `captures` sets per §0 rules 1-3; a single `[]` when the card must be trailed), `isLegal(_ decision:, by seat:) -> Bool`, `isLastPlayOfRound: Bool` (stock empty and this play empties the last non-empty hand: computed as "stock empty and total cards in hands == 1").

**Construction.** `static func newGame(playerCount:seed:) -> ScopaTable`: shuffle `scopaDeck()` with `ScopaSplitMix64(seed)` and our own Fisher-Yates (as Idiot §2.2), deal round 0 (§0; the 3-kings redraw reshuffles from the same stream). `dealer = 0`, `currentSeat = 1 % playerCount` (i.e. `dealer + 1`), `scores = [0 × teamCount]`. `newGame` returns the table *after* `roundBegan`; the manager's initial state shows it without a step (or `newGameSteps` returns the `.roundBegan` step; decide in SC3 to match Idiot).

### 2.3 `mutating func apply(_ decision: ScopaDecision, by seat: Int) throws -> [ScopaStep]`

Validate fully before mutating (`wrongPhase`, `notYourTurn`, `cardNotInHand`, `illegalCapture` if `captures` isn't one of `captureOptions(for:)` as a set); on error the table is unchanged. Every step snapshots `self`.
1. Remove the card from the hand. **Trail** → append to `tableCards`, emit `.trailed`. **Capture** → remove `captures` from `tableCards`; append the played card and the taken cards to `captured[seat]`; `lastCapturer = seat`; `scopa = tableCards.isEmpty && !isLastPlay` (`isLastPlay` computed before the removal); if `scopa`, `scope[seat] += 1`; emit `.captured`.
2. If every hand is empty:
   - stock non-empty → deal 3 to each seat in order starting `dealer + 1` (hand sizes are exact: 40 − 4 divides evenly at 2, 3 and 4 players); emit `.dealt`; `currentSeat = (seat + 1) % playerCount` (play continues in seat order, not from `dealer + 1`).
   - stock empty → end of round: if `tableCards` non-empty and `lastCapturer` set, move them into `captured[lastCapturer]` and emit `.sweptRemaining`; score the round (§0) into `lastRound`, add each team's total to `scores`, emit `.roundScored`. Then: if some team has `scores >= scopaTargetScore` and the max is unique → `phase = .gameOver`, `winningTeam`, emit `.gameOver`, return. Otherwise begin the next round: `roundNumber += 1`, `dealer = (dealer + 1) % playerCount`, clear `captured`/`scope`/`lastCapturer`, reshuffle a fresh deck with `ScopaSplitMix64(seed &+ UInt64(roundNumber) &* 0x9E3779B97F4A7C15)`, deal per §0, `currentSeat = dealer + 1`; emit `.roundBegan`.
3. Otherwise `currentSeat = (seat + 1) % playerCount`.

**Replay helper.** `static func replay(from:decisions:by:expecting:) -> [ScopaStep]?` — copy Idiot's `IdiotTable.replay` shape.

### 2.4 Invariants (enforced by the harness)
- **Card conservation:** hands + tableCards + stock + captured always total exactly 40 cards, all distinct, none of rank 8/9/10 (checked after every step, including mid-round).
- Table cards never contain a card that a legal capture is forced to take: after any step, `phase == .playing` implies the actor has at least one card and a legal decision (the last card of the deal, `captureOptions`, is never empty-and-illegal).
- Value conservation: sum of `scopaValue` over cards is 220 (`4 * (1+...+7+8+9+10)`), a cheap corruption check.
- Scope only on a capture that empties the table, never on the last play of the round. Total scope ≤ number of plays.
- Round scoring: each of carte/denari/settebello/primiera awards at most one point in total across teams; settebello goes to exactly one team; `scores` never decrease; the sum of team totals equals the sum of the component points.
- Legality: every decision built from `captureOptions` succeeds; every illegal variant (wrong card, capturing a non-matching card when a match exists, a non-summing subset, trailing when a capture exists, capturing a combination when a single match exists) throws `illegalCapture` and leaves the table unchanged.
- Determinism, JSON round-trip equality, replay equality for every turn, and the last step's `after == self`.
- Termination: rounds always end after `(40 − 4) / playerCount` plays per seat; games end (fuzz with random legal play, cap 200 rounds per game).

Named harness scenarios: a match beats a combination (a 5 with table {5, 2, 3} must take the 5); a combination when nothing matches (a 6 with {4, 2, 1}: {4, 2} legal, {4, 1} illegal); several equal-value table cards give the player a choice; face cards capture by value 8/9/10 and by sums (J takes {3, 5}); trailing is illegal when a capture exists and mandatory when none does; scopa on a table-clearing capture; **no scopa on the last play**; the end-of-round sweep goes to the last capturer and scores no scopa; a deal boundary (3 more cards each, order continues); 3-kings redeal; each scoring component with hand-built captured piles: carte 21-19 and a 20-20 tie, denari 6-4 and 5-5 tie, settebello, primiera with a missing suit and a tie, scope counting; 4-player teams pool their piles and scopa; a game-ending round, a tied-at-11 round that plays on, and a round that ends the game at exactly 11.

## 3. Payloads and turn model: `EXT/Games/Scopa/Logic/ScopaGameManager.swift` + `ScopaGameState.swift`

Same as Idiot §3 (which is Hearts §3 / Spades §3) with these substitutions; model the file on `IdiotGameManager.swift`: identity-tagged nested `PendingStep`, `stepsGeneration`, `newestSent` guard, mid-turn stash `"midTurn_\(sessionID)"` tagged by `turnNumber`, join keys `"scopa_joined_"`, `unclaimedSeat`, `lobbyIsFull`/`waitingForPlayers`.

### 3.1 V2 state
```swift
struct ScopaV2GameState: Codable, V2GameState {
    static let currentSchemaVersion = 1
    let schemaVersion: Int
    let sessionID: UUID
    let turnNumber: Int
    let seats: [UUID]                    // 2...4; unfilled = ScopaManager.unclaimedSeat
    let seatCardBacks: [String]?
    let table: ScopaTable
    let turnStartTable: ScopaTable?
    let turnDecisions: [ScopaDecision]
    let lastActorSeat: Int?
    var deck: [Card] { table.stock }
    var discardPile: [Card] { [] }       // keeps MVC's generic caption fallback
    var hands: [[Card]] { table.hands }
    var currentSeatIndex: Int { table.actor ?? 0 }
}
```
One decision per turn (no multi-decision turns), so `turnDecisions` holds one element; keep the array for the shared replay shape.

### 3.2 Manager surface differences
- `TurnPhase`: `animationPhase, playPhase, idlePhase, gameEndPhase`.
- Local UI state (not sent): `@Published var selectedHandCard: Card?`, `@Published var selectedTableCards: [Card] = []`. Actions: `tapHand(_ card:)` (selects/deselects; sets the table selection to the forced capture when exactly one option exists, or highlights each card that appears in some option), `tapTable(_ card:)` (toggles a table card into the selection when it can still lead to a legal option), `confirmPlay()` → `perform(ScopaDecision(card:, captures:))` (enabled when the selection is exactly a legal option, including the empty one for a forced trail), `cancelSelection()`. Error haptic (`playErrorFeedback()`) for an illegal tap or confirm. Tapping a hand card that has exactly one legal option and no table-card ambiguity may confirm in one tap; decide in SC5 (default: two taps, select then Play).
- Derived: `viewerSeat`, `playerCount`, `viewerTeam`, `partnerSeat` (4p), `opponentSeats` (clockwise from the viewer), `displayTable`, `displayedHand` (sorted by suit then rank, fixed), `highlightedTableCards`, `legalOptionsForSelection`, seat naming (`You`, `Opponent`, `Left/Right Opponent`, `Partner`, `Player %lld` — reuse Hearts/Cribbage keys).
- `GameEngine`: `isGameOver { table.phase == .gameOver }`, `playerHasWon` / `opponentHasWon` per §0. `revealGameEnd()` records the win only when `playerHasWon`.
- Send gate in `perform`: same `if next.actor != mySeat { sendGameState() } else { stashMidTurn() }`. A deal or round change inside `apply` may leave the same seat acting again, so it stays in one turn.

### 3.3 Message flow and volume
- One message per play. Estimate: 36 plays a round; a game to 11 is typically 3-5 rounds → about 110-180 messages (2 players; more rounds with more scopa variance). That is on the long side; a shorter target is one constant (`scopaTargetScore`), flagged as a HUMAN decision.
- Payload size: assert `url.absoluteString.count < 4000` at the worst case (start of a round: 40 cards in `table` and again in `turnStartTable`, plus `captured` piles late in a round). Cards encode as a single Int (the compact `Card` Codable), so this is far below Idiot's worst case; measure in SC3 anyway.

### 3.4 Loading, creation, join
Copy Idiot §3.4 substituting Scopa names; `resetToInit()` adds `selectedHandCard = nil`, `selectedTableCards = []`.

## 4. MessagesViewController and other integration edits

Follow `docs/cribbage/maps/menu-integration.md` and mirror the Idiot commits (same site list as Idiot §4). Scopa values:
1. `GameType.scopa` after `idiot`, before `unknown`; raw value `"scopa"`. (Vändtia is undecided, so nothing is reserved for it.)
2. `decideTranscriptView`: `case .scopa` V2-only — `ScopaV2GameState`; `seats.contains(ScopaManager.unclaimedSeat)` → `ScopaTranscriptInvite`, else `ScopaTranscriptV2`.
3. `presentGameView`: `ScopaManager` / `ScopaRootView(game:)`.
4. `createGame`: `.scopa`, `ScopaManager.shared`, image `"ScopaDefault"`, caption `"Let's Play Scopa!"`. No `is1v1` gate.
5. `sendGameMove`: win `"I won in Scopa!"` / `"You won in Scopa!"`; turn `"Your turn in Scopa!"`.
6. `sendJoinMessage`: `"Joined Scopa!"`, `"ScopaDefault"`.
7. `loadGameStateToMemory`: `case .scopa`.
8. `WinTracker.totalWins`: add `"Scopa"`.
9. `GameCenterManager.Achievement`: `firstWinScopa = "deckedout.first_win.scopa"` plus `syncAchievementsWithWinCounts()`.
10. `RulesView`: title `"Scopa Rules"`, pages §7.2.
11. `MainMenuView`: `availableGames` `MenuGame(type: .scopa, title: "Scopa")`, submenu case (reuses `cribbageSubmenuView` with the hand-size picker hidden — the seat count comes from the chat), `titleTextName` `"scopaTitleText"`, `artName` `"scopaArt"`, send-reminder / `cardsAnimatedAway` / pulse gates learn `.scopa`.
12. `DeckInviteChant`: `.scopa` case.

## 5. Game UI: `EXT/Games/Scopa/UI/`

Portrait iPhone (width 375-440), respect `extensionWidth`. Start each file from its Idiot/Hearts sibling; differences only. **Layout, top to bottom:** opponents row (1-3 seats: name plate, fan of card backs sized to the hand count, a small captured-pile stack with count, scopa tally as a broom/star badge); scoreboard strip (per team running total, target, round number); table center (the face-up table cards in a wrapping grid/fan, stock with count); utility row (rules button, skip, and the mode bar); the viewer's hand fan.

- **`ScopaRootView.swift`** — copy `IdiotRootView`.
- **`ScopaGameView.swift`** — orchestrator (layout, frame registry keyed by `ScopaFrameSlot`, flying cards, step driver, rules button); driver mechanics as Spades §5.3.
- **`ScopaOpponentsView.swift`** — 1-3 seat plates laid out by count. 4p: the partner is tinted as in Spades.
- **`ScopaTableView.swift`** — the table cards (up to ~13 in extreme cases: lay them out in a wrapping grid that shrinks the card size as the count grows, min size still tappable), stock count, selected/highlighted styling (selection lifts a card; cards in some legal option get a soft glow while a hand card is selected).
- **`ScopaPlayerHandView.swift`** — 3-card hand (small enough that no fan compression is needed). Tap to select.
- **`ScopaModeBarView.swift`** — utility-row bar: nothing selected → "Pick a card"; hand card selected → the sum/target hint ("Take cards that add up to 7" / "Take the 5" when forced / "No capture — it stays on the table") and a Play button enabled when the selection is a legal option; "Waiting for <name>…" otherwise.
- **`ScopaResultsOverlay.swift`** — round-results panel for `.roundScored` (per-team rows: cards, denari, settebello, primiera, scope, total; waits for a tap or its button), modeled on `SpadesHandResultsOverlay`.
- **`ScopaText.swift`** — string helpers (`String(localized:comment:)`), seat naming, results content.
- **`ScopaViewComponents.swift`** — `ScopaFrameSlot`: `handCard(Int)`, `tableCard(Card)`, `opponentSlot(seat:index:)`, `capturePile(seat:)`, `stock`. Reuse `CribbageCardAnchor`, `reportsCribbageAnchor`, `CribbageSpace`, `CribbageDealEntrance`, `RotatedHandLayout`, Hearts' 4-colour `HeartsSeatStyle` and Spades' team styling for 4p.

Step durations (÷ `motionSpeed`):

| Event | What happens | Duration |
|---|---|---|
| `.roundBegan` | Table cards deal out, hands deal in (staggered) | 0.9 |
| `.trailed` | Card flies from source to the table grid | 0.5 |
| `.captured` | Card flies onto the taken cards, the group pulses, then all fly to the seat's capture pile; a scopa adds a "Scopa!" flourish and sound | 0.8 (1.1 with scopa) |
| `.dealt` | 3 cards fly stock → each hand, stock count ticks down | 0.6 |
| `.sweptRemaining` | Remaining table cards sweep to the last capturer's pile | 0.6 |
| `.roundScored` | Results panel presents (§5 results overlay) | until put away |
| `.gameOver` | — | 0.2 |

Win screen: `WinScreenView` with a score line (final per-team totals); 4p shows team result.

## 6. Transcripts: `EXT/Games/Scopa/TranscriptViews/`

Mirror Idiot §6 (V2-only): `ScopaTranscriptInvite`, `ScopaTranscriptInviteHand`, `ScopaTranscriptV2`, `ScopaTranscriptPlayerHand`. The in-game bubble shows the viewer's hand (≤ 3 cards), the table cards (row, ≤ 8 with a `+n` if more), the running score line (`Your Team %lld · Opponents %lld` reuses Spades' keys for 4p; for 2/3p a "You %lld · Opponent %lld" style line), and the caption `"Your turn in Scopa!"`, `isWaiting: table.actor != viewerSeat`; a watcher sees just the table and scores. Game over shows the outcome by team. `.onAppear` records the win via `WinTracker.recordWinOnce(for: "Scopa", sessionID:)` when the viewer's team won.

**Invite chant:** `DeckInviteChantGame.scopa` with `var scopa = ["SCOPA"]` (5 wide, fits every lead in `menu-integration.md` §19 — verify while building). "Scopa" stays untranslated in Latin locales; size ja/ko/zh/ru/hi/vi forms as Spades S8c did.

## 7. Menu, rules, assets

### 7.1 MainMenuView
`availableGames` append `MenuGame(type: .scopa, title: "Scopa")`. Submenu is the deck stack (`cribbageSubmenuView`), hand-size picker hidden. Gates as §4.11.

### 7.2 RulesView scopa pages
```
title: "Scopa Rules"
1 (.custom("colored.rectangle.stack.3d.up"), "The Deal", "Everyone gets 3 cards and 4 cards go face-up on the table. Cards are dealt again, 3 at a time, until the deck runs out. Aces are 1, and the jack, queen and king are 8, 9 and 10.")
2 (.system("hand.point.up.left.fill"), "The Play", "Play one card. If a table card has the same value, you must take it. Otherwise you may take any cards that add up to your card's value. If you can't take anything, your card stays on the table.")
3 (.system("sparkles"), "Scopa!", "Taking every card on the table is a scopa and scores 1 point, except on the last play of the round. Whoever captured last takes the leftover cards.")
4 (.system("list.number"), "Scoring", "After each round score 1 point each for the most cards, the most diamonds (coins), the 7 of diamonds, and the best primiera (highest cards across all four suits), plus each scopa. First to 11 wins. With 4 players you play in teams of two.")
```
`The Deal`, `The Play` are existing keys' *titles* only; `Scopa!`, `Scoring`, `Scopa Rules` and the four descriptions are new strings (check `Scoring` and `Scopa!` against the catalog first; pick the final SF Symbols in SC7).

### 7.3 Assets (placeholders; final art is a HUMAN task)
- `gameCardArtElements/scopaTitleText.imageset` — 682×1023 RGBA, stacked bold-serif "Scopa" top-left plus 180°-rotated copy (like `idiotTitleText`; English only).
- `gameCardArtElements/scopaArt.imageset` — 682×1023 RGBA, a single large dark diamond (coin) glyph, mostly transparent.
- `transcript/ScopaDefault.imageset/ScopaDefault.png` — 1080×720 RGB no alpha, a 7♦ and a few face-up cards on felt (like `IdiotDefault`).
Build them with PIL as Idiot I7/I4a did.

## 8. Localization
Same process and tooling as Idiot §8 (`docs/cribbage/tools/l10n/extract_new_keys.py` / `merge_strings.py`; entries under `docs/scopa/l10n/` as `scNx_build.py`; rebuild after each merge). The game name "Scopa" stays untranslated everywhere (it is the Italian word for "broom" and the international name). New vocabulary:
- Captions (manual keys): `Let's Play Scopa!`, `Your turn in Scopa!`, `I won in Scopa!`, `You won in Scopa!`, `Joined Scopa!`; Voice Control labels `Scopa game`, `Scopa card game`, `Scopa Invite`, `Scopa Game Invite`.
- Game terms: `Scopa!`, `Pick a card`, `Take the %@` / `Take cards that add up to %lld`, `No capture — it stays on the table`, `Play`, `Capture pile`, `Draw pile`, results labels `Cards`, `Coins` (the ♦ suit), `Seven of coins` (7♦), `Primiera`, `Scopas`, `Round %lld`, `Target %lld`, `%@ captured %@` VoiceOver announcements, `Waiting for %@…`.
- Method as Spades/Idiot: real card-game vocabulary per language (Scopa terms — *primiera*, *settebello*, *denari* — are Italian; keep them as loanwords in the Latin locales as Cribbage kept "Crib", translate for meaning elsewhere); flag coinages for native-speaker review.

## 9. Verification
- Engine harness at `docs/scopa/tools/engine-harness/` (`run.sh`, `tests/{Support,Scenarios,Fuzz,main}.swift`) modeled on Idiot's. Named scenarios and invariants per §2.4; fuzz ≥ 2000 games per player count 2-4 with random-legal decisions and a greedy-capture bias variant.
- Payload size check `< 4000` (§3.3).
- `xcodebuild` Debug/iphonesimulator, `CODE_SIGNING_ALLOWED=NO`, green with no warnings.
- Simulator play-through (SC9) — blocked on the iMessage-send HUMAN task: invite → joins (2-4 seats) → a capture by match, by sum, a trail, a scopa → round results → next round → game over (construct directly if a natural finish is too long).

## Notes / possible later amendments
- Suit mapping is the load-bearing bit: only ♦ scores as coins and 7♦ as the settebello. If the owner later adds Italian-suited card art, the engine is unchanged (the UI would swap card images per a deck setting).
- Standard rules don't need to stop a player from trailing a card that *could* capture only by a combination they didn't see; the UI's highlighting is a courtesy, the engine enforces legality.
- Hands and the stock are in the payload like every other game here.

## 10. Release port onto the shared table base (supersedes the sections named)

Scopa now runs on `Utility/TableSession.swift` and `Utility/SeatedTable.swift`, like Hearts and Yaniv. Where this section and an earlier one disagree, this one is right.

- **§0, §3 (payload, lobby, loading, sending).** `ScopaManager: TableSession<ScopaTable>`; the payload is `SeatedEnvelope<ScopaTable>` (`typealias ScopaV2GameState`). The lobby, joins, the two-person seating by who sent the invite, lost sends and "Send again", newer-version notices, multi-turn catch-up and record pruning are the base's. A two-person chat has no lobby; a chat with yourself plays both seats. A four-seat lobby says, under the Join button and on the invite, how the teams are made ("Teams: 1st and 3rd to join against 2nd and 4th", `ScopaManager.teamsNote`): seats are taken in join order and partners sit across. The manager keeps only Scopa's own input (`tapHand`, `tapTable`, `confirmPlay`, `cancelSelection`), its step hooks and the per-session record of how many rounds' results the player has put away (`<wire name>_shownRounds_<session>` in `SessionRecords`, the wire name being `GameType.scopa.rawValue`). The message summary (`lastMoveSummary`) is set in `willSend` from the turn's last play.
- **§2.2 (`ScopaTable`).** `targetScore` is a field of the table, set by `newGame(playerCount:seed:targetScore:)` (default `scopaTargetScore`, 11) and used by `finishRound`, so a game length is one line to change and old payloads keep the length they started with. Each round's deck is shuffled from `roundSeed`, a mixed function of the game seed and the round number, so rounds are independent. `ScopaTable.isWellFormed` (in `ScopaGameState.swift`) refuses any table the engine could not have produced: 40 distinct cards across hands, table, stock and piles, legal hand sizes, seat numbers in range, scores and scopa tallies within bounds.
- **§5 (game UI).** Order top to bottom: opponents, score board, table, hint line (`ScopaModeBarView`), utility row (rules, Play, skip, card size), the player's own plate, hand. Every seat shows its capture pile count, coins count, a 7♦ marker and scopa stars (`ScopaSeatTally`; `showsCoins` switches the memory aid off). A partner's plate is tinted while it holds cards; an empty stock leaves its place without a count. What a round added to a score ("+4") stands in the score's own line, just left of it. The hint line says nothing once the game is over: the win screen, or a watcher's final card, names the winner. With Button Shapes on, the words beside the rules and card size icons go before Skip's own word is cut. J, Q and K carry an 8, 9 and 10 badge (`ScopaValueBadge`) and hints name the card to take. The round results panel comes up with the step that scores the round and waits for a tap (on it, its button or anywhere on the table).
  - *A round's results are owed until they are put away.* The step that scored a round lands as its panel goes up, and a step that has landed is never queued again. So the panel's own record is the game's: `roundResultsWereRead(round:)` is called when the player puts the panel away, never when it goes up, and `owedRoundResult` is the last round scored on screen for as long as that hasn't happened. Closing Messages before the panel leaves its step in the queue, which brings it; closing under it leaves the round owed, whoever's turn it is and whichever message is opened next. An owed panel goes up before any newer play, waiting for its tap like the step's own (`presentOwedResultsBeforeSteps`), or, with nothing waiting, at rest (`presentOwedResults`). A message that arrives while an owed panel is up leaves it up and waits behind it; a panel the player brought back up from the score board makes way. A round skipped past, or missed by coming back after more turns than a message carries (two at a two-seat table, 2 × seats − 1 at three or four seats: 5 and 7), is owed the same way. Before a round's own step has landed nothing is owed, since the step brings the panel. The round that ends the game gets its panel like any other when its turn is played back. The one exception is Skip at the very end of a game (or coming back to a finished game after more turns than a message carries): the win screen comes at once with the totals, and the score board brings the panel back once that is dismissed.
  - *The panel's layout.* The rows' names take the width they need and the sides share the rest; a long one ("Münzen-Sieben") goes on two lines, broken at a space or a hyphen, before it gets smaller. At the large text sizes the score board under the panel, of which only the top would show, is put away meanwhile. With three sides, or with two at the largest text sizes, a side's name goes under its shape and may take two lines. While the panel is up it takes every tap, so Skip is put away and the two-person waiting pill and its dim make way for it; its text and row heights stop growing at the table's text limit (set where the panel is created, since its rows are a scaled metric), and it is laid out in the app's own language's direction, unlike the table. VoiceOver is held in the panel (`.isModal`) and reads each side's column as the counts, the points of every row that scored, "No points" for the primiera of a side short of a suit, and the total. For someone watching without a seat the final-scores card lets taps through to the score board, so it makes way while the panel is up.
  - *Names, limits and taps.* A seat's name that doesn't fit its plate or its score chip on one line goes on two, broken at the space that leaves them most even, and only then gets smaller (`ScopaFittedName`); the heights in `ScopaGameView.metrics` allow for the second line. Everything laid over the table (the win screen, the final scores) stops growing at the table's text limit too. The waiting pill stops earlier (`.xxLarge`) and stands in the open felt between the table's cards and the button row, placed as Yaniv's is (`YanivOpenFeltKey`, `YanivWaitingPlacement`); `ScopaGameView.waitingPillHeight` keeps that much room for it, and the row's icons stop at 46 pt. Buttons take taps for at least 44 pt, a hand card where it is drawn, turned and raised, and a table card for its half of the gaps round it as well.
  - *Seats.* In a row of three opponents the outer two sit a little lower, plate and turn outline together; one or two opponents sit level. People in the chat without a seat see the table with a neutral end panel, and a "Watching" badge in the middle of the button row, where Play goes for a player: it covers nobody's cards there. At the largest text sizes it makes way for Skip.
  - *Picking a capture.* A tap on a table card adds it to the capture or takes it back. A card that belongs to another capture than the one being picked (another card of the same value, or a different sum) changes the pick over to it and keeps the cards already picked that go with it too. Only a card that no capture of the raised card includes is refused: the error buzz, and the hint line flashes and is repeated to VoiceOver.
  - *Deals.* Nothing ever flies into a hand or a fan: `.roundBegan` and `.dealt` commit and the new cards grow in one after another (`CribbageDealEntrance` with its default, and `ScopaTableDealEntrance` for the four table cards of a new round); a trailed card is hidden in its table slot until its flight lands, then shown with animations off. The hand and every fan carry `.id(dealKey)` (`ScopaManager.dealKey`, the round and the stock count), so a card that comes back to the same seat in a later deal is dealt in with the others even when the table jumps there (Skip, a reload). `.dealt` has no stock-to-hand flight (the table in §5 is out of date on that).
  - *VoiceOver.* Each step is announced as it lands. Another seat's play is "<seat>: Played …" (key `Played %@` with the card's name, the sentence Whot also has; not the message summary's `Played %@ of %@`, which is the sender's own words and is in the first person in Hebrew) or "<seat>: Took … with …". The viewer's own card is not told when their tap has just played it (`liveStepIDs`), and is told in the second person when the game shows it on a later open ("You played %@", "You took %@ with %@"). The cards left at the end of a round go to the last seat to capture without a tap, so that is always told, as "You took the cards left on the table" when the seat is the viewer's. "Your turn!" follows the last step once the play is the viewer's.
  - *Play.* The button's word is the key `scopa.play` (`ScopaManager.playLabel`, English "Play"): the catalog's `Play` is the menu's button that starts a game and is translated as "start" in Chinese.
- **§6 (bubbles).** `ScopaTranscript` picks the invite or the game bubble. The invite's "Joined" and teams lines are one line each above the cards at every text size: they get smaller to fit, and stop growing. The game bubble is one 150 pt band (table row and hand, or the table alone for a watcher) with the score over its foot, on a capsule dark enough to read over a card, so it is the height of the released games' bubbles; with no card left to show, the score stands in the middle. The table row closes up as it grows, so up to eight cards and their `+n` stay inside the narrowest bubble. The score line uses the names while they fit, in smaller type if need be; then the viewer's name and the other sides' shapes from the table; then shapes alone. A watcher's line puts a colon between a team's or a seat's number and its score. Finished-game captions: the winner "I won in Scopa!", the loser of a two-seat game "You won in Scopa!", everyone else "Game over!". The finished game's mark is the shared `SeatedGameOverMark` (trophy, loss mark, or the flag for someone who only watched). A message that can't be read gets a notice on the felt: "Update the app to keep playing" when a newer version wrote it, "Error loading match data." otherwise. The bubble's fans keep their left-to-right overlap in right-to-left languages.
- **§7.2 (rules).** Six pages: The Deal, The Play, Scopa!, Scoring, Primiera, How to Win. They state the 40-card deck, compulsory capture, ties scoring nothing, the primiera values and the missing-suit rule, and how the target ends the game. The Scoring page begins "When every card has been played": the engine scores a round once the stock is empty and every hand has been played, three plays a seat after the deck runs out. The Scoring page names the coin suit by the suit on the cards the app draws, in every language (Italian "quadri (denari)", Spanish "diamantes (oros)"), and uses the catalog's own words for the suit, the coins row and the primiera.
- **§8 (strings).** New keys are written to a fragment and merged by `scripts/merge_strings.py`; nothing edits the catalog directly. The fragment holds 22 keys, each in all 27 languages. Italian calls a round "mano" everywhere (the table's "Mano %lld", the rules pages).
- **§9 (verification).** `docs/scopa/tools/engine-harness/run.sh` (compiles the real `CardDef`, `SeatedTable`, engine and state files; scenarios, `WellFormed` malformed-table tests, fuzz, payload size), `docs/testing/table-harness/run.sh scopa` (whole games through the real manager for chats of 1 to 6) and `docs/testing/typecheck.sh Scopa` (also with `--release`). `ScopaTableSim` plays through the handlers the views call and, now and then, tries a tap the game has to refuse: a card of the hand, a table card or Play when the play isn't this player's, a table card or Play with nothing raised, a table card no capture includes, Play before the capture is complete, Play a second time, and the hand and the table while the card is still on its way. If the game takes one, or a pick ever holds cards no capture includes, it answers with a line that starts "BUG: " and the harness fails.
