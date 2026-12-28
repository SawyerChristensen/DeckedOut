# Host and shared utilities: robustness review

Repo: `/Users/sawyerchristensen/Documents/DeckedOut`, branch `auto-dev`, extension sources in `DeckedOut MessagesExtension/`.

Scope read in full: `MessagesViewController.swift`, `Utility/*.swift`, `Views/JoinGameView.swift`, `Views/WinScreenView.swift`, `Views/Transcript/*.swift`, `Audio/*.swift`. Managers, transcripts and `Views/MainMenuView.swift` were read only where they meet the host.

## How to read this

- Read-only review. Nothing in the repo was edited, built or run on a simulator or device. Every finding is a code trace; where a finding also depends on how Messages behaves, that is stated and listed under "Needs a device check".
- `MessagesViewController.swift` changed on disk while this review ran (another session added `#if DEBUG && targetEnvironment(simulator)` TableSim hooks and moved the protocols to `Utility/GameProtocols.swift`). **Line numbers below are for the working tree as it stands now (1501 lines).** The debug hooks do not change any release path described here.
- "Released games" = Gin Rummy, Crazy 8s, Golf. "New games" = Cribbage, Spades, Hearts, Euchre, Idiot, Scopa, Whot, Yaniv (reviewed elsewhere; they appear here only where they touch the host).

## Checks that were run

| Check | Result |
|---|---|
| URL length of the three released games' V2 payloads, built exactly as the host builds them (`/private/tmp/claude-501/s/612126696182/scratchpad/work/host/urlsize.swift`) | Under 5,000 characters up to 30 participants; Golf (5,101) and Crazy 8s (5,052) exceed it at 32. Table in finding 15. |
| Base64 through `URLComponents` round trip | Exact (`=` becomes `%3D`, `+` and `/` survive). |
| Build settings | `SWIFT_VERSION = 5.0`, no strict concurrency, iOS 17.0, version 3.9.0. Off-main calls into the host therefore do not trap at runtime. |
| Shipped branch (`main`, 3.6.4) vs `auto-dev` | `main` already has V2 payloads, the `is1v1` flag and the same `.unknown` handling, so "older client" behaviour below is the same code. |
| Apple documentation (developer.apple.com, fetched during the review) | `MSMessage.url` limit is 5,000 characters. `send` "fails with" `sendWhileNotVisible` / `sendWithoutRecentInteraction`, its completion handler runs "on a background queue", and a later `send`/`insert` replaces what is in the input field. `selectedMessage` "is not updated when you receive new messages". `localParticipantIdentifier` is "scoped to this device" and changes on reinstall. `didStartSending` is documented only for `insert` + the user tapping Send. |
| Inventories (grep) | All 11 managers conform to `GameEngine` and `GroupChatCapable`. No `didStartSending`/`didCancelSending` override. 30 strong `self` captures in transcript tap closures. No `deinit` in the host. Transcript views never touch a game manager singleton (only `WinTracker` and the dead `GameCenterManager`). All payloads have top-level `sessionID` and `turnNumber` with no renamed coding keys. |

## Verdict

The host works on the happy path and its fit/scale code is careful. Its weak points are all on the edges of the send path and the single `activeGameEngine` slot:

1. A move is committed locally before Messages has accepted it, and nothing reacts when it is not accepted. For the three released games this degrades to "reopen the bubble and play again". For the eight new games it is a permanent deadlock, because they also remember the unsent move as the newest state (finding 1). This is the one item I would not ship the new games without fixing.
2. `sendGameMove` force-unwraps `selectedMessage`, and there is a reachable way to be at a table with no selected message (finding 2).
3. Two group-chat bugs exist in the released games today: a re-join after a simultaneous join goes out flagged as a 1v1 message that nobody can load (finding 4), and a lobby needs every member of the chat to join (finding 9).
4. About 700 of the host's lines are per-game switches. A descriptor registry removes them and, done in the order given below, also fixes findings 5 and 6.

## Findings

Severity is for a shipped build. Confidence is in the trace, with the device-dependent part called out.

### 1. BLOCKER (new games): an unsent move becomes the "newest" state and the game can never continue

- Where: `MessagesViewController.swift:1210-1218` (send, error only printed), `:1291` (join, no completion handler); `Games/Spades/Logic/SpadesGameManager.swift:281-282` (stash removed and `lastSent` written before the send), `:365-370` (`newestSent` prefers it). Same `lastSent` write in Cribbage 359, Euchre 332, Hearts 302, Idiot 342, Scopa 333, Whot 318, Yaniv 331. No manager ever removes the key, and there is no resend path anywhere (`grep resend|retrySend|sendAgain` finds nothing).
- Trace: the manager bumps `turnNumber`, deletes the mid-turn stash, writes the outgoing payload to `<game>_lastSent_<session>`, then calls `onTurnCompleted`. The host calls `conversation.send`. If that fails, or only stages the message and the user never taps Send, the other players never get the move. When the player reopens the real latest bubble (turn N), `newestSent` replaces it with the ledger copy (turn N+1), so the table shows "waiting" for a move nobody else has. Nothing can send it again.
- When it happens: Voice Control (already in `TO DO.md` as "Voice Control can't send discards"; it cannot be detected, so the host does not even collapse to show the Send button); any of the five detected assistive technologies if the staged message is deleted or replaced (a second `send`/`insert` replaces the input field's contents); `sendWithoutRecentInteraction` when the send follows a long animation; `sendWhileNotVisible` when the player leaves during the deferred send (`Task { @MainActor ... onTurnCompleted }`).
- Released games in the same situation: no ledger, so reopening the bubble replays the turn. Annoying, not fatal.
- Fix: make the host the owner of "was it sent". (a) In the completion handler hop to main and report the result to the engine. (b) Engines write `lastSent` and clear the stash only on success (a new `GameEngine.didFinishSend(ok:)`, replacing `clearMidTurnState`). (c) On failure, re-stage with `conversation.insert`, collapse to compact and show "Tap Send to play your move"; if that fails too, roll the engine back to the turn-start state. (d) Override `didStartSending` / `didCancelSending` to confirm or roll back staged moves. (e) While an unconfirmed outgoing move exists for the open session, show a "Send again" control at the table.
- Risk of the fix: local-only, no wire change, older clients unaffected. The ledger exists only in unreleased games, so no shipped in-flight game depends on it. Writing the ledger later reopens a brief window in which a stale bubble could be replayed; finding 11's host-level "newest known payload" closes that for all games.
- Confidence: high for the trace; how often a send is dropped for touch users was not measured.

### 2. MAJOR: `sendGameMove` crashes when a table is on screen with no selected message

- Where: `MessagesViewController.swift:1047` (`activeConversation!`), `:1058` (`conversation.selectedMessage!`), `:1060` (`selectedMessage.session!`); reached from `:136-140` (`didReceive`) and `:149-163` (`willTransition`).
- Trace: open the drawer on the menu (no bubble tapped, so `selectedMessage` is nil by API contract). A game message arrives: `didReceive` calls `loadGameStateToMemory`, which sets `activeGameEngine`. Drag the drawer up: `willTransition(.expanded)` sees `isGameLoaded`, skips the reload because `selectedMessage` is nil (`:160`), and still calls `presentGameView()` (`:163`). The player is at a table instead of the expanded menu; it is their turn; the first move reaches `:1058` and traps.
- Second route: a deferred send (`Task { @MainActor }` in every new manager and Crazy 8s; Crazy 8s' multi-second stacking cascade) firing after the extension has resigned can find `activeConversation` nil at `:1047`.
- Same state, quieter failure: `onJoinCompleted` (`:1416-1419`) returns silently when there is no selected message, after the manager has already written its join record and applied the join locally.
- Fix: replace the three unwraps with a guard that reports failure to the engine (see finding 1). Take the session from the message the engine was loaded from: store `loadedMessageSession` when `loadGameState` runs (from `didSelect`, `didReceive` or the explicit reload) instead of reading `selectedMessage` at send time. In `willTransition(.expanded)`, show the menu when there is no selected message and no stored session.
- Risk of the fix: none for older clients or in-flight games (local only). Using the received message's session is the same `MSSession` the opponent used, so bubbles still replace each other.
- Confidence: medium (deterministic in code; the "arrives while the menu is open, then drag up" sequence was not run on a device).

### 3. MAJOR: a failed send is silent, and state has already advanced

- Where: `MessagesViewController.swift:1210-1218`, `:1291`, `:1028-1032`; `Games/Gin/Logic/GinGameManager.swift:285, 316` and `Games/Crazy 8s/Logic/Crazy8sManager.swift:714` (wins counted before the send).
- Trace: the error branch prints. By then the manager has incremented `turnNumber`, moved to the idle or game-end phase, and Gin / Crazy 8s have called the non-idempotent `incrementWins`. A non-explicit reload is rejected by the load guard (the bubble is an older turn), so the player sees "waiting" until they collapse and reopen. `sendJoinMessage` passes no completion handler. The completion handler runs on a background queue (Apple docs) and reads `self.activeGameEngine` there.
- Fix: as finding 1 (one result callback, on main). Count wins on confirmation, and use `recordWinOnce` in Gin and Crazy 8s (finding 13).
- Risk of the fix: local only.
- Confidence: high.

### 4. MAJOR (released Gin and Golf, group chats): a re-join after an overwritten join is sent flagged `is1v1=true` and nobody can load it

- Where: `MessagesViewController.swift:1420` (`is1v1: groupEngine.is1v1`); `Games/Golf/Logic/GolfGameManager.swift:402-415` (reset then early return) vs `:419` (`is1v1 = false` after it), `:312` (V2 decode gated on the flag), `:808-812`; `Games/Gin/Logic/GinGameManager.swift:508-520` vs `:525`, `:366`, and `resetToInit` `:666` (`is1v1 = true`). Cribbage already fixes this (`CribbageGameManager.swift:575`); Crazy 8s is safe only because its default is `false`.
- Trace: two members join at the same moment; the later message replaces the earlier. The overwritten player taps the newest bubble: the explicit load calls `resetToInit()` (`is1v1 = true`) and returns early on the "missing from seats but has a join record" path before `is1v1 = false`. `JoinGameView` shows "Another player joined at the same time you did. Please try again." Tapping Join calls `onJoinCompleted` before the manager reloads, so the host sends a V2 payload with `is1v1=true`. Every recipient's Gin/Golf manager skips the V2 decode, fails the legacy decode, prints, and keeps whatever it had. If that re-join was the one that filled the lobby, the starting deal is in a message nobody can open.
- Fix: in the host, always send joins with `is1v1=false` (a join is a V2 message by definition; one line at `:1420`). In Gin and Golf move `is1v1 = false` above the early return. Longer term decode by shape (see "Unifying 1v1 and group").
- Risk of the fix: the host change helps every recipient, including clients already in the field, because they gate on the flag and `false` is what they need. No effect on 1v1 legacy games (they never send joins).
- Confidence: high for the trace (it was also flagged in `docs/cribbage/review-findings.md` and fixed for Cribbage only).

### 5. MAJOR: `activeGameEngine` is both "the table on screen" and "the engine of the last message that arrived"

- Where: `MessagesViewController.swift:1364-1391` (every load reassigns it), `:136-140`, `:1042`, `:1070`, `:1076-1140`, `:1188-1193`, `:1216`, `:53-54`, `:126`.
- Trace: with a Golf table open, a Crazy 8s message arrives in the same chat. `didReceive` switches `activeGameEngine` to `Crazy8sManager.shared`; the screen still shows Golf. The next Golf move arrives at `sendGameMove(gameType: .golf, ...)`, which reads `is1v1`, `isGameOver`, `playerHasWon` and `discardPile.last` from the Crazy 8s engine. Results: a normal Golf move can go out captioned "You won in Golf!" with the win image; the `is1v1` flag can be wrong (and Golf/Gin recipients gate decoding on it); the notification summary names a card from the other game; `clearMidTurnState` is sent to the wrong engine, which deletes the other game's valid stash and leaves Golf's in place. Golf's stash is only a card with no turn number (`GolfGameManager.swift:298-309`), and only the host's call removes it, so on the player's next Golf turn the load restores the old hovering card and pops the top of the deck or discard pile (`:344-360`, `:475-491`), and that altered state is what gets sent. Width updates and `saveMidTurnState` also go to the wrong engine.
- Fix: resolve the engine from the `gameType` argument inside `sendGameMove` (the registry below gives `descriptor.engine()`), and split the slot: `presentedGame: GameType?` for what is on screen, and never reassign it in `didReceive` unless the message belongs to the session on screen.
- Risk of the fix: none on the wire.
- Confidence: high for the trace; needs two games in flight in one chat, which this app invites.

### 6. MAJOR: a payload the manager cannot decode leaves the previous game on screen, bound to the newly tapped message's session

- Where: `Games/Golf/Logic/GolfGameManager.swift:316-318`, `Games/Gin/Logic/GinGameManager.swift:370-372`, `Games/Crazy 8s/Logic/Crazy8sManager.swift:832-834` (print, no reset); `MessagesViewController.swift:159-163`, `:1058-1062`, `:1388-1390`.
- Trace: tap bubble B (session S2). Its payload does not decode in the manager (finding 4's wrong flag, finding 5's wrong flag, or a field added by a newer build, as `turnActions` was in 44483e1). The released managers keep the state of session S1. `willTransition` then presents the table, which shows S1. A move is sent with S2's `MSSession` (`:1058-1062`), replacing S2's bubble with S1's state for everyone. The new managers call `resetToInit()` on a decode failure, so they show an empty table instead.
- `.unknown` type: `loadGameState` returns without touching the engine (`:1388-1390`). That is harmless from `didReceive`. The transcript's "New game! Update your app to play!" (`:615-622`) has no tap handler, so on iOS the bubble cannot be opened, which is the right outcome; it also has no call to action and never reports its height.
- Fix: (a) make `loadState` return a result and have the host show a "Can't open this game. Update the app." screen instead of a table. (b) Before sending, decode a two-field header (`sessionID`, `turnNumber`; present at top level in all 11 payloads) from both the outgoing payload and the message the engine was loaded from, and refuse to send when the sessions differ. (c) Call `resetToInit()` on decode failure in the three released managers.
- Risk of the fix: local only. The header guard must use the stored loaded-message payload, not `selectedMessage`, or it would block legitimate sends after finding 2's fix.
- Confidence: high for the trace; medium for how often a decode failure occurs.

### 7. MAJOR: `createGame` runs on a background queue

- Where: `Views/MainMenuView.swift:2170-2172`; `MessagesViewController.swift:632-634`, `:933-1035`.
- Trace: the New Game button calls `onStartGame` inside `DispatchQueue.global(qos: .userInitiated).async`. That closure is the host's `createGame`: it reads `activeConversation`, writes `activeGameEngine` (also read on main by `viewWillLayoutSubviews` and `willTransition`), mutates a manager's `@Published` state, and calls `requestPresentationStyle(.compact)` and `conversation.insert` off the main thread. It also races the `activeGameEngine = nil` at `:1034`, which exists to stop `willTransition` from seeing a loaded game; when the transition wins the race the menu is rebuilt instead of resized.
- Fix: call `onStartGame` on main. The work is a shuffle and a small JSON encode. If the button animation needs the frame, defer with `DispatchQueue.main.async`.
- Risk of the fix: none on the wire; check the deal animation still starts on the same frame.
- Confidence: high that it runs off main; medium for visible impact (it ships today).

### 8. MAJOR: every transcript bubble's controller is retained forever

- Where: `MessagesViewController.swift:199-623` (30 occurrences of `.onTapGesture { self.requestPresentationStyle(.expanded) }`; the height callbacks beside them use `[weak self]`), `:702-707`, `:920-926`; `Views/Transcript/CaptionTextView.swift:22`.
- Trace: controller -> child `UIHostingController` -> root view -> tap closure -> controller. Children are removed only when another view is presented; there is no teardown and no `deinit`. Each leaked bubble keeps its SwiftUI graph and its timers (caption 0.6 s, hand animations 2.5 to 5 s) running on the main run loop.
- Fix: `[weak self]` in the tap closure (one place once the registry applies the tap chrome), and remove children in `didResignActive` when `presentationStyle == .transcript`.
- Risk of the fix: none.
- Confidence: high for the cycle; medium for growth, which depends on Messages creating a controller per bubble (the code's own comments at host `:114-115` and `Audio/SoundManager.swift:33-38` say it does). Confirm with the memory graph.

### 9. MAJOR (group chats): a lobby needs every member of the chat, and nothing checks the chat fits the game

- Where: `MessagesViewController.swift:1312-1329` (`normalizedSeats` = one seat per unique participant), `:629` (`MenuViewModel` gets only `is1v1`); `Games/Golf/Logic/GolfGameManager.swift:435-455` (joining phase until no seat is unclaimed); `Games/Spades/Logic/SpadesGameManager.swift:503-507`, `:383` (always four seats).
- Trace: in a six-person chat the released games deal six seats and do not start until all six have joined; one member who never opens the bubble blocks the game, and there is no "start with who is here". Spades, Hearts and Euchre always build a four-seat lobby, so in a two- or three-person chat it can never fill, and in a larger chat the first three joiners take it. The menu cannot hide or explain any of this because it is told only `is1v1`.
- Seat identity is `localParticipantIdentifier`, which Apple documents as device-scoped and reset by reinstall: a second device, or a reinstall, is a stranger to an in-flight group game and is offered a seat or shown as a spectator.
- Fix: pass the participant count to the menu and gate each game on `descriptor.seats`; let the creator (or anyone seated) start once the minimum is met, dropping unclaimed seats; show "N of M joined" with that control in `JoinGameView`.
- Risk of the fix: "start early" changes the seat array length mid-lobby, so clients already in the field would need to tolerate a shorter `seats` in an existing session. Gate it to new sessions created by the new build, and keep the old rule when the payload lacks a marker field.
- Confidence: high for the trace.

### 10. MINOR: one bubble tap loads the same state up to three times, and unstructured tasks survive the reset

- Where: `MessagesViewController.swift:104-106`, `:130-134`, `:159-161`; `Games/Crazy 8s/Logic/Crazy8sManager.swift` (stacking cascade, no cancellation or generation check).
- Trace: `willBecomeActive`, `didSelect` and the explicit reload in `willTransition` each call `loadState`. Managers that play the game-end sound or record a win inside load can do it twice. Every expand does reset + reload, and a cascade still sleeping across it can then mutate and send the freshly loaded state.
- Fix: remember `(sessionID, turnNumber)` of the last load in the host and skip identical non-explicit loads; give each manager a load generation that long tasks check after every sleep.
- Risk of the fix: low.
- Confidence: medium.

### 11. MAJOR (needs device check): collapse and re-expand reloads a stale `selectedMessage`

- Where: `MessagesViewController.swift:159-161`.
- Trace: Apple documents that `selectedMessage` is not updated when new messages arrive. After the opponent replies while the table is open, collapsing and expanding again reloads the originally tapped message with `isExplicitChange: true`. Released managers reset and rewind to that older turn, where it is the player's turn again, so the turn can be replayed and the session forks. New managers are protected for their own sends by `newestSent`, and end up showing their own last move rather than the reply.
- Not verified: whether Messages keeps the extension alive, with the same selection, when a bubble-launched expanded view is collapsed.
- Fix: keep the newest known payload per session in the host (updated by `didReceive` and by confirmed sends, compared by the header's `turnNumber`) and load that in `willTransition` when it is newer than the selected message. This generalises `newestSent` to all 11 games and to received moves.
- Risk of the fix: local only.
- Confidence: medium.

### 12. MINOR: group-chat wording is written for two players

- Where: `MessagesViewController.swift:1070-1145`, `:1150-1193`; `Games/Golf/TranscriptViews/GolfTranscriptV2.swift:60-62`; `Views/WinScreenView.swift:90`; `Views/Transcript/CaptionTextView.swift:24`.
- Trace: the template caption and `summaryText` ("Your turn in X!", "You won in X!") reach every member's notification. V2 transcripts show `playerWon ? "I won" : "You won"` without regard to who sent the bubble, so a loser reading another loser's bubble sees "You won in Golf!" (the `TO DO.md` known issue). The win screen says "Your opponent won!" with several opponents. `isFinal` is decided by `altText.contains("won")` on the English key; Yaniv's no-winner caption is passed without `isFinalOverride` and so reads as "Waiting".
- Fix: group captions name the state, not the reader ("Golf: last turn", "Golf: game over"); transcripts decide from `mySeatIndex` and show "You won" / "You lost" / "Game over"; pass `isFinalOverride` explicitly everywhere.
- Risk of the fix: caption strings are keys in `Localizable.xcstrings` (28 languages); new keys need translations. Older clients render their own transcript text, so only the template fallback changes for them.
- Confidence: high.

### 13. MINOR: win counting

- Where: `Utility/WinTracker.swift:85-100`, `:81-83`, `:155`; `Utility/WinCloud.swift:112`; `Games/Gin/Logic/GinGameManager.swift:285, 306-316`; `Games/Crazy 8s/Logic/Crazy8sManager.swift:714`.
- Gin and Crazy 8s call `incrementWins` at send time. A winning move replayed after a failed or cancelled send counts twice, and a Gin undercut win (`roundWinner = .receiver`, `:306-310`) is never counted for the winner because neither their manager nor the Gin transcripts record it. Golf and the new games use `recordWinOnce` in both places.
- `recordWinOnce` checks only the local flag `"<game>_wins_counted_<UUID>"`, not the synced session-tag list, so a device restored from a backup without that flag counts the same session again.
- `added(by:to:)` uses `max(0, wins - again)`; when a restore makes the tag overlap exceed the device's own wins it undercounts by the difference.
- `totalWins` does 11 `UserDefaults` reads and a lock per call and is read from menu view bodies. Cache it in `sync()` and on increment.
- Cross-device dedup by session tag is correct by construction.
- Risk of fixing: moving Gin and Crazy 8s to `recordWinOnce` cannot dedup wins already counted without a session flag; counts only stop drifting from the fix onward. Theme unlocks that use `requiredWins` read these counters.
- Confidence: high.

### 14. MINOR: per-session keys in `UserDefaults` are never pruned

- Where: `<game>_joined_<session>` (whole join payload, about 1 to 3 KB, though only presence is tested), `<game>_lastSent_<session>`, `<game>_wins_counted_<session>`, `crazy8s_myturns_<session>`, `midTurn_<session>`, and `SettledSheets` (`MessagesViewController.swift:1481`).
- Impact: the defaults plist is read whole at launch and rewritten on change; it grows with every game ever played.
- Fix: one host-owned `SessionStore` with an index of `(key, lastTouched)`; store `true` for join records; prune entries older than about 90 days on `willBecomeActive` of the main controller.
- Risk of the fix: pruning a join record for a lobby still open makes that player look un-joined; the age limit covers it.
- Confidence: high.

### 15. POLISH: URL size

| players | Golf | Gin | Crazy 8s (+12 actions) |
|---|---|---|---|
| 3 | 879 | 825 | 1368 |
| 5 | 1093 | 995 | 1548 |
| 10 | 1811 | 1623 | 2176 |
| 16 | 2835 | 2537 | 3088 |
| 20 | 3253 | 2877 | 3428 |
| 24 | 3869 | 3425 | 3976 |
| 28 | 4485 | 3963 | 4514 |
| 30 | 4699 | 4133 | 4684 |
| 32 | 5101 | 4501 | 5052 |

Fine in practice. Over the limit the insert or send fails with `urlExceedsMaxSize` and the only trace is a `print`. Cap seats per game in the descriptor (which finding 9 needs anyway) and assert `url.absoluteString.count <= 5000` before sending. The new games' sizes are for their own audits.

### 16. POLISH / efficiency

- `StoreManager.shared.refreshSisterEntitlements()` runs in `willBecomeActive` for every controller including each bubble (`:82`); it calls `cloud.synchronize()` and sets an `@Published` set unconditionally. Run it for non-transcript styles only and publish only on change.
- `AudioEngine.claimAmbientSession()` (`:23`) and `SoundManager.instance` (`:66-68`) run for every controller and in transcript-only process launches, so scrolling a conversation starts the audio engine and decodes every effect. Start audio on the first compact or expanded presentation. (`TO DO.md` has a related item.)
- `CaptionTextView.timer` (`:22`) is a stored `Timer.publish(...).autoconnect()` that fires when `isWaiting` is false and is rebuilt on every struct init. Use `TimelineView(.periodic)` only when waiting.
- `contentSizeThatFits` (`:112-114`) returns a height reported from `onAppear` with a 200 fallback; measuring with `sizeThatFits` on the hosting view removes the first-frame jump (the `TO DO.md` "invite transcript layout jitter").
- `willBecomeActive` never presents a table; it relies on `willTransition(.expanded)` following. Presenting there when the style is already expanded is cheap insurance (low confidence that it bites).
- `JoinGameView` (`:16-52`): `isJoining` is reset only when `needsToJoin` changes, so if `joinGame`'s guard fails or the join is dropped (finding 2), "Joining…" spins forever. Add a timeout that re-enables the button.
- `WinScreenView`: `requestReview()` one second after every win (`:131`); no modal trait and no VoiceOver announcement.
- `createGame` `:1002-1005` returns early without the `activeGameEngine = nil` at `:1034` (not reachable today), and `:991` is a `fatalError` (not reachable from the menu).
- `GameCenterManager` is dead (its auth call is commented out at `:70-73`, and Game Center cannot work in the extension) but transcripts and managers still call into it and the entitlement is still declared.
- `AudioEngine.swift:162`: after an idle pause followed by a system stop, nodes are assumed live; effects may be silent until the next rebuild (low confidence, not reproduced).
- 83 `print` calls ship in release builds.

## The registry: one `GameDescriptor` per `GameType`

### What varies per game today

| Site (lines now) | Lines | What actually differs |
|---|---|---|
| `decideTranscriptView` `:199-623` | about 425 | payload type(s), three or four view types; Crazy 8s' invite takes a variant |
| `presentGameView` `:645-700` | about 55 | manager type, root view type |
| `createGame` `:941-992` | about 52 | manager; Gin sets `handSize`; Crazy 8s sets `variant`; image name; invite caption |
| `sendGameMove` win captions `:1070-1145` | about 75 | Gin by `currentRoundWinType`; Crazy 8s and Idiot by variant; the rest by `playerHasWon` |
| `sendGameMove` turn captions and summary `:1147-1194` | about 48 | image, caption; Cribbage `lastMoveSummary` |
| `sendJoinMessage` `:1238-1277` | about 38 | image, caption |
| `loadGameState` `:1365-1391` | about 27 | manager |
| `XRootView`, `XTranscriptInvite`, `XTranscriptInviteHand` (33 files) | about 2,327 | game name only |

### Proposed shape

```swift
struct TranscriptContext {
    let isFromMe: Bool
    let localParticipantID: UUID
}

struct GameDescriptor {
    let type: GameType                       // raw value is on the wire: never renamed
    let winTitle: String                     // WinTracker title, e.g. "Gin Rummy"
    let engine: () -> any GameEngine         // XManager.shared
    let seats: ClosedRange<Int>              // chat sizes the game accepts; Spades/Hearts/Euchre 4...4
    let isReleased: Bool                     // drives MainMenuView.availableGames
    let defaultImage: String                 // "GinDefault"; win image stays shared
    let prepareNewGame: (_ handSize: Int) -> Void          // Gin: handSize. Crazy 8s: variant. Others: no-op
    let inviteCaption: () -> String
    let turnCaption: () -> String
    let joinCaption: () -> String
    let winCaption: (_ senderWon: Bool) -> String          // reads its own engine for Gin's win type and the variants
    let moveSummary: () -> String?                         // Cribbage: lastMoveSummary. Default: last discard, else nil
    let makeTable: () -> UIViewController                  // UIHostingController(rootView: XRootView(game: .shared))
    let makeTranscript: (_ payload: Data, _ context: TranscriptContext) -> AnyView?   // nil -> "can't open" bubble
}

enum GameRegistry {
    static let all: [GameType: GameDescriptor] = [ .ginRummy: .gin, .crazy8s: .crazy8s, /* ... */ ]
    static subscript(type: GameType) -> GameDescriptor? { all[type] }   // .unknown -> nil
}
```

Each game owns `Games/<X>/<X>Descriptor.swift` (`extension GameDescriptor { static let spades = ... }`).

### Judged against the real code

- Fits without loss: engine lookup (`loadGameState`, `createGame`), image and static captions, join captions, table construction, `WinTracker` title, menu listing.
- Needs the closures, not plain strings: Crazy 8s and Idiot captions depend on the current variant; Gin's win caption depends on `currentRoundWinType`; Cribbage has its own move summary. Closures that read the game's own manager cover all four, and remove the host's `as? GinRummyManager` / `as? CribbageManager` casts.
- Transcripts: every branch is "decode V2, else decode legacy, else error", then the same tap gesture and height callback. `makeTranscript` returns the bare content and the host applies tap + height once. That one place is also where `[weak self]` goes (finding 8). `AnyView` costs one type erasure per bubble, which is irrelevant here.
- `presentGameView`'s "is this root view already on screen" test (`children.first is UIHostingController<XRootView>`) cannot survive type erasure. Replace it with `presentedGame: GameType?`, which finding 5 needs anyway.
- Captions must stay literal `NSLocalizedString` / `String(localized:)` calls inside each descriptor file so the string catalog still extracts the same keys.
- `seats` is new information, not a refactor: today nothing knows that Spades needs exactly four.
- Not worth putting in the descriptor: the fit/scale design sizes (shared), win image (shared), haptics and sounds.

### Order that keeps risk low

1. Add `GameDescriptor`, the registry and `presentedGame`. In debug builds, assert that every descriptor's captions and image equal what the old switches produce for all 11 types.
2. Switch `sendGameMove`, `sendJoinMessage`, `createGame` and `loadGameState` to the registry (fixes finding 5).
3. Move transcripts; apply tap and height once (fixes finding 8).
4. Replace the 33 near-identical files with generics (`GameRootView<Manager, Table>`, one `TranscriptInvite`).

The host drops from about 1,500 lines to about 800, and adding a twelfth game stops touching `MessagesViewController.swift`.

## Unifying 1v1 and group

Short answer: yes. The split has three layers, and only one of them is on the wire.

1. Payload format: V1 (sender/receiver, two players, no participant IDs) and V2 (seat array). Gin, Crazy 8s, Golf and Cribbage have both; the other seven are V2 only and already play 1v1 as a two-seat lobby in which the last player auto-joins silently (`GolfGameManager.swift:445-449`, `SpadesGameManager.swift:432`).
2. The `is1v1` URL flag, which managers use to choose a decoder (`GolfGameManager.swift:312`). Transcripts already ignore it and decode by shape.
3. Two load paths, two send paths and two transcript views inside each dual-format game.

Steps:

- Now, no wire change: managers decode by shape (V2 first, then V1) and keep writing the flag for clients in the field; the host sends joins with `is1v1=false` (finding 4); fold `GroupChatCapable` into `GameEngine` (all 11 conform, so the cast at `:1408` is always true); drop `playerHand` from the protocol (the host never reads it) and rename `conversationID` (it is the local participant ID and managers ignore it).
- Next: new sessions of Crazy 8s, Golf and Cribbage in two-person chats start as two-seat V2. Clients in the field can read them, because V2 for these games has shipped since June 2026 and the flag tells them which decoder to use.
- Gin last: knock and undercut exist only on the V1 path (`resolveKnockRoundForLegacySender`). Port them to V2 before Gin 1v1 can move.
- Sessions that started in V1 stay V1 until they end. Keep the V1 decoder and legacy transcript read-only for a few releases after the V1 sender is deleted.

What this buys: one load path, one send path and one transcript per game; the join-flag class of bug disappears; `MenuViewModel.is1v1` becomes a participant count.

What can break: a client older than the June 2026 group-chat release cannot read a V2 payload at all, so a 1v1 game started from a new build would show such a client "Error loading match data." Decide from adoption numbers. V1 has no participant IDs, so an in-flight V1 game cannot be converted to V2 mid-game.

## Needs a device check

1. Menu open in compact, opponent's move arrives, drag up: does the table appear, and does the first move crash (finding 2)?
2. After a programmatic `send` and after `didReceive` in the same session, what is `conversation.selectedMessage`, and does the extension survive a collapse with it (finding 11)?
3. Under VoiceOver and under Voice Control: does `send` stage or fail, with which error code, and does `didStartSending` fire when the user taps Send on a staged move (finding 1)?
4. Does Messages create a new controller per live-layout bubble or reuse them (finding 8)? Use the memory graph after scrolling a long conversation.
5. Does `willTransition(.expanded)` always follow `willBecomeActive` when a bubble is tapped, including on iPad and with the extension already expanded?
6. Effects after a 10-second idle pause followed by an audio interruption (`AudioEngine.swift:162`).
