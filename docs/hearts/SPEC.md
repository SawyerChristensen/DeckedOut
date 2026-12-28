# Hearts for DeckedOut: Implementation Spec (v1)

Repo: `/Users/sawyerchristensen/Documents/DeckedOut`. Extension sources: `DeckedOut MessagesExtension/` (EXT below).

**Hearts is Spades with a different rules core.** Spades (`docs/spades/SPEC.md`, code under `EXT/Games/Spades/`) is already shipped in the same shape (V2-only, exactly 4 seats, trick-taking, identity-tagged step queue, per-seat frame registry, hand-results panel, 21-language l10n). This spec therefore says "same as Spades §N" wherever the mechanism is identical and spells out only what differs. Read the Spades SPEC first, then this. General maps: `docs/cribbage/maps/{game-view-layer,crazy8s-animation-pipeline,transcripts,menu-integration,manager-contract}.md` (`rules-and-scorer.md` is Cribbage-only; ignore it). There is no `docs/hearts/maps/`.

Like Spades' spec, this is a single-pass v1. If a later task finds a bad call, fix this file directly.

## 0. Scope and decisions

- **iMessage-only, human vs human.** No AI opponent.
- **Exactly 4 players, everyone for themselves.** No partnerships, no 3- or 5-player variants (the ROADMAP line is plain "Hearts"; 4 is the standard table and the only one specified). Seats 0-3 are individual competitors. Don't build a variable-seat-count table; a 3-player variant (remove the 2♦) could be added later without changing the engine's shape.
- **V2-only, no V1 payload**, identical reasoning to Spades §0: `createNewGameState` always builds a 4-seat lobby (seat 0 creator, seats 1-3 `unclaimedSeat`) even from a 1v1 chat; `is1v1` is always `false`; no `HeartsGameState` (V1), no sender/receiver, no non-V2 decode branch. No menu group-chat gate. Bidding-equivalent gate: the manager refuses to act (and reports `.idlePhase`, `waitingForPlayers`) until `lobbyIsFull` — Spades §3.5.
- **Rules: standard 4-player Hearts, spelled out here so nothing is guessed.** No house-rule toggles in v1.
  - Deck: standard 52, no jokers. 13 cards each. Ace is **high** (strength 14). Define `heartsStrength(_ rank:)` = `rank == .ace ? 14 : rank.rawValue + 1` (same trap as Spades: `Rank.rawValue` treats ace as low).
  - **Point cards:** every heart = 1 point, the Q♠ = 13 points. 26 points per hand. No J♦ bonus.
  - **Passing.** Before play, each player passes 3 cards face-down to another seat. Direction by `handNumber % 4`: 0 = left (seat + 1), 1 = right (seat + 3), 2 = across (seat + 2), 3 = **hold** (no pass, go straight to play). Hand 0 therefore passes left.
    - Passes are chosen **one seat at a time** in `passOrder` (left of dealer first, dealer last), each its own decision/message, because two devices can't both extend the same iMessage state at once (same reasoning as Spades' sequential bidding — see §3.3). A seat's chosen cards are hidden from the UI until the exchange resolves (the engine table necessarily holds them, like every hand in every game here).
    - When the last seat has passed, all four exchanges apply at once: each seat removes its 3 outgoing cards and receives its neighbor's 3. Then play begins. A hold hand skips the pass phase entirely.
  - **Leading.** The seat holding the **2♣ after the exchange** leads the first trick and must play the 2♣.
  - **Follow suit** if able; otherwise any card, subject to the first-trick restriction below.
  - **First trick:** a player void in clubs may not play a heart or the Q♠ on it **unless every card in their hand is a point card** (a heart or the Q♠). Hearts cannot be broken on the first trick otherwise.
  - **Leading hearts:** a heart can't be led until hearts are **broken** (a heart has been played to an earlier trick or this one — i.e. `heartsBroken` set when any heart is played), except a player whose entire hand is hearts may lead one. **The Q♠ does not break hearts.** The Q♠ is legal to lead any time (it isn't a heart).
  - **Trick winner:** highest card of the led suit; the winner collects the trick and leads the next. There is no trump.
  - **Hand scoring:** each seat's hand points = hearts captured + 13 if it captured the Q♠. **Shooting the moon:** if one seat captured all 26 points, that seat scores **0** and every other seat scores **+26**. (Only this "opponents +26" form is implemented; the "shooter −26" form is not.)
  - **Game end:** after a hand's scoring, if any seat's total is **≥ 100**, the game ends and the **lowest total wins**. If the lowest total is tied between two or more seats, `winningSeat` stays `nil` and dealing continues (same tie rule as Spades). Scores never decrease (no −26 option, so there's no floor to define).
  - Dealer rotates each hand (`dealer + 1`). First hand dealer is seat 0.
- **No separate scorer module.** Trick resolution and hand scoring are a few lines each and live in the engine (same call as Spades §0). No `HeartsScorer.swift`.
- **Game Center:** same as Spades §0 — wire `GameCenterManager.Achievement.firstWinHearts` and `reportWin`, expect it to queue forever; the HUMAN side is App Store Connect.
- New `.swift` files and imagesets under EXT are picked up automatically. Don't edit `project.pbxproj`. Match house style (`motionSpeed`, `comment:` on every string, `withAnimation(...).speed(motionSpeed)`).

## 1. Architecture in one paragraph

Identical to Spades §1: a pure, deterministic, seat-indexed engine (`HeartsTable`) holds the whole game; players decide only `.pass([Card])` and `.play(Card)`; everything else (exchange, trick resolution, scoring, next deal) resolves inside `apply(_:by:)`, returning an ordered `[HeartsStep]`. Seeded shuffles (seed + hand number). A turn is the run of decisions one seat makes until the turn passes to a different seat; only then is a message sent carrying `table`, `turnStartTable`, `turnDecisions`. Receivers replay from `turnStartTable` and animate on a match, else snap to `table`.

## 2. Engine: `EXT/Games/Hearts/Logic/HeartsEngine.swift`

**Constraints** (same as Spades §2): `import Foundation` only; compiles standalone with `swiftc CardDef.swift HeartsEngine.swift main.swift`; no `Date`, no system randomness. Name the PRNG `HeartsSplitMix64` (top-level redeclarations collide across files even when `private` — learned the hard way in Spades S2). Prefix any other file-level helper types with `Hearts`.

### 2.1 Types

```swift
enum HeartsDecision: Codable, Equatable {
    case pass([Card])   // exactly 3 distinct cards from that seat's hand
    case play(Card)
}

enum HeartsRuleError: Error, Equatable {
    case wrongPhase, notYourTurn, illegalPass, illegalPlay
}

enum HeartsPassDirection: Int, Codable { case left, right, across, hold }   // == handNumber % 4

enum HeartsEvent: Equatable {
    case passed(seat: Int)                                   // seat locked in its pass (cards NOT included; hidden until the exchange)
    case exchanged(received: [[Card]])                       // index = seat: the 3 cards each seat now holds from its neighbor
    case played(seat: Int, card: Card)
    case trickWon(seat: Int, cards: [Card?], points: Int)    // 4 cards in seat order; points = point value of this trick
    case handScored(result: HeartsHandResult)
    case newDeal(dealer: Int)
    case gameWon(seat: Int)
}

struct HeartsHandResult: Equatable {
    let points: [Int]          // per seat, hand points captured BEFORE the moon adjustment (sum is always 26)
    let moonShooter: Int?      // seat that took all 26, else nil
    let scoreDelta: [Int]      // per seat, what was actually added to the running score (moon applied)
    let totalsAfter: [Int]     // per seat, running score after this hand
}

struct HeartsStep: Equatable { let event: HeartsEvent; let after: HeartsTable }
```

### 2.2 `HeartsTable`

```swift
struct HeartsTable: Codable, Equatable {
    enum Phase: String, Codable { case passing, playing, gameOver }
    static let winningScore = 100

    let seed: UInt64
    var handNumber: Int
    var dealer: Int
    var phase: Phase
    var hands: [[Card]]              // 4 seats, 13 at deal
    var passes: [[Card]?]            // 4 seats; nil until that seat passes this hand (only meaningful while phase == .passing)
    var receivedCards: [[Card]]      // 4 seats; the 3 cards a seat received in this hand's exchange ([] before the exchange / on hold hands) — lets the UI mark them "new"
    var currentTrick: [Card?]        // 4 seats
    var trickLeader: Int
    var trickNumber: Int             // 0...12, index of the current/next trick
    var heartsBroken: Bool
    var handPoints: [Int]            // 4 seats; points captured so far this hand
    var scores: [Int]                // 4 seats; running totals across hands
    var winningSeat: Int?
}
```

**Derived** (computed, not encoded):
- `passDirection: HeartsPassDirection` = `HeartsPassDirection(rawValue: handNumber % 4)!`.
- `passOrder: [Int]` = `(0..<4).map { (dealer + 1 + $0) % 4 }`.
- `passTarget(fromSeat:) -> Int?`: `.left` → `(s+1)%4`, `.right` → `(s+3)%4`, `.across` → `(s+2)%4`, `.hold` → `nil`.
- `actor: Int?`: `.passing` → first seat in `passOrder` with `passes[seat] == nil`; `.playing` → first seat in `(0..<4).map { (trickLeader + $0) % 4 }` with `currentTrick[seat] == nil`; `.gameOver` → `nil`.
- `ledSuit: Suit?`: suit of `currentTrick[trickLeader]` once played.
- `isFirstTrick: Bool` = `trickNumber == 0`.
- `legalPlays(forSeat:) -> [Card]`:
  1. Leading the first trick (`isFirstTrick`, `ledSuit == nil`): exactly `[2♣]` (the leader is by construction the 2♣ holder).
  2. Leading later: every card except hearts, unless `heartsBroken` or the hand is all hearts → then every card.
  3. Following: the cards matching `ledSuit` if any exist. Otherwise (void): every card, **except** on the first trick remove hearts and the Q♠ unless that would leave nothing (i.e. the hand is entirely point cards, in which case everything is legal).
  4. Following on the first trick with clubs in hand: clubs only (rule 3 already yields this; note the point-card restriction never bites a club-holder).
- `canPass(_ seat:)`: `phase == .passing && actor == seat`.
- `pointValue(of card:) -> Int` (static): heart → 1, Q♠ → 13, else 0.

**Construction.** `static func newGame(seed:) -> HeartsTable`: `dealer = 0`, `handNumber = 0`, `scores = [0,0,0,0]`, deal hand 0.

**Shuffle.** Same as Spades §2.2: canonical 52-card order, `HeartsSplitMix64` seeded `seed &+ UInt64(hand) &* 0x9E3779B97F4A7C15`, our own Fisher-Yates.

**Deal** (private, `mutating deal()`): deal 13 rounds one card at a time starting left of the dealer via `removeLast`; reset `passes = [nil ×4]`, `receivedCards = [[] ×4]`, `currentTrick`, `trickNumber = 0`, `heartsBroken = false`, `handPoints = [0 ×4]`. If `passDirection == .hold` → `phase = .playing` and `trickLeader = seat holding 2♣`; else `phase = .passing` and `trickLeader` is set when the exchange resolves. Does not touch `scores`.

### 2.3 `mutating func apply(_ decision: HeartsDecision, by seat: Int) throws -> [HeartsStep]`

Validate fully before mutating; on error the table is unchanged. Each step snapshots `self` after its mutation.

**Pass.** Checks: `phase == .passing` (`wrongPhase`), `actor == seat` (`notYourTurn`), exactly 3 cards, all distinct, all in `hands[seat]` (`illegalPass`). Set `passes[seat]`; emit `.passed(seat:)`. If any seat still hasn't passed, return. Otherwise resolve the exchange: for each seat `s`, `t = passTarget(fromSeat: s)!`; remove `passes[s]` from `hands[s]`, then add them to `hands[t]`; `receivedCards[t] = passes[s]`; clear `passes` back to all-nil; emit `.exchanged(received: receivedCards)`; `phase = .playing`; `trickLeader` = seat holding 2♣. (Do all removals before all additions so a seat never receives before it has given.)

**Play.**
1. Checks: `phase == .playing`, `actor == seat`, card in `hands[seat]` and in `legalPlays(forSeat:)` (`illegalPlay`).
2. Remove from hand, set `currentTrick[seat]`; if `card.suit == .hearts` then `heartsBroken = true`. Emit `.played`.
3. If the trick is incomplete, return.
4. Resolve: `winner` = seat with the highest `heartsStrength` among cards of `ledSuit`. `points` = sum of `pointValue` over the four cards. `handPoints[winner] += points`; `trickLeader = winner`; `trickNumber += 1`; emit `.trickWon(seat:cards:points:)`; then `currentTrick = [nil ×4]`.
5. If `trickNumber == 13` (all hands empty), score the hand and return.

**Hand scoring.**
```
moon = handPoints.firstIndex(of: 26)
delta[s] = moon == nil ? handPoints[s] : (s == moon ? 0 : 26)
scores[s] += delta[s]
emit .handScored(HeartsHandResult(points: handPoints, moonShooter: moon, scoreDelta: delta, totalsAfter: scores))
if scores.max()! >= 100:
    low = scores.min()!
    lowSeats = seats where scores[s] == low
    if lowSeats.count == 1: winningSeat = lowSeats[0]; phase = .gameOver; emit .gameWon(seat:); return
    // tie for lowest: fall through and keep dealing
dealer = (dealer + 1) % 4; handNumber += 1; deal(); emit .newDeal(dealer:)
```

**Replay helper.** `static func replay(from:decisions:by:expecting:) -> [HeartsStep]?` — copy Spades' shape (`SpadesTable.replay`).

### 2.4 Invariants (enforced by the harness)
- **Card conservation:** every hand's 52 cards appear exactly once across `hands`, `passes`, `currentTrick`, and already-emitted `.trickWon` events; during `.passing` `hands` alone holds all 52 (`passes` is a copy of the chosen cards, still in `hands` until the exchange).
- `handPoints` sum equals the point value of all tricks resolved so far, and is exactly 26 after trick 13.
- Exchange is a permutation: after `.exchanged`, hand sizes are still 13 each and the multiset of all cards is unchanged; each seat received exactly the cards its source passed.
- `heartsBroken` only goes `false → true` within a hand and resets on deal.
- Whenever `actor != nil` in `.playing`, `legalPlays` is non-empty (include a scenario for the first-trick "all point cards" void hand).
- The first `.played` event of a hand is always the 2♣.
- No heart is led while `!heartsBroken` unless the leader's hand was all hearts; no point card is played on trick 0 unless forced.
- Determinism, JSON round-trip equality, replay equality for every turn, and the last step's `after == self`.
- Termination: random legal play always ends. Games run to 100 in roughly 5-10 hands; allow up to 60 in the fuzz. Scores never decrease.

Named harness scenarios (each a hand-built table via `JSONDecoder` or memberwise setup): left/right/across/hold pass directions each exchange the right cards; 2♣ holder changes after a pass; first-trick void with a mixed hand can't dump a heart/Q♠; first-trick void with only point cards can; hearts can't be led until broken; all-hearts hand may lead a heart; Q♠ doesn't break hearts; a moon shot (shooter 0, others +26); a tie for the lowest score at ≥100 keeps dealing; game-ending hand names the lowest seat.

## 3. Payloads and turn model: `EXT/Games/Hearts/Logic/HeartsGameManager.swift` + `HeartsGameState.swift`

Same as Spades §3 with these substitutions. Model the file on `SpadesGameManager.swift` (which is modeled on Cribbage's manager): identity-tagged `PendingStep` nested in the manager, `stepsGeneration`, `newestSent` guard, mid-turn stash `"midTurn_\(sessionID)"` tagged by `turnNumber`, join keys `"hearts_joined_"`, `unclaimedSeat`, `lobbyIsFull`/`waitingForPlayers`.

### 3.1 V2 state
```swift
struct HeartsV2GameState: Codable, V2GameState {
    static let currentSchemaVersion = 1
    let schemaVersion: Int
    let sessionID: UUID
    let turnNumber: Int
    let seats: [UUID]                    // always 4; unfilled = HeartsManager.unclaimedSeat
    let seatCardBacks: [String]?
    let table: HeartsTable
    let turnStartTable: HeartsTable?
    let turnDecisions: [HeartsDecision]
    let lastActorSeat: Int?
    var deck: [Card] { [] }
    var discardPile: [Card] { [] }       // keeps MVC's generic caption fallback
    var hands: [[Card]] { table.hands }
    var currentSeatIndex: Int { table.actor ?? 0 }
}
```

### 3.2 Manager surface differences
- `TurnPhase`: `animationPhase, passingPhase, playPhase, idlePhase, gameEndPhase` (priority as Spades, with `passingPhase` replacing `biddingPhase`; a hold hand never enters it).
- Local pass selection: `@Published var pendingPass: [Card] = []` (0-3 cards, local UI state, not sent). Actions: `togglePassCard(_:)` (guard `passingPhase`; add if < 3 selected, else remove; haptic `playCardReorder()`; ignore a 4th with `playErrorFeedback()`), `confirmPass()` (guard `pendingPass.count == 3` → `perform(.pass(pendingPass))`, then clear), `play(_ card:)` (guard `playPhase && playableCardIDs.contains(card.id)` else error haptic).
- Derived: `viewerSeat`, `passDirection`, `passTargetSeat` (who the viewer's cards go to), `displayedPlayerHand` (fixed suit-then-rank sort, ace high, cards received this hand flagged via `displayTable.receivedCards[viewerSeat]` for a subtle "new" marker), `playableCardIDs`, `scores` for the four lanes, `myScore`.
- `GameEngine`: `isGameOver { table.phase == .gameOver }`, `playerHasWon { table.winningSeat == mySeat && mySeat != nil }`, `opponentHasWon { isGameOver && !playerHasWon }`. `revealGameEnd()` records `WinTracker.shared.recordWinOnce(for: "Hearts", sessionID:)` only when `playerHasWon`.
- Send gate in `perform`: same `if next.actor != mySeat { sendGameState() } else { stashMidTurn() }`; on a decision that leaves the phase as `.passing`, the actor changes, so each pass is its own message.

### 3.3 Message flow and volume
- Passing: 4 messages (one per seat, in `passOrder`); none on hold hands.
- Play: a seat's turn is the run of plays until `actor` is someone else. The trick winner is the last to play in that trick and leads the next, so they keep acting into the next trick (mirror of Spades §3.3) — batching that falls out of `perform`'s existing send-vs-stash branch, no special case.
- **Volume is real and larger than Spades'.** Roughly 3 messages per trick (~40 per hand plus 4 for the pass), and 100-point games run ~5-10 hands: expect **200-450 messages per game**, well above Spades/Cribbage. The engine is indifferent, but the product may want a shorter game — `HeartsTable.winningScore` is a single constant (50 is the common short game). Tracked as a HUMAN product-decision task; ship 100 until decided.
- Payload size: assert `url.absoluteString.count < 4000` for a worst-case 4-seat state (two full tables, 4 back names, a full turn of decisions) — same method as Spades §9.

### 3.4 Loading, creation, join
Copy Spades §3.4/§3.5 substituting Hearts names: V2-only decode, replay whenever `lastActorSeat != mySeat`, game-over `revealGameEnd` guard, `resetToInit()` checklist (add `pendingPass = []`), `createNewGameState(seats:)` always 4 seats with seat 0 creator, `joinGame`/`getJoinData` with `"hearts_joined_"`, play/pass gated on `lobbyIsFull`.

## 4. MessagesViewController and other integration edits

Follow `docs/cribbage/maps/menu-integration.md` and mirror the Spades commits (`3263ce3` S3, `4e60208` S4a, `df32158` S4b are the exact site list). Hearts values:
1. `GameType.hearts` after `spades`, before `unknown`; raw value `"hearts"`.
2. `decideTranscriptView`: `case .hearts` V2-only — `HeartsV2GameState`; `seats.contains(HeartsManager.unclaimedSeat)` → `HeartsTranscriptInvite`, else `HeartsTranscriptV2`; else the generic error.
3. `presentGameView`: `HeartsManager` / `HeartsRootView(game:)`.
4. `createGame`: `.hearts`, `activeGameEngine = HeartsManager.shared`, image `"HeartsDefault"`, caption `NSLocalizedString("Let's Play Hearts!", comment: "Hearts invite caption/summary")`. No `is1v1` gate.
5. `sendGameMove`: win `"I won in Hearts!"` / `"You won in Hearts!"`; turn `"Your turn in Hearts!"`, image `"HeartsDefault"`. `discardPile` `[]` → generic caption fallback.
6. `sendJoinMessage`: `"Joined Hearts!"`, `"HeartsDefault"`.
7. `loadGameStateToMemory`: `case .hearts`.
8. `WinTracker.totalWins`: add `"Hearts"`.
9. `GameCenterManager.Achievement`: `firstWinHearts = "deckedout.first_win.hearts"` plus `syncAchievementsWithWinCounts()` (menu-integration §18).
10. `RulesView`: title `"Hearts Rules"`, pages §7.2.
11. `MainMenuView`: `availableGames` `MenuGame(type: .hearts, title: "Hearts")`, submenu case (reuses `cribbageSubmenuView` with the hand-size picker hidden, as Spades did), `titleTextName` `"heartsTitleText"`, `artName` `"heartsArt"`, send-reminder / `cardsAnimatedAway` / pulse gates learn `.hearts`.
12. `DeckInviteChant`: `.hearts` case.

## 5. Game UI: `EXT/Games/Hearts/UI/`

Portrait iPhone (width 375-440), respect `extensionWidth`. Start each file from its Spades sibling; differences only:

- **`HeartsRootView.swift`** — copy `SpadesRootView` (join gate, waiting overlay handles the lobby).
- **`HeartsGameView.swift`** — orchestrator (layout, frame registry keyed by `HeartsFrameSlot`, flying cards, step driver, rules button). Step driver identical mechanics to Spades §5.3 (`stepTask`, restarted on `stepsGeneration`, `try await Task.sleep`, per-event dwell ÷ `motionSpeed`).
- **`HeartsOpponentsView.swift`** — 3 face-down fans (left, across, right). **No partner tint**: all three are opponents. Show each opponent's captured points this hand as a small badge (hearts glyph + count, and a Q♠ mark once taken) since capturing is the point of the game; the to-act ring as in Spades.
- **`HeartsTrickView.swift`** — copy `SpadesTrickView` (seat-relative 4 slots).
- **`HeartsPlayerHandView.swift`** — 13-card fan. **Two modes:** during `.passingPhase` a tap toggles the card into `pendingPass` (selected cards lift, capped at 3); during `.playPhase` a tap plays if legal, illegal cards dimmed with error feedback (Spades treatment). Cards received in the exchange carry a subtle marker until the first trick is complete (cleared once `trickNumber > 0`).
- **`HeartsPassBarView.swift`** — (replaces `SpadesBidSheetView`) shown in the utility row during `.passingPhase`: text "Pass 3 cards left/right/across" (direction from `passDirection`), a `n/3` counter, and a confirm button enabled only at 3 cards (Spades' "Bid" confirm styling: scale+opacity entrance). While the viewer has already passed but others haven't, show "Waiting to pass…" via the waiting overlay/utility row (a seat with `passes[viewerSeat] != nil` is not the actor).
- **`HeartsScoreBoardView.swift`** — **4 lanes** (one per seat, viewer first), numeric score plus a "target 100" progress fill, and a small red-heart badge showing this hand's captured points so far (`table.handPoints`). Lowest score gets a subtle highlight (leader-in-good-sense). Model on `SpadesScoreBoardView` widened to 4 lanes, seat colors from `CribbageSeatStyle` (4-seat palette, same as Cribbage's 4 lanes).
- **`HeartsHandResultsOverlay.swift`** — copy `SpadesHandResultsOverlay`: 4 rows (name/seat, points taken, delta, new total); moon shot gets a headline ("<seat> shot the moon! Everyone else +26"); tap/`Next` to advance, 2.6s dwell.
- **`HeartsText.swift`** — string helpers (`String(localized:comment:)`), seat naming, `handResultsContent`.
- **`HeartsViewComponents.swift`** — `HeartsFrameSlot`: `playerCard(Int)`, `opponentSlot(seat:index:)`, `trickSlot(seat:)`, `passZone(seat:)` (where passed cards fly to/from), `scoreLane(seat:)`. Reuse `CribbageCardAnchor`, `reportsCribbageAnchor`, `CribbageSpace`, `CribbageDealEntrance`, `RotatedHandLayout` like Spades did.

Layout, top to bottom: opponents; scoreboard; trick center; utility row (rules button + pass bar); hand. Overlay order as Spades §5.2.

Step durations (÷ `motionSpeed`):

| Event | What happens | Duration |
|---|---|---|
| `.passed` (another seat) | 3 face-down cards slide from that seat toward its target direction and stack out of view; the viewer's own pass flies from the hand to the same edge | 0.5 |
| `.exchanged` | The viewer's 3 incoming cards fly in from their sender's edge, land in the fan with the "new" marker; hand re-sorts | 0.7 |
| `.played` | Card flies to the trick slot, flips face-up if from an opponent | 0.5 |
| `.trickWon` | Glow on the winning card; the four cards sweep to the winner's scoreboard lane; a point-bearing trick (points > 0) bumps that lane's captured-points badge (Q♠ gets a heavier pulse) | 0.7 |
| `.handScored` | Results panel (§5.4 above), tap to advance | 2.6 |
| `.newDeal` | Panel dismisses, staggered deal-in + deal sound | 0.7 |
| `.gameWon` | — | 0.2 |

Win screen: `WinScreenView` with a score line "`myScore` to `winnerScore`" style adapted for 4 players — show the viewer's total and the winner's total (comment "Hearts win screen score line"); the viewer who didn't win sees `opponentHasWon`.

## 6. Transcripts: `EXT/Games/Hearts/TranscriptViews/`

Mirror Spades §6 (V2-only): `HeartsTranscriptInvite`, `HeartsTranscriptInviteHand`, `HeartsTranscriptV2`, `HeartsTranscriptPlayerHand` (copy `SpadesTranscript*`). Differences: game over uses `winningSeat == viewerSeat` (`"I won in Hearts!"` vs `"You won in Hearts!"`); otherwise the viewer's remaining hand plus caption `"Your turn in Hearts!"`, `isWaiting: table.actor != viewerSeat`, and a compact score line of the viewer's total versus the lowest total ("You 34 · Low 21", comment "Hearts transcript score line"); a watcher sees no hand. During `.passing` the viewer's hand is shown as usual. `.onAppear` records the win via `WinTracker.recordWinOnce(for: "Hearts", sessionID:)` when the viewer is the winner.

**Invite chant:** `DeckInviteChantGame.hearts` with `var hearts = ["HEARTS"]` (6 wide, fits the 5-wide-lead Latin locales; the 4-wide leads en/da/tr need a 4,4 split e.g. `[" HEA", "RTS!"]` — same width rules as Spades' chant in `menu-integration.md` §19). Per-locale forms happen in H8 using each language's game name, sized to each lead's width as Spades S8c did; fall back to English glyphs where no split fits.

## 7. Menu, rules, assets

### 7.1 MainMenuView
`availableGames` append `MenuGame(type: .hearts, title: "Hearts")`. Submenu is the deck stack (`cribbageSubmenuView`), hand-size picker hidden (fixed 4 players/13 cards). Gates as §4.11.

### 7.2 RulesView hearts pages
```
title: "Hearts Rules"
1 (.custom("colored.rectangle.stack.3d.up") — same placeholder Spades used, "The Deal", "Each of the 4 players is dealt 13 cards. Everyone plays for themselves — the goal is to take as few points as possible.")
2 (.system("arrow.left.arrow.right"), "Passing", "Pick 3 cards to pass to another player. You pass left, then right, then across, and then hold and keep your hand.")
3 (.system("suit.heart.fill"), "The Play", "The 2 of clubs leads. Follow the suit led if you can; the highest card of that suit wins the trick. Hearts can't be led until one has been played.")
4 (.crown.fill, "How to Win", "Every heart is 1 point and the Queen of Spades is 13. Take all of them and you 'shoot the moon': you score 0 and everyone else gets 26. When someone reaches 100, the lowest score wins!")
```
`The Deal`, `The Play`, `How to Win` are existing keys' *titles* only; the descriptions and `Passing` are new strings.

### 7.3 Assets (placeholders; final art is a HUMAN task)
- `gameCardArtElements/heartsTitleText.imageset` — 682×1023 RGBA, stacked bold-serif "Hearts" top-left plus 180°-rotated copy (like `spadesTitleText`; English only).
- `gameCardArtElements/heartsArt.imageset` — 682×1023 RGBA, one red heart glyph, mostly transparent (like `spadesArt`).
- `transcript/HeartsDefault.imageset/HeartsDefault.png` — 1080×720 RGB no alpha, four white cards with hearts on felt (like the `SpadesDefault` placeholder).
Build them with PIL as Spades S7/S4a did.

## 8. Localization
Same process and tooling as Spades §8 (`docs/cribbage/tools/l10n/extract_new_keys.py` / `merge_strings.py`; entries under `docs/hearts/l10n/` as `hNx_build.py` + `.json`; rebuild after each merge). Reuse existing translations: the `Hearts` suit word, the trick vocabulary from Spades S8a, and `Next`. New vocabulary that needs translating:
- Captions (manual keys): `Let's Play Hearts!`, `Your turn in Hearts!`, `I won in Hearts!`, `You won in Hearts!`, `Joined Hearts!`; Voice Control labels `Hearts game`, `Hearts card game`, `Hearts Invite`, `Hearts Game Invite`.
- Passing: `Pass`, `Pass 3 cards left`/`right`/`across` (use a `%lld`-free three-key set or one interpolated direction word — pick one during H5), `Hold — no pass this hand`, `Confirm pass`, `Confirms your pass.`, `Waiting to pass…`, `%lld/3`.
- Play/scoring: `Hearts broken`, `Queen of Spades`, `%lld points`, `%@ shot the moon!`, `Everyone else +26`, `Total`, score-line strings from §5–6, `Hearts Rules`, `Passing`, and the four rules descriptions.
- Method as Spades/Cribbage: real card-game vocabulary per language (Hearts is widely played; most languages have a standard term for "shoot the moon" or none — translate for meaning, flag coinages for native-speaker review). The game name is the suit word (`Hearts` key) so captions match the menu title, as Spades did.

## 9. Verification
- Engine harness at `docs/hearts/tools/engine-harness/` (`run.sh`, `tests/{Support,Scenarios,Fuzz,main}.swift`) modeled on Spades'. Named scenarios and invariants per §2.4; fuzz ≥2000 games; random-legal passing (choose any 3) and random-legal play.
- Payload size check `< 4000` (§3.3).
- `xcodebuild` Debug/iphonesimulator, `CODE_SIGNING_ALLOWED=NO`, green with no warnings.
- Simulator play-through (H9) — blocked on the iMessage-send HUMAN task: invite → 4 joins → pass → exchange → a full hand → results panel → next deal (hand 1 passes right; hand 3 is the hold hand) → win screen (construct directly, 100 points isn't reachable by hand).

## Notes / possible later amendments
- 3-player (remove 2♦) and 5-player variants, the J♦ −10 bonus, "moon shooter −26" scoring, and Q♠-breaks-hearts are all deliberately out of v1.
- Passing is chosen one seat at a time because iMessage state can't be extended by two devices at once; a seat that has passed can watch the others but has nothing to do until the exchange resolves.
- Tie for lowest at ≥100 just deals another hand (as Spades); confirm the win copy reads fine once built.
