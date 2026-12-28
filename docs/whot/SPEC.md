# Whot for DeckedOut: Implementation Spec (v1)

Repo: `/Users/sawyerchristensen/Documents/DeckedOut`. Extension sources: `DeckedOut MessagesExtension/` (EXT below).

**Whot! is the Nigerian shedding game (Crazy Eights' cousin) played with a non-standard 54-card deck of five shape-suits (circles, triangles, crosses, squares, stars) plus five wild "Whot" cards.** Rules researched from Pagat (`https://www.pagat.com/com/whot.html`) and Wikipedia's *Whot!* article, both describing the Nigerian variant as the most complete/popular ruleset (Nigeria's de facto national card game). The *app shape* matches Idiot/Scopa (`docs/idiot/SPEC.md`, `docs/scopa/SPEC.md`): V2-only, identity-tagged step queue, frame registry, results-free single-round game, 21-language l10n. This spec says "same as Idiot §N" where the mechanism is identical and spells out only what differs. **Unlike every other game so far, Whot's card deck is not the shared 52-card `Card`/`Suit`/`Rank` model in `Utility/CardDef.swift` — it needs its own `WhotCard`/`WhotSuit` types and its own card-face rendering**, since a real Whot deck has no spades/hearts/clubs/diamonds and no card carries the same numbers as another suit's card of the same shape. General maps: `docs/cribbage/maps/{game-view-layer,crazy8s-animation-pipeline,transcripts,menu-integration,manager-contract}.md` (generic to any game; Whot's closest sibling for the animation/step-driver shape is Crazy 8s, but the card model and payload follow Idiot's V2-only pattern).

Single-pass v1, like Spades'/Hearts'/Idiot's/Scopa's. If a later task finds a bad call, fix this file directly.

## Changes since v1 (the release pass)

The sections below are the first design. Where they disagree with this list, this list and the code are right.

- **The manager sits on the shared table base.** `WhotManager` is a `TableSession<WhotTable>` subclass and the payload is `SeatedEnvelope<WhotTable>` (`WhotV2GameState` is a typealias); `GameType.whot`'s raw value is `"whot2"`. Loading, sending, the lobby, the step queue, the mid-turn stash and the notices for an unsent move, an unreadable message or a newer version are the base's (§3, §3.4 and the Idiot references no longer describe the code). Nobody is seated without tapping Join, and the last player to join plays first.
- **The market is turned over once.** `WhotTable.marketRefills = 1`; `marketRefillsLeft` travels in the table. When a card is owed and the market can't give it, the step `.marketRanOut` ends the game on the count: the lowest hand total wins (`countValue`: a card counts its number, a Whot 20), then fewer cards, then the first seat after the one whose turn ran the market dry (`countWinner(turnOf:)`, `endedOnCount`). This replaces §0's "Market (stock) depletion".
- **A pick is never quietly paid short.** A draw takes what the market holds, goes on through the turn-over and takes the rest; if the rest can't be given, the game ends on the count there.
- **An 8 never comes back to the player as a skip.** `skipCount(for:) = min(star ? 2 : 1, playerCount - 1)`: with two players every 8 is another turn.
- **A Whot played as the last card names no shape.**
- **General Market across a turn-over** emits the seats served so far, then `.marketReshuffled`, then the rest; only seats that received a card are listed.
- **`WhotTable.isWellFormed`** bounds every count and index, and is checked on every load and in every bubble.
- **Files.** `UI/WhotText.swift` is gone; names, prompts, notices, the move summary and the VoiceOver announcements live in `Logic/WhotNarration.swift`. The manager publishes a `WhotNotice` (skipped, Hold On, last card, market turned over, market ran out) which is shown for a moment. A hand past about ten cards is drawn in two rows. The turn of its cards is shared out over a row (`fanStep`), and `hang(of:)` keeps the lowest corner of the lower row on the page. A seat is a `WhotSeatPlate` (fan, count badge, name on its own line; three across, a name can take two lines and stops growing at `xLarge`). A count of 0 is not drawn: an empty market is an outline, an empty hand is bare.
- **Cards are dealt in once.** `WhotDealEntrance` grows in only the cards a hand or a face-down fan holds when it first appears; a card that arrives later lands as a flight and is simply there when the flight is removed (fading it in afterwards made it blink). `WhotPlayerHandView` places every card in one layer keyed by its id, so a card slides to its new place when the hand grows into a second row or the rows' split moves, instead of being created again. The pile's top card is keyed by its id too (`WhotTableView`), so the face under a landing card changes at once, and a face-down fan that is drawn at its cap of eight backs before and after a move hides none of them (`fanSlotsChanged` in `WhotGameView`): a flight only ever hides the slot it is about to fill or has just left. Several cards drawn at once fly in the order the hand sorts them, and `settle` shows the cards in the hand first and then fades the flights off them, so nothing jumps or blinks as they land.
- **What just happened has a line of its own.** `WhotNoticeLineView` (in `UI/WhotModeBarView.swift`) sits above the utility row at the table's width and at a fixed height (two lines): it shows the warning that the next tap ends the game, or else the current `WhotNotice`. `WhotModeBarView` keeps the prompt ("Pick a card", "Name a shape", the answer to a pick, who the table waits for) and the turn's one button. The text of both stops growing at xxxLarge, since neither row can grow taller. `WhotSuitPickerView` is a row between the utility row and the hand; its discs are 44 points (52 at the largest text) and have layout priority over the felt, which would otherwise be offered an equal share and leave them a dot on a small sheet.
- **The table fits by its cards.** `layoutScale` adds up what doesn't shrink (names, notice, utility row, shape picker, the felt that is held open) and gives the cards what is left, down to 0.6 of their design size. The felt over and under the pile (`emptyFelt`) shares the rest, so the pile lies in the middle; `feltUnderPile` is its least size: room for the waiting pill in a two-person chat and in a lobby, for the Watching badge when somebody watches.
- **Waiting.** `WaitingOverlayView` (the pill and its dim) is shown only while a lobby fills and, head to head, on the opponent's turn. In a group under way the utility row names who is waited for and the ring shows the seat, and nothing dims the table. The pill is centred in the open felt under the pile, measured with `WhotOpenFeltKey`, never over the player's cards or the pile. `WatchingBadge` lies in the same felt, not over the upper hands. Everything over the table (pill, badge, result) is capped at `tableTextLimit` like the table itself.
- **Rings go round the whole seat.** A tilted fan's outer backs stand higher than its middle one. `WhotSeatPlate` leaves `WhotFaceDownFan.overhang` over the fan, as much for every plate of a row, so the turn ring, the gold ring and the flash of a skipped seat enclose every card. The viewer's own hand flashes as a panel over the hand, outside its outer cards.
- **Tap targets.** Rules, Skip, Play and Draw answer in 44 points whatever their drawn size: padding and a `contentShape` inside the button, the same padding taken off again outside it. The shape discs answer halfway to their neighbours.
- **A played card leaves from where it was raised.** `WhotManager.cardLeavingHand` is the player's own live `.played` step while it waits at the head of the queue; the hand keeps that card raised, so its flight starts there and the card doesn't drop first.
- **The result card.** `WinScreenView` for players, `WhotResultView` for somebody watching; both close (X, a tap beside the card, VoiceOver's scrub) and are modal for VoiceOver while they are up. The lines after a count ending are `countLines`: the market ran out, the lowest hand wins, then, only when another hand has the winner's total, the tie-break that decided ("If hands tie, fewer cards wins", "If hands tie, the next player in turn wins"), then every seat's total. The card is drawn from the state (`phase == .gameEndPhase`: a finished table with nothing left to play back), so it comes up once at every opening of a finished game, after whatever steps this device hasn't shown yet, on whoever's turn the game ended; `.id(stepsResetGeneration)` makes that true of a card that was closed, too, when the process has stayed alive. A notice that comes up over it ("Your move wasn't sent") hides it and leaves it in the view tree, so a card that was closed doesn't open again once the move has been resent.
- **A turn of the player's own that is played back is told as theirs.** The base queues a turn again when the extension closed before all of it was shown, from the first step not shown. `WhotManager` keeps the ids of the steps the player's own taps queued on this visit (`liveStepIDs`, emptied when a bubble is opened or the queue is skipped): a card of theirs landing live is not announced, the same card played back is ("You: Played Circle 7"). "You played a 1: play again" is shown and said only when the 1 leaves the player deciding, never for a 1 in the middle of a turn being played back. At a count ending "The market ran out" is said once: by its own step, or by the result when that step was shown before the game was closed.
- **VoiceOver hears where a Skip lands and what a tap will cost.** `skipPendingSteps` announces the winner and the count when the skip ends on a finished game; "Your turn!" is followed by the warning that the draw would end the game, which is also the Draw, Play and market hint while it applies.
- **Rules pages.** Five, not four; the text is the Whot case of `Views/RulesView.swift` and matches the engine (forced play, who starts ("the last player to come to the table": the last to join in a group, the invited player in a two-person chat), the two-player 8, the pick cards, the single turn-over and the count). Page 2 says what a Whot card does ("lets you name the next shape") and no longer that it can be played on any card: page 3 says it can't while cards are owed. §7.2 below is the first draft, not the text.
- **The bubble.** `WhotTranscriptV2` counts the other seats' cards two to a row at most: with four players the seat across sits above the two neighbours, with five the two further round the table do. Someone watching sees the seats by number, three to a row.
- **Localization.** 27 languages. New strings go in a fragment merged by `scripts/merge_strings.py`, not through the `docs/whot/l10n` scripts. The Play button has its own key, `whot.play` (`WhotManager.playLabel`): the catalog's "Play" is the menu's button that starts a game.
- **Self-play tries what must be refused.** `simAutoplay` (`Logic/WhotTableSim.swift`) now and then first taps a card the pile doesn't allow, Draw with a card to play, Play with nothing raised or before a shape is named, a shape with no Whot raised, a second Play or Draw on the heels of the first, and the hand and both buttons while the game isn't waiting on the player; a tap the game takes comes back as a line starting "BUG: ", which fails the table harness. It also lowers a raised card through `cancelSelection()`, the tap on the felt. `WhotManager.simPendingInput` tells the harness what is raised and which shape is named from the table's own state rather than from `stashExtra()`, so a stash that left one of them out fails its LOST INPUT check.
- **Verification.** `docs/whot/tools/engine-harness/run.sh`, `docs/testing/table-harness/run.sh whot` (whole chats of 1 to 6 through the real manager), and `docs/testing/typecheck.sh Whot` with and without `--release`.

## 0. Scope and decisions

- **iMessage-only, human vs human.** No AI opponent.
- **2 to 5 players, everyone for themselves.** No partnerships. `playerCount = clamp(seats.count, 2, 5)` from the conversation's participants (`normalizedSeats`, as Idiot §0); extra group members spectate via the existing unseated path. A 1v1 chat makes a 2-seat lobby. Capped at 5 (4 opponents) to reuse Idiot's proven opponent-layout components (`IdiotOpponentsView`'s 1-3-in-a-row / 2×2-at-4 layout) rather than design a sixth-seat layout; real Whot supports more players, but that's out of scope for v1.
- **V2-only, no V1 payload**, even for 2 players (Idiot §0): `createNewGameState` builds a `playerCount`-seat lobby (seat 0 creator, the rest `WhotManager.unclaimedSeat`); no V1 state type, no menu group-chat gate; the manager reports `.idlePhase` / `waitingForPlayers` until `lobbyIsFull`.
- **Single round: first player to empty their hand wins and the game ends immediately**, exactly like Crazy 8s, not the classic Nigerian multi-round penalty-point/elimination meta-game (Pagat's "players with ≥100 points drop out, last one in wins"). That scoring layer adds a whole extra game-within-the-game that no other DeckedOut game has; cutting it keeps Whot's shape identical to every sibling here (one round, one winner, `WinTracker` records it). If the owner later wants the penalty-scoring tournament mode, it's a v2 amendment.
  - The moment a play empties the actor's hand, the game ends right there — **before** resolving that card's special effect (a winning Hold On doesn't grant another turn, a winning Pick Two/Pick Three/General Market does not make anyone draw, a winning Whot needs no suit call). Emit `.gameOver` as the only step after `.played` in that case.
- **The deck: 54 cards, five shape-suits plus five wild cards** (the Nigerian pack; the British pack drops one Whot card to 53 — not used here). Exact composition, confirmed against Pagat:
  - **Circle:** 1,2,3,4,5,7,8,10,11,12,13,14 (12 cards)
  - **Triangle:** 1,2,3,4,5,7,8,10,11,12,13,14 (12 cards)
  - **Cross:** 1,2,3,5,7,10,11,13,14 (9 cards — no 4, 8, 12)
  - **Square:** 1,2,3,5,7,10,11,13,14 (9 cards — same gaps as Cross)
  - **Star:** 1,2,3,4,5,7,8 (7 cards — nothing above 8)
  - **Whot:** five identical wild cards, no suit, shown as "20"
  - Total 12+12+9+9+7+5 = 54. Note the gaps are real: e.g. there is no "Cross 4" or "Star 10", so a card's legal number-match partners depend on which suits actually carry that number.
- **Card model — new types, not the shared `Card`:**
  ```swift
  enum WhotSuit: Int, CaseIterable, Codable { case circle, triangle, cross, square, star }

  struct WhotCard: Equatable, Identifiable, Codable {
      let suit: WhotSuit?   // nil = the wild Whot(20) card
      let number: Int       // 1,2,3,4,5,7,8,10,11,12,13,14 for suited cards; 20 for Whot
      let id: Int           // 0...53, index into the canonical deck below — the only thing distinguishing the 5 otherwise-identical Whot cards
  }
  ```
  `WhotCard.canonicalDeck: [WhotCard]` is a fixed 54-element array built in suit order exactly as listed above (circle 0-11, triangle 12-23, cross 24-32, square 33-41, star 42-48, whot 49-53) so `id` is stable and matches Scopa's precedent of a canonical-order id for a non-uniform deck. Compact `Codable` encodes/decodes just `id` (single-value container, `canonicalDeck[id]` on decode) — same trick as `Card`, just a table lookup instead of a formula since the number range isn't dense per suit.
- **Special cards (Nigerian ruleset, confirmed by Pagat):**
  | Number | Name | Effect |
  |---|---|---|
  | 1 | Hold On | The same player takes another turn (turn does not advance). |
  | 2 | Pick Two | The next player must play another 2 (stacking the penalty) or draw 2 from the market. Two consecutive 2s → the player who breaks the chain draws 4, and so on (`amount = 2 × consecutive count`). |
  | 5 | Pick Three | Same mechanic as Pick Two but with 5s and drawing 3 (stacks the same way: consecutive 5s multiply the draw). |
  | 8 | Suspension | The next player misses their turn entirely (skipped, no draw). **Star's 8 is special: it skips the next *two* players**, not one — a genuine Pagat-documented quirk, keep it. |
  | 14 | General Market | Every player except the one who played it immediately draws one card each, in seat order starting from the next player. Turn then passes normally to the next player. |
  | 20 (Whot) | Whot | Wild — legal on anything. The player must name one of the five real suits; the next play must match that suit or be another Whot. |
  | everything else | — | No effect beyond the normal match. |
  - **Pick Two and Pick Three never cross-stack**: only another 2 answers a pending Pick Two, only another 5 answers a pending Pick Three. A Whot(20) does **not** cancel or answer a pending pick penalty — while one is pending, the actor's only legal plays are more of the same special number; anything else forces a draw of the accumulated amount.
  - General Market (14) and Suspension (8) can't be played while a pick penalty is pending, for the same reason — they aren't a 2 or a 5, so they're simply not legal plays in that state.
- **Matching rule for an ordinary turn (no pending pick penalty).** Let `topCard` be the last card played (`nil` only before the very first play) and `calledSuit` be: `topCard.suit` if `topCard` is suited, or the named suit if `topCard` is a Whot. A card `c` is legal if: `c.suit == nil` (always — a Whot is always playable), or `c.suit == calledSuit`, or `c.number == topCard.number` (moot once a Whot is on top, since no other card is numbered 20). **Before the first play of the game, any card is legal** — Pagat: "the player to dealer's left begins by playing any card from their hand," not a flipped stock card — so the very first move can even be a Whot naming the opening suit.
- **No legal play → draw.** If `legalPlays(forSeat:)` is empty, the only legal decision is to draw. The draw amount is the pending pick penalty's `amount` if one is active, else 1 (Pagat: "you draw one card... you are not allowed to play a card on this turn" — no drawing to a playable card, unlike some Crazy Eights house rules). Drawing clears any pending pick penalty and passes the turn normally to the next seat.
- **Market (stock) depletion.** Drawing when the stock is empty reshuffles every played card **except the current top card** back into the stock first (Fisher-Yates with the running `WhotSplitMix64` stream), then draws. With 54 cards and ≤5 players this should never fail to produce enough cards for a legal draw, but the engine must not crash if a reshuffle still comes up short (draw as many as exist, possibly zero) — a defensive case the harness should probe, not a real-play scenario.
- **The deal.** Dealer is seat 0 (single round, no rotation needed). Deal 6 cards to each seat, one at a time, starting with the first player (`dealer + 1`) and proceeding in seat order (Pagat); the rest form the stock. `currentSeat = dealer + 1` to start, `topCard = nil`, `calledSuit` undefined until the first play.
- **Win/loss for tracking:** `playerHasWon` = game over and the viewer emptied their hand; `opponentHasWon` = game over and someone else did. `WinTracker` key `"Whot"`. No placing/finish-order tracking (unlike Idiot) — the moment one hand is empty the game is over, nobody else's remaining-card count matters for v1.
- **Out of v1:** the multi-round penalty-point / elimination meta-game (see above), the older 1970s-80s "only 1 and 4" mini-ruleset Pagat mentions, 6+ player tables (would also need a bigger deck or house rule), an AI opponent, a themed/purchasable Whot card-face deck (Customization Shop integration — Whot's card faces aren't part of that system at all in v1, see §7.3).
- **Game Center:** as Idiot §0: `GameCenterManager.Achievement.firstWinWhot` (`deckedout.first_win.whot`) and `reportWin`; expect it to queue forever; the App Store Connect side is a HUMAN task.
- New `.swift` files and imagesets under EXT are picked up automatically. Don't edit `project.pbxproj`. Match house style (`motionSpeed`, `comment:` on every string, `withAnimation(...).speed(motionSpeed)`).

## 1. Architecture in one paragraph

A pure, deterministic engine (`WhotTable`) holds the whole game; a player's only decisions are `WhotDecision.play(card:calledSuit:)` (`calledSuit` required only when `card.suit == nil`) and `WhotDecision.draw`; everything else (the deal, special-card effects, market reshuffles, game end) resolves inside `apply(_:by:)`, returning an ordered `[WhotStep]` of events, each carrying the full table snapshot *after* the event so the UI can animate step by step and always land on the true state. The manager (`WhotManager`) wraps it exactly as `IdiotManager` does; the game view is a step driver over the steps, structurally closer to Crazy 8s' pipeline (special-card effects, a market/stock) than to Idiot's, but using Idiot's V2-only manager shape.

## 2. Engine: `EXT/Games/Whot/Logic/WhotCardDef.swift` + `WhotEngine.swift`

**Constraints** (as Idiot §2): `import Foundation` only; compiles standalone with `swiftc WhotCardDef.swift WhotEngine.swift main.swift` (Whot does **not** import the shared `CardDef.swift` — it has no use for the standard `Card`/`Suit`/`Rank` types); no `Date`, no system randomness. PRNG named `WhotSplitMix64`; prefix every file-level helper type `Whot`.

### 2.1 `WhotCardDef.swift`
`WhotSuit`, `WhotCard`, `WhotCard.canonicalDeck` per §0. Add `localizedName`/`sfSymbolName`-equivalent helpers on `WhotSuit` for the UI (`circle.fill`, `triangle.fill`, `xmark` for cross — there's no official cross glyph, `square.fill`, `star.fill`), mirroring `Suit`'s helpers in the shared `CardDef.swift` but for five shapes instead of four. `WhotCard.isWhot { suit == nil }`, `WhotCard.isSpecial { [1,2,5,8,14].contains(number) }`.

### 2.2 Types (`WhotEngine.swift`)
```swift
enum WhotDecision: Codable, Equatable {
    case play(card: WhotCard, calledSuit: WhotSuit?)   // calledSuit required iff card.isWhot
    case draw
}

enum WhotRuleError: Error, Equatable { case wrongPhase, notYourTurn, cardNotInHand, illegalPlay, missingCalledSuit, unexpectedCalledSuit, illegalDraw }

struct WhotPenalty: Codable, Equatable { enum Kind: Codable { case pickTwo, pickThree }; let kind: Kind; let amount: Int }

enum WhotEvent: Equatable {
    case dealt                                              // initial deal; snapshot has full hands + stock
    case played(seat: Int, card: WhotCard, calledSuit: WhotSuit?)
    case skipped(seats: [Int])                              // Suspension(8)/Star-8's victims, in order
    case generalMarketDrawn(seats: [Int])                   // 14's effect: who drew, in order
    case drew(seat: Int, count: Int)                        // a no-legal-play draw or a pick-penalty payoff
    case marketReshuffled                                   // stock ran out; emitted just before the drew/generalMarketDrawn step that needed it
    case gameOver(winningSeat: Int)
}
struct WhotStep: Equatable { let event: WhotEvent; let after: WhotTable }
```
A single decision can legitimately produce several steps (e.g. a `.played` step whose snapshot already shows the market-reshuffle side effect folded in isn't enough on its own — emit `.marketReshuffled` then `.generalMarketDrawn`/`.drew` as their own steps, same pattern Scopa uses for `.dealt` after emptying hands).

### 2.3 `WhotTable`
```swift
struct WhotTable: Codable, Equatable {
    enum Phase: String, Codable { case playing, gameOver }

    let seed: UInt64
    let playerCount: Int              // 2...5
    var phase: Phase
    var hands: [[WhotCard]]           // per seat
    var stock: [WhotCard]             // draw from the end
    var discard: [WhotCard]           // played-card history, last element is the top card; empty before the first play
    var calledSuit: WhotSuit?         // nil only before the first play
    var pendingPenalty: WhotPenalty?
    var currentSeat: Int
    var winningSeat: Int?
}
```
**Derived:** `topCard: WhotCard?` (`discard.last`), `actor: Int?` (`.playing` → `currentSeat`, else `nil`), `legalPlays(forSeat:) -> [WhotCard]` (per §0's matching rule, restricted to same-number-as-penalty when `pendingPenalty != nil`), `mustDraw(forSeat:) -> Bool` (`legalPlays(forSeat:).isEmpty`), `drawAmount: Int` (`pendingPenalty?.amount ?? 1`), `isLegal(_:by:) -> Bool`.

**Construction.** `static func newGame(playerCount:seed:) -> WhotTable`: shuffle `WhotCard.canonicalDeck` with `WhotSplitMix64(seed)` and our own Fisher-Yates (as Idiot §2.2); deal 6 to each seat in order starting `dealer + 1` (`dealer` is always 0 — no rotation, single round); `currentSeat = 1 % playerCount`; `discard = []`; `calledSuit = nil`. Returns the table already dealt, paired with a `.dealt` step the manager surfaces (as Scopa's `newGame` does for `.roundBegan` — decide the exact "does the manager fake a step" question in W3 to match precedent).

### 2.4 `mutating func apply(_ decision: WhotDecision, by seat: Int) throws -> [WhotStep]`

Validate fully before mutating (`wrongPhase`, `notYourTurn`; `.play` → `cardNotInHand`, `illegalPlay` if not in `legalPlays(forSeat:)`, `missingCalledSuit`/`unexpectedCalledSuit` if `calledSuit`'s presence doesn't match `card.isWhot`; `.draw` → `illegalDraw` if `!mustDraw(forSeat:)`); on error the table is unchanged. Every step snapshots `self`.

**`.play(card, calledSuit)`:**
1. Remove `card` from `hands[seat]`, append to `discard`. Set `calledSuit` = `calledSuit` if the card is a Whot, else `card.suit`.
2. **If `hands[seat]` is now empty:** `phase = .gameOver`, `winningSeat = seat`, emit `.played` then `.gameOver`, **return immediately** — no special-card effect resolves (§0).
3. Otherwise resolve the special effect and advance `currentSeat`, all within the steps that follow `.played`:
   - **1 (Hold On):** `currentSeat` unchanged. No extra step.
   - **2 (Pick Two):** `pendingPenalty = .init(kind: .pickTwo, amount: (existing pickTwo amount ?? 0) + 2)` if the previous pending penalty was also `.pickTwo`, else starts fresh at 2 (a fresh 2 played when no Pick Two was pending, or when the pending one was a Pick Three — which couldn't have been legal to play over anyway, so this is just "start at 2"). `currentSeat = next(seat)`. No extra step (the penalty pays off on a future `.drew`).
   - **5 (Pick Three):** same shape with `.pickThree` / +3.
   - **8 (Suspension):** `skipCount = (card.suit == .star) ? 2 : 1`; the victims are the next `skipCount` seats after `seat`; `currentSeat = next(seat, by: skipCount + 1)`; emit `.skipped(seats:)`.
   - **14 (General Market):** every seat except `seat`, in order starting `next(seat)`, draws 1 (reshuffling the market first if needed, emitting `.marketReshuffled` before the draws if it does); emit `.generalMarketDrawn(seats:)`; `currentSeat = next(seat)`.
   - **anything else:** `pendingPenalty = nil` (a plain play clears a penalty only if it wasn't itself a matching 2/3 payoff — but a plain play was never legal while a penalty was pending, so this is a no-op in practice; keep the assignment for clarity); `currentSeat = next(seat)`.

**`.draw`:**
1. If `stock.isEmpty`, reshuffle `discard` minus its last element into `stock` (emit `.marketReshuffled`); `discard = [discard.last!]`.
2. Draw `min(drawAmount, stock.count)` cards into `hands[seat]`; `pendingPenalty = nil`; `currentSeat = next(seat)`; emit `.drew(seat:, count:)`.

`next(seat)` / `next(seat, by:)` wrap modulo `playerCount`.

**Replay helper.** `static func replay(from:decisions:by:expecting:) -> [WhotStep]?` — copy Idiot's `IdiotTable.replay` shape.

### 2.5 Invariants (enforced by the harness)
- **Card conservation:** hands + stock + discard always total exactly 54 cards, all distinct ids, every id in `0...53` (checked after every step).
- `phase == .playing` implies the actor has at least one legal decision (either a legal play or `mustDraw` is true — never neither).
- A pending penalty's `amount` is always a positive multiple of 2 (pickTwo) or 3 (pickThree); it's `nil` whenever `phase != .playing` right after `.gameOver`, or the moment it's paid off by a `.drew`.
- Star-8 skips exactly 2 seats, non-star-8 skips exactly 1, in every player count from 2 to 5 (wrap-around included).
- General Market makes every *other* seat draw exactly one card, never the player who played it.
- Determinism, JSON round-trip equality, replay equality for every turn, and the last step's `after == self`.
- Legality: every decision built from `legalPlays`/`mustDraw` succeeds; every illegal variant (wrong suit/number and not a Whot, a Whot with no/wrong `calledSuit`, playing a non-matching-number card while a pick penalty is pending, drawing when a legal play exists) throws and leaves the table unchanged.
- Termination: fuzz games with random-legal play terminate within a generous cap (account for long Pick-Two/Pick-Three volleys and repeated Hold Ons; cap similar to Spades'/Idiot's generous multiples of the expected length, not a tight bound).

Named harness scenarios: an ordinary suit match and an ordinary number match across two different suits sharing a number (e.g. Circle-7 → Star-7); a Whot played on anything, naming each of the five suits in turn; the very first play of the game being unconstrained (including a Whot as the opener); Hold On chained twice by the same seat; a Pick Two stacked twice then broken (drawing 6); a Pick Three stacked once then broken (drawing 6); a plain 2 illegal while a Pick Three is pending and vice versa; a Whot illegal as an answer to a pending Pick Two; Suspension skipping 1 at 2, 3 and 5 players (wrap-around); Star-8 skipping 2; General Market at 2, 3 and 5 players; a market reshuffle mid-draw and mid-Pick-Two-payoff; winning by emptying the hand on a Hold On / Pick Two / General Market / Whot (each confirms the effect never resolves); no-legal-play forcing a single-card draw; the reshuffle-comes-up-short defensive path (construct a near-empty stock/discard table directly).

## 3. Payloads and turn model: `EXT/Games/Whot/Logic/WhotGameManager.swift` + `WhotGameState.swift`

Same as Idiot §3 (which is Hearts §3 / Spades §3 / Scopa §3) with these substitutions; model the file on `IdiotGameManager.swift`: identity-tagged nested `PendingStep`, `stepsGeneration`, `newestSent` guard, mid-turn stash tagged by `turnNumber`, join keys `"whot_joined_"`, `unclaimedSeat`, `lobbyIsFull`/`waitingForPlayers`.

### 3.1 V2 state
```swift
struct WhotV2GameState: Codable, V2GameState {
    static let currentSchemaVersion = 1
    let schemaVersion: Int
    let sessionID: UUID
    let turnNumber: Int
    let seats: [UUID]                    // 2...5; unfilled = WhotManager.unclaimedSeat
    let seatCardBacks: [String]?
    let table: WhotTable
    let turnStartTable: WhotTable?
    let turnDecisions: [WhotDecision]
    let lastActorSeat: Int?
    var deck: [Card] { [] }              // WhotTable's stock isn't a `[Card]` — MVC's generic fallbacks that read this don't apply to Whot; verify at W4 which protocol members are actually load-bearing vs. vestigial for a non-Card game
    var discardPile: [Card] { [] }
    var hands: [[Card]] { [] }
    var currentSeatIndex: Int { table.actor ?? 0 }
}
```
`V2GameState`'s `deck`/`discardPile`/`hands` are typed `[Card]`/`[[Card]]` in the protocol (check `Games/Idiot/Logic/IdiotGameState.swift` or wherever `V2GameState` is declared) — if the protocol requires those exact types, Whot's conformance returns empty arrays purely to satisfy them (they exist for MVC's generic caption/summary fallbacks, which Whot doesn't need since it has real captions everywhere); if the protocol is generic over the card type, use `WhotCard` throughout instead and drop this workaround. **Resolve this for real at W3**, this spec can't see the protocol definition.

### 3.2 Manager surface differences
- `TurnPhase`: `animationPhase, playPhase, idlePhase, gameEndPhase`.
- Local UI state (not sent): `@Published var selectedCard: WhotCard?`, `@Published var pendingCalledSuit: WhotSuit?` (set while a Whot is selected and the suit picker is open). Actions: `selectCard(_:)` (selecting a Whot opens the suit picker instead of immediately confirming), `chooseCalledSuit(_:)`, `confirmPlay()` → `perform(.play(card:, calledSuit:))`, `drawCard()` → `perform(.draw)` (only enabled when `mustDrawForViewer`), `cancelSelection()`.
- Derived: `viewerSeat`, `playerCount`, `opponentSeats` (clockwise from the viewer), `displayTable`, `displayedHand` (suit then number, Whot cards last, fixed sort), `legalCardIDs`, `mustDrawForViewer`, `pendingPenaltyDescription` (for the mode-bar hint), seat naming (`You`, `Opponent`, `Left/Right Opponent`, `Player %lld` — reuse Idiot's `IdiotText.seatName` shape for 2-5 seats, no partner case needed).
- `GameEngine`: `isGameOver { table.phase == .gameOver }`, `playerHasWon` / `opponentHasWon` per §0. `revealGameEnd()` records the win only when `playerHasWon`.
- Send gate in `perform`: same `if next.actor != mySeat { sendGameState() } else { stashMidTurn() }`. A Hold On or a chain of Suspensions that returns to the same seat is still one turn's worth of steps, sent once.

### 3.3 Message flow and volume
- One message per decision (play or draw). A 54-card deck across 2-5 players with real specials (Hold On extends a turn without a message; Pick Two/Three volleys and General Market don't shorten the game much) — estimate 40-90 decisions per game based on card count alone (54 cards must all eventually move from stock/hands to someone's "win" or stay in hand; the game realistically ends well before the deck is exhausted). Roughly **50-120 iMessage messages** per game; measure for real once the harness's fuzz average is in.
- Payload size: assert `url.absoluteString.count < 4000`. `WhotCard` encodes as a single Int like `Card`/Scopa's cards, and the deck is smaller (54 vs needing to be sent twice at up to 5 seats) — expect well under Idiot's worst case, but measure in W3 anyway (worst case is early-game: full `table` + `turnStartTable`, two near-complete decks).

### 3.4 Loading, creation, join
Copy Idiot §3.4 substituting Whot names; `resetToInit()` adds `selectedCard = nil`, `pendingCalledSuit = nil`.

## 4. MessagesViewController and other integration edits

Follow `docs/cribbage/maps/menu-integration.md` and mirror the Idiot/Scopa commits (same site list as Idiot §4 / Scopa §4). Whot values:
1. `GameType.whot` after `scopa` (or wherever the most-recently-added game sits), before `unknown`; raw value `"whot"`.
2. `decideTranscriptView`: `case .whot` V2-only — `WhotV2GameState`; `seats.contains(WhotManager.unclaimedSeat)` → `WhotTranscriptInvite`, else `WhotTranscriptV2`.
3. `presentGameView`: `WhotManager` / `WhotRootView(game:)`.
4. `createGame`: `.whot`, `WhotManager.shared`, image `"WhotDefault"`, caption `"Let's Play Whot!"`. No `is1v1` gate.
5. `sendGameMove`: win `"I won in Whot!"` / `"You won in Whot!"`; turn `"Your turn in Whot!"`.
6. `sendJoinMessage`: `"Joined Whot!"`, `"WhotDefault"`.
7. `loadGameStateToMemory`: `case .whot`.
8. `WinTracker.totalWins`: add `"Whot"`.
9. `GameCenterManager.Achievement`: `firstWinWhot = "deckedout.first_win.whot"` plus `syncAchievementsWithWinCounts()`.
10. `RulesView`: title `"Whot Rules"`, pages §7.2.
11. `MainMenuView`: `availableGames` `MenuGame(type: .whot, title: "Whot")`, submenu case (reuses `cribbageSubmenuView` with the hand-size picker hidden — the seat count comes from the chat), `titleTextName` `"whotTitleText"`, `artName` `"whotArt"`, send-reminder / `cardsAnimatedAway` / pulse gates learn `.whot`.
12. `DeckInviteChant`: `.whot` case.

## 5. Game UI: `EXT/Games/Whot/UI/`

Portrait iPhone (width 375-440), respect `extensionWidth`. Copy structure from Idiot's siblings for the manager-driven shell (root view, waiting/update/win overlays, rules/skip buttons, step driver), but the card rendering is new — there is no shared `CardView` for `WhotCard`. **Layout, top to bottom:** opponents row (1-4 seats, Idiot's layout rules verbatim: ≤3 in a row, 4 in a 2×2 grid; each plate shows a name, a hand-count badge, and — while a pick penalty targets that seat — a red "+N" warning), a called-suit badge + market/stock count in the middle, the discard pile's top card, the utility row (rules, skip, mode bar), the viewer's hand fan.

- **`WhotRootView.swift`** — copy `IdiotRootView`.
- **`WhotGameView.swift`** — orchestrator (layout, frame registry keyed by `WhotFrameSlot`, flying cards, step driver, rules button); driver mechanics as Idiot §5b/§5d.
- **`WhotOpponentsView.swift`** — copy `IdiotOpponentsView`'s 1-4-seat layout, dropping the 5th (Idiot goes to 5 seats total incl. viewer, same as Whot's cap — this should need no new layout math, just new card-back visuals... which are unchanged, card backs aren't suit-specific).
- **`WhotCardFaceView.swift`** — **new, no raster art dependency.** Draws a `WhotCard` programmatically: a rounded-rect background, the suit glyph (`WhotSuit.sfSymbolName` per §2.1) large and centered, or a "WHOT" wordmark for a wild card, plus the number in two opposite corners (mirroring a real card's corner indices) except on Whot cards which just show "20" once, small. This is deliberately a v1 placeholder (see §7.3) but is the actual rendering path, not a stand-in image — it needs no PIL script and no imageset, unlike every other game's card faces. `WhotCardBackView` is unnecessary: reuse the existing purchased-theme card-back rendering, which isn't suit-specific.
- **`WhotTableView.swift`** — the stock (count badge) and the single face-up top-of-discard card, plus the called-suit indicator (a small glyph badge, separate from the top card whenever the top card is a Whot).
- **`WhotPlayerHandView.swift`** — fanned hand of `WhotCardFaceView`s (reuse `RotatedHandLayout` shape), tap to select; illegal cards dim (per `legalCardIDs`) exactly like every other game's hand view.
- **`WhotSuitPickerView.swift`** — appears in the utility row (or as an inline overlay over the hand) when a Whot card is selected: five buttons, one per `WhotSuit`, each showing that suit's glyph; picking one enables the mode bar's Play button.
- **`WhotModeBarView.swift`** — utility-row bar: nothing selected + a legal play exists → "Pick a card"; a plain card selected → Play button; a Whot selected → the suit picker, then Play; no legal play → a Draw button showing the amount ("Draw 2" while a Pick Two is pending, "Draw 3" for Pick Three, "Draw a card" otherwise); "Waiting for %@…" otherwise.
- **`WhotText.swift`** — string helpers, seat naming (copy Idiot's `IdiotText.seatName` for 2-5 seats verbatim — same seat-count range, same vocabulary need).
- **`WhotViewComponents.swift`** — `WhotFrameSlot`: `handCard(id)`, `discardTop`, `stock`, `opponentSlot(seat:index:)`. Reuse `CribbageCardAnchor`, `reportsCribbageAnchor`, `CribbageSpace`, `CribbageDealEntrance`, `RotatedHandLayout` as every prior game does.

Step durations (÷ `motionSpeed`):

| Event | What happens | Duration |
|---|---|---|
| `.dealt` (initial) | Hands deal in, staggered (no table cards to deal, unlike Scopa) | 0.9 |
| `.played` | Card flies from source to the discard pile; a Whot's flight pauses briefly on the suit-picker choice already having been made (the picker closes before the flight starts) | 0.5 |
| `.skipped` | The skipped seat's plate flashes/dims briefly | 0.4 per seat, can overlap |
| `.generalMarketDrawn` | One card flies stock → each drawing seat's hand, staggered | 0.5 per seat |
| `.drew` | Card(s) fly stock → the drawing seat's hand (fan for a multi-card Pick Two/Three payoff, like Idiot's `.drew`/`.pickedUp`) | 0.5 + 0.1 per extra card |
| `.marketReshuffled` | Discard (minus top) flips and shuffles into the stock, a quick shimmer on the stock badge | 0.4 |
| `.gameOver` | — | 0.2 |

Win screen: plain `WinScreenView` (You won! / Your opponent won!) — no results panel, no placing lines (unlike Idiot/Spades/Hearts/Euchre/Scopa, since v1 has no scoring to show).

## 6. Transcripts: `EXT/Games/Whot/TranscriptViews/`

Mirror Idiot §6 (V2-only): `WhotTranscriptInvite`, `WhotTranscriptInviteHand`, `WhotTranscriptV2`, `WhotTranscriptPlayerHand`. The in-game bubble shows the viewer's hand (fan, capped at 8 with a `+N` badge like Idiot's), the discard pile's top card plus the called suit, and `Cards left: %lld` per opponent or a compact line; a watcher sees just the table state. Game over: winner gets the trophy and `"I won in Whot!"`, everyone else `"You won in Whot!"` (no Idiot-style loser framing — see §0, there's no designated loser).

**Invite chant:** `DeckInviteChantGame.whot` with `var whot = ["WHOT"]` (4 wide, fits every lead width in `menu-integration.md`'s table with room to spare — verify while building, size the non-Latin locales at W8 as Scopa/Idiot did).

## 7. Menu, rules, assets

### 7.1 MainMenuView
`availableGames` append `MenuGame(type: .whot, title: "Whot")`. Submenu is the deck stack (`cribbageSubmenuView`), hand-size picker hidden. Gates as §4.11.

### 7.2 RulesView whot pages
```
title: "Whot Rules"
1 (.custom("colored.rectangle.stack.3d.up"), "The Deal", "Everyone gets 6 cards from a 54-card Whot deck: five shapes — circles, triangles, crosses, squares and stars — plus five wild Whot cards. Match the shape or the number of the last card played, or play a Whot card on anything.")
2 (.system("hand.point.up.left.fill"), "Special Cards", "1 holds your turn for another go. 2 makes the next player pick up two cards (or play another 2). 5 does the same with three cards. 8 skips the next player — a Star 8 skips two. 14 makes everyone else pick up a card. A Whot card lets you name the next shape.")
3 (.custom("suit.spade.fill"), "Can't Play?", "If you have no legal card, draw one from the market. If you owe a pick-two or pick-three, draw that many instead — unless you can play another matching card to pass it on.")
4 (.system("trophy.fill"), "How to Win", "The first player to play their last card wins.")
```
`The Deal` reuses an existing key's *title* only (check the catalog); the four descriptions, `Special Cards`, `Can't Play?`, `How to Win` (may already exist — check first) and `Whot Rules` are new strings (final SF Symbols chosen at W7 — no official "cross" glyph exists, `xmark` or a custom shape may read better than borrowing `suit.spade.fill` above, which was a placeholder pick for this spec only).

### 7.3 Assets (placeholders; final art is a HUMAN decision)
- **Card faces: no raster art at all in v1** — `WhotCardFaceView` (§5) draws every card programmatically from its suit + number. This is a real architectural choice, not just a stand-in: Whot has no existing house art style to imitate (unlike every other game, which reuses the app's one true 52-card deck under different themes), and generating ~50 accurate placeholder card-face PNGs would be far more placeholder busywork than value. HUMAN: decide whether the programmatic look should become the permanent style (just refine colors/typography) or be replaced by illustrated/licensed Whot card art; either way nothing here blocks W2-W9.
- `gameCardArtElements/whotTitleText.imageset` — 682×1023 RGBA, stacked bold-serif "Whot" top-left plus 180°-rotated copy (like `idiotTitleText`; English only).
- `gameCardArtElements/whotArt.imageset` — 682×1023 RGBA, a single large dark shape glyph (e.g. a star), mostly transparent.
- `transcript/WhotDefault.imageset/WhotDefault.png` — 1080×720 RGB no alpha, a few of the new card faces fanned on felt (like `IdiotDefault`; render straight from `WhotCardFaceView` or redraw with PIL — decide at W7 based on which is less work).
Build the two imagesets with PIL as Idiot I7/I4a did; the card faces need no PIL work at all.

## 8. Localization
Same process and tooling as Idiot §8 (`docs/cribbage/tools/l10n/extract_new_keys.py` / `merge_strings.py`; entries under `docs/whot/l10n/` as `wNx_build.py`; rebuild after each merge). The game name "Whot" stays untranslated everywhere (it's a proper noun / trademark-style name, no other-language equivalent, same treatment as "Euchre"/"Scopa"). New vocabulary:
- Captions (manual keys): `Let's Play Whot!`, `Your turn in Whot!`, `I won in Whot!`, `You won in Whot!`, `Joined Whot!`; Voice Control labels `Whot game`, `Whot card game`, `Whot Invite`, `Whot Game Invite`.
- Shape names (new — no existing catalog precedent for "Whot's circle/triangle/cross/square/star as card suits," distinct from any geometry term already in the app): `Circle`, `Triangle`, `Cross`, `Square`, `Star` (as suit nouns, may collide with unrelated existing uses of those words — check the catalog and disambiguate with `comment:` if reused).
- Game terms: `Pick a card`, `Draw a card`, `Draw %lld`, `Cards left: %lld`, `Waiting for %@…` (existing key), `Name a shape`, `Whot Rules`, `Special Cards`, `Can't Play?`, `How to Win` (check existing keys first — `How to Win` almost certainly already exists), the four rules-page descriptions.
- Method as Idiot/Scopa: real Whot vocabulary where an established community translation exists (unlikely outside English/Nigerian Pidgin sources), otherwise translate for meaning; the five shape names are plain geometry nouns in every language, low ambiguity risk. Flag coinages for native-speaker review, same standing caveat as every prior game.

## 9. Verification
- Engine harness at `docs/whot/tools/engine-harness/` (`run.sh`, `tests/{Support,Scenarios,Fuzz,main}.swift`) modeled on Idiot's/Scopa's. Named scenarios and invariants per §2.5; fuzz ≥ 2000 games per player count 2-5 with random-legal decisions.
- Payload size check `< 4000` (§3.3).
- `xcodebuild` Debug/iphonesimulator, `CODE_SIGNING_ALLOWED=NO`, green with no warnings.
- Simulator play-through (W9) — blocked on the iMessage-send HUMAN task (same blocker as every prior game): invite → 2-5 joins → an ordinary play, a Hold On, a Pick Two stacked and broken, a Suspension (including a Star-8), a General Market, a Whot naming a suit, a market reshuffle → game over.

## Notes / possible later amendments
- The multi-round penalty-point/elimination scoring (see §0) is the biggest cut from "real" Whot; if the owner wants it later it changes the game-end condition and adds a whole scoring layer, closer in size to adding a second game mode than a small amendment.
- `WhotCardFaceView`'s programmatic rendering (§7.3) is unusual for this codebase (every other game's card faces are raster assets); if a future contributor is confused why Whot has no imageset for its cards, this is why.
- Star-8's double-skip and the no-cross-stacking-between-2-and-5 rule are both easy to "fix" into something more uniform by someone who hasn't read Pagat closely — don't; they're the documented real rules.
