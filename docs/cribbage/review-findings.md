### [critic:sync-lifecycle] CRITICAL — The step queue breaks under tap-to-skip, a new message arriving, and collapse/expand (§3.4 commitNextStep/skipPendingSteps, §3.5 loaders, §5.3 step driver)
PROBLEM: `runSteps` reads `pendingSteps.first`, awaits `animate(step)`, then calls `commitNextStep()`, which removes whatever is first in the queue *at that moment*. Three things change the queue during that await:

1. **Tap-to-skip (§5.3).** It is only allowed during `.animationPhase`, which means the loop is always mid-await. `skipPendingSteps()` empties the queue, and when the sleep ends `commitNextStep()` runs on an empty array. A literal `pendingSteps.removeFirst()` traps, so every skip crashes.
2. **`didReceive` load (MVC:127-131).** The loader replaces `displayTable` and `pendingSteps` mid-await. The old loop then commits the first step of the new replay without animating it, while the old step's show overlay or flying card is still on screen. In 3-4 player games this is routine: a watcher is still in a ~10s show replay when the next actor skips and sends.
3. **Collapse/expand.** §5.3 starts the loop from `.onChange` via `Task { await runSteps() }`, the same unstructured pattern as Crazy8sGameView:67-73. That task is not cancelled when compact tears down the hosting controller (`willTransition` → `presentMenuView`, MVC:155-157). Re-expanding resets and reloads (MVC:146-151) and builds a fresh view whose `@State isRunningSteps` is false, so two loops consume the same singleton queue. Steps get skipped and sounds double. With `try? await Task.sleep`, a cancelled `.task` loop also spins through every remaining step instantly, firing slap, deal and game-end sounds while the menu is showing.
FIX: Make the queue safe in the manager, not in view `@State`:
- Add `private(set) var stepGeneration: Int`, bumped in `resetToInit`, in every loader that touches `pendingSteps`, and in `skipPendingSteps`.
- Replace `commitNextStep()` with `commitStep(_ step: CribbageStep, generation: Int)`. It is a no-op unless `generation == stepGeneration && pendingSteps.first == step` (`CribbageStep` is already Equatable).
- `runSteps` captures the generation at start and exits once it changes or `Task.isCancelled`.
- Keep the running flag in the manager (`isDrivingSteps`), or store the view's Task in `@State` and cancel it in `.onDisappear`.
- In the loader, when `!pendingSteps.isEmpty && state.turnStartTable == self.table` (the new turn continues the one being animated), append the new steps instead of replacing `displayTable`/`pendingSteps`. Otherwise bump the generation and replace.
- Add a harness test: skip mid-step, load mid-step, and two concurrent drivers must each end with `displayTable == table` and no trap.

### [critic:sync-lifecycle] MAJOR — Retrying after an overwritten join sends `is1v1=true`, and nobody else can open that message (§3.5 V2 loader ("copy Golf"), §3.6 join, §3.5 resetToInit)
PROBLEM: Golf's join-overwritten path returns (Golf:404-416) before `self.is1v1 = false` (Golf:419). If that load came from a fresh process (`is1v1` defaults to true) or an expand (`resetToInit` sets `is1v1 = true`, Golf:562; the spec §3.5 does the same), the manager still says 1v1.

The user taps Join Game → `joinGame` → `onJoinCompleted` → MVC `sendJoinMessage(is1v1: groupEngine.is1v1)` (MVC:725) runs before `joinGame`'s own `loadState(... is1v1: false)`. The join message goes out with `is1v1=true`.

Every other device then skips the V2 decode (spec §3.5 dispatch `if !is1v1`), and the V1 decode fails. The transcript router tries V2 first, so the bubble still looks correct, but tapping it loads nothing. Because `resetToInit` only runs after a successful decode, `presentGameView` (MVC:151) shows whatever cribbage session the singleton last held. That can be a different chat's game, which the user can then play and send into this conversation's session (`sendGameMove` uses the current `selectedMessage.session`, MVC:500-504).

Related dead end on the same path: if a concurrent join filled the last seat, `getJoinData` returns nil (Golf:824-825). The Join button then does nothing and JoinGameView sits on "Joining…" forever (JoinGameView:64-66). In cribbage this happens when two players open a lobby with one seat left: both auto-join silently, both discard as seat n-1, and one gets overwritten.
FIX: - Set `self.is1v1 = false` as the first line of `loadV2State`, before any early return. Belt and braces: have `joinGame` call `onJoinCompleted` after its own `loadState`, or have MVC pass `is1v1: false` for joins.
- In `loadState`, when both decodes fail, call `resetToInit()` so a stale session is never rendered. Also consider having MVC skip `presentGameView` when the engine's `sessionID` doesn't match the decoded payload.
- In the overwritten path, if `!state.seats.contains(unclaimedSeat)`, delete `cribbage_joined_<session>` and fall through to the spectator path instead of `isJoiningPhase = true`.

### [critic:sync-lifecycle] MAJOR — The V1 replay condition checks the local variable the loader just cleared, so 1v1 never animates (§3.5 Legacy loader (lines 399-401), §2.3 replay helper)
PROBLEM: The legacy loader first does `turnStartTable = nil; turnDecisions = []` (the manager's private vars), then says "if `turnStartTable != nil`, `CribbageTable.replay(...)`…". Implemented as written, that condition is always false. 1v1 players never see the opponent's discard, pegging plays, go points, the show or the new deal; the table just snaps.

The spec also never names the `by:` argument. Replay has to use `state.senderSeat` (V1) or `state.lastActorSeat` (V2). For V2 invite and join messages `lastActorSeat` is nil, and "replay whenever `state.lastActorSeat != mySeat`" (line 406) is true for every seated player, so the implementer needs an explicit nil guard.
FIX: - V1: `if isPlayersTurn, let start = state.turnStartTable, let steps = CribbageTable.replay(from: start, decisions: state.turnDecisions, by: state.senderSeat, expecting: state.table), !steps.isEmpty { displayTable = start; pendingSteps = steps } else { displayTable = state.table; pendingSteps = [] }`.
- V2: `if let actor = state.lastActorSeat, actor != mySeat, let start = state.turnStartTable, ...replay(by: actor)...`.
- Add a harness test that decodes an encoded V1 turn message and asserts the replay is non-empty and equals `table`.

### [critic:sync-lifecycle] MAJOR — Collapsing mid-animation or sending with VoiceOver loses the show and the opponent's replay (§3.4 perform/mid-turn stash restore, §3.5 loaders, MVC lifecycle)
PROBLEM: Every expand runs `isExplicitChange` → `resetToInit` → reload of `selectedMessage` (MVC:146-151). Three consequences:

1. **Stash restore hides everything.** Restore re-applies decisions "silently… `displayTable = table` with no steps". Common case: the player lays the last card, is first discarder of the next hand (so no send), and collapses during the ~10s show to reply in chat. On re-expand they never see the opponent's replay, the pegging result or any show breakdown; the scores just jump.
2. **Own sent turns never replay.** V1 replays only when `isPlayersTurn`; V2 only when `lastActorSeat != mySeat`. A sender who collapses during their own show never sees it.
3. **VoiceOver users lose it every time.** `sendGameMove` collapses to compact synchronously on every send when assistive tech is on (MVC:584-590). `perform()` sends in the same call stack, before SwiftUI has processed the `pendingSteps` change. Crazy 8s defers its callback with `Task { @MainActor }` for this reason (Crazy8sManager.swift:1332-1336). So VoiceOver users never hear their own "15 for 2", go, last-card or show announcements.

Needs device verification: if `selectedMessage` still points at the opponent's message after `send`, a collapse and re-expand reloads turn N as `isPlayersTurn`. The stash was already cleared at send, so the player can play turn N again and send a second, conflicting N+1 bubble that forks the session.
FIX: - Stash `seenStepCount` with the decisions. On restore, rebuild the full queue from `replay(state.turnStartTable → state.table)` plus the stashed decisions' steps, then drop the first `seenStepCount`, so the user resumes where they left off and tap-to-skip still works.
- Persist the last outgoing payload and a `lastAnimatedTurn` per session (UserDefaults, like `crazy8s_myturns_`). On an explicit reload:
  - if the persisted payload's `turnNumber` is higher than the selected message's, load the persisted payload instead (this also blocks the redo fork);
  - replay its steps when `lastAnimatedTurn < turnNumber`.
- Defer `onTurnCompleted` with `Task { @MainActor }` as Crazy 8s does.
- Verify `selectedMessage` behaviour after `send` on device and write it down in the spec.

### [critic:sync-lifecycle] MAJOR — Unseated watchers get a loss screen and are drawn as seat 0; the win result shows before the replay reaches it (§3.4 phase/viewerSeat/win flags, §6.1 CribbageTranscriptV2)
PROBLEM: 1. **Loss screen for watchers.** `phase` checks `displayTable.phase == .gameOver` before the unseated check. Watchers therefore get `WinScreenView(playerHasWon: false)`, which says "Your opponent won!" in loss styling (WinScreenView.swift:53-58), and `revealGameEnd` plays the loss sound. Golf's watcher path never reaches game end (Golf:462-467).
2. **Watchers drawn as seat 0.** `viewerSeat = mySeat ?? 0`, so a watcher's layout labels seat 0's lane "You", titles seat 0's show "Your Hand"/"Your Crib", and flies seat 0's `.played` cards from player-card frames that don't exist (their hand is `[]`).
3. **`mySeat` defaults to 0.** It starts at `0` and `resetToInit` sets `mySeat = 0`. The lobby-open early return (Golf:435-456) exits before `mySeat` is assigned, so a non-joined viewer is "seated" as the creator.
4. **Transcript.** `CribbageTranscriptV2` uses `team(viewer) == winningTeam` with a nil `viewer`. Golf guards the nil index (GolfTranscriptV2.swift:15-23).
5. **Spoiled results.** `playerHasWon`/`opponentHasWon`/`isGameOver` read the authoritative `table`, but §5.7 drives the hand's win glow from `playerHasWon`. The receiver sees the glow while the opponent's winning card is still flying.
FIX: - Order `phase` as: `unseated` → `.idlePhase`, then `!pendingSteps.isEmpty` → `.animationPhase`, then `displayTable.phase == .gameOver` → `.gameEndPhase`. Alternatively give watchers a neutral end screen, and skip `revealGameEnd`'s sound when `mySeat == nil`.
- Default `mySeat` to nil (also in `resetToInit`) and assign `mySeat = state.seats.firstIndex(of: localParticipantID)` before any early return in `loadV2State`.
- Watcher layout: either keep all n seats in the opponents arc, or anchor on seat 0 with seat-colour labels instead of "You"/"Your".
- In the transcript, guard nil `viewerSeat`: show the game-over icon without a win, and no hand.
- Add display-level `displayPlayerHasWon`/`displayIsGameOver` derived from `displayTable` for views. Keep the authoritative ones for MVC captions only.

### [critic:sync-lifecycle] MINOR — Hard dependencies on the shuffle and payload format will break in-flight games when a future update changes either (§2.2 derived deck/starter, §2.1/§3.1 Codable payload)
PROBLEM: 1. **The cut depends on recomputing the shuffle.** The starter is re-derived by recomputing `shuffledDeck(seed:hand:)` on the device of the last discarder. Hands were dealt on another device, possibly running another app version. If a future update touches `Suit.allCases`/`Rank.allCases` order or the RNG, both versions share in-flight games during a staged rollout. The cutter then turns up a card that is already in someone's hand. The Suit order has changed before (CardDef.swift:38-39 comment).
2. **The payload has no version and doesn't tolerate new decision types.** `turnDecisions` is non-optional and `CribbageDecision` uses synthesized enum Codable. Any new decision case, or a new non-optional table field, makes older clients fail to decode the whole state: the game can't be opened, and it feeds the stale-session problem above. Replay `==` failures across versions are handled (snap), but decode failures are not.
FIX: - Store the cut card in the table at deal time (e.g. `var stockTop: Card?`, the would-be starter; ~3 bytes). Cutting then reads it instead of recomputing, and the conservation test checks it.
- Add `let schemaVersion: Int` to both states.
- Give `CribbageGameState`/`CribbageV2GameState` a custom `init(from:)` that decodes `turnDecisions` with `(try? ...) ?? []`, so unknown decisions just disable the animation.
- Rule: any future field on `CribbageTable` must be Optional with a default.
- A receiver whose `schemaVersion` is lower than the payload's should show "Update to keep playing" rather than applying old rules.

### [critic:sync-lifecycle] MINOR — Payload size is fine, but the size check measures the wrong thing and skips group payloads (§9 Verification (payload size))
PROBLEM: I built the exact §2.2/§3.1/§3.2 structs with synthesized Codable against the real CardDef.swift, filled with a deliberate over-estimate (2-digit card ids, full hands, kept hands, played cards, 8 count cards, 8 decisions, 3-digit scores, a 19-character back name, max seed). Measured with MVC's `URLComponents` (is1v1, gameType, gameState):

| Payload | JSON | Base64 | Full URL |
|---|---|---|---|
| V1, 2 players | 1,180 B | 1,576 | 1,620 |
| V2, 3 players | — | 1,948 | 1,989 |
| V2, 4 players | 1,608 B | 2,144 | 2,185 |

- `Card` encodes as one Int, so it isn't what drives the size. What does: the repeated long table keys (~420-520 B per table, times two) and the enum wrapper (`{"play":{"_0":40}}`, about 12 B of overhead per decision). `UInt64` is fine.
- Apple's hard limit applies to the whole `MSMessage` URL: 5,000 characters, error `MSMessageErrorCode.urlExceedsMaxSize`.
- So staying under 3,000 is realistic, but §9 only checks V1 base64 and would miss V2 growth.
FIX: - Change the §9 check to build the real URL (`components.url!.absoluteString.count`) for V1 and for a 4-seat V2 with two tables, a 19-character back name ×4 and 8 decisions. Assert it stays under about 4,000, leaving headroom below Apple's 5,000.
- No compaction is needed now. If the payload ever grows, shorten the `CodingKeys` first.

### [critic:sync-lifecycle] MINOR — V1 doesn't send the receiver's card back, so a sender re-opening their own message sees opponent cards as red (§3.1 V1 payload, §3.5 legacy loader, §5.2 deck/crib backs)
PROBLEM: `opponentCardBack` is only set when `isPlayersTurn`, and `resetToInit` sets it back to "cardBackRed". Every expand is an explicit reset, so a sender who opens their own last bubble renders the opponent's fan, the deck (dealer's back) and the crib (dealer's back) as red instead of the opponent's theme.

In cribbage those opponent-owned stacks are on screen all the time, including at game over, and the sender can lose on their own decision (heels, show order). Gin added `receiverCardBack` for exactly this (GinGameManager.swift:41, 946).
FIX: Add `let receiverCardBack: String?` to `CribbageGameState`, set to `opponentCardBack` when sending. In the loader, when `!isPlayersTurn`, apply it if non-nil (never overwrite a known back with nil).

### [critic:ui-ux-consistency] CRITICAL — Step driver commits by queue position, so skip, reloads and view rebuilds commit the wrong step or crash (§5.3 Step driver; §3.4 commitNextStep / skipPendingSteps; §3.5 loaders)
PROBLEM: The loop `while let step = pendingSteps.first { await animate(step); commitNextStep() }` pairs each animation with 'whatever is first when I wake up', not with the step that was animated.

1. **Crash on skip.** Tap-to-skip sets `pendingSteps = []` while `animate` is awaiting. The loop then calls `commitNextStep()` on an empty queue, and a literal `removeFirst()` traps.
2. **User's play committed with no animation.** If that call is guarded, the phase is no longer `.animationPhase` after the skip, so the user can tap a card at once. `perform` appends steps, and `onChange(of: count)` fires, but `isRunningSteps` is still true, so the new Task returns. The stale loop then wakes (up to 2.6s later, from the show dwell) and commits the user's own `.played` step without animating it. The card stays hidden until then, and the hidden-card state is never cleared.
3. **Missed enqueue on reload.** `loadState` replaces `pendingSteps` (e.g. the next seat's message arrives while a group replay is still running). If the new count is equal or lower, `onChange(of: pendingSteps.count)` doesn't fire. The running loop then commits the new turn's first step at the end of the old animation.
4. **Fast-forward on cancel.** `.task` is cancelled when the view disappears: a collapse to compact, or a `.id(sessionID)` rebuild. With the codebase's `try? await Task.sleep` idiom, every remaining sleep returns immediately, so the loop fast-forwards through the queue. It fires commit side effects (slap/deal sounds, `revealGameEnd`'s win/loss sound and `WinTracker`) while the UI is being torn down.
5. **Two loops after a rebuild.** The loop spawned from `onChange` is an unstructured Task that is never cancelled, and the re-entry guard is per-view `@State`. After an `.id` rebuild, two loops can drain the same manager queue.
FIX: Make the manager own the queue's identity:
1. Wrap each step as `PendingStep { id: Int; step: CribbageStep }`. Keep the engine's `CribbageStep` id-free so the determinism and `==` tests still hold.
2. Publish a `stepsGeneration` counter, bumped on every append, replace and skip. Views observe it instead of `.count`.
3. Change `commitNextStep()` to `commitStep(id:)`, which does nothing unless `pendingSteps.first?.id == id`.
4. Hold a single loop Task in `@State var stepTask`. Cancel it in `onDisappear` and on skip, and restart it when the generation changes.
5. Use `try await Task.sleep`. On `CancellationError`, break without committing. Skip applies the final table silently, with no per-step sound or haptic.
6. In one transaction, skip must also resume the show-dwell continuation and clear `flyingCards`, `hiddenCardIDs`, `hiddenOpponentCardCount` and the callouts.

### [critic:ui-ux-consistency] MAJOR — Animate-then-commit makes the count, pegs, sounds and new hands lag behind what's on screen (§5.3 per-event table; §3.4 commitNextStep / confirmCribDiscard; §5.6 Show overlay)
PROBLEM: Views render `displayTable`, and it only advances in `commitNextStep`, after an event's full duration.
- **Scoring play:** the card lands at about 0.5s. The '15 for 2' callout (+1.0s) then runs while the count badge still shows the old count. The pegs don't move, and the slap sound and haptic (which fire in `commitNextStep`) don't play, until about 1.55s, a full second after the card landed.
- **`.heels` / `.goPoint`:** the callout finishes before the peg moves.
- **Show steps:** the pegs move only when the panel is dismissed. The panel (about 280pt tall: title, 70pt cards, up to 5 breakdown lines, total) is centred on the table area and covers the gauge directly above it, so the score it explains is never seen landing.
- **Can't be animated before commit:** `.countReset` ('the count badge resets') and `.newDeal` ('new hands appear with a staggered transition… and the deal sound') describe state that only exists after the commit. The deal sound fires after the 0.7s wait, and the stagger then overlaps the next step. For example, a following `.discarded` step would measure frames of fans that are still mid-insertion.
- **Crib discard:** `confirmCribDiscard()` clears `selectedForCrib` in the same tick as `perform`. The two raised cards spring back into the fan before the step Task starts and hides them, so they visibly drop and then fly.
FIX: Split each event into three parts: animate in, commit, dwell.
- **`.played` / `.discarded` / `.starterCut`:** commit when the card lands (sound, count and pegs), then run the callout as a post-commit dwell.
- **`.heels` / `.goPoint` / show steps:** commit when the callout or panel appears, so the pegs move while it is on screen.
- **`.newDeal`:** commit first, then play the stagger.
- **Show panel:** anchor it over the hand and lower table, which are empty during the show, so the gauge stays visible.
- **Crib selection:** keep `selectedForCrib` until the local `.discarded` step commits, and set the hidden flags for the flying cards' sources synchronously in the tap handler.

### [critic:ui-ux-consistency] MAJOR — The fixed-size stack overflows small iPhones, group arc fans overlap the gauge, and 150pt table cards can't fit across (§5.2 Layout; §5.7 hand geometry; §5.1 Opponents (group arc); §5.2.3 Table center)
PROBLEM: **1. Vertical budget.** Gin's minimum stack is about 563pt: 25+150 opponent, 150 deck, collapsible utility Spacer, 150+40 hand, 4 VStack gaps. The spec keeps all of that and adds:
- a gauge (about 56pt for 2 lanes, about 78pt for 3);
- a hint line that can't collapse like Gin's Spacer overlay;
- a count badge;
- a 22pt raise for selected cards.

That comes to roughly 700-720pt in 1v1 and about 750pt in group games. The expanded safe area is at most 647pt below the status bar on an iPhone SE (3rd gen) and at most 728pt on a 13 mini, before the Messages header is subtracted. A VStack whose fixed children exceed the proposed height overflows symmetrically, so the opponent fan slides under the header and the bottom of the hand is clipped.

The existing games are no evidence it fits: Golf's 1v1 stack is already about 786pt.

**2. Group arc overlaps the gauge.** `GinOpponentsArcView` uses a fixed `frameHeight`, and `RotatedHandLayout` reports the un-rotated size. With the 5-card group deal, the tilted side fans hang out of the frame:
- 2 opponents at ±60°: 57.5pt below a 161pt frame.
- 3 opponents at ±90°: 56.7pt below a 193pt frame.

In Gin that overflow lands in a Spacer. In Cribbage it lands on the gauge directly below, and the opponents section (zIndex 2) draws over the lanes.

**3. Table centre width.** Deck, starter, pile and crib at Gin's 105pt-wide cards need 420pt with no overlap, against about 359pt available. Even with the starter tucked under the deck there is no room for a pile. Showing 8 pile cards at about 35% visible needs table cards of about 80pt height. The spec never sizes them.

The 150pt hand is the largest single item and is not needed for a 4-6 card hand.
FIX: Write an explicit height budget into §5.2 and verify it with screenshots on the SE 3rd gen and 13 mini simulators, in both 1v1 and 4-player. Suggested sizes:
- **1v1 opponent fan:** scale about 0.55 (about 82pt). A face-down fan only needs to convey its card count.
- **Gauge:** at most 44pt for 2 lanes, 60pt for 3.
- **Table centre:** about 80-90pt cards; starter peeking from under the deck (as Golf's discard slot); pile at about 35% overlap; crib stack at the same size.
- **Hand:** 130pt (Golf's size), with the 22pt raise reserved inside the hand's frame rather than overflowing via `.offset`.
- **Hint:** inside the utility row, `lineLimit(1)` plus `minimumScaleFactor`.
- **Scaling:** drive one `tableScale` (clamped 0.75…1) from a GeometryReader on the available height, the way Crazy 8s already shrinks its hands.
- **Group arc:** size `frameHeight` to include the rotated fans' extents, or cut `maxAngle` for Cribbage.

### [critic:ui-ux-consistency] MAJOR — Flying-card geometry: global frames vs local positioning, and start points that ignore the fan offset, raise, rotation and scale (§5.3 Frame registry and flying overlay; §5.1 player hand (22pt raise))
PROBLEM: - **Wrong coordinate space.** Frames are captured in `.global`, and a `FlyingCard` is 'positioned at the from center' in a top ZStack layer. That layer respects the safe area, so `.position(from.mid)` puts every card too low by the layer's global origin: the top inset/header on iPhone, plus the sheet inset on iPad.
- **Start point misses the fan offset and the raise.** In the Gin hand, the GeometryReader wraps the CardView and the rotation/offset are applied *inside* it, so the captured frame omits the arc offset (hence the `arcOffset` subtraction in `voiceDiscard`). A 'raised 22pt' offset would be omitted the same way. Every crib discard, which is always a raised card, would start 22pt plus up to 12.5pt below where the card is drawn.
- **No start rotation or scale.** `FlyingCard` has neither, so cards snap from their ±10° fan angle to 0°. A card from a 0.58-scaled group fan pops to full size at takeoff.
- **Opponent launch point.** Opponent cards launch from 'the opponent hand center' while the hand hides its *last* card, so the flight starts from the middle while the end card vanishes.
- **Ambiguous key.** `.playerCard(Int)` doesn't say index or `card.id`. Sorting has no phase guard, so index keys retarget mid-flight.
FIX: - Put `.coordinateSpace(.named("cribTable"))` on the game's root ZStack, and capture every frame (and position the overlay) in that space instead of `.global`.
- Add `fromRotation` and `fromScale` to `FlyingCard`.
- Have the hand report each card's *visual* centre (layout frame + fan x/y offset + raise) and its fan angle.
- Capture per-slot frames for opponent fans, as `GinOpponentHandView.slotFrames` does, and launch from the slot being hidden.
- Key the player's frames by `card.id`.
- Set the source-hidden flag in the same transaction that inserts the flying card.

### [critic:ui-ux-consistency] MAJOR — One tap on a show panel can skip every remaining show and the crib (§5.3 Tap to skip; §5.6 Show overlay tap-to-advance)
PROBLEM: During `.animationPhase`, a tap on the table calls `skipPendingSteps()`. The show panel sits in the middle of that same table area, and a tap on it is supposed to advance one panel. The spec gives no precedence between the two.

If the skip gesture sees the tap:
- In 2-player, tapping the pone's panel to move on discards the dealer-hand and crib panels. The pegs jump and the next deal appears.
- In 4-player, 4 of the 5 panels are lost.

The show is the densest scoring moment of every hand, so this is the likeliest place for an accidental skip.
FIX: - While a show panel is presented, it consumes taps (`.contentShape` plus its own gesture, advance only) and the table's skip gesture is disabled.
- Make skip-all an explicit small 'Skip' capsule during `.animationPhase`, with an accessibility label and action, instead of a bare tap on the felt.
- Write the precedence into §5.3.

### [critic:ui-ux-consistency] MAJOR — Tap-to-play sends immediately on a tightly overlapped fan, and the mandatory Crib button is icon-only (§5.1 Player hand; §5.2.4 Crib confirm button; §5.7 Interaction rules)
PROBLEM: - **Mis-taps are sent.** In the play phase, a single tap calls `perform(.play)`, which sends the message as soon as the next actor is another seat. With 105pt cards at -60 spacing, each card shows about a 45pt strip, rotated 4° per step, so the rectangular hit areas overlap their neighbours. A tap meant for the 5 that lands on the adjacent 10 is played and sent, and can't be undone.
- **Inconsistent with the other card games.** Gin and Crazy 8s play by a deliberate drag to the pile. The spec removes dragging entirely, so players who try to drag get no response at all.
- **Crib confirm is hard to find.** It is required every hand, but without Button Shapes it shows only a `tray.and.arrow.down.fill` icon in the house style (50% white for utility buttons). Neither the enabled vs disabled look nor where to tap is obvious to a first-time player.
FIX: - **Two-step play:** the first tap raises the card (reuse the 22pt raise) and glows the pile; a second tap on that card, or a tap on the pile, plays it. Tapping another card moves the raise.
- **Drag:** also accept a drag onto the pile, matching Gin and Crazy 8s.
- **Confirm button:** always show its text label ('Crib'), at full opacity once `canConfirmCribDiscard` is true.
- **Second target:** make the crib stack tappable to confirm as well.
- **Voice Control / VoiceOver:** `accessibilityAction` can stay single-step, since it is already deliberate.

### [critic:ui-ux-consistency] MAJOR — VoiceOver users can't follow the pegging, and never hear the results of their own turns (§5.3 Callouts / VoiceOver; §5.1 per-card accessibility; §5.6 dwell; §3.4 send-before-animate)
PROBLEM: 1. **Only scoring events are announced.** Announcements exist only for callouts, i.e. scoring plays, go and heels. A non-scoring opponent play, the running count, the starter, discards, the new deal and show totals are never spoken, and the spec gives the pile, count badge, starter, crib and opponent card counts no accessibility labels.
2. **Hand cards lack state.** 'As in Gin' has no selected state and no disabled state, so VoiceOver can't tell which cards are selected for the crib or which are unplayable (the dimming is visual only).
3. **Announcements cut each other off.** Default-priority announcements posted about 0.55-1.0s apart interrupt one another.
4. **Panels auto-advance.** Show panels advance after 2.6s, and skip/advance are raw taps with no accessibility action.
5. **The extension collapses on send.** For VoiceOver, Switch Control and similar users, MVC calls `requestPresentationStyle(.compact)` right after `conversation.send`. Because the spec sends *before* animating, their own step queue (score callouts, go points, and the whole show when they lay the last card) is destroyed unannounced.
FIX: - **Announce every replayed event** in one sentence, e.g. 'Opponent played Seven of Hearts. Count 22. Fifteen for 2.' Use an AttributedString with `accessibilitySpeechAnnouncementPriority = .low` so announcements queue, or post a single per-turn summary.
- **Label the table:** pile ('Count 22. Last card: …'), starter, crib ('Your crib, 4 cards') and each opponent ('Opponent, 3 cards').
- **Card state:** add `.accessibilityAddTraits(.isSelected)` for crib picks (as MainMenuView's hand-size `cardOption` does), and an `accessibilityValue` of 'Can't play, count would pass 31' on dimmed cards.
- **Show panels under VoiceOver:** wait for an explicit 'Next' button, and move focus to the panel.
- **Before sending:** compose and post a summary of the local steps in `perform`, because MVC will collapse the view.

### [critic:ui-ux-consistency] MAJOR — Group seats are identified by colour alone, labels repeat or are ambiguous, and spectators are labelled 'You' (§5.4 lanes; §5.6 show titles; §5.2 crib labels; §3.4 viewerSeat)
PROBLEM: - **Colour-only lanes.** In 3-player, both opponent lanes have empty labels.
- **Duplicate and ambiguous titles.** In 4-player, both opponents' show panels read 'Opponent's Hand'. Other group seats get 'Player's Hand' or 'Crib' plus a coloured dot.
- **Unusable for colour-blind and VoiceOver users.** A tritan or low-vision user can't match a lane or panel to the left vs right fan. VoiceOver would read 'Score. You: 45. Opponent: 38. Opponent: 50.' The codebase has only a commented-out `accessibilityDifferentiateWithoutColor`.
- **Colours contradict card backs.** The fixed red/blue/green lanes can contradict each seat's own card back, the most visible per-seat colour on screen (e.g. a player on a blue-backed theme gets the red lane).
- **Watchers labelled as players.** `viewerSeat = mySeat ?? 0` makes an unseated group member see 'You', 'Your Crib' and 'Your Hand' for seat 0. WinScreenView also tells them 'Your opponent won!'.
FIX: - **Position names:** name seats by where they sit in the arc — 'Left', 'Across'/'Partner', 'Right' — in the lane labels, show titles, crib labels and accessibility labels (e.g. 'Left Opponent's Hand'). Use these as full literal localized keys.
- **Non-colour marker:** give each seat a distinct glyph (circle, square, triangle) on its peg, lane and fan marker.
- **Colours:** choose lane colours that stay distinct in grayscale against the felt, or derive them from each seat's theme colour with a collision fallback.
- **Spectators:** when `mySeat == nil`, use seat-neutral labels ('Player 1…') and skip the loss copy.

### [critic:ui-ux-consistency] MAJOR — 121 dots in a ~250pt track can't be read, and front and back pegs overlap (§5.4 121 scoreboard gauge)
PROBLEM: - **Too little track per point.** A full-width strip minus 16pt is 343pt on a 375pt phone. A leading 'label + score' column of about 70-110pt (wider in de/fr/ru, wider still with Dynamic Type) leaves 233-273pt for 120 intervals: about 1.9-2.3pt per point (about 6px at 3x). 'Tiny dots grouped in fives' at that pitch read as a grey line, and the 61/91 skunk markers are indistinguishable.
- **Back peg hidden.** Pegging gains are usually 1-2 points, so any peg of 6pt or more fully covers the half-opacity back peg. The back peg, the whole point of two pegs, is invisible exactly when it matters.
- **Dynamic Type doesn't fit.** A text label plus a monospaced score in an 18-22pt lane overflows at accessibility text sizes, and the spec gives no scaling rule.
FIX: - **Track shape:** draw it like a real board. Two segments (0-60, 61-121) or three rows of 40 give a hole pitch of at least 6-8pt on a 343pt strip. Use tick marks every 5 instead of 121 dots.
- **Labels:** move each label and score into a pill above or beside the lanes so they don't eat the track. Use `.monospacedDigit()`, `lineLimit(1)`, `minimumScaleFactor(0.7)`, and a lane height from `@ScaledMetric` with a cap.
- **Back peg:** draw it as a small outlined marker below the lane, or show the gain as a translucent bar from back peg to front peg.
- **Score changes:** flash '+N' next to the score when it changes.

### [critic:ui-ux-consistency] MAJOR — Discard hint tells a player their partner's crib is 'their crib', and a count-interpolated key would pluralize wrongly (§5.2.4 discard hint; §8 Localization)
PROBLEM: - **Wrong owner in partnerships.** The hint only has 'your crib' and 'their crib'. In a 4-player game where the partner deals, the crib belongs to the player's own team, but the hint says 'their crib'. That inverts discard strategy: the player throws away their worst cards thinking they are feeding the opponents. The crib label in §5.2 already distinguishes 'Partner's Crib'; the hint doesn't.
- **Plural forms.** If the hint is built as `"Choose \(n) cards for…"`, English gets '1 cards', and ru/pl need plural variations. §8's pipeline writes plain `stringUnit` entries marked translated and never mentions plural variations. The catalog has only 3 variation keys today.
FIX: Since the count is fixed per mode, use literal, non-interpolated keys, each with a comment:
- 'Choose 2 cards for your crib'
- 'Choose 2 cards for your opponent's crib'
- 'Choose 1 card for your crib'
- 'Choose 1 card for your partner's crib'
- 'Choose 1 card for the dealer's crib' (group opponent)

Pick the key by `team(ofSeat: dealer) == myTeam`, not by `dealer == mySeat`.

### [critic:ui-ux-consistency] MAJOR — Win and loss glows read the authoritative table and give away the result before the replay (§5.7 win glow; §3.4 playerHasWon / opponentHasWon)
PROBLEM: `playerHasWon` and `opponentHasWon` are computed from `table`, which is already the final state at load. Gin's glow idiom (`onAppear` / `onChange(of: playerHasWon)`) therefore lights up as soon as the message opens.
- **Opponent pegs out:** their fan still holds cards, so a copied Gin opponent loss glow (`lossRed`, driven by `opponentHasWon`) turns red before the replay shows the winning card.
- **Heels win for the receiving dealer:** their 4-card hand glows yellow before the cut animates.

The existing code warns about exactly this: Gin's opponent reveal is gated on `phase == .gameEndPhase` because gating on the win flags reveals the result before the closing turn animates.
FIX: - Add display-derived flags: `displayPlayerHasWon = phase == .gameEndPhase && displayTable.winningTeam == myTeam && mySeat != nil`, and the same for opponents.
- Drive every glow and win cue from those flags.
- Keep the authoritative flags only for MVC's send-time captions.
- Document in §5 that views must never read `table`, `playerHand` or `isGameOver`.

### [critic:ui-ux-consistency] MINOR — The sort choice resets every time a message is opened, which in pegging is almost every card (§3.4 sortMode; §3.5 resetToInit; §5.2.4 sort button)
PROBLEM: `sortMode` lives in the manager and `resetToInit()` sets it to 0. MVC reloads with `isExplicitChange: true` on every expand, which calls `resetToInit`. So a player who picks 'Rank' has the hand back in dealt order on the next opened message.

In Gin and Crazy 8s, a sort effectively persists because the sorted `playerHand` order travels in the payload. Cribbage's engine keeps dealt order and sorts only for display, so nothing survives.
FIX: - Store the sort as a preference (`@AppStorage("cribbageSortMode")` or UserDefaults) and don't reset it in `resetToInit`.
- Add an `accessibilityValue` naming the current mode, which the Gin sort button lacks.

### [critic:ui-ux-consistency] MINOR — The waiting pill covers the pegging pile and count (§5.2 Overlays (WaitingOverlayView))
PROBLEM: `WaitingOverlayView` centres its pill (offset y -10) over the whole game view. In the spec's layout, the vertical middle is the table centre: the pegging pile and count badge. During pegging the overlay fades in and out after nearly every card, and while it is up it hides the last cards played and the count, the information a player wants to keep in view while waiting.
FIX: - Add an optional alignment or vertical-offset parameter to `WaitingOverlayView`, defaulting to today's behaviour so other games don't change.
- In Cribbage, anchor the pill over the hand or utility row, or skip the dim while `displayTable.phase == .pegging` and show the waiting text in the utility row instead.

### [critic:ui-ux-consistency] MINOR — ~70-90 messages per game all get the same summary, and waiting players can't pre-select crib cards (§3.1 discardPile / §4 captions; §2.2 discardOrder)
PROBLEM: - **Identical summaries.** A 2-player hand is about 8-9 messages: a discard, a discard plus lead, then up to 7 plays. With about 8-10 hands, that is roughly 70-90 bubbles and notifications per game. Because `discardPile` is always `[]`, MVC's `summaryText` falls back to 'Your turn in Cribbage!' for every one, so the collapsed session history and the notifications carry no information. Other games summarize the move ('Discarded X of Y').
- **Extra waits in group games.** Discards happen one seat at a time, which adds n−1 messages per hand. `toggleCribSelection` requires `.discardPhase`, so waiting players can't prepare their pick, and every seat's discard turn costs a full think time.
FIX: - Add an optional `summaryText` requirement to `GameEngine`, with a default `nil` in a protocol extension so other games keep today's behaviour. Cribbage returns e.g. 'Played Seven of Hearts (22)', 'Discarded to the crib' or 'Scored 12 in the show', each a literal localized key.
- Let seated players toggle a crib pre-selection while idle in `.discarding`, saved in the mid-turn stash, so their discard turn becomes a single confirm tap.

### [critic:ui-ux-consistency] MINOR — Localization loose ends: duplicate callout keys, missing jargon comments, win-screen line wrapping, Russian chant centring (§5.3 / §5.5 callout strings; §5.7 win message; §7.2 RulesView; §6.2 ru chant)
PROBLEM: - **Duplicate callout keys.** §5.3 and §5.5 spell the same callouts differently ('His heels! +2' vs 'His heels for 2', 'Go +1' vs 'Go for 1', 'Last card +1' vs 'Last card for 1'). That creates duplicate keys and inconsistent translations.
- **Jargon without context.** Heels, nobs, go, 'The Show', 'Skunk!' and 'Double skunk!' are cribbage terms with no literal equivalent in many of the 21 languages. RulesView page keys are `LocalizedStringKey` tuples that get extracted without comments, so 'The Play' and 'The Show' reach translators with no context.
- **Win message loses a score.** `"%lld to %lld"` never shows a 3-player loser their own score; Golf shows 'You: %lld\nBest: %lld'.
- **Skunk line wraps.** Appending the skunk text as a second line of WinScreenView's 36pt black `winMessage` wraps in longer languages (e.g. 'Doppelter Skunk!' is wider than the ~295pt text width).
- **Russian chant.** `["КРИБ", "БЕДЖ"]` in a 5-wide fan sits left-aligned, against the header's leading-space centring rule.
FIX: - Use the §5.5 forms everywhere.
- Give every cribbage term a translator comment explaining its meaning, and add manual comments for the RulesView keys in the catalog.
- Build the win message with the viewer's score first, reusing 'You: %lld\nBest: %lld' or a positional variant.
- Render the skunk label as a separate smaller line: add an optional `detail: String?` parameter to WinScreenView, defaulting to nil.
- Use `[" КРИБ", " БЕДЖ"]` for ru.

### [critic:ui-ux-consistency] MINOR — Transcript hand's back letters are unspecified for 4-6 cards and non-Latin locales (§6.1 CribbageTranscriptPlayerHand)
PROBLEM: Copying `Crazy8sTranscriptPlayerHand` brings its 5-second flip to back letters. Those come from `variant.titleLetters`, which is hard-coded per language, and the spec gives Cribbage no letters. 'CRIBBAGE' has 8 letters, but a transcript hand holds 4-6 cards, so a naive port shows 'CRIB' or 'CRIBBA'. ja, ko, ru and zh need their own glyphs. Separately, flipping a pegging hand to letter backs hides which cards are dimmed as already played.
FIX: - Specify a `cribbageTranscriptLetters(count:)` table: 4 cards → C R I B; 5 → C R I B !; 6 → blank + CRIB + blank. Take the non-Latin glyphs from the §6.2 chant words.
- Either disable the flip while `phase == .pegging`, or apply the same dimming to the back faces.
