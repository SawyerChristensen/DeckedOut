# Card Games for iMessage (DeckedOut): prioritised feature list

Read-only study, 2026-12-24, branch `auto-dev`. Nothing in the repo was changed, built or run.
Paths are under `DeckedOut MessagesExtension/` unless they start with `docs/` or `scripts/`.
`MVC` = `MessagesViewController.swift`. Other sessions were editing `MVC` while I read it, so its line numbers can be off by a few lines; function names are the stable reference.

Effort: **S** = up to about two days, **M** = about a week, **L** = several weeks. Art is the owner's and is not counted.

---

## 0. What the list is built on

### 0.1 What exists today (traced)

| Area | State | Where |
|---|---|---|
| Menu | Three games listed; eight more commented out | `Views/MainMenuView.swift:49-63` |
| Per-game options | One only: Gin hand size (7 or 10), passed as a bare `handSize` | `MainMenuView.swift:24`, `:2172`; `MVC createGame(conversation:gameType:handSize:)` ~933 |
| Regional variants | Crazy 8s (Mau-Mau, Switch, Pesten) and Idiot (Vändtia), chosen by the creator's region only, carried in the payload | `Games/Crazy 8s/Logic/Crazy8sManager.swift:14-76`; `Games/Idiot/Logic/IdiotEngine.swift:10-28` |
| End of game | Trophy card with a close button. No rematch, no score history | `Views/WinScreenView.swift:43-46`, `:112-115`, `:164-168` |
| Results kept | Wins only, per game, synced over iCloud key-value store. No losses, games played, opponents or streaks | `Utility/WinTracker.swift:85-100`; `Utility/WinCloud.swift:39-55` |
| Win-gated decks | Two: Sunset at 1 win, Ocean at 2 | `Themes/DeckTheme.swift:45`, `:89`, `:95`; lock UI `MainMenuView.swift:79-81`, ~1525, ~1537 |
| Store | Non-consumable decks, a master unlock, region-gated flag decks; a consumable purchase path already exists for the sister app | `Themes/StoreManager.swift:66`, `:367`, `:499` |
| Achievements | 23 defined and reported at the right moments, but sign-in is commented out, so nothing is ever shown | `Utility/GameCenterManager.swift:28-61`; `MVC` ~69-72; e.g. `Games/Golf/Logic/GolfGameManager.swift:714-727` |
| Group lobby | One seat per chat member. Play starts only when every seat is claimed. No "start now", leave, skip or concede anywhere | `GolfGameManager.swift:732`, `:775-778`, `:435-456`; `MVC normalizedSeats` ~1312; repo-wide grep for `resign|forfeit|leaveGame|kick` returns nothing |
| Four-seat games | Spades, Hearts, Euchre always open four seats, even in a two-person chat | `Games/Spades/Logic/SpadesGameManager.swift:500-519`; `MVC` ~962 |
| Seat identity | A seat is the joiner's device-scoped participant UUID | `GolfGameManager.swift:440`, `:462`; `Games/Cribbage/Logic/CribbageGameManager.swift:577` |
| Seat names | "You", "Partner", "Player N". The card back is the only thing that tells players apart | `Games/Spades/UI/SpadesText.swift:18-23`; `Games/Cribbage/UI/CribbageText.swift:34-41` |
| Fallback bubble | Image and one caption. `subcaption`, `trailingCaption`, `imageTitle` are never set | `MVC createGame` ~936-995 |
| Game length | Fixed constants: Spades 500, Hearts 100, Euchre 10, Cribbage 121, Scopa 11 | `SpadesEngine.swift:56`, `HeartsEngine.swift:53`, `EuchreEngine.swift:62`, `CribbageEngine.swift:50`, `ScopaEngine.swift:9` |
| Settings | None. The only stored preference is the onboarding flag | `MainMenuView.swift:229` |
| Localisation | 27 languages at 571 to 577 of 580 keys | `Localizable.xcstrings` (counted by script) |

### 0.2 Platform limits that decide feasibility

- **URL size.** A message URL may not exceed 5,000 characters (Apple, `MSMessageErrorCode.urlExceedsMaxSize`). The specs hold payloads under 4,000; Cribbage measured about 1,620 (two players) and 2,185 (four seats) (`docs/cribbage/SPEC.md:680`). Small additions (names, a series score, an emote) fit; images do not.
- **One live bubble per session.** The newest message of an `MSSession` replaces the bubble and older ones collapse to their `summaryText` (Apple). So any extra message sent into a game's session competes with real moves. This is why I route nudges and emotes away from "just send another session message".
- **Who sees the live bubble.** Only devices with the app on iOS or iPadOS. Everyone else, including Macs, sees the template fallback (Apple, `MSMessageLiveLayout`).
- **Identity.** Participant UUIDs are scoped to one device and change when the extension is disabled and re-enabled or reinstalled (Apple, `localParticipantIdentifier`, `senderParticipantIdentifier`). The extension gets no names.
- **No push, no background work, no transcript access.** The only notification is a message somebody sends. The extension can read only `selectedMessage`.
- **Sending needs a touch.** `conversation.send` works after a tap; assistive input falls back to staging the message (`MVC` ~1221, ~1294). `conversation.sendText` sends plain text the same way (Apple, `MSConversation`).
- **No Game Center** in the extension (the owner's own finding).

### 0.3 Market snapshot

- **GamePigeon** is the incumbent: 4.0 stars from about 235K ratings, 24 games, one card game (Crazy 8!), last three updates are "Bug fixes" (latest September 2024). It sells a $4.99 GamePigeon+ and cosmetic packs at $1.99 to $4.99. Reviewers complain about ads while waiting for a turn and the price of skins, and ask for a rules manual ("Game manual coming soon"), replays of past games, achievements that unlock cosmetics, rewards for winning, computer opponents and a resign button.
- **Cribbage for iMessage** is the only cribbage rival inside Messages: $0.99, 3.0 stars from 2 ratings. Its one written review objects that both players must pay and that played cards are hard to see.
- **No Spades or Hearts app inside Messages** turned up in search. Plato (a standalone app with accounts) lists Ocho, Gin Rummy, Spades, Hearts and Go Fish.
- **This app:** 4.8 stars from 12 ratings, 65.9 MB. Reviews praise smoothness; the complaints were Gin bugs (since fixed) and confusion over a shared rules page.
- **Demand, United States** (YouGov 2023, share who have ever played): Solitaire 83%, Go Fish 79%, Blackjack 70%, Old Maid 66%, War 62%, Crazy Eights 56%, Gin Rummy 52%, Spades 50%, Hearts 46%, Cribbage 20% (33% in the West), Euchre 19% (37% in the Midwest).
- **Demand, the owner's own keyword study** (`scripts/keyword_analysis/en/keywords.csv`, popularity score; a star in that file marks an estimate): solitaire 69, uno 67, blackjack 66, poker 66, spades 63, hearts 58 (estimated), "imessage games" 57. Cribbage and euchre were not measured.
- **Async play in reviews elsewhere:** players value not having to schedule, and ask for a rematch button; a campus review of GamePigeon notes that turn-based games sit so long the sender forgets them.

---

## Top 15 overall

| # | Item | Why it ranks here | Effort |
|---|---|---|---|
| 1 | Rematch button with a running series score (1.1) | Highest retention for the least work; nothing like it exists; groups restart with no lobby | S to M |
| 2 | Group lobby: choose seat count and "Start with who's here" (2.1) | Today one member without the app blocks a group game forever | M |
| 3 | Ship Cribbage next, with a 61-point short game (5.1) | Works in every two-person chat, art exists, the only rival is weak | Audit-dependent |
| 4 | Seat badges: initials and avatar in the payload (2.2) | In Spades you cannot tell which friend is "Partner" | M |
| 5 | Results ledger: losses, streaks, head-to-head, stats (1.2) | Foundation for items 1, 10 and most bubble copy | S to M |
| 6 | Nudge (1.3) | The best-documented complaint about turn-based chat games is forgotten turns | S, then M |
| 7 | Install-converting fallback bubble text (1.4) | Every invite to a non-user is the app's only advertisement | S |
| 8 | Game options plumbing and shorter games (2.3) | Hearts to 100 is 200 to 450 messages by the spec's own estimate | M |
| 9 | Skip an absent player, and concede (2.4) | One silent seat freezes a group game with no way out | M |
| 10 | Local trophy shelf and milestone decks (1.5) | 23 achievements are already wired and currently invisible | M |
| 11 | Play on any of your devices: portable seat identity (2.5) | Cheapest before the first seat-only game ships | M |
| 12 | Deck of the Day and "played with" upsell (3.1, 3.2) | Cosmetic revenue without ads or a server | S to M |
| 13 | Accessibility pass: bubble labels, four-colour suits, toggles, real Reduce Motion (4.1 to 4.4) | Four concrete gaps, each traced | M |
| 14 | Replay the last move (1.6) | Reuses the reload that already replays a turn | S |
| 15 | Solitaire Showdown with a daily deal (5.2) | Largest search demand, two messages a game, nobody waits on anybody | L |

---

## 1. Retention and virality

### 1.1 Rematch, with a series score
- **Value.** One tap starts the next game from the win screen. The owner's list already asks for a "Restart button on the win screen". A score line ("You 3, them 2") gives a reason to play again.
- **How, without a server.** Build a fresh invite exactly as `createGame` does, but send it with `conversation.send` (the tap qualifies) on a **new** `MSSession`. A new session keeps the trophy bubble in the chat and needs no change to the load guards. Carry the score as an Optional payload field.
- **Group bonus.** A rematch can copy the old `seats` array. Each device recognises its own UUID, so the game starts with no lobby.
- **Effort.** S for the button, S more for the score.
- **Depends on.** 1.2 for a score that survives an old client: a client on an older version drops unknown fields when it re-encodes its turn.
- **Risk.** Low. Both players tapping at once yields two invites; either works.
- **Extends to.** Gin to 100, nine holes of Golf and Crazy 8s points are all "a series with a cumulative score".

### 1.2 Results ledger: losses, streaks, head-to-head, stats
- **Value.** "3 in a row", "you lead this chat 4 to 2", win rate, best Golf score. The menu's "N Wins" line (`MainMenuView.swift:1117`) can roll between them.
- **How.** Extend `WinTracker.recordWinOnce` into a result record (won or lost, game, session). Losses can be recorded at the same two places wins are: the manager's game-end and the transcript's `.onAppear`. `WinSnapshot` already decodes tolerantly (`WinCloud.swift:51-55`), so adding fields is safe across versions.
- **Head-to-head key.** The remote participant UUIDs of the chat. They are device-scoped, so the record is per device and resets on reinstall. The series score in 1.1 is the cross-device copy.
- **Effort.** S to M. **Risk.** Low.

### 1.3 Nudge
- **Value.** Brings back stalled games. No push exists, so the only reminder is a message.
- **Step one (S, no state risk).** A "Nudge" button on the waiting overlay calls `conversation.sendText` with a short localised line. A text does not touch the game's session at all. Enable it a few hours after the player's own send (store that time locally) and limit it to once per game per half day.
- **Step two (M).** Re-post the game bubble at the bottom of the chat by re-sending the current payload in the same session. Turn order survives: two-player games derive the turn from who sent the last message (`MVC loadGameStateToMemory`, `isPlayersTurn: !isFromMe`) and the nudger is that sender; group games use `currentSeatIndex`.
- **Risk in step two.** If the nudge crosses with the opponent's move, the newest bubble holds the older state, and opening it reloads that state (`MVC willTransition` ~161, `isExplicitChange: true`). Fix first: remember the newest turn seen per game on the device and refuse to load anything older.
- **Depends on.** Nothing for step one.

### 1.4 Fallback bubble text that converts
- **Value.** People without the app, and anyone on a Mac, see only the template image and the caption "Let's Play Gin!". That bubble is the whole acquisition funnel.
- **How.** Set `subcaption` on the template in `createGame`, `sendGameMove` and `sendJoinMessage`: free, no account, tap to play on iPhone or iPad. Localise it.
- **Effort.** S. **Risk.** None in code. Check on a device without the app how Messages presents the install prompt.

### 1.5 Local trophy shelf and milestone decks
- **Value.** A GamePigeon reviewer asks for exactly this: achievements that unlock cosmetics. The triggers are already written.
- **How.** Point `GameCenterManager.report` at a local store (defaults plus an iCloud snapshot shaped like `WinCloud`) and show a shelf from the menu. Add decks at 10, 25, 50 and 100 wins using the existing `requiredWins` field and lock UI, and a few achievement-gated backs.
- **Effort.** M. **Depends on.** Art. **Risk.** Low.

### 1.6 Replay the last move
- **Value.** "What did they just do?" after returning to a game hours later.
- **How.** Expanding a bubble already resets and replays the opponent's turn. The newer engines carry the start table and the decisions and re-simulate them (`CribbageGameManager.swift` ~547); Crazy 8s carries `turnActions`. A replay button calls the same explicit reload, shown only before the player's first action of the turn.
- **Effort.** S. **Risk.** Low, provided it cannot run mid-turn (Golf and Gin keep a mid-turn stash).

### 1.7 An emote attached to your move
- **Value.** Table talk that plays during the replay ("Nice one", "Ouch").
- **How.** One Optional enum field on the move payload, drawn as a speech bubble over the mover's seat. Fixed, localised phrases only, so there is no free text to moderate.
- **Why not separate messages.** See 0.2: an extra session message can displace a real move.
- **Effort.** S to M. **Risk.** Low. Old clients ignore it.
- **Spectator reactions.** Not worth building. Tapbacks and stickers already land on the bubble.

### 1.8 Sticker pack
- **Value.** Stickers carry the app's name to recipients, and "sticker games" scores as a reachable keyword in the owner's study (popularity 41, difficulty 40).
- **Effort.** S in code, M in art. **Risk.** Another mode in a small menu. Lower priority.

### 1.9 Tournaments in a group chat: do not build
- A bracket needs several writers updating one shared state. With newest-message-wins sessions, no transcript access and no server, concurrent results overwrite each other. The join race already shows the cost of this (`joinWasOverwritten`).
- The series score in 1.1, kept per seat across a rematch chain, gives a group standing for a fraction of the work.

---

## 2. Quality of life

### General

#### 2.1 Group lobby: seat count and "Start with who's here"
- **Problem.** Gin, Crazy 8s and Golf create one seat per chat member and wait for all of them. A member without the app, or simply not interested, means the game never starts. Spades, Hearts and Euchre open four seats in a two-person chat that can never fill.
- **Feature.** A seat stepper in the submenu for group chats, defaulting to a small number, and a "Start with N players" button for any seated player once the game's minimum is met. Hide or disable four-seat games in chats with fewer than four people.
- **How.** The start message drops unclaimed seats. The older engines pre-deal every hand into the payload, so return those cards to the deck; the seeded engines can deal again for the final count.
- **Effort.** M. **Risk.** Medium: it touches the join state machine, the most delicate code in each manager. A late joiner must land as a spectator.
- **Side benefit.** A seat cap keeps large chats well inside the URL limit. A rough model of a 32-member Golf invite came to about 4,300 characters before late-game growth (`/private/tmp/claude-501/s/612126696182/scratchpad/work/features/payload_size.py`; an estimate, not a measurement).

#### 2.2 Seat badges: initials and avatar
- **Problem.** No name is available to the live bubble, so seats are "Partner" and "Player 3".
- **Feature.** The player picks up to three letters and an emoji or colour once. It travels beside `seatCardBacks`, written at join and refreshed on each send, about ten characters a seat.
- **Where it shows.** Opponent plates, score boards, "Waiting for KJ" in the bubble.
- **Effort.** M. **Risk.** Low to medium. Keeping it to initials and emoji avoids user-written text; that is my judgement of App Review, not something I verified.
- **Opens.** Paid avatar packs, already on the owner's shop list.

#### 2.3 Game options plumbing and shorter games
- **Problem.** Message volume by the specs' own estimates: Hearts 200 to 450 per game, Euchre 100 to 200, Scopa 110 to 180 for two, Cribbage 70 to 90 (`docs/hearts/SPEC.md:195`, `docs/euchre/SPEC.md:164`, `docs/spades/SPEC.md:273`).
- **Feature.** One options struct per game, chosen in the submenu where the Gin hand-size picker sits, stored as an Optional field of the table. First options: target score (Hearts 50, Spades 200 or 300, Euchre 5 or 7, Cribbage 61, Scopa 7).
- **Version safety.** The newer payloads have `schemaVersion` and a `requiresUpdate` flag (`SpadesGameManager.swift:419`). Gin, Crazy 8s and Golf payloads do not, so an old client would quietly play the default rule. For those three, a rule-changing mode can ship under a new `gameType` value, which old clients already answer with "New game! Update your app to play!" (`MVC` ~616).
- **Effort.** M. **Risk.** Medium: mixed versions.
- **Also.** Auto-play the last trick of a hand, where every seat has one card left. No trick engine does this today (grep of `Games/{Spades,Hearts,Euchre}/Logic`). It saves up to four messages a hand and takes no decision away.

#### 2.4 Skip an absent player, and concede
- **Problem.** No way out of a stalled game exists.
- **Feature.** Concede in two-player games. In groups, after a state has been the newest on a device for a day, any seated player may skip or remove the seat on turn.
- **How.** Time comes from the device's own first-seen record, so the payload needs no clock. The skip must be a fixed rule (for example the seat's hand returns to the deck), so two players skipping at once produce the same state.
- **Effort.** M. **Risk.** Medium.

#### 2.5 Play on any of your devices
- **Problem.** A seat is a device-scoped UUID. Opening a group game on an iPad makes its owner a spectator, and re-enabling the extension loses every seat. Two-player games in the older engines are safe because they use who sent the message. The eight unreleased games are seat-based (Cribbage only above two players), so this will bite more once they ship.
- **Feature.** A secret kept in the iCloud key-value store the app already uses. Each seat also stores a short key derived from the secret and the game's ID. Any of the player's devices can recompute it; different games give unrelated keys, so nothing links a player across chats.
- **Cheaper partial fix.** If the device is not seated but the newest message is from the same person, adopt the seat that just acted.
- **Effort.** M. **Risk.** Medium: a new device whose secret has not synced yet must not be allowed to take a second seat.
- **Timing.** Before the first seat-only game ships; afterwards it needs a schema bump.

#### 2.6 Smaller items
- **Variant picker (S).** The Crazy 8s variant is fixed by the creator's region; a player abroad cannot choose Mau-Mau. The variant already travels in the payload.
- **Resume from the menu (owner's list): needs a spike.** The extension cannot list a chat's messages and I could not confirm that a session can be stored and reused. Do not schedule it until that is tested.

### Per game: released

| Game | What players expect | Can the engine take it | Effort |
|---|---|---|---|
| Gin Rummy | A live deadwood count | Yes: `GinRummyValidator.minimumDeadwoodPoints` exists and is used only for the knock check (`GinGameManager.swift:238`); no UI shows it | S |
| Gin Rummy | Match play to 100 with gin, undercut and box bonuses | A game is one hand today; needs per-hand scoring plus the series from 1.1 | M |
| Gin Rummy | Drag to the discard pile; a note that aces are low | UI only (both on the owner's list) | S |
| Crazy 8s | More regional names: Makao (Poland), Tschau Sepp (Switzerland, now mapped to Mau-Mau at `Crazy8sManager.swift:67`), Last Card (Australia, New Zealand) | Yes: the variant is a table of ranks | S each |
| Crazy 8s | Draw rule choice: one card, three (today, `:352`) or until playable | One constant behind an option | S |
| Golf | Nine holes with a running total | One deal per game today; use the series from 1.1 | M |
| Golf | Jokers worth minus two | `Card` cannot represent a joker; Yaniv built its own card type for that | M |
| Golf | Choosing your two starting face-up cards | Random today (`GolfGameManager.swift:752`); choosing adds a message each. Not worth it | Skip |

### Per game: unreleased (options only; readiness is audited elsewhere)

| Game | Option | Engine today | Effort |
|---|---|---|---|
| Cribbage | Short game to 61 | One constant; skunk lines need rescaling | S |
| Cribbage | Muggins or manual counting | Counting is automatic and the spec rules muggins out (`docs/cribbage/SPEC.md:20`); needs a new decision type and screen | L |
| Spades | Target 200 or 300; blind nil | Constant; the spec says blind nil is UI only (`docs/spades/SPEC.md:18`) | S, M |
| Spades | A two-player version for one-to-one chats | Fixed at four seats; a draw-your-hand phase is new | L |
| Hearts | Target 50 | Constant | S |
| Hearts | Jack of diamonds minus ten; shooter minus 26 | Not implemented (`docs/hearts/SPEC.md:16`, `:25`); a scoring branch | S to M |
| Hearts | Three players | Fixed at four seats | M |
| Euchre | Stick the dealer; game to 5 or 7 | Hand is thrown in today (`docs/euchre/SPEC.md:21`); constant | S to M |
| Idiot | The name "Palace" in the United States and Canada | The engine's own comment calls it "Shithead / Palace" (`IdiotEngine.swift:11`); a display-name change | S |
| Scopa | Target 7, 11, 16 or 21 | One constant | S |
| Yaniv | Call limit 5 or 7; elimination at 100 or 200 | Constants (`docs/yaniv/SPEC.md:42`) | S |

---

## 3. Monetisation (no ads, cosmetics only)

| # | Idea | Value | Effort | Depends | Risk |
|---|---|---|---|---|---|
| 3.1 | **Deck of the Day.** One paid deck is free to equip each day, chosen from the date | Trial at the moment of choice; the opponent sees it too, since the back's name travels in every payload | S to M | A loan flag beside `StoreManager.isOwned` | Low. Changing the clock only changes which deck is on loan |
| 3.2 | **"Played with Tarot" chip** on the win screen when the opponent's deck is a paid one the player lacks, opening the existing deck preview | Social proof at the highest-interest moment | S | `Views/ViewComponents/DeckPreview.swift`; the opponent's back is already in memory | Low |
| 3.3 | **Cribbage boards and pegs** as a cosmetic line | The board is the game's icon; launches with Cribbage | M plus art | Cribbage release | Low |
| 3.4 | **Avatar packs** | Follows 2.2 | S after 2.2 | 2.2 | Low |
| 3.5 | **Design-your-own back** in place of the planned photo back | A photo cannot fit a 5,000-character URL, so opponents would never see it. A palette, pattern and monogram fit in about 20 characters and do travel | M | Drawn backs | Medium |
| 3.6 | **Tip jar** | Fits the no-ads promise; GamePigeon reviews resent ads between turns | S | `StoreManager.purchaseConsumable` exists | Low |
| 3.7 | **Seasonal decks** with dated availability | Reasons to reopen the shop | S plus art | None | Low |
| 3.8 | **Revisit the master unlock price** as full decks are added | It is $4.99 against two $2.99 decks | None | Owner's call | Low confidence; a prompt, not a finding |

Say "no ads, ever" in the listing. It is the clearest contrast with the incumbent.

---

## 4. Accessibility and localisation

### 4.1 Bubbles that tell VoiceOver the state (S)
The bubble is one element labelled only "Golf" (`Games/Golf/TranscriptViews/GolfTranscriptV2.swift:99-101`). Add a value: your turn, waiting, last turn, you won. Same for each game's bubbles.

### 4.2 Four-colour suits (S to M)
Drawn fronts are red or black only (`Views/ViewComponents/CardFace.swift:99`) and the Differentiate Without Colour setting is read nowhere (commented out at `Games/Gin/UI/GinGameView.swift:13`). Add a four-colour style for the drawn fronts, on by default with that setting and offered as a free front. Painted decks are unaffected.

### 4.3 Sound, music and haptics switches (S)
None exist, and music starts with the game (`MVC` ~108, ~699).

### 4.4 Real Reduce Motion (M)
Today the setting plays every animation at two-thirds speed (`Views/WinScreenView.swift:20`, `Views/JoinGameView.swift:60`, `Views/ViewComponents/WaitingOverlayView.swift:18`). Slower is not less. Replace card flights with cross-fades when it is on. The owner's list already has this.

### 4.5 Localisation
- **No new language is the priority.** In my judgement the 27 shipped already cover the large iMessage markets. Before Bengali (on the owner's list): finish the right-to-left check (Arabic in progress, Hebrew unchecked in `TO DO.md`), the localised listing graphics and the in-app purchase names.
- **One inconsistency.** A Ukrainian flag deck is sold (`DeckTheme.swift` ~366) but there is no Ukrainian localisation.
- **Regional game names (S each).** "Palace" for Idiot in North America; Tschau Sepp for Swiss players.

---

## 5. Games

### 5.1 Which built game ships first: Cribbage
- **It works in every chat.** Two players, so it runs in one-to-one chats, where four-seat games cannot start.
- **The art exists**, and the owner's roadmap already slots it as 4.0.0.
- **The competition is weak.** One paid rival at 3.0 stars from 2 ratings; GamePigeon has no cribbage.
- **Its audience is devoted**, and strongest in the West of the United States.
- **Ship it with** the 61-point option (70 to 90 messages is long) and, if art allows, a board to sell.

Suggested order after it, by demand against what each still needs:

| Order | Game | For | Against, or needed first |
|---|---|---|---|
| 2 | Spades | Highest measured demand of the built games (63); three invitees a game | Needs four seats, so 2.1; needs 2.2 to know your partner; needs 2.4 and a shorter target |
| 3 | Idiot, as "Palace" | Two to five players, works one-to-one, suits a young audience | Name; games lengthen when piles keep being picked up (the spec's fuzz notes a long tail under random play, `docs/idiot/SPEC.md:138`) |
| 4 | Hearts | 46% have played | Four seats only; the longest game of all |
| 5 | Yaniv | Two to five players, short rounds, Hebrew is shipped | Small audience outside Israel |
| 6 | Euchre | 37% in the Midwest | Four seats only |
| 7 | Scopa | Italian is shipped | Long; wants Italian-suited art |
| 8 | Whot | Complete and distinct | Its home market is mostly Android |

### 5.2 New games worth adding

Message counts are my estimates.

| Rank | Game | Players | Messages a game | Demand | Effort | Note |
|---|---|---|---|---|---|---|
| 1 | **Solitaire Showdown** (same deal, compare results) plus a **daily deal** | 1 to any | 2, one result each | Solitaire is the top keyword (69) and 83% have played | L | Nobody waits on anybody. A date-derived seed gives a shared daily deal with no server, and a result bubble anyone can tap to play. Gives the app its only solo play. Concurrent results need the same "post again" handling the join race has |
| 2 | **Thirty-One** (Schwimmen in Germany and Austria) | 2 to 8 | 30 to 60 | Family and pub game; regional names fit the app's variant approach | S to M | Reuses Gin's draw, discard and knock loop almost as is |
| 3 | **Go Fish** | 2 to 5 | 25 to 45 | 79% have played | M | Asking a named friend for a card suits a chat |
| 4 | **President** (Daifugo in Japan, Big Two in Taiwan and Hong Kong) | 3 to 6 | 40 to 60 a round | Group-chat game for a young audience; the owner's earlier Japanese keywords already named Daifugo (`scripts/keyword_history.json`) | M to L | One engine, regional variants. Weak for two |
| 5 | **Cheat** ("I Doubt It") | 3 to 6 | 30 to 60 | Among the best-loved games in the YouGov survey | M | Only the next player may challenge. Hands travel readable in the payload, as in every game here |
| 6 | **Tonk** | 2 to 4 | 10 to 25 | Niche, shares Spades' audience | M | Reuses the meld validator |
| 7 | **Briscola** | 2 or 4 | 20 to 25 | Italy | S to M after Scopa | Same 40-card deck and art as Scopa; one deal is a whole game |

With eight games waiting, only the first of these belongs in near-term plans.

### 5.3 Not recommended

- **War.** No decisions; pointless over messages.
- **Blackjack and other casino games.** High demand (66), but simulated gambling would end the 4+ rating, and the sister app owns that ground.
- **Speed, Spit, Slapjack, Egyptian Rat Screw, Nerts.** Real-time; impossible with message passing.
- **Bridge, Canasta, Pinochle.** Long and complex for async play.
- **UNO, Phase 10, Skip-Bo.** Trademarks. Crazy 8s is the public-domain answer.

---

## Checks I could not make from here

1. Which string the notification banner shows for a move: `summaryText` ("Discarded Queen of Hearts") or the caption ("Your turn in Gin!"). If it is the first, the banner never says it is your turn.
2. Whether `$<participant UUID>` in template text resolves to a contact's name on other devices. Developer reports conflict, and one saw a phone number instead.
3. What a device without the app shows when the fallback bubble is tapped.
4. Whether a message sent from a player's second device reads as "from me" there (2.5's partial fix assumes it).
5. Whether an `MSSession` can be stored and reused (resume from the menu).
6. That iMessage is little used in Japan and Vietnam relative to other messengers; this is my understanding, not something I sourced.

## Sources

- Apple: [MSConversation](https://developer.apple.com/documentation/messages/msconversation), [MSMessageErrorCode](https://developer.apple.com/documentation/messages/msmessageerrorcode), [MSMessageLiveLayout](https://developer.apple.com/documentation/messages/msmessagelivelayout), [localParticipantIdentifier](https://developer.apple.com/documentation/messages/msconversation/localparticipantidentifier), [senderParticipantIdentifier](https://developer.apple.com/documentation/messages/msmessage/senderparticipantidentifier), [summaryText](https://developer.apple.com/documentation/messages/msmessage/summarytext)
- Apple Developer Forums: [URL length](https://developer.apple.com/forums/thread/60779), [participant names](https://developer.apple.com/forums/thread/52130)
- App Store: [GamePigeon](https://apps.apple.com/us/app/gamepigeon/id1124197642), [Cribbage for iMessage](https://apps.apple.com/us/app/cribbage-for-imessage/id6746084198), [Card Games for iMessage](https://apps.apple.com/us/app/id6757935828), [Plato](https://apps.apple.com/us/app/id1054747306), [Cribbage Pro](https://apps.apple.com/us/app/id409644287)
- [YouGov: how Americans feel about 30 card games](https://yougov.com/en-us/articles/45795-how-americans-feel-about-30-card-games)
- [The Bucknellian on GamePigeon](https://bucknellian.net/?p=131339)
- [iGeeksBlog: best iMessage games 2026](https://www.igeeksblog.com/best-imessage-games/)
- A search result cited an Android Authority report (October 2026) that Google Messages is building in-conversation games including Crazy 8s; the page refused my request, so I did not read it.
