# Hearts for DeckedOut: Implementation Spec (v1)

Repo: `/Users/sawyerchristensen/Documents/DeckedOut`. Extension sources: `DeckedOut MessagesExtension/` (EXT below).

**Hearts is Spades with a different rules core.** Spades (`docs/spades/SPEC.md`, code under `EXT/Games/Spades/`) is already shipped in the same shape (V2-only, exactly 4 seats, trick-taking, identity-tagged step queue, per-seat frame registry, hand-results panel, 21-language l10n). This spec therefore says "same as Spades §N" wherever the mechanism is identical and spells out only what differs. Read the Spades SPEC first, then this. General maps: `docs/cribbage/maps/{game-view-layer,crazy8s-animation-pipeline,transcripts,menu-integration,manager-contract}.md` (`rules-and-scorer.md` is Cribbage-only; ignore it). There is no `docs/hearts/maps/`.

Like Spades' spec, this is a single-pass v1. If a later task finds a bad call, fix this file directly.

**Release pass (December 2026).** The manager shell this spec describes (load, send, lobby, step queue, stash) is no longer Hearts' own: every table game now sits on the shared `TableSession<Table>` base (`EXT/Utility/TableSession.swift`, payload `SeatedEnvelope<Table>` in `EXT/Utility/SeatedTable.swift`). §3 is rewritten for it, and §0, §2, §5, §6, §7.2, §8 and §9 are amended in place where the release pass changed a fact. Where an older "same as Spades §N" pointer describes the old shell, the base's two files are the specification.

## 0. Scope and decisions

- **iMessage-only, human vs human.** No AI opponent.
- **Exactly 4 players, everyone for themselves.** No partnerships, no 3- or 5-player variants (the ROADMAP line is plain "Hearts"; 4 is the standard table and the only one specified). Seats 0-3 are individual competitors. Don't build a variable-seat-count table; a 3-player variant (remove the 2♦) could be added later without changing the engine's shape.
- **One payload, group chats only.** The message is `SeatedEnvelope<HeartsTable>` (`typealias HeartsV2GameState`). Hearts exists only where four people can sit: `HeartsManager.seatCount(forChatOf:)` returns 4 for a conversation of four or more and `nil` below that (the menu refuses to offer it there; the table harness reports `notCreatable`). Seats are claimed in the base's claim order, so the last seat to fill is the one that acts first; nobody is ever seated by opening a bubble. In a chat of exactly four the last person still presses Join, which takes the seat on their device without a message of its own: their first pass is what tells everyone the table is full. Nobody may act until `lobbyIsFull` (the base's `moment` is `.idle`, the view shows the lobby count). People in the chat beyond the four watch (`isWatching`): they get the animations, Skip and the result, and no decision, win or loss.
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
  - **Game end:** after a hand's scoring, if any seat's total is **≥ the table's `targetScore`** (100: `HeartsTable.standardTargetScore`), the game ends and the **lowest total wins**. If the lowest total is tied between two or more seats, `winningSeat` stays `nil` and dealing continues; that hand's result says so (`isTieBreak`), the results panel shows "Tied for the lowest score. One more hand!", and the rules page states it. Scores never decrease (no −26 option, so there's no floor to define).
  - Dealer rotates each hand (`dealer + 1`). First hand dealer is seat 0.
- **No separate scorer module.** Trick resolution and hand scoring are a few lines each and live in the engine (same call as Spades §0). No `HeartsScorer.swift`.
- **Game Center:** `recordWin(sessionID:)` still calls `GameCenterManager.shared.reportWin(firstWin: .firstWinHearts)` beside `WinTracker`; Game Center cannot work in the extension (a standing decision), so it stays a no-op.
- New `.swift` files and imagesets under EXT are picked up automatically. Don't edit `project.pbxproj`. Match house style (`motionSpeed`, `comment:` on every string, `withAnimation(...).speed(motionSpeed)`).

## 1. Architecture in one paragraph

A pure, deterministic, seat-indexed engine (`HeartsTable`) holds the whole game; players decide only `.pass([Card])` and `.play(Card)`; everything else (exchange, trick resolution, scoring, next deal) resolves inside `apply(_:by:)`, returning an ordered `[HeartsStep]`. Seeded shuffles (seed + hand number). A turn is the run of decisions one seat makes until the turn passes to a different seat; only then does the shared base send a message. The payload carries the last seven turns (`2·seats − 1`: `turnLimit(seatCount:)` in `SeatedTable.swift`), so a player who returns is shown everything since the last step they saw, replayed from each turn's starting table.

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

enum HeartsPlayRefusal: Equatable {       // why a card isn't among the legal plays: the hint a refused tap gets
    case mustLeadTwoOfClubs, mustFollow(Suit), heartsNotBroken, noPointsOnFirstTrick
}

enum HeartsEvent: Equatable {
    case passed(seat: Int)                                   // seat locked in its pass (cards NOT included; hidden until the exchange)
    case exchanged(received: [[Card]])                       // index = seat: the 3 cards each seat now holds from its neighbor
    case played(seat: Int, card: Card)
    case trickWon(seat: Int, cards: [Card?], points: Int)    // 4 cards in seat order; points = point value of this trick
    case handScored(result: HeartsHandResult)
    case newDeal(dealer: Int)
    case gameWon(seat: Int)
}

struct HeartsHandResult: Equatable, Codable {   // Codable: a device keeps a result it hasn't shown yet (§3.2)
    let points: [Int]          // per seat, hand points captured BEFORE the moon adjustment (sum is always 26)
    let moonShooter: Int?      // seat that took all 26, else nil
    let scoreDelta: [Int]      // per seat, what was actually added to the running score (moon applied)
    let totalsAfter: [Int]     // per seat, running score after this hand
    let isTieBreak: Bool       // the target was reached but the lowest total is shared: another hand follows
}

struct HeartsStep: Equatable { let event: HeartsEvent; let after: HeartsTable }
```

### 2.2 `HeartsTable`

```swift
struct HeartsTable: Codable, Equatable {
    enum Phase: String, Codable { case passing, playing, gameOver }
    static let standardTargetScore = 100

    let seed: UInt64
    let targetScore: Int             // the game ends after a hand that leaves any seat at or above this; fixed when the game is made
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
- `passDirection: HeartsPassDirection` = `HeartsPassDirection(rawValue: ((handNumber % 4) + 4) % 4) ?? .hold`.
- `passOrder: [Int]` = `(0..<4).map { (dealerSeat + 1 + $0) % 4 }` with `dealerSeat = ((dealer % 4) + 4) % 4`. Both are read before a payload has been checked (`isWellFormed`), so they hold for any hand number or dealer a message could carry; for a well-formed table they are `handNumber % 4` and `(dealer + 1 + i) % 4`.
- `passTarget(fromSeat:) -> Int?`: `.left` → `(s+1)%4`, `.right` → `(s+3)%4`, `.across` → `(s+2)%4`, `.hold` → `nil`.
- `actor: Int?`: `.passing` → first seat in `passOrder` with `passes[seat] == nil`; `.playing` → first seat in `(0..<4).map { (trickLeader + $0) % 4 }` with `currentTrick[seat] == nil`; `.gameOver` → `nil`.
- `ledSuit: Suit?`: suit of `currentTrick[trickLeader]` once played.
- `isFirstTrick: Bool` = `trickNumber == 0`.
- `legalPlays(forSeat:) -> [Card]`:
  1. Leading the first trick (`isFirstTrick`, `ledSuit == nil`): exactly `[2♣]` (the leader is by construction the 2♣ holder).
  2. Leading later: every card except hearts, unless `heartsBroken` or the hand is all hearts → then every card.
  3. Following: the cards matching `ledSuit` if any exist. Otherwise (void): every card, **except** on the first trick remove hearts and the Q♠ unless that would leave nothing (i.e. the hand is entirely point cards, in which case everything is legal).
  4. Following on the first trick with clubs in hand: clubs only (rule 3 already yields this; note the point-card restriction never bites a club-holder).
- `refusal(of:forSeat:) -> HeartsPlayRefusal?`: why a card in the actor's hand isn't in `legalPlays` (nil when it is, or when it isn't that seat's to play): leading the first trick → `.mustLeadTwoOfClubs`; leading a heart → `.heartsNotBroken`; holding the led suit → `.mustFollow(suit)`; otherwise (void on the first trick) → `.noPointsOnFirstTrick`.
- `canPass(_ seat:)`: `phase == .passing && actor == seat`.
- `pointValue(of card:) -> Int` (static): heart → 1, Q♠ → 13, else 0.

**Construction.** `static func newGame(seed:targetScore: = standardTargetScore) -> HeartsTable`: `dealer = 0`, `handNumber = 0`, `scores = [0,0,0,0]`, deal hand 0. A shorter game is that one argument (or the constant).

**Shuffle.** Canonical 52-card order, our own Fisher-Yates over `HeartsSplitMix64`. Each hand's generator is seeded with the first output of a second SplitMix64 keyed `seed ^ (hand &* 0xD6E8FEB86659FD93)`. (The first version seeded `seed &+ hand &* 0x9E3779B97F4A7C15`, the generator's own increment: every hand then drew the previous hand's stream one draw later, so consecutive deals were correlated. The harness scenario `shufflesAreIndependent` holds this.)

**Deal** (private, `mutating deal()`): deal 13 rounds one card at a time starting left of the dealer via `removeLast`; reset `passes = [nil ×4]`, `receivedCards = [[] ×4]`, `currentTrick`, `trickNumber = 0`, `heartsBroken = false`, `handPoints = [0 ×4]`. If `passDirection == .hold` → `phase = .playing` and `trickLeader = seat holding 2♣`; else `phase = .passing` and `trickLeader` is set when the exchange resolves. Does not touch `scores`.

### 2.3 `mutating func apply(_ decision: HeartsDecision, by seat: Int) throws -> [HeartsStep]`

Validate fully before mutating; on error the table is unchanged. Each step snapshots `self` after its mutation.

**Pass.** Checks: `phase == .passing` (`wrongPhase`), `actor == seat` (`notYourTurn`), exactly 3 cards, all distinct, all in `hands[seat]` (`illegalPass`). Set `passes[seat]`; emit `.passed(seat:)`. If any seat still hasn't passed, return. Otherwise resolve the exchange: for each seat `s`, `t = passTarget(fromSeat: s)!`; remove `passes[s]` from `hands[s]`, then add them to `hands[t]`; `receivedCards[t] = passes[s]`; clear `passes` back to all-nil; emit `.exchanged(received: receivedCards)`; `phase = .playing`; `trickLeader` = seat holding 2♣. (Do all removals before all additions so a seat never receives before it has given.)

**Play.**
1. Checks: `phase == .playing`, `actor == seat`, card in `hands[seat]` and in `legalPlays(forSeat:)` (`illegalPlay`).
2. Remove from hand, set `currentTrick[seat]`; if `card.suit == .hearts` then `heartsBroken = true`. Emit `.played`.
3. If the trick is incomplete, return.
4. Resolve: `winner` = seat with the highest `heartsStrength` among cards of `ledSuit`. `points` = sum of `pointValue` over the four cards. `handPoints[winner] += points`; `trickLeader = winner`; `trickNumber += 1`; `currentTrick = [nil ×4]`; then emit `.trickWon(seat:cards:points:)`. The trick is off the table in that step's own snapshot (the event carries its cards), so no later step, the hand's results and a finished game included, shows a swept trick again.
5. If `trickNumber == 13` (all hands empty), score the hand and return.

**Hand scoring.**
```
moon = handPoints.firstIndex(of: 26)
delta[s] = moon == nil ? handPoints[s] : (s == moon ? 0 : 26)
scores[s] += delta[s]
low = scores.min()!; lowSeats = seats where scores[s] == low
targetReached = scores.max()! >= targetScore
isTieBreak = targetReached && lowSeats.count > 1
emit .handScored(HeartsHandResult(points: handPoints, moonShooter: moon, scoreDelta: delta, totalsAfter: scores, isTieBreak: isTieBreak))
if targetReached && !isTieBreak: winningSeat = lowSeats[0]; phase = .gameOver; emit .gameWon(seat:); return
// otherwise (target not reached, or a tie for the lowest): keep dealing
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

Named harness scenarios (each a hand-built table via `JSONDecoder` or memberwise setup): left/right/across/hold pass directions each exchange the right cards; 2♣ holder changes after a pass; first-trick void with a mixed hand can't dump a heart/Q♠; first-trick void with only point cards can; hearts can't be led until broken; all-hearts hand may lead a heart; Q♠ doesn't break hearts; a moon shot (shooter 0, others +26); a tie for the lowest score at ≥100 keeps dealing and is marked `isTieBreak`; game-ending hand names the lowest seat; the game ends at the table's own `targetScore` (`targetScoreIsTheTables`); a won trick is off the table in its own step (`wonTrickLeavesTheTable`); every refused card has its reason (`refusalReasons`); consecutive hands' shuffles are independent (`shufflesAreIndependent`).

`tests/WellFormed.swift` holds `isWellFormed` (§3.1): every table a real game passes through is well formed (the fuzz checks each one), `passDirection` and `passOrder` never trap whatever the payload's counters say, and tables broken one to three fields at a time (wrong array lengths, out-of-range seats and counters, duplicated cards, impossible totals) are either refused or, where the mutation happens to leave a legal table, played on without a trap, every table on the way passing the check too. (The one exception is by design: a table at `handLimit` is accepted and the one after its hand is not, so a game brought there by hand becomes unreadable rather than counting on.)

## 3. Payload and session: `EXT/Games/Hearts/Logic/`

`HeartsGameState.swift`, `HeartsGameManager.swift`, `HeartsNarration.swift`, `HeartsTableSim.swift`. The session itself (loading, sending, the lobby, the step queue, catch-up, the unsent-move notice, per-session records) is `TableSession`; nothing here re-implements it.

### 3.1 Payload: `HeartsGameState.swift`
`typealias HeartsV2GameState = SeatedEnvelope<HeartsTable>`, `extension HeartsStep: SeatedStep {}`, and `extension HeartsTable: SeatedTable` with `schemaVersion` 1, `seatCount` 4, `isOver`, and `isWellFormed`. A payload that passes `isWellFormed` cannot crash the views, the bubble or `apply`: all six per-seat arrays have four entries; `handNumber`, `dealer`, `trickLeader` and `targetScore` are in range; no total exceeds 26 a scored hand, and between them the totals are 26 a scored hand or 78 for a moon; a hand is in play only while nobody has reached the target or the lowest total is tied; no card appears twice; and per phase the table is one the engine could have left between two decisions (passing: full hands, passes only by the first seats of the pass order and only of cards in hand; playing: the trick's cards belong to the first seats after its leader, hand sizes match the trick number, the points taken are the point cards no longer in play, and the actor has a legal play; game over: nothing in play, a single lowest total at or past the target, and it is the winner's). The conformance stays out of `HeartsEngine.swift` so the engine harness compiles that file alone.

### 3.2 `HeartsManager: TableSession<HeartsTable>`
- Overrides: `gameType`, `seatCount(forChatOf:)` (4 when `people >= 4`, else nil), `newTable`, `seatWon`, `recordWin`, `didRevealGameEnd`, `didCommit`, `didLoad(keepingInput:)`, `didPerform`, `willSend`, `lastMoveSummary`, `stashExtra`/`restoreStashExtra`, `skipPendingSteps()`, `commitStep(id:)`, `playerHand`.
- `TurnPhase` (`animationPhase, passingPhase, playPhase, idlePhase, gameEndPhase`) is read off the base's `moment`; `.deciding` is the only time the player may act (a hold hand never enters `passingPhase`).
- Local pass selection: `@Published var pendingPass` (0-3 cards, not sent until confirmed). `togglePassCard(_:)` adds or takes back; a fourth card is refused with the error haptic and `refusedPassCount += 1` (the counter shakes). `confirmPass()` performs `.pass` at exactly 3. The picked cards survive closing the extension through `stashExtra`, and are restored only as far as it is still the player's pass and the cards are still in hand (distinct, at most 3); a message arriving in place keeps them the same way.
- `play(_:)`: a legal card performs `.play`; an illegal one gets the error haptic and `refusedPlay` (`HeartsPlayRefusal`), which the view shows as a hint for 2.5 s and VoiceOver speaks.
- `didCommit`: card slap for a play, a tick for a pass, the exchange and a trick, a thump for the Queen of Spades' trick or a moon shot, the deal sound, and the VoiceOver announcements (§5.5).
- **A hand's results are owed until their panel has been up.** The base keeps one record of how far this device has watched (the first step it has not shown) and writes it as each step lands, whoever's turn it is, so a step that has landed is never queued again, on the same message or a later one. A player who closes before a hand is scored therefore sees the panel on the next open from its own step, in its place after the last trick; anyone who closes with the panel up finds its step behind them. For that the results are kept on file from the moment their step lands: `didCommit` saves them on every device as `.handScored` is committed (`SessionRecords`, key `hearts_handResult_<session>`, tagged with the hand that follows the scored one, also where the game ended instead of dealing it: `handAfterLastScored(in:)`), and `skipPendingSteps()` saves one it jumps over. Nothing else saves them. `unshownHandResult` holds it from the commit of its `.handScored` step (or from the load, or the skip) until the view calls `handResultWasShown(_:)`, which it does only once the panel has had its dwell with no table notice over it, or when the player presses Skip with the panel up. `owedHandResult` is that result unless its own step is still waiting in the queue; the view shows an owed result before anything newer. So the panel has its dwell exactly once in each of: watched live; closed on the send, or anywhere before the hand is scored, and reopened on the same or a later message (from the step); closed with the panel up, by the player who ended the hand, by anyone catching up or by a watcher, and reopened on the same or a later message (kept: it comes up before the deal and anything newer); closed after the panel and before the deal (not again); Skip before the panel, live or during the playback (kept, once the table has settled); Skip with the panel up (not again); "Your move wasn't sent." already up when the step lands (no panel under the notice, kept, shown when it is gone); the notice arriving over the panel (the panel stays, its clock stopped, and has its whole dwell once the notice is gone); closed under the notice (kept, shown after Send Again).
  - **The game's last hand is no different.** Its results are kept the same way, the `.gameWon` step waits behind them (also under a notice), and the end screen stays down while they are owed: panel, then trophy, on this open or the next. Only Skip to the end of the game drops them: the end screen it goes to has the totals.
  - The record is dropped when the panel has had its dwell, on that Skip, or when the hand after it is over (only a watcher can stay away that long: a player has to act in every trick). A record ahead of the loaded table is left alone: it is the player's own unsent turn (they ended the hand, saw it scored and act first in the next), which `restoreStashExtra` takes up once the mid-turn stash has put the turn back, or an older bubble is on screen.
- **Steps the player just tapped are told apart from the same steps played back.** `didPerform` notes the ids of the steps a decision queued (`liveStepIDs`); `commitStep(id:)` tells `didCommit` whether the step landing is one of them. A card the player has just tapped is not read back to them; the same card played back from a payload or the stash is announced like any seat's, under the name "You" (§5.5). That holds wherever the playback starts in the turn: a bubble being opened clears the ids and queues what is left of the turn under new ones, and a message arriving for the game on screen is queued behind the steps still waiting, which keep theirs.
- `lastMoveSummary`: "Played Queen of Spades" (`Played %@ of %@`) or "Passed 3 cards", so a group's notifications say what happened instead of "Your turn in Hearts!" hundreds of times. Wins are recorded only in `recordWin(sessionID:)` and the bubble's `onAppear`.
- `HeartsNarration.swift` (Foundation + UIKit, compiled by the table harness): seat and card names, the pass prompt, the hold note, the "Waiting for %@…" status, the refusal hints, the move summary, the winner headline and the VoiceOver announcements.

### 3.3 Message flow and volume
- Passing: 4 messages (one per seat, in `passOrder`); none on hold hands.
- Play: a seat's turn is the run of plays until `actor` is someone else. The trick winner is the last to play in that trick and leads the next, so they keep acting into the next trick; the base sends when the actor stops being the local seat.
- **Volume is real.** Roughly 3 messages per trick (~40 per hand plus 4 for the pass); the table harness measures about 580-660 messages for a 100-point game of random legal play (random play runs longer than people do). Game length is the owner's call and a standing decision keeps it at 100: `HeartsTable.standardTargetScore` (or `newGame(seed:targetScore:)`) is the one place to change it, and the scoreboard, the fuzz and `isWellFormed` all read the table's own `targetScore`. The rules page's "When someone reaches 100" would change with it.

### 3.4 Self-play: `HeartsTableSim.swift` (`#if DEBUG`)
`extension HeartsManager: TableSimPlayable`: `simAutoplay()` does one thing a player could do through the functions the views call (`togglePassCard`, `confirmPass`, `play`): pick a card for the pass, take one back, confirm, play a legal card. Now and then it first makes a tap the game has to refuse (Pass before three cards are picked, a fourth card, an unplayable card, which must also give its reason) or taps again straight after (Pass twice, a card of the hand while the last tap is still animating: a trick's winner leads again in the same turn, so only the handler's own guard stops a second card), and whenever the decision is not the local player's (someone else's turn, steps still animating, the game over) it taps a card of the hand and Pass anyway. A refused tap is not an action: the call goes on to a real one, or answers nil. Each such tap is checked against the table, the shown table, the turn number, the turn's decisions, the waiting steps and the picked cards; if anything moved, the answer is a line starting `BUG: `, which fails the table harness. `simResult` and `simSummary` read the winner and the four totals from `table`.

## 4. MessagesViewController and other integration edits

Follow `docs/cribbage/maps/menu-integration.md` and mirror the Spades commits (`3263ce3` S3, `4e60208` S4a, `df32158` S4b are the exact site list). Hearts values:
1. `GameType.hearts` after `spades`, before `unknown`. Its raw value on the wire is `"hearts2"` (the plain name is retired: builds 3.8.0 and 3.9.0 still answer to it with the old payload). Always use the enum case, never the string.
2. `decideTranscriptView`: `case .hearts` hands the payload to `HeartsTranscript` (§6), which decides for itself what to draw; the host attaches the tap that opens the table.
3. `presentGameView`: `HeartsManager` / `HeartsRootView(game:)`.
4. `createGame`: `.hearts`, `activeGameEngine = HeartsManager.shared`, image `"HeartsDefault"`, caption `NSLocalizedString("Let's Play Hearts!", comment: "Hearts invite caption/summary")`. Offered only where `seatCount(forChatOf:)` is not nil (`GameType.minimumChatSize`).
5. `sendGameMove`: the host words the outgoing caption (the winner's "I won in Hearts!", otherwise "Game over!" for a finished group game) and uses the manager's `lastMoveSummary` for a move; image `"HeartsDefault"`.
6. `sendJoinMessage`: `"Joined Hearts!"`, `"HeartsDefault"`.
7. `loadGameStateToMemory`: `case .hearts`.
8. `WinTracker.totalWins`: add `"Hearts"`.
9. `GameCenterManager.Achievement`: `firstWinHearts = "deckedout.first_win.hearts"` plus `syncAchievementsWithWinCounts()` (menu-integration §18).
10. `RulesView`: title `"Hearts Rules"`, pages §7.2.
11. `MainMenuView`: `availableGames` `MenuGame(type: .hearts, title: "Hearts")`, submenu case (reuses `cribbageSubmenuView` with the hand-size picker hidden, as Spades did), `titleTextName` `"heartsTitleText"`, `artName` `"heartsArt"`, send-reminder / `cardsAnimatedAway` / pulse gates learn `.hearts`.
12. `DeckInviteChant`: `.hearts` case.

## 5. Game UI: `EXT/Games/Hearts/UI/`

Portrait iPhone (width 375-440), respect `extensionWidth`. Start each file from its Spades sibling; differences only:

- **`HeartsRootView.swift`** — the join gate (`JoinGameView(currentPlayers: game.joinedSeatCount, ...)`), then the game view with `.tableNotices(for: game)` (update needed / unreadable / move wasn't sent) and left-to-right layout: the table is a spatial diagram.
- **`HeartsGameView.swift`** — orchestrator (layout, frame registry keyed by `HeartsFrameSlot`, flying cards, step driver, rules button, the status row). The step driver animates `pendingSteps.first`, then calls `commitStep(id:)`; it is restarted on `stepsResetGeneration` and launched on `stepsGeneration`, every wait is a `try await Task.sleep` scaled by `motionSpeed`, and before anything newer it puts up a hand result this device still owes (`owedHandResult`, §3.2), unless a table notice is up: then it waits, and the driver is started again when `hasTableNotice` clears. A `.handScored` step puts its panel up itself unless a notice is up, and `.gameWon` waits while results are owed. `presentResults` stops the panel's clock while a notice is over it and calls `handResultWasShown(_:)` when the dwell ends; Skip with a panel up calls it too, and does nothing once the queue is empty. Its `statusOverlay` shows nothing of its own while `game.hasTableNotice`, nor the end of the game while its last results are owed, and stops growing where the table's text does. A watcher's `WatchingBadge` is part of the table, not an overlay: it sits above the face-down fan at the bottom (the room the smaller fan leaves in the hand's frame), where it covers nobody's cards.
- **`HeartsOpponentsView.swift`** — 3 face-down fans (left, across, right). **No partner tint**: all three are opponents. Show each opponent's captured points this hand as a small badge (hearts glyph + count, white on a dark red capsule once there are any; it pulses harder when a trick with the Queen of Spades lands, and there is no separate Q♠ mark) since capturing is the point of the game; the to-act ring as in Spades. The light and the ring go round the whole seat: the fan with its turned end cards, the name and the points badge. `RotatedHandLayout` reports one upright card's height, so the seat takes the fan's real room from `HeartsFaceDownFan.reach` (a full 13's corners above and below the middle, whatever is left of the hand, so nothing under it moves); a side seat's tilted fan reaches further up, which is what sets it lower than the far one. A long name takes a second line before it gets smaller. The seat that dealt wears a "D" mark beside its points, where it takes no room from the name. `HeartsFaceDownFan` takes the hand number as its `dealKey` (below).
- **`HeartsTrickView.swift`** — copy `SpadesTrickView` (seat-relative 4 slots).
- **`HeartsPlayerHandView.swift`** — 13-card fan. A card's tap area is taken before it is turned, dropped or raised, so a tap plays the card drawn under it (a full hand leaves 21 pt of each showing). **Two modes:** during `.passingPhase` a tap toggles the card into `pendingPass` (selected cards lift, capped at 3); during `.playPhase` a tap plays if legal, illegal cards dimmed with error feedback (Spades treatment). Cards received in the exchange carry a subtle marker until the first trick is complete (cleared once `trickNumber > 0`). **A hand is one deal** (`dealKey`, the hand number, here and in `HeartsFaceDownFan`): its cards grow in through `CribbageDealEntrance` when the deal lands or the view first appears, and the view notes that deal as dealt on the next pass of the run loop (`dealtKey`). A card created later in the same deal (the three a seat receives in the exchange, which is the only way a card reaches a hand after the deal) gets `isDealing: false` and is there at once. Card ids repeat from hand to hand, so it is the hand number, not the cards, that says a new deal has come.
- **`HeartsPassBarView.swift`** — (replaces `SpadesBidSheetView`) shown in the utility row during `.passingPhase`: text "Pass 3 cards left/right/across" (direction from `passDirection`), a `n/3` counter, and a confirm button that is disabled (not merely dimmed) until 3 cards are raised; the counter shakes when a fourth card is tapped, and is never cut short: the words give way. With button shapes on, the rules and card-size buttons drop their words while the bar is up. Where the prompt has a line of its own (the utility row, below), the bar is the button alone (`showsPrompt`). Once the viewer has passed, their three cards stay raised and the row says who the table is waiting for.
- **`HeartsScoreBoardView.swift`** — **4 lanes** (one per seat, viewer first), numeric score plus a "target 100" progress fill, and the same badge with this hand's captured points so far (`table.handPoints`); as a hand is scored, what it added ("+26") takes the badge's place for a moment, in the lane it belongs to. Lowest score gets a subtle highlight (leader-in-good-sense), once the four differ. The viewer's own lane carries the dealer's "D" mark when that seat dealt (the bottom seat has no label under its cards to wear it), and VoiceOver's score value says "Dealer" for it. Model on `SpadesScoreBoardView` widened to 4 lanes, seat colors from `CribbageSeatStyle` (4-seat palette, same as Cribbage's 4 lanes).
- **`HeartsHandResultsOverlay.swift`** — copy `SpadesHandResultsOverlay`: 4 rows (name/seat, points taken, delta, new total); moon shot gets a headline ("<seat> shot the moon! Everyone else +26"); tap/`Next` to advance, 2.6s dwell. The numbers are never cut; a long name takes a second line first. It is read, not part of the table's diagram, so it is laid out in the app language's own direction (`LayoutDirection.ofAppLanguage`), as are the end screens.
- **`HeartsText.swift`** — the strings only the views use: `handResultsContent` (with "You shot the moon!" for the viewer and the tie-break note), `standingsLines`, the seats' VoiceOver values. Seat and card names, hints and announcements are in `Logic/HeartsNarration.swift`.
- **`HeartsViewComponents.swift`** — `HeartsFrameSlot`: `playerCard(Int)`, `opponentSlot(seat:index:)`, `trickSlot(seat:)`, `scoreLane(seat:)` (there is no pass zone: a pass flies toward the middle of its target's fan). Reuse `CribbageCardAnchor`, `reportsCribbageAnchor`, `CribbageSpace`, `CribbageDealEntrance`, `RotatedHandLayout` like Spades did.

Layout, top to bottom: opponents; scoreboard; trick center; utility row; hand. Overlay order as Spades §5.2.

**The utility row** is where the table talks, since it covers nothing: rules button, then the pass bar while passing or otherwise up to two lines of status (why the card just tapped wasn't played, for 2.5 s; "No passing this hand" at the start of a hold hand; "Your turn!" or "Waiting for Left Opponent…"), Skip while animating, and the card-size button. The seat to act is lit and ringed. At larger text (`xxLarge` and up) or with button shapes on, the room between the buttons is too narrow for a sentence and its seat name, so the same words, pass prompt included, get a line of their own above the row (`statusHasOwnLine`), always kept free so the table doesn't move. With button shapes on, the words beside the rules and card size icons go where the row can't hold every button's; Skip keeps its own. The bare icons and the pass button answer taps over 44 pt without being drawn any larger. The waiting pill is for the lobby only ("n / 4" over the empty trick area); once everyone is in nothing covers the hand the player is planning with.

**Sizing.** `layoutScale` gives the cards (the three fans, the trick, the hand) whatever height the parts that don't scale leave, between 0.55 and 1 of their design size. The table's text follows Dynamic Type up to `accessibility1` and stops there (one fixed page, no scrolling; the card-size switch is what makes the cards readable); the scoreboard lanes, seat labels and button row grow with it up to their own caps.

**Decks.** A card played by another seat keeps that seat's deck art in the trick and in the sweep (`CardView(backImageName:)`), as it had in flight. Cards a seat has passed are out of its fan from the moment they're passed (`passedCardCount(forSeat:)`), on this open and any later one; the viewer's own stay raised in the hand until the exchange. Cards received in the pass stand 8 pt proud of the fan with a yellow dot on the top-left corner until the first trick is done.

### 5.5 Accessibility
- VoiceOver hears what happens as each step lands (`didCommit` → `announcements(for:)`, queued at low priority): another seat's pass or play ("Left Opponent: Queen of Spades"), the viewer's own card when it is played back on a later open ("You: Queen of Spades"; never the card they have just tapped, and never their own pass), the cards received in the pass, who took the trick and what it cost, "No passing this hand", who won, and "Your turn!" (with the pass prompt when that is the turn). A refused card speaks its reason.
- Every element reads its state: each seat ("Left Opponent. Cards: 12", value "Points this hand: 3, Dealer, Their turn"), the trick in play order from the lead plus "Hearts are broken", the scoreboard (four totals and points this hand, and "Dealer" on the viewer's own seat when it dealt), each card in hand (selected to pass / received in the pass / can't play this card), the pass button ("2 of 3 selected", disabled until 3).
- The results panel waits for "Next" under VoiceOver, takes the focus and is modal while it is up (not under a notice, which is modal itself); the two-finger scrub moves on too. A watcher's final standings are not modal: nothing puts them away, and the revealed hands and the rules button behind them stay in reach.
- Numbers go through `.formatted()` and lists through `ListFormatter`, so they follow the device's numerals and separators.

Step durations (÷ `motionSpeed`):

| Event | What happens | Duration |
|---|---|---|
| `.passed` | Another seat's 3 face-down cards slide off the end of its fan toward the middle of its target's fan and fade out. The viewer's own pass has no flight: those cards stay raised in the hand until the exchange | 0.5 |
| `.exchanged` | No flight: the passed cards leave every fan and the three each seat receives are in their place as the step lands, with no deal-in of their own (`isDealing: false`); the viewer's are raised and wear the "new" marker; the hand re-sorts | 0.7 |
| `.played` | Card flies to the trick slot, flips face-up if from an opponent | 0.5 |
| `.trickWon` | Glow on the winning card; the four cards sweep to the winner's scoreboard lane; a point-bearing trick (points > 0) bumps that lane's captured-points badge (Q♠ gets a heavier pulse) | 0.7 |
| `.handScored` | Results panel (§5.4 above), tap to advance | 2.6 |
| `.newDeal` | Panel dismisses, staggered deal-in + deal sound | 0.7 |
| `.gameWon` | — | 0.2 |

Win screen: `WinScreenView(playerHasWon:winMessage:lines:showsResultLine: false)` with the winner by seat as the message ("You won!" / "Left Opponent won!": one of three opponents winning isn't "your opponent won") and the four totals as lines, lowest first. A watcher gets `HeartsFinalStandingsView` instead ("Game over!", the winner, the four totals), in the empty trick's place under the score board: no trophy and no loss. The hearts-broken mark is gone by then.

## 6. Transcripts: `EXT/Games/Hearts/TranscriptViews/`

`HeartsTranscript` is the bubble's entry view: it decodes the payload once, treats one that is not `isWellFormed` as unreadable, takes its identity from `localIdentity(for:isFromMe:)`, and draws `HeartsTranscriptInvite` while `showsInvite`, else `HeartsTranscriptV2`. An unreadable payload gets a notice on the felt at the bubble's usual size: "Update the app to keep playing" when its `schemaVersion` is newer than this app's, "Error loading match data." otherwise.

`HeartsTranscriptV2`: the viewer's remaining hand (sorted as in the game; a fan that keeps its left-to-right overlap in right-to-left languages and narrows its spread as it fills; with big-letter faces on, the cards take the bubble's whole width and get smaller as the hand gets fuller, so every rank shows whole) with the score line "You 34 · Low 21" on a dark capsule (one line, which stops growing at `accessibility1` so the last number is never cut off), and a caption worded for whoever is looking, since four players and any number of watchers read the same message: "Your turn in Hearts!" for the seat to act, "Waiting for Left Opponent…" for the others, "Watching" for someone with no seat (who sees the trick in play instead of a hand, or the one just taken until the next is led, and "Low 21"; with no card played yet, the four totals). Finished: the winner sees the trophy and "I won in Hearts!"; the other three see the loss mark and "Game over!"; a watcher sees a checkered flag and "Game over!". VoiceOver reads the caption and the score line, the four totals for a watcher, and at the end who won and the four totals. `.onAppear` records the win via `WinTracker.recordWinOnce(for: "Hearts", sessionID:)` only for the winner. The invite bubble takes its back from `senderCardBack` and its count from `claimedSeatCount` (seats no longer fill in index order).

**Invite chant:** `DeckInviteChantGame.hearts` with `var hearts = ["HEARTS"]` (6 wide, fits the 5-wide-lead Latin locales; the 4-wide leads en/da/tr need a 4,4 split e.g. `[" HEA", "RTS!"]` — same width rules as Spades' chant in `menu-integration.md` §19). Per-locale forms happen in H8 using each language's game name, sized to each lead's width as Spades S8c did; fall back to English glyphs where no split fits.

## 7. Menu, rules, assets

### 7.1 MainMenuView
`availableGames` append `MenuGame(type: .hearts, title: "Hearts")`; `MenuGame.displayTitle` returns `HeartsManager.gameName` for it, so the menu shows the game's name and not the suit word. Submenu is the deck stack (`cribbageSubmenuView`), hand-size picker hidden (fixed 4 players/13 cards). Gates as §4.11.

### 7.2 RulesView hearts pages
```
title: "Hearts Rules"
1 (.custom("colored.rectangle.stack.3d.up") — same placeholder Spades used, "The Deal", "Each of the 4 players is dealt 13 cards. Everyone plays for themselves — the goal is to take as few points as possible.")
2 (.system("arrow.left.arrow.right"), "Passing", "Pick 3 cards to pass to another player. You pass left, then right, then across, and then hold and keep your hand. Everyone picks in turn, and the cards change hands once all four have chosen.")
3 (.system("suit.heart.fill"), "The Play", "The 2 of clubs leads. Follow the suit led if you can; if you can't, play any card. The highest card of the suit led wins the trick. The winner leads the next trick. Hearts can't be led until one has been played, unless hearts are all you have. On the first trick you can't play a heart or the Queen of Spades unless you have nothing else. Aces are high.")
4 (.crown.fill, "How to Win", "Every heart is 1 point and the Queen of Spades is 13. Take all of them and you 'shoot the moon': you score 0 and everyone else gets 26. When someone reaches 100, the lowest score wins! If the lowest score is tied, another hand is played.")
```
`The Deal`, `The Play`, `How to Win` are existing keys' *titles* only; the descriptions and `Passing` are new strings. The last sentence of pages 2-4 was added in the release pass so the pages say what the engine enforces (sequential passing, leading hearts when they are all you hold, the first-trick restriction, aces high, the tie-break hand), and the polish pass added what to do when you can't follow suit and who leads next; "100" is `standardTargetScore` and changes with it.

### 7.3 Assets (placeholders; final art is a HUMAN task)
- `gameCardArtElements/heartsTitleText.imageset` — 682×1023 RGBA, stacked bold-serif "Hearts" top-left plus 180°-rotated copy (like `spadesTitleText`; English only).
- `gameCardArtElements/heartsArt.imageset` — 682×1023 RGBA, one red heart glyph, mostly transparent (like `spadesArt`).
- `transcript/HeartsDefault.imageset/HeartsDefault.png` — 1080×720 RGB no alpha, four white cards with hearts on felt (like the `SpadesDefault` placeholder).
Build them with PIL as Spades S7/S4a did.

## 8. Localization
Release pass: new strings go in a fragment (key → comment and 27 translations, plural forms where a count is in a sentence) that `scripts/merge_strings.py` merges into `Localizable.xcstrings`; `%lld points` now has plural forms ("1 point"). What follows is the original v1 process and vocabulary.

Same process and tooling as Spades §8 (`docs/cribbage/tools/l10n/extract_new_keys.py` / `merge_strings.py`; entries under `docs/hearts/l10n/` as `hNx_build.py` + `.json`; rebuild after each merge). Reuse existing translations: the `Hearts` suit word, the trick vocabulary from Spades S8a, and `Next`. New vocabulary that needs translating:
- Captions (manual keys): `Let's Play Hearts!`, `Your turn in Hearts!`, `I won in Hearts!`, `You won in Hearts!`, `Joined Hearts!`; Voice Control labels `Hearts game`, `Hearts card game`, `Hearts Invite`, `Hearts Game Invite`.
- Passing: `Pass`, `Pass 3 cards left`/`right`/`across` (use a `%lld`-free three-key set or one interpolated direction word — pick one during H5), `Hold — no pass this hand`, `Confirm pass`, `Confirms your pass.`, `Waiting to pass…`, `%lld/3`.
- Play/scoring: `Hearts broken`, `Queen of Spades`, `%lld points`, `%@ shot the moon!`, `Everyone else +26`, `Total`, score-line strings from §5–6, `Hearts Rules`, `Passing`, and the four rules descriptions.
- Method as Spades/Cribbage: real card-game vocabulary per language (Hearts is widely played; most languages have a standard term for "shoot the moon" or none — translate for meaning, flag coinages for native-speaker review). The game's own name has its own key, `game.hearts.title` (`HeartsManager.gameName`): the catalog's `Hearts` is the suit, which many languages inflect or number differently from the game. The bubbles' Voice Control labels and the menu title (`MenuGame.displayTitle`) use it.

## 9. Verification
- Engine harness at `docs/hearts/tools/engine-harness/` (`run.sh`, `tests/{Support,Scenarios,WellFormed,Fuzz,main}.swift`): named scenarios and invariants per §2.4, the well-formedness mutations (§3.1), and a fuzz of 2000 games of random-legal passing and play (a fifth of them to a target of 50). It compiles `CardDef.swift`, `SeatedTable.swift`, `HeartsEngine.swift` and `HeartsGameState.swift`.
- Table harness: `docs/testing/table-harness/run.sh hearts --games 40 --players 1,2,3,4,5,6 [--seed S]` plays whole games through the real `HeartsManager` for every participant, with its chaos checks (lost sends and devices, stale bubbles, in-place opens, catch-up accounting, the sender's own turn played back from the first step not yet shown, a pass picked but not confirmed still there after a close, one win recorded once) and the self-play's refused taps (§3.4); chats of 1, 2 and 3 are `notCreatable`, chats of 5 and 6 have watchers. `--plain` runs without the chaos, for volume.
- `docs/testing/typecheck.sh Hearts` and `docs/testing/typecheck.sh --release Hearts`: 0 errors under Hearts in both.
- `xcodebuild` Debug/iphonesimulator, `CODE_SIGNING_ALLOWED=NO`, green with no warnings (the owner's last word; not part of the release pass's gates).
- Simulator play-through (H9) — blocked on the iMessage-send HUMAN task: invite → 4 joins → pass → exchange → a full hand → results panel → next deal (hand 1 passes right; hand 3 is the hold hand) → win screen (construct directly, 100 points isn't reachable by hand).

## Notes / possible later amendments
- 3-player (remove 2♦) and 5-player variants, the J♦ −10 bonus, "moon shooter −26" scoring, and Q♠-breaks-hearts are all deliberately out of v1.
- Passing is chosen one seat at a time because iMessage state can't be extended by two devices at once; a seat that has passed can watch the others but has nothing to do until the exchange resolves.
- Tie for lowest at the target deals another hand; the results panel and the rules page say so. Sharing the win instead would be an owner's rules decision.
- Not built in the release pass: an incoming flight for the three cards received in the pass (they are in the hand as the exchange lands, raised and marked, and VoiceOver names them), a flight for the viewer's own pass (the cards stay raised until the exchange), a Queen of Spades mark on the seat that took her (its points badge shows 13 or more), and a way to look back at the last trick.
