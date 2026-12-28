# Idiot for DeckedOut: Implementation Spec (v1)

Repo: `/Users/sawyerchristensen/Documents/DeckedOut`. Extension sources: `DeckedOut MessagesExtension/` (EXT below).

**Idiot is the shedding game (a.k.a. Shithead / Palace): get rid of all your cards; the last player holding cards is the Idiot.** It is not trick-taking, but the *app shape* is the same as Hearts/Euchre (`docs/hearts/SPEC.md`, `docs/euchre/SPEC.md`, code under `EXT/Games/Hearts/` and `EXT/Games/Euchre/`): V2-only, seat-indexed pure engine, identity-tagged step queue, per-seat frame registry, one message per turn, 21-language l10n. This spec says "same as Spades/Hearts §N" wherever the mechanism is identical and spells out only what differs. Read `docs/spades/SPEC.md` and `docs/hearts/SPEC.md` first. General maps: `docs/cribbage/maps/{game-view-layer,crazy8s-animation-pipeline,transcripts,menu-integration,manager-contract}.md` (`rules-and-scorer.md` is Cribbage-only). There is no `docs/idiot/maps/`.

Single-pass v1, like Spades'/Hearts'. If a later task finds a bad call, fix this file directly.

**Release pass (2026-12).** Idiot now sits on the shared session base (`EXT/Utility/TableSession.swift`, `SeatedTable.swift`), which loads and sends the payloads, runs the lobby, owns the animation queue and the lost-move recovery. §3, §5, §6 and §9 describe the game as it is after that port; where an older section still says "copy Hearts' manager", the base is what is meant.

## 0. Scope and decisions

- **iMessage-only, human vs human.** No AI opponent.
- **2 to 5 players, everyone for themselves.** `seatCount(forChatOf:) = clamp(people, 2, 5)`; extra group members watch without a seat. A two-person chat (and texting yourself) is head to head with no lobby: the two seats are told apart by who sent the message, so either player's other devices can play. A group opens a lobby with one seat per member, up to five.
- **One payload, the shared envelope**, even for 2 players: `SeatedEnvelope<IdiotTable>` (§3.1). The base seats the creator so that the seat that acts first (seat 0, which swaps first) is the last one filled; whoever fills the table therefore makes the first move and their message carries the full seat list. Nothing can be done at the table until the lobby is full (`moment` is `.idle`). Unlike Spades/Hearts the seat count varies (2-5), so the table stores `playerCount` and every seat loop uses it; nothing hard-codes 4. Seat-relative UI (viewer at the bottom, others clockwise) is the Cribbage/Golf idiom.
- **Rules: one fixed ruleset per region, no house-rule toggles.** (7-lower, 8-skip, 3-transparent and joker-wild variants are out of v1; see Notes.) Sweden plays the **Vändtia** variant instead, picked by the creator's region the way Crazy 8s picks Mau-Mau/Switch/Pesten: see §10. Everything below §10 describes Idiot; §10 lists only what Vändtia changes.
  - Deck: standard 52, no jokers. Each seat is dealt **3 face-down** ("blind") cards, **3 face-up** cards, and **3 hand** cards, dealt round-robin one at a time starting at seat 1 (left of the dealer, seat 0). The rest is the **stock** (face-down draw pile). 5 players use 45 cards, so the stock is 52 - 9n cards (n = 2..5 → 34, 25, 16, 7).
  - **Rank order (low → high):** 3 4 5 6 7 8 9 J Q K A. Define `idiotStrength(_ rank:)`: 3→3 … 9→9, J→11, Q→12, K→13, A→14 (`Rank.rawValue` treats ace as low; don't use it). **2 and 10 are special and have no strength** (see below).
  - **Swap phase** (before play): each seat, one at a time in seat order 0…n-1, may swap any number of its hand cards with its face-up cards (public information: everyone sees face-up cards), then declares `.ready`. A seat's swaps plus its `.ready` are one turn (one message). Nothing is played until every seat is ready. On the device the rearranging is local until Ready (§3.2): what is sent is the fewest exchanges that reach the final arrangement, never more than five, so a player who fiddles for a minute can't grow the message.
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

## 3. Payloads and turn model: `EXT/Games/Idiot/Logic/`

`IdiotManager` is a `TableSession<IdiotTable>`. The base (read its header) does the loading, the lobby, the sending, the lost-move recovery (`hasUndeliveredMove` / Send Again), the mid-turn stash, the per-session records (pruned to the newest 40 sessions) and the step queue. The manager adds only what Idiot knows.

| File | What it holds |
|---|---|
| `IdiotEngine.swift` | The rules (§2). Foundation only. |
| `IdiotGameState.swift` | `typealias IdiotV2GameState = SeatedEnvelope<IdiotTable>`, the `SeatedTable` conformance and `IdiotTable.isWellFormed`. |
| `IdiotSwap.swift` | `IdiotSwapArrangement` and the arithmetic that turns a rearranged hand and face-up row into the fewest `.swap` decisions. |
| `IdiotGameManager.swift` | `IdiotManager`: display state, taps, the session overrides. |
| `IdiotNarration.swift` | Seat names, the pile's requirement in words, the message summary, VoiceOver announcements. |
| `IdiotTableSim.swift` | DEBUG only: the table harness's player (`simAutoplay`, which also makes the taps the game must refuse and answers "BUG: ..." if one is taken), `IDIOT_VARIANT`, and `simSpoken`, the last things handed to VoiceOver. |

Everything in `Logic/` is Foundation/UIKit only, because the table harness compiles the folder for the Mac.

### 3.1 The payload
`SeatedEnvelope<IdiotTable>`: `schemaVersion` (1), `sessionID`, `turnNumber`, `seats`, `seatCardBacks`, `table`, and the last `2n - 1` turns, two head to head (`turns`, each a seat and its decisions, replayed from `turnStartTable`; `SeatedEnvelope.turnLimit`), so a player coming back to a group sees every move since their own, and what was left of their own if they closed before it had played out. Unreadable `turns` decode as none (the table is simply shown as it stands); a `schemaVersion` above this build's shows the shared "Update the app" notice and can't be joined or played.

**`IdiotTable.isWellFormed`** is checked on every payload before anything indexes into it (the manager's load, the bubble, and `turnStartTable` before a replay): 2-5 seats; every per-seat array the right length with three face-down slots and at most three face-up cards; `currentSeat`, `idiotSeat` and `finishOrder` in range and distinct; every card distinct; the variant's `faceUpSlots` present and consistent (Vändtia) or absent (Idiot); and per phase, the facts §2.4 lists (swapping: an untouched 3/3/3 deal with `ready` a prefix; playing: at least two seats left, the seat to act still in, no 10 in the pile, no four of a kind on top; game over: exactly the Idiot left, last in `finishOrder`). A table that fails is treated as unreadable.

### 3.2 Manager surface
- `TurnPhase`: `animationPhase, swapPhase, playPhase, idlePhase, gameEndPhase`, read off the base's `moment` (`.deciding` is the only time the player may act; someone without a seat is always idle or animating).
- **Swap turn.** `swapPick` is the card tapped first (from either row), `swapArrangement` the hand and face-up row as rearranged so far. A tap on a card of one row and then one of the other trades them locally; the same card again puts it back; another card of the same row moves the pick. `ready()` turns the arrangement into decisions with `IdiotTable.exchanges(to:forSeat:)` (at most five for any arrangement; the engine harness checks all 480), performs them and `.ready`, and skips its own playback since the cards already lie that way.
- **Play turn.** `selectedCards` are the raised cards. A tap raises a legal card; a card of the same rank joins it; a raised card tapped again is lowered when several are raised, and played when it is the only one; a legal card of another rank replaces the raise. `confirmSelection()` (the Play button) always plays the raise. Cards the pile refuses answer with the error haptic; taps while the player's own move is still animating are ignored without one.
- **Picking up.** Forced (`mustPickUp`): one tap. By choice (Vändtia, `canPickUp` without `mustPickUp`): the first tap arms the button (`isPickUpArmed`, which shows what it costs), the second takes the pile; any card tap disarms it.
- Raised cards, a half-made rearrangement and the card picked first for a swap survive closing the extension (`stashExtra` / `restoreStashExtra`). An armed Pick up does not: it asks again.
- **Picked input is re-validated whenever the table under it changes** (`keepInput`): on the way back in from the stash, and when a message for the game on screen arrives (`didLoad(keepingInput: true)`), which happens with input picked when the same player moved on another device of theirs in a two-person chat. Only what the authoritative table still allows is kept: raised cards that are still legal for the seat to act, a rearrangement of the cards the seat still holds, a pick still in its row. A new message always disarms Pick up, since it was armed for another pile.
- Derived for the views: `cardsTakingOff` (the cards of the play the viewer has just confirmed, until it lands: the views keep them raised, so they fly from where they were raised to; never for a play that is told again), `displayedPlayerHand` (sorted, ace high), `displayedPlayerFaceUp`, `legalCardIDs`, `viewerZone`, `mustPickUp`, `canPickUp`, `canPlayBlind`, `pileTopRun` (the equal cards on top of the pile), `opponentSeats`, `variant`.
- Wins: `seatWon` is "the game is over and this seat isn't the Idiot"; recorded only in `recordWin(sessionID:)` and the bubble's `onAppear`.
- **The player's own turn, played back.** The base notes how far this device has shown the game as each step lands, whoever's turn it is, and an open picks up at the first step not yet shown, whichever message it comes from: nothing is shown twice, and nothing is skipped. So a turn of this device's own is replayed when the extension closed before it had finished landing (it closes on every send for players with VoiceOver, Switch Control, AssistiveTouch, Speak Screen or Speak Selection on). Only the last decision's steps can be waiting when a turn is sent: an earlier decision of the same turn (a burn, or Ready by the seat that then leads) has to finish landing before the next can be made, and `ready()` skips its own. So a played-back turn usually starts in its middle (at the draw, the burn, the pick-up, the place badge), and on another device of the same player it starts at the first swap. Nothing in the manager or the view's step driver reads a step as "someone else's" or "the turn's first": the driver works from `displayTable` and the step's `after`, and every flight has its own-seat branch. The manager keeps the ids of the steps the player's own taps queued on this visit (`liveStepIDs`, noted in `didPerform`, forgotten when a bubble is opened) and its `commitStep(id:)` tells `didCommit` whether the step being shown is one of them; that is the only difference between a live step and a played-back one, and only VoiceOver hears it (§5).
- Sounds and haptics per step are in `didCommit` (a slap for a play, the deal sound for cards that move, a haptic alone for a 2's reset and for another seat going out); the player's own last card also plays the win sound, since for them the game is won however long the others play on. Skipped steps make no sound.
- **Message summary** (`lastMoveSummary`, set in `willSend`): what the turn's last decision did, e.g. "Played 7 of Hearts and Spades", "Picked up the pile", "Ready". It is the notification everyone in the chat gets.

### 3.3 Message flow and volume
- Swap: one message per seat (n messages), in seat order. Each is at most five swaps and a Ready.
- Play: one message per turn (a burn keeps the turn). The table harness's human-like player averages 120-260 messages a game with its extra lost sends and re-opens; the reviewers measured a median of 70-105 for plain play.
- Payload size: the engine harness sends a message per turn of whole games and the longest possible swap round, for 2-5 seats and both variants, and asserts every URL is under 4000 characters (Apple's limit is 5000). Worst case measured: 3304.

## 4. MessagesViewController and other integration edits

Follow `docs/cribbage/maps/menu-integration.md` and mirror the Hearts/Euchre commits (the site list is identical to Hearts §4). Idiot values:
1. `GameType.idiot` after `euchre`, before `unknown`. Its wire name is the enum's raw value (`"idiot2"` since the release pass: builds that shipped the pre-release manager under the plain name ask for an update instead); code uses the case, never the string.
2. `decideTranscriptView`: `case .idiot` → `IdiotTranscript(stateData:isFromMe:localParticipantID:onHeightChange:)`, which picks the invite or the table itself (§6).
3. `presentGameView`: `IdiotManager` / `IdiotRootView(game:)`.
4. `createGame`: `.idiot`, `IdiotManager.shared`, image `"IdiotDefault"`, caption `"Let's Play Idiot!"`. No `is1v1` gate.
5. `sendGameMove`: the game-over caption is `variant.gameOverCaption(senderWon:)`, which is always the "I won" form (the seat whose play ends the game has just gone out, so the Idiot never sends the last message); turn `"Your turn in Idiot!"`, and the message summary is the manager's `lastMoveSummary` (§3.2).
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
- **`IdiotOpponentsView.swift`** — 1-4 seat plates laid out by count (2 → one centered; 3 → two; 4 → three across; 5 → four in a 2x2 grid that goes round the table as the turn does: the viewer's neighbours in the lower row, `Left Opponent` and `Right Opponent`, and the two further round above them, `Top Left Opponent` and `Top Right Opponent`). Each plate, top to bottom: a fan of `hands[seat].count` backs (capped visually at 8 with a count badge), the name, the seat's `faceUp` cards face up over its `faceDown` slots as backs. Three across, a name can take two lines and stops growing at `xLarge`, and all three take the room of the tallest, so the cards stay level. Once the seat is out its place badge stands where its hand was, not beside the name, where three plates in a row left neither readable; the hand's count goes then. The fan is brought back to the middle of its frame (its ends ride up, and a turned fan has one end higher still) and its cards lie as close as keeps the turned end cards inside the plate, so the to-act ring (`idiotTurnRing`), which runs 3 pt under the stack, goes round all of the seat's cards. **Every seat's `faceUp` is visible, `hands`/`faceDown` are not.** A plate is one VoiceOver element: name and hand size, then its face-up cards and how many are face down. The to-act ring needs a session: over a message that couldn't be read, the placeholder deal behind the notice marks nobody. Only the backs a fan held when it first appeared are dealt in; when cards fly into a hand, only the slots the fan gains are hidden for the landing (a fan at its cap of 8 gains none, and the flights land on the backs already drawn).
- **`IdiotStacksView.swift`** — the per-seat 3+3 stack (used by the viewer's zone and, scaled down, by the opponent plates): face-down slots under face-up cards, as in the physical game. The row in play glows (the face-up row also during the viewer's swap turn). The viewer's own stack is six controls for VoiceOver and Voice Control, one per card, each doing what a tap does. A card answers a tap over its half of the gaps beside it too: at a full table, on a phone the host draws the page smaller for, the cards alone come out under 44 pt wide.
- **`IdiotTableView.swift`** — stock (count badge inside its frame; an empty dashed outline once it is gone), pile (the run of equal cards on top fanned so a coming four of a kind can be seen, a count badge for what a pick-up costs, and the requirement by rank name: "Any card" / "Queen or higher"), and the burn/reset effects. The requirement's one line is centred under the pile and may reach the page's nearer edge (`requirementWidth`): its text keeps its size when the cards shrink, nothing else stands in its row, and at a width tied to the card (2.1 card widths, 74 pt on a five-seat table on a small phone) seven languages were cut short at the default text size and most at the largest. It isn't shown while seats are open (the pill lies there) or once the game is over.
- **`IdiotPlayerHandView.swift`** — the hand, always sorted. One fanned row while every card can show a 28 pt strip; past that two, then three, straight rows of smaller cards in the same frame (33 cards at the narrowest phone width before a strip drops below 28 pt). Tap rules are §3.2's. What answers a tap is taken before the card is turned and raised, so it is the card as drawn (in the face-up row as well); with several rows the back row also answers over the headroom above it. Its strips can't be 44 pt when 20 or 30 cards are held; 28 is the least. Cards the pile refuses are dimmed. Only the cards present when the hand first appears are dealt in; later arrivals land as flights.
- **`IdiotModeBarView.swift`** — utility-row bar: swap turn → "Swap cards, then Ready" + Ready; play turn → "Your turn!" until a card is raised, then "Play n cards" (plural forms in the catalog); when `mustPickUp`, the red "Pick up the pile"; Vändtia's quieter two-tap "Pick up" beside either; blind turn → "Tap a face-down card". Otherwise: "Waiting for <seat>…" (not in a two-person chat, where the waiting pill says it), "You made it out!" for a player who has gone out, and at the end nothing for a player (the win card says it) and "Game over!" for someone watching. Someone watching has the `WatchingBadge` here, beside the seat the table waits for where both fit, and while cards move.

  The row is narrow and the words are not, so it says what gives way (`promptRow`): the prompt wraps, then the button drops its checkmark, then the prompt gets smaller, and last the button has the row to itself; a button's words go over two lines before they shrink. The rules, skip and card size buttons are icons alone even with Button Shapes on, which leaves the bar about 245 pt instead of 115 at 375 pt. Every button in the row answers over 44 pt, drawn as it was.
- **`IdiotTableLayout.swift`** — the page's height added up from the views' sizes, and the card scale that fits it (see **Height** below). CoreGraphics only; the views take their design sizes from it.
- **`IdiotText.swift`** — the variant's names and captions (`IdiotVariant` extension). Everything else that is words lives in `Logic/IdiotNarration.swift`.
- **`IdiotViewComponents.swift`** — Idiot's own `IdiotSpace`, `IdiotCardAnchor`, `reportsIdiotAnchor`, `IdiotFrameSlot`, `IdiotDealEntrance`, `IdiotSeatStyle`, `IdiotFlyingCard`, `IdiotPileEffect`, the place and count badges and the seat name row. No other game's components are used.

**Overlays** (`IdiotGameView.statusOverlay`): the shared table notice (update needed / unreadable / move not sent) comes first, from `IdiotRootView`'s `.tableNotices(for:)`. Someone watching gets an undimmed table whose bottom seat is a seat like the others (name, to-act ring, place); their badge is in the button row, over nobody's cards. The waiting pill shows while seats are open, over the stock and the empty pile, and in a two-person chat during the other player's turn, as in the app's other games, on the felt between the pile and the button row (`IdiotFrameSlot.centre`, `.openFelt`), where its text stops at `xxLarge`: one line in every language, clear of the pile's label. The player's own place badge stands at the bottom of the page once the game is over, under the tallest win card, or on the hand the Idiot still holds. In a group under way the mode bar says who is awaited. The win screen is for seated players only, is modal for VoiceOver, and comes up once per opening of the game: a notice that appears over it ("Your move wasn't sent") hides it instead of removing it, so a result that was closed doesn't open again when the notice goes. If Messages closes before the last step has been shown, or while the result is up, the next open shows what is left and then the result, once. All of these follow the table's text limit.

**Height.** `IdiotTableLayout` (CoreGraphics only) adds the page up from the views' own sizes: the card heights, which are multiplied by one scale, and what doesn't scale (the seat names, the pile's label, the paddings, the button row). `layoutScale` is the largest scale, up to 1, at which that sum fits the height it is given, and never below 0.6. That height is never under 790 pt: the host lays an expanded table out at no less than 375 × 790 and draws it smaller where the sheet is (`MessagesViewController.tableDesignSize`; an SE's 375 × 590 is laid out as 502 × 790 and drawn at 0.75). Only a five-seat table (two rows of plates) needs less than full size there: 0.91 to 0.94 at the default text size and about 0.85 at the largest; two to four seats are drawn at 1. (`docs/idiot/tools/layout-check` prints the table.)

**Text size.** The table is one fixed page, so its text stops growing at `DynamicTypeSize.accessibility1`, over the table as well as on it, and the scaled metrics are clamped and counted in `layoutScale`. **Right to left:** the table keeps its left-to-right layout (`IdiotRootView`).

**VoiceOver.** Every card the player can act on is an element with an action; `didCommit` announces each step as it lands (who played or picked up what, a card another seat swapped onto its face-up row, burns, who went out) and then what the player has to do. The player's own swap is said as it is made ("Face up: Queen of Hearts"). Vändtia's Pick up says "Confirm: Pick up the pile" with the pile's size on its first tap, and is labelled so until the second.

What is said of the player's own seat (`announcements(for:isLive:)`): a card their tap has just played lands without a word, since they chose it; the same step played back from a payload is told like anyone else's, under their own name ("You: 7 of Hearts", "You: Ready", "You: Face up: 7 of Diamonds"). A blind card is always told, since it is news to them too. Their own cards drawn are named ("Draw pile: 9 of Clubs"); another seat's are not. A pick-up of their own is a sentence in the second person ("You picked up the pile: 5 cards"), because "Picked up the pile" is a third-person verb in several languages and reads wrongly after "You:". Going out is two announcements, "You made it out!" and "Place 2". Each step is announced when it is committed and never otherwise, so a step shown before the extension closed is not said again when the rest of the turn is played back. `docs/idiot/tools/playback-probe` prints all of this from the real manager.

A seat's row of face-up cards is labelled "Face-up cards: ..." on its plate; one card is "Face up: ...". Voice Control's "Play" for the Play button is Idiot's own key (`idiot.play`): the catalog's "Play" belongs to the menu's start button.

Step durations (÷ `motionSpeed`):

| Event | What happens | Duration |
|---|---|---|
| `.swapped` | The two cards trade places (hand ↔ face-up), other seats' swap shown by the face-up card changing | 0.4 |
| `.ready` | Ready tick on the seat's plate | 0.2 |
| `.playBegan` | To-act ring lands on the first seat | 0.3 |
| `.played` | Cards fly from source (hand fan / face-up slot; the viewer's own from where they are raised) to the pile, fanned slightly | 0.5 |
| `.blindFlipped` | Face-down card flips face-up in place, then flies to the pile (legal) or the pile-pickup follows (illegal, with a red flash) | 0.7 |
| `.drew` | Cards fly stock → hand (backs for opponents), stock count ticks down. The viewer's fly in the order their hand overlaps, and fade over the cards already in place, so none seems to drop between its neighbours | 0.6 |
| `.reset` | Pile pulses; requirement label resets to "Any card" | 0.4 |
| `.burned` | Pile lights up and dissolves with a flame-free "poof" (fade + scale) and a sound | 0.7 |
| `.pickedUp` | Pile sweeps to the seat's hand, landing as `.drew` does; the count badge bumps | 0.7 |
| `.finished` | The seat's plate shows its place badge; a soft chime | 0.6 |
| `.gameOver` | — | 0.2 |

Win screen: `WinScreenView`, but for the Idiot's own device show the loss variant ("You're the Idiot!") and for the others "You made it out (1st…)" with their place; final placings list from `finishOrder` + `idiotSeat`. The win-screen art/emotion is a HUMAN product call.

## 6. Transcripts: `EXT/Games/Idiot/TranscriptViews/`

`IdiotTranscript` decodes the envelope once, treats a table that isn't well formed as unreadable (a notice on the felt: "Update the app to keep playing" when a newer version of the app wrote it, otherwise "Error loading match data."), and works out who this device is (`localIdentity(for:isFromMe:)`: head to head that is by who sent the message). `showsInvite` → `IdiotTranscriptInvite` (the chant on `senderCardBack`, "Joined n / N", which VoiceOver reads after the game's name); otherwise `IdiotTranscriptV2`:

- In play: what the viewer plays from next (the hand; the face-up cards once it is gone; the backs of the face-down cards after that; "You made it out!" and their place once they are out), then a row of fixed height with the pile's top card (nothing in its place when the pile is empty: the counts are centred then) and "Pile n · Draw n", so a game's bubbles are all one height. During the swap phase it is the hand alone; for someone watching it is the row alone. A fan of up to 8 cards lies as close as keeps it inside a 260 pt bubble. The words over the caption stop growing at `accessibility1` and shrink before they are cut, so the counts at a line's end are never lost.
- The caption is worded for whoever is looking: "Your turn in Idiot!" for the seat to act, "Waiting for <seat>…" for the other seats (two players: the caption bar's own animated "Waiting for opponent…"), "Watching" for someone without a seat.
- Game over, worded as every table game's bubble is (`SeatedGameOverMark` draws the mark): a seated viewer who isn't the Idiot gets the trophy and "I won in Idiot!" and the win is recorded (`recordWinOnce`); the Idiot gets the red X, with "You won in Idiot!" under a two-person game and "Game over!" under a group's; someone who had no seat gets the flag and "Game over!". VoiceOver, which can't see the X, reads the Idiot "You're the Idiot!" (Vändtia: "You finished last!"). The message that ends a game is always sent by a seat that just went out, so its notification reads "I won in Idiot!".

**Invite chant:** `DeckInviteChantGame.idiot` with `var idiot = ["IDIOT"]` (5 wide, fits every lead in `menu-integration.md` §19). The game name stays "Idiot" in Latin locales (it is the same word in most), so localized forms only matter for ja/ko/zh/ru/hi/vi; size each to its lead as Spades S8c did.

## 7. Menu, rules, assets

### 7.1 MainMenuView
`availableGames` append `MenuGame(type: .idiot, title: "Idiot")`. Submenu is the deck stack (`cribbageSubmenuView`), hand-size picker hidden. Gates as §4.11.

### 7.2 RulesView idiot pages
```
title: "Idiot Rules"
1 (.custom("colored.rectangle.stack.3d.up"), "The Deal", "Everyone gets 3 face-down cards, 3 face-up cards, and 3 cards in hand. Before play, you may swap your hand cards with your face-up cards. Then the player with the lowest card in hand goes first. 2s and 10s don't count.")
2 (.system("arrow.up.circle"), "The Play", "Play one or more cards of the same rank that are equal to or higher than the top of the pile. If you can't, pick up the whole pile. Keep 3 cards in hand while there are cards left to draw.")
3 (.system("flame"), "Special Cards", "Aces are high. 2s and 10s can be played on anything. A 2 resets the pile. A 10 burns it, and so do four cards of the same rank in a row. Burn the pile and you go again.")
4 (.system("person.fill.xmark"), "How to Lose", "When your hand is gone, play your face-up cards, then your face-down cards blind. A face-down card that can't be played goes to your hand with the whole pile. The last player with cards is the Idiot!")
```
The pages say what the engine enforces, including the rules a new player would otherwise meet by being hit by them (who goes first, ace high, 10 on anything, the blind card's penalty, a burn's extra turn; a tie for the lowest card goes by suit, which the page leaves out). Vändtia shares page 3, and its page 1 ends with the same two sentences.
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

**Polish pass (2026-12).** The strings this game adds or changes are in the fragment the lead merges (`scripts/merge_strings.py <fragment> --check` verifies it): `idiot.play` (Voice Control's "Play", apart from the menu's), `Face up` (one card) and `Face-up cards` (a seat's row), `You picked up the pile`, `Picked up the pile`, `Burned the pile`, `%@ or higher`, `Face-down card %lld`, `Top Left Opponent` / `Top Right Opponent`, the two rules paragraphs, `You won in %@!`, the plural forms of `Play %lld cards`, and `Waiting for %@…` with a colon in the languages that would otherwise have to inflect the seat's name. Until that merge the catalog has one form of `Play %lld cards` ("Play 1 cards").

## 9. Verification
- **Engine harness** `docs/idiot/tools/engine-harness/run.sh [--games N]` (default 500 per player count, variant and style; about four minutes): `tests/{Support,Scenarios,Vandtia,Swap,Fuzz,WellFormed,Payload,main}.swift`. Named scenarios and invariants per §2.4; every reachable swap arrangement and its minimal exchanges; fuzz across 2-5 players, both variants, random and lowest-first; `isWellFormed` against hand-made breakages and a mutation fuzz (anything it accepts is played on to the end); payloads of whole games decoded, replayed and measured.
- **Table harness** `docs/testing/table-harness/run.sh idiot --games 40 --players 1,2,3,4,5,6 --seed S` plays whole games through the real manager, with lost sends, lost devices, stale bubbles, join races and out-of-turn taps. **Run it once per rule set:** `IDIOT_VARIANT=vandtia docs/testing/table-harness/run.sh idiot …` forces Vändtia (DEBUG only; without it the Mac's region decides, which is Idiot anywhere but Sweden).
- The table harness's player (`IdiotTableSim.swift`) also makes taps the game has to refuse, through the functions the views call: a card the pile doesn't take, a face-up or face-down card before its turn, Play with nothing raised, a second tap on Play, Ready, Pick up, a blind card or a card just played while the move is still landing, and any card of the player's while the table waits on someone else or the game is over. It checks that nothing moved (the table, what is shown or waiting, the turn, what is raised or picked, and that VoiceOver was told nothing) and answers "BUG: ..." otherwise, which fails the game. A refused tap is not an action: the same call goes on to a real one. Everything picked but not played (raised cards, a rearrangement, the card picked first for a swap) is in `stashExtra()`, which the harness compares over a close and reopen; an armed Pick up is deliberately not kept (§3.2).
- **Playback probe** `docs/idiot/tools/playback-probe/run.sh`: the real manager as one seat of three. It makes a move with the views' functions (a one-decision turn of two and of three steps, a refused blind card, Vändtia's pick-up by choice and a turned-up card, going out, the play that ends the game, and the longest turn: three swaps, Ready, a 10 that burns, another card), lets none, some, all but one or all of the waiting steps be shown, closes, and opens the same message, the next seat's reply, or the same message on another device; the longest turn is also closed in its middle. It prints what is queued (`simQueuedTurns`, `simQueuedStepCounts`, the steps) and everything handed to VoiceOver, and checks that each step is shown once, that the player's own cards are told as theirs only when played back, and that the result is given once.
- **Input probe** `docs/idiot/tools/input-probe/run.sh`: the real manager with input picked but not played (a raised card, an armed Pick up, a swap being arranged) while the same player moves on a second device, and over a collapse and expand. The table harness plays one device per player at a time and never gets there.
- **Layout check** `docs/idiot/tools/layout-check/run.sh`: `IdiotTableLayout`'s sums over every seat count, width, height and text size (the scale it picks fits and is the largest that does; its sum agrees with the views' sizes written out again there), and the scale a few phones get at the size the host lays them out at.
- **Typecheck** `docs/testing/typecheck.sh Idiot`: 0 errors under Idiot.
- Not covered by any of these, and still to be looked at on a device: the flights in motion (their first and last frames were drawn on the Mac), and VoiceOver reading order. The pages and bubbles were drawn on the Mac for every seat count, default to largest text, with Button Shapes on and off, and the button row in all 28 languages.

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
- Mode bar: in Vändtia the play bar also shows a quieter "Pick up" button whenever `canPickUp`. It takes two taps (the first turns it into "Pick up the pile" with the pile's size, alone in the row), so a stray touch can't take the pile; the forced red "Pick up the pile" bar is unchanged.
- Names and captions follow the payload's variant (`IdiotVariant.displayName`, `inviteCaption`, `turnCaption`, `joinCaption`, `gameOverCaption(senderWon:)`, `lastPlaceMessage`). Vändtia reuses the Crazy 8s variants' "%@" sentences (`Let's Play %@!`, `Your turn in %@!`, `Joined %@!`, `I won in %@!`) and adds `You won in %@!` for the two-person bubble. The loser's win screen says "You finished last!" rather than "You're the Idiot!".
- Menu: `MenuGame.displayTitle`/`titleTextName` follow the region (`vandtiaTitleText`, a placeholder stacked bold-serif "Vändtia"; art stays `idiotArt`). `RulesView` takes `idiotVariant` and shows "%@ Rules" and the Vändtia deal/play/lose pages. Win tracking and Game Center stay under "Idiot", like every Crazy 8s variant counts as Crazy 8s.
- Invite chant (`IdiotVariant.titleWords`): `SPELA / MED / VAND / TIA` for Swedish readers, otherwise `LETS / PLAY / VAND / TIA!` (unaccented, since the deck fonts are ASCII-only; four cards a page, since seven are wider than the bubble).

**Localization:** 6 new keys (`Vändtia`, `You finished last!`, the pick-up VoiceOver hint, three rules pages) in all 21 languages plus Arabic: `docs/idiot/l10n/v1_build.py` → `v1_entries.json` (merge_strings.py) and `v1_ar_entries.json` (add_language.py). No native-speaker review.

## Notes / possible later amendments
- Out of v1: 7-lower / 8-skip / 3-transparent variants, jokers, "swap after seeing the face-down flip", a multi-game series with Idiot/Scumbag rank carry-over, an AI.
- Swaps are visible to opponents (face-up cards are public). Hand contents are in the payload like every other game here.
- A `burned` array is deliberately not stored (the harness tracks burns from events) to keep the payload small.
