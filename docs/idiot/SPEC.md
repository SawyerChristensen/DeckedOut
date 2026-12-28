# Idiot for DeckedOut: Implementation Spec (v1)

Repo: `/Users/sawyerchristensen/Documents/DeckedOut`. Extension sources: `DeckedOut MessagesExtension/` (EXT below).

**Idiot is the shedding game (a.k.a. Shithead / Palace): get rid of all your cards; the last player holding cards is the Idiot.** It is not trick-taking, but the *app shape* is the same as Hearts/Euchre (`docs/hearts/SPEC.md`, `docs/euchre/SPEC.md`, code under `EXT/Games/Hearts/` and `EXT/Games/Euchre/`): V2-only, seat-indexed pure engine, identity-tagged step queue, per-seat frame registry, one message per turn, 21-language l10n. This spec says "same as Spades/Hearts §N" wherever the mechanism is identical and spells out only what differs. Read `docs/spades/SPEC.md` and `docs/hearts/SPEC.md` first. General maps: `docs/cribbage/maps/{game-view-layer,crazy8s-animation-pipeline,transcripts,menu-integration,manager-contract}.md` (`rules-and-scorer.md` is Cribbage-only). There is no `docs/idiot/maps/`.

Single-pass v1, like Spades'/Hearts'. If a later task finds a bad call, fix this file directly.

## 0. Scope and decisions

- **iMessage-only, human vs human.** No AI opponent.
- **2 to 5 players, everyone for themselves.** `playerCount = clamp(seats.count, 2, 5)` from the conversation's participants (`normalizedSeats`); extra group members spectate via the existing unseated path. A 1v1 chat makes a 2-seat lobby.
- **V2-only, no V1 payload**, even for 2 players. `createNewGameState` builds a `playerCount`-seat lobby (seat 0 creator, the rest `IdiotManager.unclaimedSeat`); `is1v1` is always `false`; no `IdiotGameState` (V1), no non-V2 decode branch, no menu group-chat gate. The manager refuses to act (reports `.idlePhase`, `waitingForPlayers`) until `lobbyIsFull` (Spades §3.5). Unlike Spades/Hearts the seat count varies (2-5), so the table stores `playerCount` and every seat loop uses it; nothing hard-codes 4. Seat-relative UI (viewer at the bottom, others clockwise) is the Cribbage/Golf idiom.
- **Rules: one fixed ruleset per region, no house-rule toggles.** (7-lower, 8-skip, 3-transparent and joker-wild variants are out of v1; see Notes.) Sweden plays the **Vändtia** variant instead, picked by the creator's region the way Crazy 8s picks Mau-Mau/Switch/Pesten: see §10. Everything below §10 describes Idiot; §10 lists only what Vändtia changes.
  - Deck: standard 52, no jokers. Each seat is dealt **3 face-down** ("blind") cards, **3 face-up** cards, and **3 hand** cards, dealt round-robin one at a time starting at seat 1 (left of the dealer, seat 0). The rest is the **stock** (face-down draw pile). 5 players use 45 cards, so the stock is 52 - 9n cards (n = 2..5 → 34, 25, 16, 7).
  - **Rank order (low → high):** 3 4 5 6 7 8 9 J Q K A. Define `idiotStrength(_ rank:)`: 3→3 … 9→9, J→11, Q→12, K→13, A→14 (`Rank.rawValue` treats ace as low; don't use it). **2 and 10 are special and have no strength** (see below).
  - **Swap phase** (before play): each seat, one at a time in seat order 0…n-1, may swap any number of its hand cards with its face-up cards (public information: everyone sees face-up cards), then declares `.ready`. A seat's swaps plus its `.ready` are one turn (one message). Nothing is played until every seat is ready.
  - **First player:** the seat holding the lowest *plain* card (strength 3-9, 11-14) in its hand after the swaps; ties broken by suit order clubs < diamonds < hearts < spades, then lowest seat. If no hand holds a plain card (only 2s/10s), seat 0.
  - **The pile** (face-up discard pile) starts empty. On your turn you must either **play** or, if you have no legal play, **pick up the pile**.
  - **Legal play:** one or more cards **of the same rank**, all from the same zone (below). They are legal if the rank is **2 or 10**, or the pile's *requirement* is empty, or `idiotStrength(rank) >= requirement`. The **requirement** is empty when the pile is empty or its top card is a 2; otherwise it is the strength of the top card (a 10 never stays on the pile, so the top is always plain or a 2).
  - **2 = reset:** playable on anything; the next player may play any card (requirement empty).
  - **10 = burn:** playable on anything; the whole pile (including the 10s) goes out of the game, and the same player plays again (if they still have cards).
  - **Four of a kind burns:** whenever the top four cards of the pile share a rank (e.g. two 5s already there and you add two 5s; or four 2s), the pile burns and the same player plays again.
  - **Zones, in order:** you may only play from **hand** while it has cards. Once the **stock is empty and your hand is empty** you play from your **face-up** cards (any number of the same rank). Once those are gone you play your **face-down** cards **blind**, one at a time (`.playBlind(index)`): the card is turned over and played if legal; if it is *not* legal, you pick it up **together with the whole pile** (the turned card joins the pile first). Face-up cards are unplayable while the hand has cards; picking up the pile puts it in your hand, which sends you back to the hand zone even if your stock/face-up are exhausted.
  - **Drawing:** right after playing from hand while the stock is non-empty, draw until the hand has 3 cards again (or the stock runs out). Draws are automatic, part of the same decision. A burn's replay happens after the draw.
  - **Picking up:** allowed only when no legal play exists (`.pickUp`); the entire pile goes to your hand and the turn passes to the next seat still in the game (requirement empty, since the pile is empty).
  - **Going out:** a seat with no cards in hand, face-up, or face-down is out and gets the next place (`finishOrder`). A seat that goes out on a burn doesn't replay; the turn passes to the next seat still in the game. Turn order otherwise runs seat + 1, skipping out seats.
  - **Game end:** when exactly one seat still has cards, the game ends and that seat is the **Idiot**. (Everyone else has a place in `finishOrder`.) There is no scoring across games, no rounds: one session = one deal. Rematch = a new invite.
- **Win/loss for tracking:** `playerHasWon` = the game is over and the viewer is **not** the Idiot; `opponentHasWon` = game over and the viewer **is** the Idiot (existing `GameEngine` naming; the copy says "You're the Idiot!" instead of a win). `WinTracker.recordWinOnce(for: "Idiot", sessionID:)` only for non-Idiot seats.
- **No separate scorer module.** Legality and burn checks are a few lines and live in the engine.
- **Game Center:** as Spades §0: wire `GameCenterManager.Achievement.firstWinIdiot` (`deckedout.first_win.idiot`) and `reportWin`; expect it to queue forever; the App Store Connect side is a HUMAN task.
- New `.swift` files and imagesets under EXT are picked up automatically. Don't edit `project.pbxproj`. Match house style (`motionSpeed`, `comment:` on every string, `withAnimation(...).speed(motionSpeed)`).

## 1. Architecture in one paragraph

Identical to Spades §1 / Hearts §1: a pure, deterministic engine (`IdiotTable`) holds the whole game; players decide only the five `IdiotDecision`s; everything else (draws, burns, resets, going out, game end) resolves inside `apply(_:by:)`, returning an ordered `[IdiotStep]`. The one seeded shuffle (`seed`) means any device can re-simulate. A turn is the run of decisions one seat makes until the turn passes to a different seat (a burn replay keeps it going); only then is a message sent carrying `table`, `turnStartTable`, `turnDecisions`. Receivers replay from `turnStartTable` and animate on a match, else snap to `table`.

## 2. Engine: `EXT/Games/Idiot/Logic/IdiotEngine.swift`

**Constraints** (as Spades §2): `import Foundation` only; compiles standalone with `swiftc CardDef.swift IdiotEngine.swift main.swift`; no `Date`, no system randomness. PRNG named `IdiotSplitMix64`; prefix every file-level helper type `Idiot`.

### 2.1 Types

```swift
enum IdiotZone: String, Codable { case hand, faceUp, faceDown }

enum IdiotDecision: Codable, Equatable {
    case swap(hand: Card, up: Card)   // swap phase: exchange one hand card with one face-up card
    case ready                        // swap phase: done swapping
    case play([Card])                 // 1-4 cards, same rank, all from the zone the seat may play from
    case playBlind(index: Int)        // 0-2, index into faceDown (slots keep position; see faceDown)
    case pickUp
}

enum IdiotRuleError: Error, Equatable { case wrongPhase, notYourTurn, illegalSwap, illegalPlay, illegalPickUp }

enum IdiotBurnReason: String, Codable { case ten, fourOfAKind }

enum IdiotEvent: Equatable {
    case swapped(seat: Int, hand: Card, up: Card)
    case ready(seat: Int)
    case playBegan(startSeat: Int)                       // swap phase over; first seat named
    case played(seat: Int, cards: [Card], zone: IdiotZone)
    case blindFlipped(seat: Int, index: Int, card: Card, legal: Bool)   // replaces `played` for a blind card; `after` already has the card on the pile; a burn/reset/finish or the pickup follows
    case drew(seat: Int, count: Int)                     // stock -> hand (count is 1...3; not emitted when nothing is drawn)
    case reset(seat: Int)                                // a 2 was played
    case burned(seat: Int, reason: IdiotBurnReason)      // pile removed
    case pickedUp(seat: Int, count: Int)                 // pile -> hand (count includes a flipped blind card)
    case finished(seat: Int, place: Int)                 // place 1 = first out
    case gameOver(idiot: Int)
}

struct IdiotStep: Equatable { let event: IdiotEvent; let after: IdiotTable }
```

### 2.2 `IdiotTable`

```swift
struct IdiotTable: Codable, Equatable {
    enum Phase: String, Codable { case swapping, playing, gameOver }

    let seed: UInt64
    let playerCount: Int             // 2...5
    var phase: Phase
    var hands: [[Card]]              // per seat
    var faceUp: [[Card]]             // per seat, 3 at deal (fewer as played)
    var faceDown: [[Card?]]          // per seat, 3 slots at deal; nil = that slot's card was taken (positions stay put so the UI can keep the stack shape)
    var stock: [Card]                // draw from the end
    var pile: [Card]                 // last = top
    var ready: [Bool]                // swap phase: seat declared ready
    var currentSeat: Int             // valid while .playing (the seat to act)
    var finishOrder: [Int]           // seats in the order they went out
    var idiotSeat: Int?              // set with .gameOver
}
```

**Derived:**
- `actor: Int?`: `.swapping` → first seat (0...n-1) with `ready[seat] == false`; `.playing` → `currentSeat`; `.gameOver` → `nil`.
- `zoneInPlay(forSeat:) -> IdiotZone?`: `.hand` if the hand is non-empty; else if `stock.isEmpty` and `faceUp` non-empty → `.faceUp`; else if `stock.isEmpty` and any `faceDown` slot non-nil → `.faceDown`; else `nil` (seat is out). (When the hand is empty the stock is empty too except in the transient after a pickup/draw; the stock check keeps the rule literal.)
- `requirement: Int?` = `nil` if `pile.isEmpty || pile.last!.rank == .two` else `idiotStrength(pile.last!.rank)`.
- `isPlayable(_ rank:) -> Bool`: rank is 2 or 10, or `requirement == nil`, or `idiotStrength(rank) >= requirement!`.
- `legalPlayRanks(forSeat:)` and `legalCards(forSeat:) -> [Card]`: cards in `zoneInPlay` whose rank `isPlayable` (`.faceDown` → `[]`; blind plays are not chosen by rank).
- `mustPickUp(forSeat:) -> Bool`: zone is `.hand`/`.faceUp` with no legal card. (`.faceDown` never "must pick up": it always has the blind play.)
- `isOut(_ seat:)`: hand, faceUp empty and every faceDown slot nil.
- `nextSeat(after:) -> Int?`: the next seat clockwise that isn't out, skipping the argument seat; `nil` if none.

**Construction.** `static func newGame(playerCount:seed:) -> IdiotTable`: shuffle a canonical 52-card order with `IdiotSplitMix64(seed)` and our own Fisher-Yates (as Spades §2.2); deal 3 face-down, 3 face-up, 3 hand round-robin starting at seat 1, in three passes (all blind first, then face-up, then hand); rest is `stock`. `phase = .swapping`, `ready = [false × n]`, `pile = []`.

### 2.3 `mutating func apply(_ decision: IdiotDecision, by seat: Int) throws -> [IdiotStep]`

Validate fully before mutating; on error the table is unchanged. Every step snapshots `self`.

**Swap** (`.swapping`, `actor == seat`, `hand` in `hands[seat]`, `up` in `faceUp[seat]`, else `illegalSwap`): exchange the two cards' positions; emit `.swapped`.

**Ready** (`.swapping`, `actor == seat`): `ready[seat] = true`; emit `.ready`. If everyone is ready → `phase = .playing`, `currentSeat` = the first player (§0); emit `.playBegan`.

**Play** (`.playing`, `actor == seat`, `zoneInPlay == .hand or .faceUp`): `cards` non-empty (≤ 4), distinct, all in that zone, all the same rank, rank `isPlayable` (else `illegalPlay`). Then:
1. Remove from the zone, append to `pile` in the given order; emit `.played`.
2. If `zone == .hand` and `stock` is non-empty: draw `min(3 - hand.count, stock.count)` cards (if positive) from `stock`'s end; emit `.drew`.
3. Resolve the pile: if rank is 2 → emit `.reset` (no other effect). If rank is 10 → burn (`.ten`); else if the top four pile cards share a rank → burn (`.fourOfAKind`). A burn empties `pile` and emits `.burned`. (A 2 that completes four 2s burns as `.fourOfAKind`, emitted after `.reset`.)
4. If the seat is now out: append to `finishOrder`, emit `.finished(place:)`. If exactly one seat is left with cards → `phase = .gameOver`, `idiotSeat` = that seat, emit `.gameOver`, return. (The Idiot is appended to `finishOrder` last, un-emitted.)
5. Next actor: a burn keeps `currentSeat` unless the seat is out (then `nextSeat(after:)`); otherwise `currentSeat = nextSeat(after: seat)`.

**PlayBlind** (`.playing`, `actor == seat`, `zoneInPlay == .faceDown`, slot `index` non-nil else `illegalPlay`): take the card out of the slot (set nil) and append it to `pile`; emit `.blindFlipped(card:legal:)` with `legal = isPlayable(rank)` (no separate `.played`). Legal → resolve as Play steps 3-5 (no draw; the stock is empty here). Illegal → move the whole `pile` into `hands[seat]` and emit `.pickedUp(count:)` (count includes the flipped card); `pile = []`; the seat isn't out (it now holds cards); next actor `nextSeat(after: seat)`.

**PickUp** (`.playing`, `actor == seat`, `mustPickUp(forSeat:)` else `illegalPickUp`): `hands[seat] += pile`, `pile = []`, emit `.pickedUp`; next actor `nextSeat(after: seat)`.

**Replay helper.** `static func replay(from:decisions:by:expecting:) -> [IdiotStep]?` — copy Spades' `SpadesTable.replay` shape.

### 2.4 Invariants (enforced by the harness)
- **Card conservation:** hands + faceUp + non-nil faceDown + stock + pile + burned cards always account for all 52 cards. The table does not store `burned` (payload size); the harness accumulates burned piles from `.burned` events.
- `phase == .swapping` implies `pile`, `finishOrder` are empty and `stock` is the deal remainder; swaps never change zone sizes.
- After any Play from hand with a non-empty stock, `hands[seat].count >= 3` unless the stock ran out.
- Whenever `actor != nil` in `.playing`, the actor has a legal decision: a legal play, or `mustPickUp`, or is in `.faceDown`. `actor` is never an out seat.
- `finishOrder` has no duplicates; `gameOver` has exactly one seat with cards and `idiotSeat` is it.
- The pile after any step never has four equal-rank cards on top (burned) and never contains a 10 at rest.
- Determinism, JSON round-trip equality, replay equality for every turn, and the last step's `after == self`.
- Termination: random legal play (choose any legal decision) always ends, but pick-up-heavy random play has a long tail (a 4-player game took 12,508 decisions), so the fuzz uses a decision cap of 50,000 per game and the check is "ends within the cap for ≥ 99.9% of games", plus a bias variant that plays the lowest legal rank four times in five (pure lowest-first can cycle forever) and finishes fast. Both are reported.

Named harness scenarios: swap exchanges the right cards and can't swap a card the seat doesn't hold; first-player selection incl. ties and the all-specials fallback; 3 on a 9 is illegal; 9 on a 3 legal; 2 on a K legal and leaves requirement empty; 10 burns and the seat plays again; four-of-a-kind across two plays burns; two cards of one rank played together; hand refill from stock and from a short stock; face-up locked until the stock and hand are empty; blind play legal; blind play illegal picks up flipped card plus pile; must-pick-up when nothing plays, including when the only plain card is too low; going out on a 10; going out mid-table skips that seat; last card of two players → game over with the right Idiot; 5-player deal leaves a 7-card stock.

## 3. Payloads and turn model: `EXT/Games/Idiot/Logic/IdiotGameManager.swift` + `IdiotGameState.swift`

Same as Hearts §3 (which is Spades §3) with these substitutions; model the file on `HeartsGameManager.swift`: identity-tagged nested `PendingStep`, `stepsGeneration`, `newestSent` guard, mid-turn stash `"midTurn_\(sessionID)"` tagged by `turnNumber`, join keys `"idiot_joined_"`, `unclaimedSeat`, `lobbyIsFull`/`waitingForPlayers`.

### 3.1 V2 state
```swift
struct IdiotV2GameState: Codable, V2GameState {
    static let currentSchemaVersion = 1
    let schemaVersion: Int
    let sessionID: UUID
    let turnNumber: Int
    let seats: [UUID]                    // 2...5; unfilled = IdiotManager.unclaimedSeat
    let seatCardBacks: [String]?
    let table: IdiotTable
    let turnStartTable: IdiotTable?
    let turnDecisions: [IdiotDecision]
    let lastActorSeat: Int?
    var deck: [Card] { table.stock }     // MVC treats it as the draw pile; if a generic path mutates it, return [] instead
    var discardPile: [Card] { [] }       // keeps MVC's generic caption fallback
    var hands: [[Card]] { table.hands }
    var currentSeatIndex: Int { table.actor ?? 0 }
}
```

### 3.2 Manager surface differences
- `TurnPhase`: `animationPhase, swapPhase, playPhase, idlePhase, gameEndPhase` (priority as Hearts, `swapPhase` in place of `passingPhase`; `swapPhase` when the viewer is the actor in `.swapping`).
- Local UI state (not sent): `@Published var selectedCards: [Card] = []` — the viewer's raised multi-card selection in the play zone; `@Published var pendingSwapHand: Card?` — the hand card picked in the swap phase, waiting for a face-up partner. Actions: `tap(_ card:, zone:)` (swap phase: first tap on a hand card sets `pendingSwapHand`, a following tap on a face-up card performs `.swap`; tapping another hand card replaces the pick; play phase: rules in §5), `confirmSelection()` → `perform(.play(selectedCards))`, `playBlind(index:)`, `pickUp()`, `ready()`. Error haptic (`playErrorFeedback()`) for illegal taps.
- Derived: `viewerSeat`, `playerCount`, `viewerZone` (`table.zoneInPlay(forSeat:)`), `legalCardIDs`, `mustPickUp`, `canPlayBlind`, `displayedHand` (fixed rank-then-suit sort with 2s and 10s shown where their rank falls; ace high), opponents' seat naming (`You`, `Opponent`, `Left/Right Opponent`, `Player %lld` — reuse Hearts/Cribbage keys; with 2 players the other seat is `Opponent`).
- `GameEngine`: `isGameOver { table.phase == .gameOver }`, `playerHasWon` / `opponentHasWon` per §0. `revealGameEnd()` records the win only when `playerHasWon`.
- Send gate in `perform`: same `if next.actor != mySeat { sendGameState() } else { stashMidTurn() }`. A burn replay keeps the actor, so it stays inside one turn.

### 3.3 Message flow and volume
- Swap: one message per seat (n messages) — the lobby fill plus n swap turns delay the first real play, which is acceptable.
- Play: one message per turn. Estimated 50-120 messages for a 2-4 player game (pick-up loops lengthen it); no shortening knob is needed.
- Payload size: assert `url.absoluteString.count < 4000` for a worst-case 5-seat state at the start of the play (all 52 cards live, `turnStartTable` included) — encode `Card` compactly if this fails (the tables hold every card twice); see Hearts §3.3 for the method. The worst case here is *larger* than the 4-seat games because the stock and blind cards are all in the payload, so measure this in I3, not later.

### 3.4 Loading, creation, join
Copy Hearts §3.4 substituting Idiot names; `resetToInit()` adds `selectedCards = []`, `pendingSwapHand = nil`.

## 4. MessagesViewController and other integration edits

Follow `docs/cribbage/maps/menu-integration.md` and mirror the Hearts/Euchre commits (the site list is identical to Hearts §4). Idiot values:
1. `GameType.idiot` after `euchre`, before `unknown`; raw value `"idiot"`.
2. `decideTranscriptView`: `case .idiot` V2-only — `IdiotV2GameState`; `seats.contains(IdiotManager.unclaimedSeat)` → `IdiotTranscriptInvite`, else `IdiotTranscriptV2`.
3. `presentGameView`: `IdiotManager` / `IdiotRootView(game:)`.
4. `createGame`: `.idiot`, `IdiotManager.shared`, image `"IdiotDefault"`, caption `"Let's Play Idiot!"`. No `is1v1` gate.
5. `sendGameMove`: win `"I won in Idiot!"` / `"You won in Idiot!"` (won = not the Idiot; the Idiot's device sends the game-over caption `"I lost in Idiot!"` — new key, and the recipient side reads `"%@ is the Idiot!"` if the generic path needs it: decide in I4 by reading the `sendGameMove` win/lose captions); turn `"Your turn in Idiot!"`.
6. `sendJoinMessage`: `"Joined Idiot!"`, `"IdiotDefault"`.
7. `loadGameStateToMemory`: `case .idiot`.
8. `WinTracker.totalWins`: add `"Idiot"`.
9. `GameCenterManager.Achievement`: `firstWinIdiot = "deckedout.first_win.idiot"` plus `syncAchievementsWithWinCounts()`.
10. `RulesView`: title `"Idiot Rules"`, pages §7.2.
11. `MainMenuView`: `availableGames` `MenuGame(type: .idiot, title: "Idiot")`, submenu case (reuses `cribbageSubmenuView` with the hand-size picker hidden — there's no size choice; the seat count comes from the chat), `titleTextName` `"idiotTitleText"`, `artName` `"idiotArt"`, send-reminder / `cardsAnimatedAway` / pulse gates learn `.idiot`.
12. `DeckInviteChant`: `.idiot` case.

## 5. Game UI: `EXT/Games/Idiot/UI/`

Portrait iPhone (width 375-440), respect `extensionWidth`. Start each file from its Hearts/Euchre sibling; differences only. **Layout, top to bottom:** opponents row (1-4 seats: each a small plate with name, hand-count fan of card backs, and its 3 face-up + 3 face-down stack); table center (stock with count, pile with top card and a requirement hint); utility row (rules button, skip, and the mode bar); the viewer's stacks (3 face-down under 3 face-up) and hand fan.

- **`IdiotRootView.swift`** — copy `HeartsRootView`.
- **`IdiotGameView.swift`** — orchestrator (layout, frame registry keyed by `IdiotFrameSlot`, flying cards, step driver, rules button); driver mechanics as Spades §5.3.
- **`IdiotOpponentsView.swift`** — 1-4 seat plates laid out by count (2 → one centered; 3 → two; 4 → three across, or two rows if width demands; 5 → four in a 2x2 grid). Each plate: name, to-act ring, a fan of `hands[seat].count` backs (capped visually at ~8 with a count badge), the seat's `faceUp` cards face up and `faceDown` slots as backs, a finished-place badge ("1st"…) once out. **Every seat's `faceUp` is visible, `hands`/`faceDown` are not.**
- **`IdiotStacksView.swift`** — the per-seat 3+3 stack (used by the viewer's zone and, scaled down, by the opponent plates): face-down slots under face-up cards, as in the physical game. Highlights the zone currently in play.
- **`IdiotTableView.swift`** — stock (count badge), pile (top card, plus a small "Any card"/"7 or higher" requirement label, from `requirement`), and the burn/reset effects.
- **`IdiotPlayerHandView.swift`** — hand fan. **Play mode:** tap a legal card to raise it; tapping another card of the *same rank* adds it (raised); tapping a different legal rank replaces the selection; tapping a selected card again, or the Play button, plays the selection. Illegal cards are dimmed with error feedback. **Swap mode** (swap phase, viewer is actor): tap a hand card then a face-up card to swap; Ready button in the mode bar. Face-up cards are tappable in play mode only when `viewerZone == .faceUp` (same selection rules). Blind slots tappable only when `viewerZone == .faceDown`.
- **`IdiotModeBarView.swift`** — utility-row bar: swap phase → "Swap cards, then Ready" hint + Ready button; play phase → `Play n cards` confirm (enabled when a selection exists) and, when `mustPickUp`, a prominent "Pick up the pile" button; blind phase → "Tap a face-down card". While it isn't the viewer's turn: "Waiting for <name>…" reusing the waiting overlay's lobby text where possible.
- **`IdiotText.swift`** — string helpers (`String(localized:comment:)`), seat naming, place labels.
- **`IdiotViewComponents.swift`** — `IdiotFrameSlot`: `playerCard(Int)`, `playerUp(Int)`, `playerBlind(Int)`, `opponentSlot(seat:index:)`, `opponentUp(seat:index:)`, `opponentBlind(seat:index:)`, `pile`, `stock`. Reuse `CribbageCardAnchor`, `reportsCribbageAnchor`, `CribbageSpace`, `CribbageDealEntrance`, `RotatedHandLayout`, and Hearts' 4-colour `HeartsSeatStyle` (extend to 5 colours in `IdiotSeatStyle` if needed).

Step durations (÷ `motionSpeed`):

| Event | What happens | Duration |
|---|---|---|
| `.swapped` | The two cards trade places (hand ↔ face-up), other seats' swap shown by the face-up card changing | 0.4 |
| `.ready` | Ready tick on the seat's plate | 0.2 |
| `.playBegan` | To-act ring lands on the first seat | 0.3 |
| `.played` | Cards fly from source (hand fan / face-up slot) to the pile, fanned slightly | 0.5 |
| `.blindFlipped` | Face-down card flips face-up in place, then flies to the pile (legal) or the pile-pickup follows (illegal, with a red flash) | 0.7 |
| `.drew` | Cards fly stock → hand (backs for opponents), stock count ticks down | 0.4 |
| `.reset` | Pile pulses; requirement label resets to "Any card" | 0.4 |
| `.burned` | Pile lights up and dissolves with a flame-free "poof" (fade + scale) and a sound | 0.7 |
| `.pickedUp` | Pile sweeps to the seat's hand; the count badge bumps | 0.7 |
| `.finished` | The seat's plate shows its place badge; a soft chime | 0.6 |
| `.gameOver` | — | 0.2 |

Win screen: `WinScreenView`, but for the Idiot's own device show the loss variant ("You're the Idiot!") and for the others "You made it out (1st…)" with their place; final placings list from `finishOrder` + `idiotSeat`. The win-screen art/emotion is a HUMAN product call.

## 6. Transcripts: `EXT/Games/Idiot/TranscriptViews/`

Mirror Hearts §6 (V2-only): `IdiotTranscriptInvite`, `IdiotTranscriptInviteHand`, `IdiotTranscriptV2`, `IdiotTranscriptPlayerHand` (copy `HeartsTranscript*`). Differences: game over shows the outcome by `idiotSeat == viewerSeat`; otherwise the viewer's hand (fan of ≤ 8, with a count if larger) plus, below it, the pile's top card and a count, and the caption `"Your turn in Idiot!"`, `isWaiting: table.actor != viewerSeat`; a watcher sees just the pile and stock counts. During the swap phase the transcript shows the viewer's hand and face-up cards. `.onAppear` records the win via `WinTracker.recordWinOnce(for: "Idiot", sessionID:)` when the viewer is a non-Idiot.

**Invite chant:** `DeckInviteChantGame.idiot` with `var idiot = ["IDIOT"]` (5 wide, fits every lead in `menu-integration.md` §19 — verify while building). The game name stays "Idiot" in Latin locales (it is the same word in most), so localized forms only matter for ja/ko/zh/ru/hi/vi; size each to its lead as Spades S8c did.

## 7. Menu, rules, assets

### 7.1 MainMenuView
`availableGames` append `MenuGame(type: .idiot, title: "Idiot")`. Submenu is the deck stack (`cribbageSubmenuView`), hand-size picker hidden. Gates as §4.11.

### 7.2 RulesView idiot pages
```
title: "Idiot Rules"
1 (.custom("colored.rectangle.stack.3d.up"), "The Deal", "Everyone gets 3 face-down cards, 3 face-up cards, and 3 cards in hand. Before play, you may swap your hand cards with your face-up cards.")
2 (.system("arrow.up.circle"), "The Play", "Play one or more cards of the same rank that are equal to or higher than the top of the pile. If you can't, pick up the whole pile. Keep 3 cards in hand while there are cards left to draw.")
3 (.system("flame"), "Special Cards", "A 2 resets the pile and can be played on anything. A 10 burns the pile and lets you go again. Four of a kind in a row also burns it.")
4 (.system("person.fill.xmark"), "How to Lose", "When your hand is gone, play your face-up cards, then your face-down cards blind. The last player with cards is the Idiot!")
```
`The Deal`, `The Play` are existing keys' *titles* only; `Special Cards`, `How to Lose` and the four descriptions are new strings. (Pick the final SF Symbols in I7; `flame` and a "person.fill.xmark"-style symbol exist in SF Symbols.)

### 7.3 Assets (placeholders; final art is a HUMAN task)
- `gameCardArtElements/idiotTitleText.imageset` — 682×1023 RGBA, stacked bold-serif "Idiot" top-left plus 180°-rotated copy (like `heartsTitleText`; English only).
- `gameCardArtElements/idiotArt.imageset` — 682×1023 RGBA, a single large dark "2" (or a joker-style face) glyph, mostly transparent.
- `transcript/IdiotDefault.imageset/IdiotDefault.png` — 1080×720 RGB no alpha, three white face-up cards over three face-down cards on felt (like `HeartsDefault`).
Build them with PIL as Hearts H7/H4a did.

## 8. Localization
Same process and tooling as Spades §8 (`docs/cribbage/tools/l10n/extract_new_keys.py` / `merge_strings.py`; entries under `docs/idiot/l10n/` as `iNx_build.py`; rebuild after each merge). The game name "Idiot" stays untranslated everywhere (grammar-adapted only where needed, as Euchre's did). New vocabulary:
- Captions (manual keys): `Let's Play Idiot!`, `Your turn in Idiot!`, `I won in Idiot!`, `You won in Idiot!`, `I lost in Idiot!` (if I4 adds it), `Joined Idiot!`; Voice Control labels `Idiot game`, `Idiot card game`, `Idiot Invite`, `Idiot Game Invite`.
- Game terms: `Swap`, `Ready`, `Play`, `Play %lld cards`, `Pick up the pile`, `Face-up cards`, `Face-down cards`, `Draw pile`, `Discard pile`, `Any card`, `%lld or higher`, `Reset`, `Burn`, `Waiting for %@…`, `Tap a face-down card`, `1st`/`2nd`/`3rd`/`4th`/`5th` (or one `Place %lld` key), `You're the Idiot!`, `%@ is the Idiot!`, rules title `Idiot Rules` + the new page strings.
- Method as Spades/Cribbage: real card-game vocabulary per language (Idiot has close equivalents: Shithead/Palace/Karnöffel-adjacent terms; translate for meaning, flag coinages for native-speaker review).

## 9. Verification
- Engine harness at `docs/idiot/tools/engine-harness/` (`run.sh`, `tests/{Support,Scenarios,Fuzz,main}.swift`) modeled on Hearts'. Named scenarios and invariants per §2.4; fuzz ≥ 2000 games across player counts 2-5 with random-legal decisions (swaps included) and a lowest-card-first bias variant.
- Payload size check `< 4000` (§3.3).
- `xcodebuild` Debug/iphonesimulator, `CODE_SIGNING_ALLOWED=NO`, green with no warnings.
- Simulator play-through (I9) — blocked on the iMessage-send HUMAN task: invite → joins (2 and 4+ seats) → swaps → play with a reset, a burn and a pick-up → blind phase → game over (construct directly if a natural finish is too long).

## 10. Vändtia (regional rules variant)

Owner's decision (2026-10-18): Vändtia is Idiot's regional rules variant for Sweden, "similar to how we modify Crazy 8s". Vändtia is the Swedish shedding game Shithead descends from (Pagat `beating/vandtia.html`, contributed by Dan Glimne; sv/en Wikipedia). Sources disagree on the house rules, so v1 takes **Pagat's main rules** and skips its optional variations:

- **Covered face-down cards, no blind play.** Each face-down card lies under a face-up card. Playing a face-up card turns the card under it face up at once; it joins the face-up cards and plays like one. Nothing is ever played blind. (sv Wikipedia lists this as one of two options; en Wikipedia as a variation.)
- **You may pick up the pile instead of playing**, from hand or from the face-up cards, whenever the pile has cards ("if you cannot or do not want to play"). With nothing playable you still must.
- Everything else is Idiot's: the deal, the swap phase, the lowest card leads (en/sv Wikipedia), 2 resets, 10 and four of a kind burn and replay, draw back to 3, last player holding cards loses.
- Left out on purpose: "no 2 as your last card" (a Pagat variation that can deadlock: a seat holding only a 2 on an empty pile could neither play nor pick up), the "glass 7" and drawing from the stock before picking up (en Wikipedia only), and 6+ players with two decks.

**Region:** `IdiotVariant.forCurrentRegion()` is `.vandtia` for `SE` and `AX` (Åland, Swedish-speaking), otherwise `.idiot`. No source names another country. The creator's region picks it at `createNewGameState`, and the table carries it, so every seat plays the creator's game whatever its own region.

**Engine** (`IdiotEngine.swift`):
- `enum IdiotVariant: String, Codable { case idiot, vandtia }` with `turnsUpCoveredCards` / `allowsChoosingToPickUp`.
- `IdiotTable` gains two Optional fields (older tables still decode as Idiot): `variant: IdiotVariant?` (read through `rules`, nil = `.idiot`) and `faceUpSlots: [[Int]]?`: Vändtia only, parallel to `faceUp`, the face-down slot (0-2) each face-up card sits on. A deal puts every face-up card on its own slot (`[0, 1, 2]`); swaps trade in place, so the slots never change in the swap phase.
- Playing face-up cards in Vändtia removes each card and its slot, then for every played card that covered a face-down card: `faceDown[slot] = nil`, the card is appended to `faceUp` with its slot, and `.turnedUp(seat:index:card:)` is emitted (after `.played`, before any reset/burn). A face-up card whose slot is already bare turns nothing up.
- `canPickUp(forSeat:)` = `mustPickUp` or (Vändtia, pile not empty, zone is hand/face-up). `.pickUp` checks it instead of `mustPickUp`.
- Invariant (harness): at rest, every non-nil face-down slot in a Vändtia table has a face-up card on it, so `zoneInPlay` is never `.faceDown` and `.blindFlipped` never happens. Idiot tables have no `faceUpSlots`.

**Payload:** no schema bump (Idiot hasn't shipped; the new fields are Optional). Worst-case URL is 1,982 characters across 2-5 seats and both variants.

**UI:**
- `IdiotStacksView` takes `faceUpSlots`: each slot draws its face-down card with its cover on top, and a turned-up card lies face up where the face-down card was. Idiot keeps its centred face-up row.
- `.turnedUp` animation: the uncovered face-down card flips face up in place (0.3s), then commits with no fade.
- Mode bar: in Vändtia the play bar also shows a quieter "Pick up" button whenever `canPickUp`; the forced red "Pick up the pile" bar is unchanged.
- Names and captions follow the payload's variant (`IdiotVariant.displayName`, `inviteCaption`, `turnCaption`, `joinCaption`, `gameOverCaption(senderWon:)`, `lastPlaceMessage`). Vändtia reuses the Crazy 8s variants' "%@" sentences (`Let's Play %@!`, `Your turn in %@!`, `Joined %@!`, `I won in %@!`). The loser sees "You finished last!" rather than "You're the Idiot!".
- Menu: `MenuGame.displayTitle`/`titleTextName` follow the region (`vandtiaTitleText`, a placeholder stacked bold-serif "Vändtia"; art stays `idiotArt`). `RulesView` takes `idiotVariant` and shows "%@ Rules" and the Vändtia deal/play/lose pages. Win tracking and Game Center stay under "Idiot", like every Crazy 8s variant counts as Crazy 8s.
- Invite chant (`IdiotVariant.titleWords`): `SPELA / MED / VAND / TIA` for Swedish readers, otherwise ` LETS / PLAY / VANDTIA` (unaccented; the deck fonts are ASCII-only).

**Localization:** 6 new keys (`Vändtia`, `You finished last!`, the pick-up VoiceOver hint, three rules pages) in all 21 languages plus Arabic: `docs/idiot/l10n/v1_build.py` → `v1_entries.json` (merge_strings.py) and `v1_ar_entries.json` (add_language.py). No native-speaker review.

## Notes / possible later amendments
- Out of v1: 7-lower / 8-skip / 3-transparent variants, jokers, "swap after seeing the face-down flip", a multi-game series with Idiot/Scumbag rank carry-over, an AI.
- Swaps are visible to opponents (face-up cards are public). Hand contents are in the payload like every other game here.
- A `burned` array is deliberately not stored (the harness tracks burns from events) to keep the payload small.
