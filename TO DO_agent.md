# DeckedOut — Agent To Do

Working file for auto-dev agents. Humans don't normally read this; be as technical as needed.

## How this file works
- Each `##` heading in the Features part matches a feature line in `TO DO.md` exactly (without the status text after " — ").
- Under a heading: ordered `- [ ]` / `- [x]` / `- [-]` tasks, nested as deep as needed, plus free-form `Notes:` bullets (context, file paths, gotchas).
- A task that can't start until a human task is done says so inline: `(needs 👤: <exact human task text>)`.
- A feature heading with only `Notes:` and no checkboxes hasn't been started. The agent that starts it writes the tasks.
- Everything under `# Reference` at the bottom is context only. Nothing there counts as a task.

## Project rules

**Adding a new card game** (Hearts, Euchre, Idiot, Vändtia, Scopa, Whot, Yaniv, Spades…): follow the shape Cribbage used. Read `docs/cribbage/README.md` and `docs/cribbage/SPEC.md` first as the worked example, then plan roughly this task sequence, adjusted to the game:
1. Write `docs/<game>/SPEC.md` — rules for every supported table size, payload shape, integration sites, UI, transcripts, menu/rules, l10n, verification. Detail later tasks depend on goes there, not in this file.
2. Pure scoring/rules engine, Foundation-only, verified by a standalone harness under `docs/<game>/tools/` (the scorer and engine harnesses in `docs/cribbage/tools/` are the model: named scenarios, fuzz across player counts, determinism, JSON round trip, replay equality).
3. V1 (1v1) and V2 (group chat) payloads plus a `<Game>Manager: ObservableObject, GameEngine, GroupChatCapable`, copying the structure of `Games/Golf/Logic/GolfGameManager.swift`.
4. App integration: add the `GameType` case and fill every site in `docs/cribbage/maps/menu-integration.md` §1 — some are compiler-caught, some are silent.
5. Game view, then transcript bubbles + invite chant, then main menu card/submenu + rules pages.
6. Localization across all 21 languages via `docs/cribbage/tools/l10n/` (`extract_new_keys.py`, `merge_strings.py`).
7. Simulator play-through verification, 1v1 and group join.

Also:
- The maps in `docs/cribbage/maps/` describe this codebase generally (manager contract, game-view anatomy, animation pipeline, transcripts, menu integration) — use them for any game, not just Cribbage.
- New `.swift` files and imagesets under `DeckedOut MessagesExtension/` are picked up automatically (synchronized folder). Don't edit `project.pbxproj`.
- Card art, title text and menu art are human work. Build with placeholders and add a `TO DO_human.md` task to replace them.
- Anything needing a real iMessage send can't be verified in the simulator without a signed-in account — see the Cribbage notes below.

---

# Features

## Cribbage
Notes:
- Handoff plan: `docs/cribbage/README.md` (tasks T1–T8, commands). Binding spec: `docs/cribbage/SPEC.md` (amendments A1–A25). Human vs human only: "Single Player" = 1v1 chat, no AI.
- New `.swift` files and imagesets under `DeckedOut MessagesExtension/` are picked up automatically (synchronized folder). Don't edit `project.pbxproj`.
- The simulator can't send iMessage extension content without a signed-in iMessage account ("Unable to Send… via satellite").
- [x] Hand-scoring engine `CribbageScorer` (exhaustively verified; do not modify)
- [x] T1: `CribbageEngine` hardened; the full engine harness passes (46M checks)
- [x] T2: V1/V2 payloads and `CribbageManager`
- [x] T3: App integration (`GameType.cribbage`, MessagesViewController, WinTracker)
- [x] T4: Game view implemented in SwiftUI (`Games/Cribbage/UI/`)
  - [x] T4a: Main menu card, deck-stack submenu, and invite compose verified on iPhone SE (3rd gen) + iPhone 13 mini simulators
- [x] T5: Transcript bubbles + invite chant implemented (invite chant verified on simulator)
- [x] T6: Main menu card/submenu + rules pages (builds green; submenu verified on simulator)
- [x] T7: Localization for 21 languages. Split into ordered subtasks (each: translate a batch, merge with `merge_strings.py`, rebuild):
  - [x] T7a: Reviewed the European cluster (da, de, de-CH, es, fi, fr, it, nb, nl, pl, pt-BR, pt-PT, sv, tr) of the 13 pre-translated keys in `docs/cribbage/l10n/stable_translations.json` — read correctly, no fixes needed. Added `comment`/`manual` metadata and merged all 13 into the catalog.
  - [x] T7b: Translate + merge the seat/crib/hand-label and discard-hint keys (e.g. `Opponent`, `Your Crib`, `Left Opponent's Hand`, `Choose 2 cards for your crib`, …)
  - [x] T7c: Translate + merge the pegging-callout and show-breakdown keys (e.g. `15 for 2`, `Pair for 2`, `Fifteens: %lld`, `Go for 1`, `His heels for 2`, …)
  - [x] T7d: Translate + merge the UI-button, sort-state, win-screen and transcript-label keys (e.g. `Crib`, `Skip`, `Dealt order`, `Skunk!`, `Double skunk!`, …)
  - [x] T7e: Translate + merge the VoiceOver-announcement and message-summary keys (the longest sentences, e.g. `%@ played %@. Count %lld.`, `Scored %lld in the show`, …)
  - [x] T7f: Rebuild, confirm the merges validate with no errors and no Cribbage key is missing a language (spot-check with a small script over `Localizable.xcstrings`) — done as part of T7e's verification: `merge_strings.py --dry-run` reported 0 errors, the MessagesExtension build stayed green with zero new warnings, and a spot-check script confirmed all 14 T7e keys have a non-empty value in all 21 languages
  - Notes:
    - Regenerate the working key list any time with: `python3 docs/cribbage/tools/l10n/extract_new_keys.py build/agent-dd "DeckedOut MessagesExtension/Localizable.xcstrings" --only-path-substring Cribbage` (needs an `xcodebuild` of the MessagesExtension scheme into `build/agent-dd` first, see README Commands). As of T7a this reported 78 new keys; 5 of them (`Cribbage`, `Cribbage game`, `Cribbage card game`, `Cribbage Invite`, `Cribbage Game Invite`) were already covered by T7a's merge, leaving ~73 across T7b–e.
    - T7b merged 26 keys: 6 seat names (`You`, `Opponent`, `Left/Right Opponent`, `Partner`, `Player %lld`), 3 score-board team labels (`Opponents`, `Your Team`, `Team %lld`), 6 `X's Crib` labels, 6 `X's Hand` labels, and 5 discard-hint sentences (`Choose N card(s) for ... crib`). ~47 keys remain across T7c–e.
    - T7c merged 17 keys: 10 pegging callouts (`15 for 2`, `31 for 2`, `Pair for 2`, `3 of a kind for 6`, `4 of a kind for 12`, `Run of %lld for %lld`, `Go`, `Go for 1`, `His heels for 2`, `Last card for 1`) and 7 show-breakdown lines (`Fifteens: %lld`, `Pairs: %lld`, `Runs: %lld`, `Flush: %lld`, `Nobs: %lld`, `Total: %lld`, `No points`). 30 keys remain across T7d–e (the other 47 - 17 minus the show-panel items `Starter`/`Next` which read as UI-button/label text and were left for T7d, matching its example list).
    - T7d merged 16 keys: 5 buttons/labels (`Crib`, `Skip`, `Next`, `Score`, `Starter`), a pair of Voice Control alt-phrasings (`Discard to crib`/`Send to crib`), 3 sort-state values (`Dealt order`, `Sorted by rank`, `Sorted by suit and rank`), 2 win-screen exclamations (`Skunk!`, `Double skunk!`), a version-mismatch notice (`Update the app to keep playing`), and 3 short VoiceOver hints (`Puts the selected cards in the crib.`, `Skips to the end of the animations.`, `Plays the raised card.`). 14 keys remain, all in T7e.
    - T7e merged the last 14 keys: 8 VoiceOver announcements (`%@ discarded to the crib.`, `%@ played %@. Count %lld.`, `%@. Cards: %lld`, `%@: %@`, `Can't play, the count would go over 31`, `Count %lld.`, `Count %lld. Last card: %@.`, `New hand: %@`, `Starter: %@.`, `You discarded to the crib.`, `You played %@. Count %lld.` — that's 11, plus 3 message summaries: `Discarded to the crib`, `Played %@ of %@`, `Scored %lld in the show`). Reused rather than re-coined wherever a prior key already had the vocabulary: `Discarded %@ of %@`'s verb/preposition pattern for `Played %@ of %@` (same per-language structure, swapped verb, kept the `%1$@`/`%2$@` positional refs so languages that reorder rank/suit still parse the right argument), `%@ of %@`'s "of" pattern for card names (passed in pre-localized, so these 14 keys never re-translate a card name themselves), `Starter`'s and `Last card for 1`'s existing words for "starter card"/"last card", and `The Show`'s per-language word for the counting phase (root of `Scored %lld in the show`) — reused again for `Count %lld.` in most languages, except it/pt where the show's word (`Il conteggio`/`A Contagem`) already collides with itself, so it/pt-BR/pt-PT pegging "count" got a distinct word (`Conta`/`Soma`) to keep the two concepts apart. `Crib` stayed the loanword/functional-term split established in T7b/T7c. Coined "count" (the running pegging total, distinct from the show's total) fresh per language where no anchor existed — one of the concepts most likely to need a native-speaker pass, along with "new hand"/"new deal" (`Ny deling`/`Neue Runde`/`Nuovo reparto`/etc.), which was deliberately translated as "new deal/round" rather than literally "new hand" to avoid colliding with the already-merged `Your Hand` key's word for "hand of cards held". Punctuation followed patterns already in the catalog: French gets a space before `:`/`;` (confirmed via the existing `Total : %lld`), Hindi sentence-final periods become `।` while colons stay literal `:` (confirmed via existing full-sentence rules text), Japanese/Chinese sentence-final periods become the fullwidth `。` (confirmed via existing Crazy 8s rules text) while colons stay the existing halfwidth `: ` already used throughout the catalog (e.g. `Total: %lld`). Korean's dynamic-subject sentences (`%@ played %@...`, `%@ discarded...`) use the honorific `님이` after the seat-name placeholder since it attaches the same way regardless of whether the interpolated name ends in a consonant or vowel — no existing catalog key had a Korean sentence with a dynamic subject to confirm this against, so it's a judgment call, not a reused pattern. None of T7e's translations have had native-speaker review, same standing caveat as T7b–d; this closes out T7's translation work, leaving only T7f (rebuild + validate, no new translation).
    - Reused established vocabulary rather than re-coining: "Crib" as loanword in the European cluster / functional term elsewhere, exactly per T7b/T7c's precedent (`किट्टी`/`ボーナス手札`/`보너스 패`/`прикуп`/`Bài Thưởng`/`奖励手牌`/`獎勵手牌`). Pulled the per-language word for "starter card" straight out of T7c's already-merged `His heels for 2` (e.g. de `Startkarte`, ja `スタート札`, ru `стартовая карта`) and the "rank"/"suit" vocabulary + "original order" phrasing out of the pre-existing shared key `Cycles between the original order, sorted by suit and rank, and sorted by rank.` (used by Gin/Crazy 8s/Cribbage) and the pre-existing `Rank` key, so `Sorted by rank`/`Sorted by suit and rank` match the wording players already see in that shared hint. `Update the app to keep playing` reuses the existing `New game!\nUpdate your app to play!` notice's per-language "update your app" phrasing.
    - `Skunk!`/`Double skunk!` have no equivalent term in any other language (checked: not even a loanword pattern like "Crib"), so — following the same choice already made for `Go`/`His heels`/`Nobs` (translate the *meaning*, don't transliterate the jargon) rather than the choice made for `Crib` (keep the noun as a loanword) — they're rendered as a plain escalating pair of "lopsided win!"/"total wipeout!" exclamations per language, since the win screen shows them as a neutral banner (`CribbageGameView.swift`'s `skunkText`, confirmed not player-perspective-specific). Not native-speaker reviewed, same caveat as T7b/T7c.
    - None of T7d's translations have had native-speaker review, same standing caveat as T7b/T7c.
    - Coined terms with no prior in-catalog precedent, reused from real card-game vocabulary where possible: `Pair`→Paar/Pareja/Coppia/对子/etc. (mirrors poker "pair" per language), `3/4 of a kind`→each language's actual poker term (Drilling/Brelan/Tris/Trinca/三条 for trips; Vierling/Carré/Poker/Kareta/四条 for quads — note Spanish and Italian "Póker"/"Poker" *is* the real word for four-of-a-kind in those languages, not a mistranslation), `Run`→each language's poker "straight" term (Straße/Suite/Scala/Escalera/顺子/Стрит/Kent/Sảnh), `Flush`→loanword where the poker scene borrows it (da/de/nl/sv/pt), native poker term elsewhere (Color/Couleur/Colore/Kolor/Renk/同花/Флеш), `Go`→each language's card-game "pass" term (Pass/Pas/Paso/Passe/パス/패스/过牌), matching how T7b/`Knock` translate for meaning rather than transliterate. `His heels` has no equivalent idiom anywhere, so it's rendered functionally as "Jack as starter card, for 2" per language (self-contained; doesn't depend on the not-yet-translated `Starter` key). `Nobs` similarly has no equivalent, rendered as "matching Jack" per language.
    - None of T7c's coinages have had native-speaker review — same caveat as T7b, flagged there for a future pass, especially fi/hi/ja/ko/ru/tr/vi and the invented collective plurals for "fifteens" (Fünfzehner/Quinzes/Quindicine/Piętnastki/etc. — some are real established cribbage terms in that language, e.g. German "Fünfzehner" and French/Portuguese "Quinzes"; others like Finnish `15:t` and Russian `Пятнадцатки` are original coinages).
    - "Crib" (the dealer's bonus hand) has no existing catalog precedent. Followed T7a's suggested approach: kept "Crib" as an untranslated capitalized loanword in da/de/de-CH/es/fi/fr/it/nb/nl/pl/pt-BR/pt-PT/sv/tr; used a short functional term elsewhere reusing each language's existing card-game vocabulary where one exists — hi "किट्टी" (kitty, the existing Hindi rummy term for a shared extra pile), ru "прикуп" (the standard Russian card-game term for a bonus/extra dealt pile, e.g. in preference/durak), zh-Hans/zh-Hant "奖励手牌"/"獎勵手牌" (bonus hand), ja "ボーナス手札" (bonus hand, echoing the existing 手札="hand of cards" term), ko "보너스 패" (bonus hand, echoing existing 패="hand of cards" term), vi "Bài Thưởng" (bonus cards). Also coined "dealer" per language since no prior key used it (e.g. de "Geber", da/nb "giver", ja "親" the standard Japanese card/mahjong dealer term, zh "庄家"/"莊家" the standard Chinese card/mahjong dealer term, ru "сдающий").
    - These 26 translations are original (no prior in-catalog string to crib from beyond the "opponent"/"hand"/"card" vocabulary already established by Golf/Gin/Crazy 8s keys like `Waiting for opponent`, `Sort hand`, `%lld cards`). They have NOT been reviewed by a native speaker — unlike T7a's stable_translations.json batch, which was reviewer-passed. A future task should give these the same native-speaker review T7a gave the European cluster, especially fi/hi/ja/ko/ru/tr/vi where grammatical gender, possessive suffixes, and loanword conventions are easy to get subtly wrong.
    - The extraction script filters by filename substring "Cribbage", so keys added to shared files without "Cribbage" in the name (`RulesView.swift`, `MainMenuView.swift`, `WinTracker.swift`, `MessagesViewController.swift`) never show up in its output even though the compiler does extract them — that's why T7a's 8 "manual" keys (`Cribbage Rules`, `Let's Play Cribbage!`, `Your turn in Cribbage!`, `I won in Cribbage!`, `You won in Cribbage!`, `Joined Cribbage!`, `The Play`, `The Show`) had to be merged by hand with `"manual": true` instead of relying on the extractor.
    - No existing keys/games have a translated term for "crib" (the dealer's bonus hand) to reuse — grepped the catalog, nothing hits. Suggested approach for T7b to stay consistent: keep "Crib" as an untranslated loanword in da/de/de-CH/es/fi/fr/it/nb/nl/pl/pt-BR/pt-PT/sv/tr (mirrors how "Cribbage" itself stayed untranslated in those languages in `stable_translations.json`); use a short descriptive/functional term rather than a literal transliteration in hi, ja, ko, ru, vi, zh-Hans, zh-Hant (house style elsewhere favors meaning over transliteration, e.g. "Knock" → 敲牌/노크/Постучать) — not binding, just avoids re-deriving it.
- [x] T7g: Translated + merged the 4 Cribbage rules-page descriptions across 21 languages (`docs/cribbage/l10n/t7g_build.py`; reused the crib/starter/dealer/count/Go vocabulary from T7b–e; CJK text uses fullwidth punctuation; no native-speaker review, same caveat as T7b–e)
- [ ] T4b–e: Play through discard, pegging, show panel, and win screen on simulator; fix any issues (needs 👤: Set up a way to actually send iMessage games: two simulators signed into sandbox Apple IDs with iMessage, or two real devices. Right now sending an invite fails with "Unable to Send", so nothing past the invite can be tested. Once it works, note how here.)
- [ ] T5 verification: mid-game and game-over transcript bubbles render correctly (needs 👤: Set up a way to actually send iMessage games: two simulators signed into sandbox Apple IDs with iMessage, or two real devices. Right now sending an invite fails with "Unable to Send", so nothing past the invite can be tested. Once it works, note how here.)
- [ ] T8: Full simulator play-through, 1v1 + group join (needs 👤: Set up a way to actually send iMessage games: two simulators signed into sandbox Apple IDs with iMessage, or two real devices. Right now sending an invite fails with "Unable to Send", so nothing past the invite can be tested. Once it works, note how here.)

## Spades (4 players)
Notes:
- Spec: `docs/spades/SPEC.md` (v1, single-pass — not amendment-reviewed like Cribbage's). Human vs human only, no AI.
- Fixed at exactly 4 players/2 partnerships. **No V1 (1v1) payload exists for this game** — it's V2-only by design (see SPEC §0); don't build a sender/receiver state type.
- Reuses `docs/cribbage/maps/*.md` (general to any game) and `docs/cribbage/tools/l10n/*.py` (general-purpose) directly — no `docs/spades/maps/` or `docs/spades/tools/l10n/` needed.
- Task sequence follows the project rules' new-game recipe (top of this file), adapted to Spades' V2-only scope:
- [x] S1: Write `docs/spades/SPEC.md` (engine rules incl. bidding/trick/scoring math spelled out precisely, payloads, manager, integration sites, UI, transcripts, menu/rules/assets, l10n, verification)
- [x] S2: Pure engine `SpadesEngine.swift` (`Games/Spades/Logic/`) per SPEC §2, verified by a standalone harness under `docs/spades/tools/engine-harness/` (model: `docs/cribbage/tools/engine-harness/`) — named scenarios (made bid, set, nil made, nil broken, sandbag penalty, game-ending hand, spades-can't-lead edge case, all-spades forced lead), fuzz of 2000+ games, determinism, JSON round trip, replay equality
  - Notes:
    - `SpadesEngine.swift` was already present (uncommitted, from an earlier interrupted run) and matched SPEC §2 closely; this task built the harness against it and fixed two real bugs the harness's invariant checks surfaced: (1) `SpadesTable.actor`'s `.playing` case returned a bogus non-nil seat once a hand's 13th trick had just been won but scoring hadn't run yet (all hands empty, `currentTrick` still holding stale slots) — now returns `nil` in that case, per SPEC §2.4's "whenever actor != nil, that actor has a legal decision" invariant. (2) The file's own `SplitMix64` PRNG (marked `private`) still collided with `CribbageEngine.swift`'s internal `SplitMix64` at the real Xcode build (exit 65, "invalid redeclaration") — `private`/`fileprivate` does *not* relax Swift's top-level redeclaration check the way the SPEC's own comment assumed; renamed to `SpadesSplitMix64`.
    - Engine harness lives at `docs/spades/tools/engine-harness/` (`run.sh`, `tests/{Support,Scenarios,Fuzz,main}.swift`), modeled directly on Cribbage's. No `Shims.swift`/`Payload.swift` yet — those cover `SpadesV2GameState`/the manager, which doesn't exist until S3; S2's harness only compiles `CardDef.swift` + `SpadesEngine.swift`.
    - `docs/spades/tools/engine-harness/run.sh --games 2000` passes clean: 71.9M checks, 0 failures (scenarios + fuzz, ~170s). Fuzz bidding uses a rough hand-strength heuristic (count of A/K/Q, nilBid only when that's 0) rather than true random 1-13 bids — pure-random bidding makes team bids average ~14 against 13 available tricks, so hands get set almost every time and the score random-walks for hundreds of hands before reaching 500. The heuristic keeps games converging in the SPEC's expected range (~27 hands avg across 2000 games) but is not skilled play, so occasional outliers run long (max observed: 162 hands in one 2000-game run) — the harness's own `maxHands` sanity check is set to 200 to allow for that without masking genuine non-termination (which the loop's own `history`/`handNumber` runaway guard, capped well above that, would still catch and fail on).
    - Two `SpadesTable` fields worth remembering for later tasks: `bags[team]` has no fixed upper bound between hands — the sandbag check in `scoreHand` fires at most once per hand, so a single hand with a very large overtrick count can leave the counter `>= 10` until the *next* hand's check catches the remainder (matches SPEC §2.2's stated behavior, don't "fix" this into a `while` loop). `SpadesHandResult` doesn't carry the sandbag penalty as its own field — it's only visible as a discrepancy between `bagsAfter` and `bagsBefore + bagPoints`.
- [x] S3: V2 payload (`SpadesV2GameState`, `Games/Spades/Logic/SpadesGameState.swift`) and `SpadesManager` (`Games/Spades/Logic/SpadesGameManager.swift`) per SPEC §3
  - Notes:
    - Modeled on `CribbageManager` (not Golf's): identity-tagged step queue, `newestSent` last-sent guard, mid-turn stash tagged by `turnNumber`. Payload adds `schemaVersion`/`requiresUpdate` like Cribbage's (SPEC §3.1 shows none; SPEC updated). `PendingStep` is nested in `SpadesManager` because Cribbage already owns the top-level `PendingStep`. `mySeat` starts `nil` (watchers), not 0.
    - No `lastMoveSummary`: MVC's generic caption fallback covers Spades (`discardPile` is `[]`). No VoiceOver announcements yet (S5). `phase` reports `.idlePhase` until `lobbyIsFull`; `perform` also refuses while a seat is empty.
    - Added `GameType.spades` here (the manager's send/join callbacks need it) and, because that breaks five exhaustive switches, the S4 sites that compile without new views: MVC `createGame`/`sendGameMove` win+turn captions/`sendJoinMessage`/`loadGameStateToMemory`, `MainMenuView` `titleTextName`/`artName` (asset names only; the assets don't exist yet), `RulesView` (Spades falls into the `.unknown` title/pages until S7). MVC `decideTranscriptView` returns the generic "Error loading match data." for `.spades` until S6.
    - The manager itself has no automated test (only the engine has a harness); it's exercised in S9.
- [x] S4: App integration — `GameType.spades` and every site in SPEC §4 / `docs/cribbage/maps/menu-integration.md` (some compiler-caught, some silent); compiling placeholder views with final init signatures so S5/S6 can proceed
  - [x] S4a: Non-menu sites — `presentGameView` branch, `SpadesRootView`/`SpadesGameView` placeholders (`Games/Spades/UI/`), `WinTracker.totalWins`, `GameCenterManager.Achievement.firstWinSpades` + sync + `reportWin` from `SpadesManager.revealGameEndIfNeeded`, `DeckInviteChantGame.spades` (placeholder `["SPADES"]`), placeholder `SpadesDefault` transcript template image
  - [x] S4b: Menu sites in `MainMenuView` — `availableGames` entry, submenu switch case, send-reminder/`cardsAnimatedAway` gates (`.golf`-style checks at ~1394/1544/1569 and Gin/C8s check at ~1501) learning `.spades`, and a compiling placeholder `spadesSubmenuView` (S7 does the real design and assets); keep `backButton` reset in sync (`spadesSubmenuView` just returns `cribbageSubmenuView`; the pulse gate learned `.spades`; no other per-game gates existed for Cribbage-style games; `backButton` needed no change)
  - Notes:
    - Partly done in S3: `GameType.spades`, MVC create/caption/join/load sites, `MainMenuView` `titleTextName`/`artName`, and `RulesView` placeholders.
    - `decideTranscriptView`'s `.spades` case is still the generic error text; S6 replaces it with the V2-only invite/V2 branch (no legacy view).
    - Cribbage never got a `GameCenterManager` achievement/sync line (only Spades did in S4a) — not part of Spades work.
    - `SpadesDefault.png` is a generated placeholder (four white cards with spades on felt, 1080×720 RGB); `spadesArt`/`spadesTitleText` imagesets don't exist yet (S7 builds placeholders; `GameLogoCard` skips missing layers silently).
    - The `DeckInviteChant` spades page is 6 wide, which only fits a 5-wide lead (en/da/tr are 4-wide leads); S6 must size it per locale.
- [x] S5: Game UI (`Games/Spades/UI/`) per SPEC §5 — split into ordered subtasks:
  - [x] S5a: Static table — `SpadesGameView` layout, `SpadesOpponentsView` (partner tinted, bid label, to-act ring), `SpadesTrickView`, `SpadesPlayerHandView` (tap plays, illegal cards dimmed), `SpadesScoreBoardView` (2 lanes, tricks/bid line, bag badge), `SpadesText.swift`, rules button, skip button, waiting/update/win overlays, and a minimal step driver that only commits each step after its SPEC §5.3 dwell (no flying cards)
  - [x] S5b: `SpadesBidSheetView` — 1–13 picker plus Nil, confirm gated on `pendingBid != nil`, shown in the utility row during `.biddingPhase` (SPEC §5.1/§5.2 item 4)
  - [x] S5c: Step animations — replaces the minimal dwell-only driver in `SpadesGameView.animate`:
    - [x] S5c-1: Frame registry (`SpadesFrameSlot`, `SpadesViewComponents.swift`), flying cards for `.played`, glow + trick sweep to the winning team's scoreboard marker for `.trickWon`
    - [x] S5c-2: Opponent bid badge pop for `.bid`, staggered deal-in for `.newDeal` (hand + opponent fans)
  - [x] S5d: Hand-results panel for `.handScored` (SPEC §5.4; tap to advance, VoiceOver waits for Next) and the polished win screen (the S5a `WinScreenView` with the score line already satisfies SPEC §5.5)
  - Notes:
    - S5d: `SpadesHandResultsOverlay.swift` mirrors `CribbageShowOverlay` (panel takes the tap, `Next` button under VoiceOver, 2.6s dwell). The driver commits `.handScored` first (the scoreboard's gain float plays), then presents; a following `.newDeal` clears the panel in its own commit, otherwise (`.gameWon`) `presentResults` fades it. `SpadesManager.handResultsContent` (`SpadesText.swift`) must run before the commit because the sandbag penalty is inferred from `displayTable.bags`. New unextracted strings for S8: `Next`, `Made %lld, %@`, `Set, %@`, `+%lld bags`, `Nil made, %@`, `Nil broken, %@`, `Bags reset, %@`, `Bid %lld · Took %lld`, `Bags: %lld` (the last also exists in the scoreboard). Build-checked only; S9 covers layout on small phones.
    - S5c-1 reuses Cribbage's `CribbageCardAnchor`, `reportsCribbageAnchor` and `CribbageSpace` (anchors share the `cribTable` coordinate space); `SpadesFrameSlot` cases carry a seat instead of the SPEC's bare Int (`opponentSlot(seat:index:)`, `trickSlot(seat:)`) plus `teamLane(relativeTeam:)`, the glyph in each scoreboard lane that a won trick shrinks into. Trick-slot cards now use `.transition(.identity)` because the flight lands exactly there. A watcher's own-seat fan has no anchors, so its plays launch from the trick slot itself. Build-checked only; flight positions/timing need the S9 visual pass.
    - S5c-2: the bid label in `SpadesOpponentsView` is now a capsule badge with a scale+opacity transition, popped by committing `.bid` inside `commit(_:)`'s spring. The deal-in needed no new code: hand and fan cards already carry `CribbageDealEntrance` (staggered on appear), so committing `.newDeal` through `commit(_:)` is enough because the hands are empty after the last trick. Build-checked only; S9 covers how it looks.
    - S5a reuses Cribbage's `CribbageSeatStyle` (team colour/glyph), `CribbageDealEntrance` and `RotatedHandLayout` rather than copying them. Team 0 (viewer's) is red/circle, opponents blue/square.
    - S5a's `SpadesRootView` is unchanged: `WaitingOverlayView` inside the game view carries the "waiting for players" count (`game.waitingForPlayers`), which is enough for the SPEC's lobby sub-state; only `needsToJoin` uses `JoinGameView`.
    - S5b is an inline horizontal chip strip (Nil, 1–13) plus a "Bid" confirm button beside the rules button, not a modal sheet. Build-checked only, like S5a. New unextracted strings for S8: `Bid`, `Confirms your bid.`, `Confirm`, `Confirm bid` (`Nil` and `Bid %lld` reuse S5a keys).
    - The S5a strings (`Bid %lld`, `Nil`, `%lld/%lld`, `Current trick`, `%lld to %lld`, …) all carry `comment:`s but aren't in `Localizable.xcstrings` yet — S8 extracts them.
    - Not verified on a simulator: no in-game state is reachable without an iMessage account (see the human blocker), so S5a was only build-checked. S9 covers the visual pass, including whether 13 face-down cards per opponent fit their third of the width.
- [x] S6: Transcripts + invite chant (`Games/Spades/TranscriptViews/`) per SPEC §6 — V2-only (no Legacy view)
  - Notes:
    - `SpadesTranscriptInvite`/`InviteHand`/`V2`/`PlayerHand` mirror Cribbage's; MVC `decideTranscriptView`'s `.spades` case now picks invite vs V2 by `seats.contains(unclaimedSeat)` (undecodable data still gets the generic error). The transcript hand is the viewer's remaining cards sorted like the game view; a watcher sees just the score line, and the game-over bubble omits it. Build-checked only, no simulator send.
    - Chant: the default `["SPADES"]` (one 6-wide page) suits the 5-wide Latin leads; the 4,4 leads (en, da, tr) use `[" SPA", "DES!"]`; ja `スペード`, ko `스페`/`이드`, zh `" 黑桃"` fit their leads. de/nl/nb/sv/fi/es/pt/fr/it/pl/ru keep the English glyphs `SPADES` (S8 should check each language's actual Spades name still splits within the width rule).
    - New unextracted strings for S8: `Let's Play Spades!`-family are already in MVC; new here are `Spades`, `Spades game`, `Spades Invite`, `Spades Game Invite`, `Spades card game`, `Your Team %lld · Opponents %lld`, `Team %lld %lld · Team %lld %lld`. `I won in Spades!`/`You won in Spades!`/`Your turn in Spades!` reuse the MVC keys.
- [x] S7: Menu card/submenu + rules pages per SPEC §7 — placeholder art/title-text/transcript-template assets (final art is a HUMAN task) so the build stays visually complete
  - Notes:
    - The submenu is Cribbage's deck stack (`spadesSubmenuView` returns `cribbageSubmenuView`, hidden hand-size picker) — that is the SPEC §7.1 design, so no separate view. `availableGames`, the send-reminder gate and the title/art names were already done in S3/S4.
    - Rules: `RulesView` has a `.spades` title ("Spades Rules") and 4 pages per SPEC §7.2. Page 1 reuses `colored.square.stack.3d.up` (no spade-stack custom symbol exists) and page 3 uses SF `suit.spade.fill`. New unextracted strings for S8: `Spades Rules`, `Bidding`, and the four page descriptions (`The Deal`, `The Play`, `How to Win` already exist).
    - Placeholder assets: `gameCardArtElements/spadesTitleText.imageset` (stacked bold-serif "Spades" top-left + rotated copy, English only — no zh/ko/ru variants yet) and `spadesArt.imageset` (a single dark spade glyph), both 682×1023 RGBA; `SpadesDefault.png` was S4a. Built with PIL, not visually checked in the running app.
- [x] S8: Localization across 21 languages per SPEC §8, using the existing `docs/cribbage/tools/l10n/` scripts — split into ordered subtasks (entries live in `docs/spades/l10n/`, built by a `sNx_build.py` per batch, merged with `merge_strings.py`, then rebuild):
  - [x] S8a: 5 caption keys (`Let's Play Spades!`, `Your turn in Spades!`, `I won in Spades!`, `You won in Spades!`, `Joined Spades!`, merged `manual`), 4 Voice Control labels (`Spades game`, `Spades card game`, `Spades Invite`, `Spades Game Invite`), and the bid/trick vocabulary (`Bid`, `Bid %lld`, `Nil`, `Confirm`, `Confirm bid`, `Confirms your bid.`, `Current trick`, `No cards played`, `Can't play this card`)
  - [x] S8b: hand-results, scoreboard and transcript keys (13 keys, `docs/spades/l10n/s8b_build.py`)
  - [x] S8c: Spades rules keys (`Spades Rules`, `Bidding`, 4 page descriptions; `docs/spades/l10n/s8c_build.py`), rebuilt, spot-check found no Spades key missing a language, and the `DeckInviteChant` Spades forms were localized to fit each lead's width
  - Notes:
    - Re-list what's still missing with `extract_new_keys.py build/agent-dd "DeckedOut MessagesExtension/Localizable.xcstrings"` after an `xcodebuild` into `build/agent-dd`. Filtering with `--only-path-substring Spades` misses `RulesView.swift`/`MessagesViewController.swift` keys, so run it unfiltered.
    - S8b rendered "bags" (sandbags) as each language's *overtricks* term where one exists (de Überstiche, es sobrebazas, nl overslagen, sv/nb överstick/overstikk, fr plis en trop, ja オーバートリック, zh 超墩 …) instead of a literal "bag", since sandbag has no equivalent outside English; `Made`/`Set` reuse the bid word with achieved/failed verbs (fr `Chute` is the bridge term for a failed contract). `%lld/%lld` is identical in every language. No native-speaker review, same caveat as S8a.
    - S8a used the catalog's existing suit word (`Spades` key: Pik, Picas, Espadas, Пик…) as the game name so captions match the menu title, inflected where the language needs it (ru `Пики/Пиках/Пикам`, fi `Pata/Padassa/Pataan`, tr `Maça'da/Maça'ya`). Vocabulary picks: bid = bridge/whist term per language (de Gebot, fr Annonce, ru Заказ, es Puja, ja ビッド, zh 叫牌 …), trick = de Stich, fr Pli, it Presa, es Baza, nl Slag, pl Lewa, ru Взятка, zh 墩 …, nil = each language's "zero/null" (`Nil` is kept as ニル/닐 in ja/ko). No native-speaker review, same caveat as Cribbage's T7b–e; the game-name choice (suit word vs. English "Spades") is the likeliest to want a second opinion, e.g. de/fr/it players often say "Spades".
    - S8c: game name in the rules text is the suit word (`Spades` key), "bags" → overtricks, Nil/bid/trick words reused from S8a/S8b; no native-speaker review, same caveat. Chant: each language's suit word now, unaccented and centred in its lead's width (de/pl ` PIK `, da `SPAR`, nb ` SPAR`, fi ` PATA`, es `PICAS`, fr `PIQUE`, it `PICCHE`, sv `SPADER`, nl `SCHOP`/` PEN `, pt `ESPA`/`DAS`, ru ` ПИКИ`); tr keeps ` SPA`/`DES!` (the Turkish `Maça` has a cedilla, ruled out), hi/vi fall back to the English chant like the other games. Build-checked only — not seen on a simulator.
    - The 4 Cribbage rules-page descriptions in `RulesView.swift` are still uncatalogued; tracked as Cribbage T7g.
- [ ] S9: Simulator play-through verification — invite, 4 joins, a full hand (bid → play → results → next deal), win screen (needs 👤: Set up a way to actually send iMessage games: two simulators signed into sandbox Apple IDs with iMessage, or two real devices — same blocker already logged under Cribbage's T4b-e/T5/T8)


## Hearts
Notes:
- Spec: `docs/hearts/SPEC.md` (v1). Human vs human only, no AI. Fixed at 4 players, everyone for themselves (no partners); **V2-only, no V1 payload** — same scope as Spades. It is "Spades with a different rules core": every H-task starts by copying the Spades sibling file (`Games/Spades/...`) and changing only what SPEC says differs.
- Hearts-specific: a pass phase before play (3 cards left/right/across/hold by `handNumber % 4`, chosen one seat at a time in `passOrder`), 2♣ leads, first-trick no-points rule, hearts-broken (Q♠ doesn't break), moon = shooter 0 / others +26, lowest score wins at ≥100 (tie for lowest keeps dealing). 4-lane scoreboard, no partner tint.
- Message volume is high (~200–450 per game); `HeartsTable.winningScore` is one constant if a shorter game is chosen (see HUMAN).
- Placeholders needed: `heartsArt`, `heartsTitleText`, `HeartsDefault` (PIL, like Spades S4a/S7).
- H-tasks follow the project rules' new-game recipe:
- [x] H1: Write `docs/hearts/SPEC.md`
- [x] H2: Pure engine `HeartsEngine.swift` (`Games/Hearts/Logic/`) with a standalone harness under `docs/hearts/tools/engine-harness/` (2000-game fuzz passes, 24.6M checks, 0 failures; real-project build clean)
  - Notes:
    - Harness mirrors Spades': `run.sh [--games N]`, `tests/{Support,Scenarios,Fuzz,main}.swift`; only compiles `CardDef.swift` + `HeartsEngine.swift`. Fuzz makes one game in four use a greedy seat so moon shots occur (60 moons in 500 games) and reports tie-for-lowest continuations (~14 in 500 games).
    - `passes[seat]` is a copy of the chosen cards; they stay in `hands` until the exchange (SPEC §2.4 amended). `trickNumber` hits 13 transiently, only inside the last `trickWon` step before scoring.
    - Message volume measured: ~600 per game (~52 per hand, ~11.5 hands avg), higher than SPEC §0's 200-450 guess; the length decision in HUMAN still stands.
    - Hold hands (`handNumber % 4 == 3`) deal straight into `.playing` with the 2♣ holder leading; verified by a scenario that plays to hand 3.
    - `HeartsSplitMix64` is `private` and distinctly named; the full extension build had no redeclaration clash.
- [x] H3: V2 payload (`HeartsV2GameState`, `HeartsGameState.swift`) and `HeartsManager` (`HeartsGameManager.swift`) per SPEC §3, incl. `pendingPass`/`togglePassCard`/`confirmPass`, plus the `GameType.hearts` integration sites that compile without new views
  - Notes:
    - Copied from the Spades files and changed per SPEC §3: `passingPhase`, `pendingPass`, `passDirection`/`passTargetSeat`, `scores`/`myScore`, `receivedCardIDs` (the viewer's exchange cards until trick 0 ends), win = `winningSeat == mySeat`. `partnerSeat`/`myTeam` are gone; `acrossOpponentSeat` added. Ace is 14 in `displayedPlayerHand`'s sort.
    - `GameType.hearts` and its MVC sites (create/win/turn/join captions, `loadGameStateToMemory`) plus `MainMenuView` `titleTextName`/`artName` (assets don't exist until H7) landed here; `RulesView` treats Hearts as `.unknown` until H7. MVC `decideTranscriptView`'s `.hearts` is the generic error until H6; `presentGameView` has no Hearts branch until H4a (needs `HeartsRootView`).
    - `revealGameEndIfNeeded` records the `WinTracker` win but does NOT call `GameCenterManager.reportWin(firstWin: .firstWinHearts)` yet: the achievement case doesn't exist until H4a, which must add that call.
    - The `< 4000` payload-size check (SPEC §3.3) is not automated; do it when H9/verification runs.
- [x] H4: App integration per SPEC §4 — compiling placeholder views with final init signatures so H5/H6 can proceed
  - [x] H4a: Non-menu sites — `presentGameView` branch, `HeartsRootView`/`HeartsGameView` placeholders (`Games/Hearts/UI/`), `WinTracker.totalWins`, `GameCenterManager.Achievement.firstWinHearts` + sync + `reportWin` from `HeartsManager.revealGameEndIfNeeded`, `DeckInviteChantGame.hearts`, placeholder `HeartsDefault` transcript image
    - Notes:
      - `HeartsDefault.png` is a generated placeholder (four white cards with hearts on felt, 1080×720, PIL). The chant default `["HEARTS"]` is 6 wide, fine only for 5-wide leads; English has `[" HEA", "RTS!"]`, and da/tr (4,4 leads) plus the non-Latin locales still use the default until H6/H8 size them.
      - The `deckedout.first_win.hearts` achievement is not created in `GameCenterResources.gamekit` or App Store Connect (Spades' isn't either); `report` for it is a no-op until it exists (see HUMAN).
  - [x] H4b: Menu sites in `MainMenuView` — `availableGames`, submenu case (`heartsSubmenuView` returns `cribbageSubmenuView`), pulse gate learned `.hearts`
- H5 notes:
  - H5a-1 files are copies of the Spades siblings. `HeartsSeatStyle` (in `HeartsViewComponents.swift`) gives all four seats their own colour/glyph (red circle, blue square, gold triangle, green diamond), since `CribbageSeatStyle` only has three. The across seat is named `Opponent` (existing key), so no partner naming.
  - The Q♠ mark on the opponent badge is NOT built: `HeartsTable` only tracks `handPoints`, and 13 hearts vs. Q♠ can't be told apart from it. H5c can track who took Q♠ from the `.trickWon` events in the view if wanted.
  - New unextracted strings for H8: `Opponent` (across; existing Cribbage key), `Points this hand: %lld`, `Received in the pass`; the rest reuse Spades/Cribbage keys (`Current trick`, `No cards played`, `Can't play this card`, `Score`, `%@ of %@`, `%@: %@`, `%@. Cards: %lld`, `You`, `Left/Right Opponent`, `Player %lld`).
  - H5a-2: `HeartsGameView` is the Spades view minus the results panel, flying-card layer and bid bar (the utility row is a bare spacer until H5b's pass bar). Taps in the pass phase go to `game.play`, which refuses them; H5b replaces that. `hiddenFromEnd` is passed `[:]`, and `anchors` is recorded but unread until H5c. Win screen line: the winner's total alone if the viewer won (`%lld points`), else `%lld to %lld` (winner, viewer); both new-comment strings are unextracted for H8, as is the `Update the app to keep playing` reuse. Build-checked only.
  - H5b: `HeartsPlayerHandView` takes `selectedCardIDs` (selected cards rise 16pt, VoiceOver `.isSelected`); `HeartsGameView.onTap` routes to `togglePassCard` in `.passingPhase`, else `play`. Raised cards = `pendingPass` plus the viewer's locked-in `passes[seat]`, so a passed hand stays raised until the exchange. `HeartsPassBarView` (direction text + `n/3` confirm button) fills the utility row; a "Waiting to pass…" label shows when passing is open but it isn't the viewer's turn. Hold hands never enter `.passingPhase` (engine deals straight to play), so no extra handling. New unextracted strings for H8: `Pass 3 cards left`, `Pass 3 cards right`, `Pass 3 cards across`, `Waiting to pass…`, `Pass`, `Confirm`, `Confirm pass`, `%lld of 3 selected`, `Passes the selected cards.`, `Selected to pass`. Not seen on a simulator (needs the iMessage blocker); H9 covers layout on small phones.
- [x] H5: Game UI (`Games/Hearts/UI/`) per SPEC §5:
  - H5d note: `HeartsManager.handResultsContent(id:result:)` (`HeartsText.swift`) builds four rows (viewer first: seat name, `%lld points` captured, delta, new total) plus a moon headline/subheadline; the driver mirrors Spades' (commit `.handScored` so the scoreboard tallies, then present; tap/2.6s/VoiceOver `Next`; `.newDeal` clears it). New unextracted strings for H8: `Next` (existing key), `%lld points` (also the win line), `%@ shot the moon!`, `Everyone else +26`. Not seen on a simulator (iMessage blocker); H9 covers it.
  - H5c-2 note: no `passZone` anchor was needed (the case was removed): an opponent's pass flies from the end of its fan to the middle of the target's fan (or the viewer's hand) and fades, and those cards stay hidden in the fan (`hiddenSeatCards`) until `.exchanged` clears them. The viewer's own pass has no flight: the cards stay raised (H5b) until the exchange. The Q♠ pulse lives in `HeartsPointsBadge` and fires on any +13 jump in a seat's hand points (only the Q♠ makes a trick worth that), so it covers both the opponent and scoreboard badges. Not seen on a simulator (iMessage blocker); H9 covers it.
  - H5c-1 note: the `.played`/`.trickWon` flights are the Spades ones with `.scoreLane(seat:)` as the sweep target; the winner's `HeartsPointsBadge` already springs when its count changes at the commit, so the point-badge bump needs no extra code, and `.newDeal`'s deal-in already works through `CribbageDealEntrance`. Not seen on a simulator (iMessage blocker); H9 covers it.
  - [x] H5a: Static table — split into two subtasks:
    - [x] H5a-1: Component views (`HeartsViewComponents`, `HeartsText`, `HeartsTrickView`, `HeartsPlayerHandView` play mode + received-card marker, `HeartsOpponentsView` with `HeartsPointsBadge`, 4-lane `HeartsScoreBoardView`); build-checked, not yet on screen
    - [x] H5a-2: `HeartsGameView` layout wiring those views, rules/skip buttons, waiting/update/win overlays, dwell-only step driver (copy `SpadesGameView`; `.passed`/`.exchanged` just dwell, `.handScored` dwells 2.6s without a panel until H5d)
  - [x] H5b: Passing — hand pass-selection mode, `HeartsPassBarView`, hold-hand handling (build-checked only)
  - [x] H5c: Step animations — split into two subtasks:
    - [x] H5c-1: `.played` flights and `.trickWon` glow + sweep to the winner's `scoreLane` (flying-card layer, hidden-source state, copied from `SpadesGameView`; build-checked only)
    - [x] H5c-2: opponents' `.passed` flights (3 face-down cards slide toward the target's fan and fade), Q♠ heavier badge pulse (build-checked only)
  - [x] H5d: Hand-results panel with moon headline; win screen score line (`HeartsHandResultsOverlay.swift`; the win score line already existed from H5a-2; build-checked only)
- [x] H6: Transcripts + invite chant (`Games/Hearts/TranscriptViews/`; `decideTranscriptView` `.hearts` branch wired; build-checked only)
  - Notes:
    - Copies of the Spades transcript files. Score line is `You %lld · Low %lld` (a watcher without a seat sees `Low %lld`); win = `winningSeat == viewerSeat`. New unextracted strings for H8: `Low %lld`, `You %lld · Low %lld`, `Hearts`, `Hearts game`, `Hearts card game`, `Hearts Invite`, `Hearts Game Invite`, `Joined: %lld / %lld` (existing).
    - The `DeckInviteChantGame.hearts` case and English form (`[" HEA", "RTS!"]`) already existed from H4a; other locales still fall back to the default `["HEARTS"]` until H8 sizes them per lead width.
- [x] H7: Menu card/submenu + rules pages per SPEC §7 — placeholder `heartsArt`/`heartsTitleText` imagesets
  - Notes:
    - The submenu (deck stack), `availableGames` entry, gates and title/art names already existed from H3/H4b. H7 added the `RulesView` `.hearts` title and 4 pages (SPEC §7.2) and the placeholder assets `heartsTitleText.imageset` (stacked Times Bold "Hearts" + 180° copy, English only) and `heartsArt.imageset` (one red heart), built with PIL; `HeartsDefault` was H4a. Build-checked only. New unextracted strings for H8: `Hearts Rules`, `Passing`, and the four page descriptions (`The Deal`, `The Play`, `How to Win` titles already exist).
- [x] H8: Localization across 21 languages per SPEC §8 (`docs/hearts/l10n/`, `hNx_build.py` per batch, merge with `merge_strings.py`, rebuild) — split into ordered subtasks:
  - [x] H8a: 5 caption keys (merged `manual`), 4 Voice Control labels, and the 10 passing keys (`Pass`, `Pass 3 cards left/right/across`, `Confirm pass`, `Passes the selected cards.`, `%lld of 3 selected`, `Selected to pass`, `Received in the pass`, `Waiting to pass…`); `docs/hearts/l10n/h8a_build.py`
  - [x] H8b: hand-results and score-line keys (6 keys: `%@ shot the moon!`, `%lld points`, `Everyone else +26`, `Low %lld`, `You %lld · Low %lld`, `Points this hand: %lld`; `docs/hearts/l10n/h8b_build.py`)
  - [x] H8c: rules keys (`Hearts Rules`, `Passing`, the 4 page descriptions; `docs/hearts/l10n/h8c_build.py`), `DeckInviteChantGame.hearts` forms localized per lead width, rebuilt, spot-check found no Hearts key missing a language
  - Notes:
    - H8a used the suit word (`Hearts` key) as the game name, inflected where needed (ru `Червы/Червах/Червам`, fi `Hertta/Hertassa/Herttaan`, tr `Kupa'da`), following Spades S8a; exceptions: pl uses the real game name `Kierki` (`Kier` alone isn't grammatical there), vi mirrors Spades' `Bài Bích` as `Bài Cơ`, fr uses the plural `Cœurs`. "Pass" (hand cards over) is each language's give/hand-over verb, not the `Go` skip-turn word (fr `Donner`, since `Passer` is already `Skip`). No native-speaker review, same caveat as Spades S8.
    - Re-list what's still missing with `extract_new_keys.py build/agent-dd "DeckedOut MessagesExtension/Localizable.xcstrings"` after an `xcodebuild` into `build/agent-dd`; after H8a it reports 12 keys, all in H8b/H8c.
    - H8b: "shot the moon" keeps the idiom where the language has one (de `den Mond geschossen`, it `sparato alla luna`, ja `ムーンシュート`, ko `슈팅 더 문`, zh `射月`), and is phrased without a gendered verb after the seat name in pl/ru (`Strzał w księżyc: %@!`, `%@ — выстрел в Луну!`). `Low` is the lowest total at the table (`Niedrig`/`Mínimo`/`最低`…); the score line uses positional `%1$lld`/`%2$lld` like `%lld to %lld`, with `Du`/`Sinä`/`Tú`… as the subject. `%lld points` is ru `Очки: %lld` (avoids Russian number-case agreement). No native-speaker review, same caveat as H8a. After H8b the extractor lists only the 6 H8c keys (`Hearts Rules`, `Passing`, 4 page descriptions).
    - H8c: rules title is `<Hearts word> Rules` like S8c (pl `Zasady Kierek`, hi `पान के नियम`); `Passing` is each language's card-exchange noun (de `Das Weitergeben`, es `Pasar cartas`, fr `Les échanges` since `Passer` is Skip, pt `A Troca de Cartas`); the four descriptions reuse S8c's trick/follow-suit wording and H8b's shoot-the-moon phrasing. Chant: 6-wide-or-less single pages (de ` HERZ`, nl `HARTEN`, fi `HERTTA`, fr `COEURS`, it `CUORI`, pl `KIERKI`, pt `COPAS`, tr `KUPA`, ru `ЧЕРВЫ`, ja `ハート`, ko `하트`, zh ` 紅心`/` 红桃`); da/nb `HJER`/` TER`, sv `HJAR`/` TER`, es `CORA`/`ZONES` split; hi/vi use the English chant. Build-checked only, not seen on a simulator; no native-speaker review.
- [ ] H9: Simulator play-through — invite, 4 joins, pass, a full hand, results, next deal, win screen (needs 👤: Set up a way to actually send iMessage games: two simulators signed into sandbox Apple IDs with iMessage, or two real devices — same blocker already logged under Cribbage's T4b-e/T5/T8)

## Euchre (4 players)
Notes:
- Spec: `docs/euchre/SPEC.md` (v1). Human vs human only, no AI. Fixed at 4 players, 2 partnerships (seat % 2, partner across); **V2-only, no V1 payload**, same scope as Spades/Hearts. It is "Spades with a different rules core, plus Hearts' one-seat-at-a-time pre-play phases": every E-task starts by copying the Spades sibling file (`Games/Spades/...`) and changing only what SPEC says differs.
- Euchre-specific: 24-card deck (9-A), 5-card hands, up-card + 3-card kitty, two bidding rounds (order up / name trump), dealer pickup + discard, going alone (partner sits out, 3-card tricks), right/left bowers (left bower counts as trump — every suit comparison uses `effectiveSuit`), first to 10 points, thrown-in hand when all pass twice (no stick-the-dealer).
- Placeholders needed: `euchreArt`, `euchreTitleText`, `EuchreDefault` (PIL, like Hearts H7/H4a).
- E-tasks follow the project rules' new-game recipe:
- [x] E1: Write `docs/euchre/SPEC.md`
- [x] E2: Pure engine `EuchreEngine.swift` (`Games/Euchre/Logic/`) with a standalone harness under `docs/euchre/tools/engine-harness/` (2000-game fuzz passes, 13.6M checks, 0 failures; real-project build clean)
  - Notes:
    - Harness mirrors Spades': `run.sh [--games N]`, `tests/{Support,Scenarios,Fuzz,main}.swift`; only compiles `CardDef.swift` + `EuchreEngine.swift`. Fuzz cycles three bidding temperaments (timid/balanced/bold) so throw-ins (~4/game), alone hands, dealer-sits-out and lone marches all occur, and cross-checks every trick winner and every legal-play set against an independent colour-based reference (`referenceWinner`/`referenceEffectiveSuit` in `Support.swift`). ~14 hands and ~236 messages per random-play game (real play scores faster; still inside SPEC §3.3's estimate range).
    - Snapshot quirks E3+ should know: the 4th pass of a round is snapshotted with `passesThisRound == 4` (the round change follows as its own step); the `.called` snapshot has trump/maker/alone set but the phase still `.biddingRound1/2` and the dealer's hand not yet 6; a `.trickWon` step that isn't last carries the full un-cleared `currentTrick`. `actor` returns nil once `trickNumber == 5` and for `.gameOver`. A sitting-out seat keeps its 5 cards in `hands` for the whole hand. `EuchreTable.euchreStrength`, `sameColorSuit`, `isRightBower`/`isLeftBower` are static helpers the UI can reuse for trump-aware hand sorting.
- [x] E3: V2 payload (`EuchreV2GameState`, `EuchreGameState.swift`) and `EuchreManager` (`EuchreGameManager.swift`) per SPEC §3, incl. `pendingAlone`/`pendingDiscard` actions, plus the `GameType.euchre` sites that compile without new views
  - Notes:
    - Copied from the Hearts files. `TurnPhase` is `animationPhase/biddingPhase/discardPhase/playPhase/idlePhase/gameEndPhase`; actions `pass()`, `call(_:)` (sends `pendingAlone`, then clears it; `pass()` also clears it), `selectDiscard(_:)` (toggles `pendingDiscard`), `confirmDiscard()`, `play(_:)`. Derived: `myTeam`, `partnerSeat`, `isDealer`, `trumpSuit`, `makerSeat`, `viewerIsSittingOut`, `teamScores`/`myTeamScore`/`opponentTeamScore`, and a trump-aware `displayedPlayerHand` (trump suit first, left bower second-highest). Win = `winningTeam == myTeam`.
    - `GameType.euchre` and its MVC sites (create/win/turn/join captions, `loadGameStateToMemory`) plus `MainMenuView` `titleTextName`/`artName` (assets don't exist until E7) landed here; `RulesView` treats Euchre as `.unknown` until E7. MVC `decideTranscriptView`'s `.euchre` is the generic error until E6; `presentGameView` has no Euchre branch until E4a (needs `EuchreRootView`).
    - `revealGameEndIfNeeded` records the `WinTracker` win but does NOT call `GameCenterManager.reportWin` yet: `firstWinEuchre` doesn't exist until E4a, which must add that call (there's a comment marking the spot).
    - The `< 4000` payload-size check (SPEC §3.3) is not automated; do it when E9/verification runs. `pendingAlone`'s toggle and the bid/discard bars are E5c.
- [x] E4: App integration per SPEC §4 — compiling placeholder views with final init signatures
  - [x] E4a: Non-menu sites — `presentGameView` branch, `EuchreRootView`/`EuchreGameView` placeholders (`Games/Euchre/UI/`), `WinTracker.totalWins`, `GameCenterManager.Achievement.firstWinEuchre` + sync + `reportWin` from `EuchreManager.revealGameEndIfNeeded`, `DeckInviteChantGame.euchre`, placeholder `EuchreDefault` transcript image
    - Notes:
      - `EuchreDefault.png` is a generated placeholder (four white cards showing a J of each suit on felt, 1080×720, PIL). The chant default is `["EUCHRE"]` (6 wide, fine only for 5-wide leads); English has `[" EUC", "HRE!"]`, and da/tr (4,4 leads) plus the non-Latin locales still use the default until E6/E8c size them.
      - The `deckedout.first_win.euchre` achievement is not created in `GameCenterResources.gamekit` or App Store Connect; `report` for it is a no-op until it exists (see HUMAN). `MainMenuView` still has no `.euchre` menu sites until E4b.
  - [x] E4b: Menu sites in `MainMenuView` — `availableGames`, submenu case (`euchreSubmenuView` returns `cribbageSubmenuView`), pulse gate learned `.euchre` (build-checked only; the menu card shows no art until E7's `euchreArt`/`euchreTitleText` exist)
- [x] E5: Game UI (`Games/Euchre/UI/`) per SPEC §5:
  - [x] E5a: Component views (`EuchreViewComponents`, `EuchreText`, `EuchreTrickView`, `EuchrePlayerHandView`, `EuchreOpponentsView` with maker/dealer badges, 2-lane `EuchreScoreBoardView`) — build-checked
    - Notes:
      - Copied from the Spades siblings. `EuchrePlayerHandView` takes `selectedCardIDs` (discard pick, raised by `selectionRise`) and `isSittingOut`; its `lift` stays 12 but the frame adds `selectionRise` headroom, so E5b sizes the hand row with both statics. `EuchreScoreBoardView.Lane` is `(id, label, score, tricks?)`; build lanes from `game.laneLabel`, `teamScores`, and `game.tricksTaken(forTeam:)`. `EuchreFrameSlot` already has `kittySlot`/`upCard` for E5c/E5d. The opponent plate's badge slot shows only the maker's trump capsule for now; the transient "Pass" pill (E5d) needs event-driven state, since the table doesn't record who passed. A sitting-out seat's fan is dimmed to 0.3 (the slide-away is E5d). Unextracted strings for E8a: `Alone`, `Trump %@`, `Trump %@, alone`, `Selected`, `%lld of %lld`, `Tricks: %lld`, plus the seat/lane/trick strings copied from Spades.
  - [x] E5b: `EuchreGameView` layout wiring those views, rules/skip buttons, waiting/update/win overlays, dwell-only step driver (build-checked only)
    - Notes:
      - Copied from `SpadesGameView`. The driver commits each step then dwells per SPEC §5's table (`.trickWon` glows `winningSeat` 0.5s before committing); no flights, badges or results panel yet. The utility row has rules + skip and a spacer where E5c's bid/discard bars go. Hand taps route to `selectDiscard` in `.discardPhase`, else `play`; `pendingDiscard` feeds `selectedCardIDs`. `anchors` is recorded but unused until E5d; the opponents view gets `hiddenFromEnd: [:]` and the hand `hiddenCardIDs: []`, both for E5d to drive. The win line reuses Spades' `"%lld to %lld"` key. Until E5c a viewer can't bid or discard (no bars), so the placeholder is not playable end to end.
  - [x] E5c: Bidding UI — split into two subtasks:
    - [x] E5c-1: `EuchreBidBarView` (Pass, Order up / three suit buttons, Go alone toggle), `EuchreDiscardBarView`, both wired into the utility row (build-checked only)
      - Notes:
        - The dealer's discard mode itself already existed (E5b routes hand taps to `selectDiscard`). Non-dealers get a "Dealer is discarding…" label in the utility row. New unextracted strings for E8a: `Pass`, `Order up`, `Order up %@`, `Name %@`, `Makes this suit trump.`, `Go alone`, `Applies to your next call.`, `Alone`, `No`, `Order it up`, `Choose a card to discard`, `Discard`, `Discards the selected card.`, `Confirm`/`Confirm discard`, `Dealer is discarding…`. `Pass` collides with Hearts' key of the same text (a different meaning there: hand cards over), so E8a must check the existing translation suits Euchre's "decline" sense.
    - [x] E5c-2: `EuchreUpCardView` — kitty stack + face-up up-card in the trick area during bidding (`kittySlot`/`upCard` anchors), persistent trump badge (suit glyph + maker seat) once trump is set (build-checked only)
      - Notes:
        - `EuchreUpCardView.swift` holds `EuchreUpCardView` and `EuchreTrumpBadge`, both overlaid on `EuchreTrickView` in `EuchreGameView` (badge at the trick area's top-leading corner, which the four card slots leave free). The kitty shows in `.biddingRound1/2` and `.dealerDiscard`; the up-card only in the two bidding rounds (face up in round 1, flipped face down and shifted aside in round 2), so nothing is drawn once trump is named. The pickup/discard flights are E5d: the kitty/up-card anchors are recorded (`.kittySlot`, `.upCard`) but unread until then. The dealer's card back is used for the kitty. New unextracted strings for E8a: `Up-card`, `Turned down`; the badge's VoiceOver reuses `Trump %@`/`%@: %@`.
  - [x] E5d: Step animations — split into ordered subtasks:
    - [x] E5d-1: `.played` flights (hand/fan → trick slot) and `.trickWon` glow + sweep to the winning team's lane (build-checked only)
      - Notes:
        - Copied from `SpadesGameView`: `flyingCards`, `hiddenPlayerCardIDs`/`hiddenSeatCards`/`hiddenTrickSeats`, `flyingCardLayer`, `flyToTrick`, `sweepTrick`, all wired into the opponents/trick/hand views' existing hide parameters. A sitting-out seat's `nil` slot in `.trickWon` is skipped by the `compactMap`, so lone hands sweep three cards. Flight positions/timing need the E9 visual pass.
    - [x] E5d-2: `.pickedUp` (up-card flies to the dealer's fan) and `.discarded` (one face-down card from the dealer's fan/hand to the kitty) flights; `.upCardTurnedDown` already flips/shifts inside `EuchreUpCardView` (build-checked only)
      - Notes:
        - `flyPickup`/`flyDiscard` in `EuchreGameView` copy `flyToTrick`'s shape. `EuchreUpCardView` gained `hidesUpCard` so the static up-card vanishes while the flight is up. The pickup lands on the dealer's last existing fan slot (or the viewer's last hand card), and the sixth card then appears at the commit with its normal deal entrance; the viewer's sorted hand may make that landing spot only approximate. The discard flies `step.after.kitty.last` face down to the `kittySlot` anchor; the kitty stack then fades because it isn't drawn in `.playing`. Positions/timing need the E9 visual pass.
    - [x] E5d-3: Badges and banners — transient "Pass" pill on `.passed`, `.called` trump-badge pop + sit-out partner's fan slides back, "Everyone passed" banner on `.thrownIn` (build-checked only)
      - Notes:
        - `passingSeat`/`showsThrownInBanner` are game-view state set inside `commit(_:)` and cleared after the dwell (and in `clearTransientState`). `EuchreOpponentsView` takes `passingSeat` and shows the pill in the badge slot; the viewer has no plate, so their own pass shows no pill. The sit-out fan now also shrinks and lifts (not just dims), animated by the `.called` commit's spring. The banner sits over the trick area. New unextracted strings for E8a: `Pass` (already listed; the pill reuses the same key with a Euchre-specific comment), `Everyone passed`. Look and timing need the E9 visual pass.
  - [x] E5e: Hand-results panel (`EuchreHandResultsOverlay`) and win screen score line (build-checked only)
    - Notes:
      - Copied from Spades' overlay/driver: one headline block (`Euchred!`/`March!`/`Alone march!`/`Made it`, plus `<maker>: Trump <suit>[, alone]`) over two team rows (glyph, label, `+points`, `Tricks: n`, `Total: n`); tap/2.6s dwell/VoiceOver `Next`, and `.newDeal` clears it. `EuchreManager.handResultsContent(id:result:)` is in `EuchreText.swift`. The win-screen score line already existed from E5b. New unextracted strings for E8b: `Euchred!`, `March!`, `Alone march!`, `Made it`, `Tricks: %lld`, `Total: %lld` (existing Cribbage key), `Next` (existing); `Trump %@[, alone]` and `%@: %@` reuse E5a keys. Look and timing need the E9 visual pass.
- [x] E6: Transcripts + invite chant (`Games/Euchre/TranscriptViews/`; `decideTranscriptView` `.euchre` branch wired; build-checked only)
  - Notes:
    - Copies of the Spades transcript files. `EuchreTranscriptPlayerHand.contents` sorts like `EuchreManager.displayedPlayerHand` (trump first, bowers high); a sitting-out viewer or watcher sees no fan. The score line reuses Spades' `Your Team %lld · Opponents %lld` / watcher `Team %lld %lld · Team %lld %lld` keys, with the named trump suit as a small white-disc glyph beside it. New unextracted strings for E8: `Euchre`, `Euchre game`, `Euchre card game`, `Euchre Invite`, `Euchre Game Invite`, plus the score-line keys with Euchre-specific comments.
    - Chant: only English (`[" EUC", "HRE!"]`) has a sized form; da/tr (4,4 leads) and non-Latin locales still use the default `["EUCHRE"]` until E8c.
- [x] E7: Menu card/submenu + rules pages per SPEC §7 — placeholder `euchreArt`/`euchreTitleText` imagesets, `RulesView` `.euchre` title and 4 pages
  - Notes:
    - The submenu (deck stack), `availableGames` entry, gates and title/art names already existed from E3/E4b. E7 added the `RulesView` `.euchre` title and 4 pages (SPEC §7.2; page 2 uses SF `suit.spade.fill`, page 3 `suit.club.fill`) and the placeholder imagesets `euchreTitleText` (stacked Times Bold "Euchre" + 180° copy, English only) and `euchreArt` (one dark "J"), built with PIL; `EuchreDefault` was E4a. Build-checked only. New unextracted strings for E8c: `Euchre Rules`, `Choosing Trump`, and the four page descriptions (`The Deal`, `The Play`, `How to Win` titles already exist).
- [x] E8: Localization across 21 languages per SPEC §8 (`docs/euchre/l10n/`, `eNx_build.py` per batch, merge with `merge_strings.py`, rebuild) — split into ordered subtasks:
  - [x] E8a: caption keys (merged `manual`), Voice Control labels, bidding/discard keys (29 keys; `docs/euchre/l10n/e8a_build.py`)
    - Notes:
      - Euchre's decline `Pass` got its own key `euchre.pass` (`LocalizedStringResource` `EuchreManager.passLabel` in `EuchreText.swift`, used by the bid bar and the pill) because Hearts' `Pass` key is translated as "hand cards over"; its values are the existing `Go` (skip-turn pass) words, plus a hand-added `en` value "Pass" in the catalog (`merge_strings.py` only writes the 21 target languages, so an id key needs that extra step).
      - The game name "Euchre" stays untranslated everywhere (grammar-adapted only where needed: fi `Euchressa/Euchreen`, tr `Euchre'de`). Trump words: da/nb/sv trumf, de Trumpf, es triunfo, fi valtti, fr atout, it briscola, ja 切り札, ko 으뜸패, nl troef, pl atut, pt trunfo, ru козырь, tr koz, vi chủ bài, zh 将牌/將牌. `Order up` = "have the dealer pick it up" in each language (no established term). Dealer words follow Cribbage's keys. No native-speaker review.
      - `Trump %@`, `Trump %@, alone`, `%lld of %lld`, `Tricks: %lld` moved to E8b as score-line/plate keys; the extractor (`extract_new_keys.py build/agent-dd ... --only-path-substring Euchre`) now lists exactly those 4 plus the 4 headlines.
  - [x] E8b: hand-results and score-line keys (8 keys; `docs/euchre/l10n/e8b_build.py`; extractor now reports 0 new Euchre keys)
    - Notes:
      - `Euchred!` has no equivalent outside English, so (like Spades' `Set`) it is the failed-contract word per language and `March!` is "all five tricks"; trump/trick words reuse E8a/S8a (hi uses तुरुप). `%lld of %lld` is positional (hi `%2$lld में से %1$lld`, vi `trên`, fr `sur`, CJK/fi/tr/pl-style `/`). No native-speaker review, same caveat as E8a.
  - [x] E8c: rules keys (`Euchre Rules`, `Choosing Trump`, 4 page descriptions; `docs/euchre/l10n/e8c_build.py`), `DeckInviteChantGame.euchre` forms localized per lead width, rebuilt, spot-check found no Euchre key missing a language
    - Notes:
      - Rules titles keep "Euchre" untranslated in every script (like E8a's captions); "euchred" stays `'euchred'`/`Euchred` inside the win text. "Bower" has no equivalent: kept as a loanword with the jack described beside it (ja ライトバウアー, ko 라이트 바워, zh 右鲍尔/右鮑爾, ru правый бауэр, hi दायाँ बाउर). de/da/nb/sv add "(Rot/Schwarz)"-style hints because their word for "colour" is also the suit word. Chant: da/tr `[" EUC", "HRE!"]` (4,4 leads), ja `ユーカー`, ko `유커`, zh `尤克牌` (transliterations sized to their leads), everything else (incl. ru) keeps `["EUCHRE"]` (6 wide, within one of the 5-wide leads), hi/vi use the English chant. Build-checked only; no native-speaker review, same caveat as E8a/E8b.
- [ ] E9: Simulator play-through — invite, 4 joins, bidding, discard, a full hand, results, next deal, alone hand, throw-in, win screen (needs 👤: Set up a way to actually send iMessage games: two simulators signed into sandbox Apple IDs with iMessage, or two real devices — same blocker already logged under Cribbage's T4b-e/T5/T8)
- Notes:
  - E1: SPEC decisions worth remembering: the dealer skips pickup/discard when their partner orders up alone (dead up-card); the up-card stays in `upCard` while turned down (round 2's `legalCalls` needs its suit); a discard is appended to `kitty`; team scores are indexed by `seat % 2`. Message volume is estimated ~100-200 per game.

## Idiot
Notes:
- Spec: `docs/idiot/SPEC.md` (v1). Human vs human only, no AI. **2-5 players**, everyone for themselves, shedding game (3 face-down + 3 face-up + 3 hand; 2 resets, 10 burns, four of a kind burns; last player with cards is the Idiot). **V2-only, no V1 payload**, even for a 1v1 chat (2-seat lobby). Same app shape as Hearts/Euchre (copy `Games/Hearts/...`) but the seat count varies, so nothing may hard-code 4 and the UI lays out 1-4 opponents.
- Placeholders needed: `idiotArt`, `idiotTitleText`, `IdiotDefault` (PIL, like Hearts H7/H4a).
- Watch the payload size: the table holds every card twice (`table` + `turnStartTable`) including the stock and 3 blind cards per seat, so a 5-seat start is the worst case in the app. Measure it in I3 (SPEC §3.3).
- I-tasks follow the project rules' new-game recipe:
- [x] I1: Write `docs/idiot/SPEC.md`
- [x] I2: Pure engine `IdiotEngine.swift` (`Games/Idiot/Logic/`) with a standalone harness under `docs/idiot/tools/engine-harness/` (4000-game fuzz over 2-5 players passes, 30.6M checks, 0 failures; real-project build clean)
  - Notes:
    - Harness mirrors Hearts': `run.sh [--games N]` (N per player count and per style, default 500), `tests/{Support,Scenarios,Fuzz,main}.swift`; compiles only `CardDef.swift` + `IdiotEngine.swift`. Two fuzz styles: uniform random legal decisions (long tail, up to ~12.5k decisions in a 4p game, ~650-800 messages avg) and an 80% lowest-rank-first bias (~85-135 messages avg, the realistic length). Pure lowest-first cycles forever, hence the 80%.
    - Snapshot quirks I3+ should know: `currentSeat` inside a decision's steps still names the seat that just acted (the next actor is folded into the final step only, as in Hearts), so anything reading `after.actor` mid-decision must use the last step. A blind card gets `.blindFlipped` (with the card already on the pile) instead of `.played`; `.drew` is only emitted for 1-3 cards. The Idiot is appended to `finishOrder` with no event, right after `.gameOver`'s state change. Swap turns can run straight into play (the last seat's `.ready` emits `.playBegan`, and that seat may be the first player).
    - Public helpers for the UI: `idiotStrength(_:)`, `IdiotTable.isSpecial(_:)`, `legalCards(forSeat:)`, `legalPlayRanks(forSeat:)`, `mustPickUp(forSeat:)`, `zoneInPlay(forSeat:)`, `requirement`, `nextSeat(after:)`, `isOut(_:)`.
- [x] I3: V2 payload (`IdiotV2GameState`, `IdiotGameState.swift`) and `IdiotManager` (`IdiotGameManager.swift`), payload-size measured (worst case 1786 URL chars, 2-5 seats), plus the `GameType.idiot` sites that compile without new views
  - Notes:
    - Copied from `HeartsGameManager.swift`. `tap(_:zone:)` covers swap and play selection (tapping a raised card plays the raise); `confirmSelection()`, `playBlind(index:)`, `pickUp()`, `ready()` are the other actions. Views read `displayTable`, `phase`, `viewerZone`, `legalCardIDs`, `mustPickUp`, `canPlayBlind`, `opponentSeats` (clockwise from the viewer), `displayedPlayerHand` (ace-high sort), `displayPlayerHasWon`/`displayOpponentHasWon` (the viewer is or isn't the Idiot). Seat naming lives in `IdiotText` (I5a), not the manager, as Hearts does.
    - Harness now also compiles `IdiotGameState.swift` with `tests/Shims.swift` and runs `tests/Payload.swift` (size at 2-5 seats for a full swap turn and a play chain, round trips, tolerant decoding).
    - MVC sites done: `GameType.idiot`, `createGame`, win/turn/join captions, `loadGameStateToMemory`, plus `MainMenuView` title/art names and `RulesView` placeholders. `decideTranscriptView` `.idiot` is an error-text placeholder until I6. Win caption is Hearts' "I won/You won in Idiot!" (the sender is always the second-to-last player out, never the Idiot); I4a still decides whether the Idiot's side needs its own caption. `reportWin(firstWin: .firstWinIdiot)` waits for I4a's achievement case; `presentGameView` is I4a.
    - Still open for I4a: `WinTracker.totalWins` "Idiot", `Achievement.firstWinIdiot`, `DeckInviteChantGame.idiot`, `IdiotDefault` image (the new captions reference it; a missing image just yields nil).
- [x] I4: App integration per SPEC §4 — compiling placeholder views with final init signatures
  - [x] I4a: Non-menu sites — `presentGameView` branch, `IdiotRootView`/`IdiotGameView` placeholders, `WinTracker.totalWins`, `GameCenterManager.Achievement.firstWinIdiot` + sync + `reportWin`, `DeckInviteChantGame.idiot`, placeholder `IdiotDefault` transcript image; decide the Idiot's game-over caption (SPEC §4.5)
    - Notes:
      - `IdiotDefault.png` is a generated placeholder (four cards showing the reset 2 and burn 10 on felt, 1080×720, PIL over the Euchre image). Chant default `["IDIOT"]` (5 wide); English has `[" IDI", "OT!!"]`; da/tr (4,4 leads) and the non-Latin locales still use the default until I6/I8 size them.
      - Game-over caption decision (SPEC §4.5): no "I lost" caption is needed. The seat that goes out second to last sends the game-over message, so the sender is never the Idiot; the existing "I won/You won in Idiot!" captions stand.
      - `reportWin(firstWin: .firstWinIdiot)` is wired in `IdiotManager.revealGameEndIfNeeded`; the achievement doesn't exist in App Store Connect / `GameCenterResources.gamekit` yet (HUMAN), so it's a no-op. `MainMenuView` still has no `.idiot` sites until I4b.
  - [x] I4b: Menu sites in `MainMenuView` (`availableGames`, submenu case, pulse/send-reminder gates)
    - Notes:
      - Added `MenuGame(type: .idiot, title: "Idiot")` to `availableGames`, an `idiotSubmenuView` (reuses `cribbageSubmenuView`, per SPEC §7.1 — no hand-size picker, seat count comes from the chat), the `.idiot` case in the top-level submenu switch, and `.idiot` in the `cardsAnimatedAway` pulse gate. `titleTextName`/`artName` already had `.idiot` cases from I4a; grepping every `.euchre`/`.spades`/`.hearts` site in `MainMenuView.swift` confirmed no other site needed it. Menu card shows no art yet (I7's `idiotArt`/`idiotTitleText`). Build-checked only (no simulator UI pass — that's I9, blocked on the iMessage-send blocker).
- [x] I5: Game UI (`Games/Idiot/UI/`) per SPEC §5 — split into ordered subtasks:
  - [x] I5a: Component views (`IdiotViewComponents`, `IdiotText`, `IdiotStacksView`, `IdiotTableView` stock+pile, `IdiotOpponentsView` for 1-4 opponents, `IdiotPlayerHandView` play mode) — build-checked only, not wired into `IdiotGameView` yet (I5b)
    - Notes:
      - `IdiotFrameSlot` (in `IdiotViewComponents.swift`) matches SPEC §5's list exactly: `playerCard(Int)`, `playerUp(Int)`, `playerBlind(Int)`, `opponentSlot(seat:index:)`, `opponentUp(seat:index:)`, `opponentBlind(seat:index:)`, `pile`, `stock`. `IdiotSeatStyle` extends `HeartsSeatStyle`'s 4 colours/glyphs to 5 (adds purple `pentagon.fill`) since Idiot seats 2-5.
      - `IdiotText.seatName` covers all of 2-5 players per SPEC §3's vocab (`You`, `Opponent`, `Left/Right Opponent`, `Player %lld`): at 5 players the two middle seats (no immediate-neighbor relation to the viewer) fall back to `Player %lld` even though they're seated, not just watching — there's no directional word for them and the spec's vocab list doesn't add one.
      - `IdiotStacksView` is one reusable view for both the viewer's own 3+3 stack (`isViewer: true`, interactive via `onTapFaceUp`/`onTapFaceDown`) and each opponent's, scaled down and non-interactive, inside `IdiotOpponentsView`. The face-up row is drawn in a `ZStack` offset above the face-down row (not a true per-slot pairing, since the engine doesn't track which face-down slot a face-up card originally sat on) so it reads as 3 piles.
      - `IdiotTableView.requirementText` shows the raw `idiotStrength` number (`"%lld or higher"`, 3-14) rather than a rank name — a literal reading of SPEC §8's listed key `%lld or higher` (not `%@ or higher`), so a Jack/Queen/King/Ace threshold shows as 11/12/13/14 rather than the rank name. Worth a second look in I5b/I9 if that reads as confusing next to the pile's actual top card.
      - `IdiotOpponentsView` layout: ≤3 opponents (2-4 player games) lay out in one `HStack`; 4 opponents (5-player games) use two rows of two (`VStack` of two `HStack`s) for the spec's "2x2 grid". `IdiotFaceDownFan` (opponent hand) is visually capped at 8 cards with a `+N` badge — a new pattern, since Hearts/Euchre/Spades never exceed their fixed starting hand size but Idiot hands grow via draws/pickups.
      - New unextracted strings for I8: `Face-down cards`, `Draw pile`, `Discard pile`, `Any card`, `%lld or higher`, `Place %lld`. Reused existing keys (no new catalog entries needed): `Selected`/`Can't play this card` (Euchre/Hearts), `You`/`Opponent`/`Left Opponent`/`Right Opponent`/`Player %lld` (Cribbage/Hearts), `%@ of %@`/`%@: %@`/`%@. Cards: %lld` (shared card-name/VoiceOver keys).
      - Real `xcodebuild` (Debug/iphonesimulator, `CODE_SIGNING_ALLOWED=NO`) is green with zero warnings; not seen on a simulator (no wiring yet, and the iMessage-send blocker applies to actual play regardless).
  - [x] I5b: `IdiotGameView` layout wiring those views, rules/skip buttons, waiting/update/win overlays, dwell-only step driver
    - Notes:
      - Found already implemented (uncommitted) at the start of this run, from an interrupted prior session; verified it matches this task's scope (layout, `layoutScale` for small phones, `utilityButtonSection`, `playerZone`, `statusOverlay`, dwell-only `runSteps`/`animate`/`commit` step driver — no flights yet, that's I5d), rebuilt clean with zero warnings, and committed as-is.
      - `DeckedOut MessagesExtension/Themes/StoreManager.swift` also had uncommitted changes at the start of this run (a `consumableHandler` signature rework, unrelated to Idiot and not referenced by any caller in this codebase — likely stray WIP from another task). Left uncommitted and untouched; a future run should investigate and either finish/commit or discard it.
  - [x] I5c: Swap phase (`IdiotModeBarView` swap hint + Ready, tap hand then face-up) and play-mode multi-card selection, Play button, Pick up button, blind-slot taps
    - Notes:
      - The multi-card selection, Play/Pick up/Ready/blind actions were already implemented in `IdiotGameManager.swift` (`tap`, `confirmSelection`, `playBlind`, `pickUp`, `ready`) from I3/I4 — this task was the UI: `IdiotModeBarView.swift` (new file) switches on `game.phase`/`canPlayBlind`/`mustPickUp` to show the swap hint + Ready button, the "Play n cards" confirm (green, disabled at 0), the "Pick up the pile" button (`Color.lossRed` tint, distinct from the green confirm styling), the blind-phase hint, or (new) a "Waiting for %@…" note reusing `IdiotText.seatName` when it's another seat's turn mid-game — replaces the `Spacer` placeholder in `IdiotGameView.utilityButtonSection`. Modeled on `HeartsPassBarView`/`EuchreBidBarView`/`EuchreDiscardBarView`'s bar styling.
      - `IdiotGameView.playerZone` now wires the viewer's `IdiotStacksView` with `selectedFaceUpIDs`/`dimmedFaceUpIDs` (new computed properties, mirroring `dimmedCardIDs`/`selectedHandCardIDs` but scoped to `viewerZone == .faceUp`) and `onTapFaceUp`/`onTapFaceDown` (routing to `game.tap(_:zone:)` and `game.playBlind(index:)`), so face-up play-mode selection and blind-slot taps now reach the manager; previously only the hand fan was wired.
      - New unextracted strings for I8 (beyond §8's list): `Ready`, `Ends your swap turn.`, `Play %lld cards`, `Plays the raised cards.`, `Pick up`, `Tap a face-down card` (already listed), `Waiting for %@…` (already listed).
      - `xcodebuild` Debug/iphonesimulator, `CODE_SIGNING_ALLOWED=NO`, green with zero warnings (one unrelated toolchain notice, "Metadata extraction skipped, no AppIntents.framework dependency found", present on every build of this target regardless of code changes). Not seen on a simulator — no in-game state is reachable without the iMessage-send blocker (I9).
      - `DeckedOut MessagesExtension/Themes/StoreManager.swift` still has the same uncommitted stray WIP noted at I5b (a `consumableHandler` signature rework, unrelated to Idiot, no caller in this codebase). Left uncommitted and untouched again this run; still needs a future run to investigate and either finish/commit or discard.
  - [x] I5d: Step animations — split into ordered subtasks:
    - [x] I5d-1: `.played` flights (hand/face-up → pile, fanned slightly for multi-card plays)
      - Notes:
        - `IdiotGameView.swift`: added the Euchre-style flight-layer state (`flyingCards`, `transientID`, `hiddenPlayerCardIDs`, `hiddenPlayerFaceUpIDs`, `hiddenSeatCards`, `hiddenSeatFaceUpIDs`), `flyingCardLayer`, `newFlyingCard`/`updateFlyingCard`, `launchAnchor(for:seat:zone:)`, and `flyToPile(_:from:zone:pending:)` (handles 1-4 same-rank cards at once, spread ±6pt/±6° around the pile anchor); `restartStepDriver` now clears it via `clearTransientState()`. `commit` gained Euchre's `alongside changes:` closure.
        - `IdiotOpponentsView`/`IdiotGameView.playerZone` now thread `hiddenFaceUpIDs`/`hiddenFromEnd`/`hiddenCardIDs` into `IdiotStacksView`/`IdiotPlayerHandView` (those views already accepted the params, unwired until now).
        - Opponent hand-fan launch anchors for a multi-card play use `handCount - cards.count + index` (distinct trailing slots) rather than Euchre's single `count - 1` slot, since Idiot can play up to 4 cards from one zone at once.
        - `IdiotTableView`'s `hidesPileTop` param is still unused — it's for `.reset`/`.burned`/`.pickedUp` (I5d-3/I5d-4), not `.played`.
        - Real `xcodebuild` (Debug/iphonesimulator, `CODE_SIGNING_ALLOWED=NO`) is green with zero warnings. Not seen on a simulator (iMessage-send blocker, I9).
    - [x] I5d-2: `.drew` flights (stock → hand, 1-3 cards) and `.pickedUp` sweep (pile → hand)
      - Notes:
        - `IdiotGameView.flyIntoHand(seat:from:pending:dwell:)` serves both: it commits the step first with the arriving cards hidden at their landing slots (viewer: `hiddenPlayerCardIDs`; opponent: `hiddenSeatCards`), waits a frame for the hand to re-lay out, then flies each card to its `.playerCard(id)` anchor or the opponent fan's end slot (staggered 0.06s), flipping face up for the viewer's draw and face down for an opponent's pick-up. Only the last 3 (draw) / 6 (pick-up) arriving cards fly; the rest just join the hand. A watcher's own seat (no fan anchors) commits and dwells.
        - Fixed I5d-1's opponent launch indexing: `IdiotFaceDownFan` only draws its last 8 cards and anchors index within those, so `fanSlot(seat:handCount:fromEnd:)` now converts (made `visualCap` non-private).
        - Real `xcodebuild` (Debug/iphonesimulator, `CODE_SIGNING_ALLOWED=NO`) is green; only the usual "Metadata extraction skipped" toolchain notice. Not seen on a simulator (iMessage-send blocker, I9).
        - `StoreManager.swift` still has the same stray uncommitted `consumableHandler` WIP noted at I5b/I5c; left untouched again.
    - [x] I5d-3: `.blindFlipped` (flip face-down slot in place, then fly to pile if legal or trigger the pickup sweep if not, with a red flash) and `.reset`/`.burned` pile effects
      - Notes:
        - `IdiotGameView.flipBlind` hides the slot (`hiddenPlayerBlindIndices`/`hiddenSeatBlindIndices`, new `hiddenFaceDownIndices` params on `IdiotStacksView`/`IdiotOpponentsView`), flips a flying card in place, flashes it red (`IdiotFlyingCard.redFlash`, plus an error haptic) if illegal, then flies it to the pile and commits. An illegal card is already on the pile in `after`, so the following `.pickedUp` sweep takes it with the rest. A watcher's own seat has no slot anchors and just commits and dwells.
        - `IdiotPileEffect` (in `IdiotViewComponents.swift`) drives `IdiotTableView`'s top card: `.reset` commits then pulses (scale + glow); `.burned` glows, then fades and scales out before the step empties the pile. `IdiotManager.commitStep` now plays the deal sound on `.burned` (no dedicated burn sound asset).
        - Real `xcodebuild` (Debug/iphonesimulator, `CODE_SIGNING_ALLOWED=NO`) is green with no warnings besides the usual "Metadata extraction skipped" toolchain notice. Not seen on a simulator (iMessage-send blocker, I9).
        - `StoreManager.swift` still has the same stray uncommitted `consumableHandler` WIP noted at I5b/I5c; left untouched and uncommitted again.
    - [x] I5d-4: `.finished` place badge on a seat's plate
      - Notes:
        - The opponent plate already drew a badge from `finishOrder` (I5a); this task pulled it into `IdiotPlaceBadge` (`IdiotViewComponents.swift`, scale+opacity transition) so it pops in with the `.finished` commit's spring, and added the same badge over the viewer's own stacks (top-trailing overlay in `playerZone`), since the viewer has no plate. No chime: `SoundManager` has no soft-chime effect and SPEC's "soft chime" would need a new asset (the win jingle is too loud mid-game); the step just commits and dwells 0.6s.
        - Real `xcodebuild` (Debug/iphonesimulator, `CODE_SIGNING_ALLOWED=NO`) is green with no warnings besides the usual "Metadata extraction skipped" toolchain notice. Not seen on a simulator (iMessage-send blocker, I9).
        - `StoreManager.swift` still has the same stray uncommitted `consumableHandler` WIP noted at I5b–I5d-3; left untouched and uncommitted again.
  - [x] I5e: Win screen with the Idiot/placing variants (`finishOrder`)
    - Notes:
      - `WinScreenView` gained optional `lines: [String]` (rows under the message) and `showsResultLine` (false drops "You won!/Your opponent won!"). Idiot passes `IdiotManager.placingLines` (`Place n: <seat>` via the existing `Place %lld` and `%@: %@` keys, in `IdiotText.swift`), the viewer's own place as `detail`, and hides the result line for the Idiot, whose message is "You're the Idiot!" (others: "You made it out!" + "You won!"). `You made it out!`'s comment changed only. Build green, only the usual "Metadata extraction skipped" notice. Not seen on a simulator (iMessage-send blocker, I9).
      - `StoreManager.swift` still has the same stray uncommitted `consumableHandler` WIP noted at I5b–I5d-4; left untouched and uncommitted again.
- [x] I6: Transcripts + invite chant (`Games/Idiot/TranscriptViews/`; `decideTranscriptView` `.idiot` branch wired; build-checked only)
  - Notes:
    - `IdiotTranscriptInvite`/`InviteHand` are Hearts copies; `IdiotTranscriptV2` + `IdiotTranscriptPlayerHand` are new. The fan shows the viewer's playable cards (`contents(of:seat:)`: hand, or face-up once the hand is gone, nothing for blind/out; during the swap phase hand then face-up), capped at 8 with a `+N` badge. In play, a line under it shows the pile's top card and `Pile %lld · Draw %lld`; a watcher sees just that line. Game over: a non-Idiot viewer gets the trophy and `I won in Idiot!`, a watcher `You won in Idiot!` (Hearts' convention), the Idiot gets the loss glyph and the existing `You're the Idiot!` key (final caption forced through `isFinalOverride`). `recordWinOnce("Idiot")` fires for every seated non-Idiot viewer.
    - Chant: `DeckInviteChantGame.idiot` already existed from I4a (English `[" IDI", "OT!!"]`, default `["IDIOT"]`); da/tr (4,4 leads) and ja/ko/zh/ru/hi/vi are sized in I8c.
    - New unextracted string for I8: `Pile %lld · Draw %lld`; the Voice Control labels are `Idiot`, `Idiot game`, `Idiot card game`, `Idiot Invite`, `Idiot Game Invite` (already listed in SPEC §8).
    - `StoreManager.swift` still has the same stray uncommitted `consumableHandler` WIP noted at I5b–I5e; left untouched and uncommitted again.
- [x] I7: Menu card/submenu + rules pages per SPEC §7 — placeholder `idiotArt`/`idiotTitleText` imagesets, `RulesView` `.idiot` title and 4 pages
  - Notes:
    - Submenu, `availableGames`, gates and title/art names already existed from I3/I4b. I7 added `RulesView` `.idiot` ("Idiot Rules" + 4 pages per SPEC §7.2; symbols `colored.square.stack.3d.up`, `arrow.up.circle`, `flame`, `person.fill.xmark`) and the placeholder imagesets `idiotTitleText` (stacked Times Bold "Idiot" + 180° copy, English only) and `idiotArt` (one large dark "2"), built with PIL; `IdiotDefault` was I4a. Build green, only the usual "Metadata extraction skipped" notice. Not seen on a simulator. New unextracted strings for I8: `Idiot Rules`, `Special Cards`, `How to Lose`, and the four page descriptions (`The Deal`, `The Play` titles already exist).
    - `StoreManager.swift` still has the same stray uncommitted `consumableHandler` WIP noted at I5b–I6; left untouched and uncommitted again.
- [x] I8: Localization across 21 languages per SPEC §8 (`docs/idiot/l10n/`, `iNx_build.py` per batch, merge with `merge_strings.py`, rebuild) — split into ordered subtasks:
  - [x] I8a: 5 caption keys (merged `manual`), the `Idiot` key and 4 Voice Control labels (10 keys; `docs/idiot/l10n/i8a_build.py`)
  - [x] I8b: 18 game-term keys merged (`docs/idiot/l10n/i8b_build.py`); extractor now reports only the 7 I8c keys
  - [x] I8c: rules keys (`Idiot Rules`, `Special Cards`, `How to Lose`, the 4 page descriptions; `docs/idiot/l10n/i8c_build.py`) + `DeckInviteChantGame.idiot` forms per lead width; rebuilt, extractor reports 0 new keys, spot-check found no Idiot key missing a language
  - Notes:
    - I8c: rules title is `<game> Rules` like E8c (game name `Idiot` untranslated, inflected only in fi `Idiotin`/pl `Idiota`); pile/draw pile/face-down words reuse I8b, "burn" is each language's verb for setting fire to the pile and "reset" the "zero/restart" verb (ru `обнуляет`, since `сбрасывает` reads as discard). Chant: da/nb-style 4,4 leads (da, tr) use the English `[" IDI", "OT!!"]`; 5-wide Latin leads keep `["IDIOT"]`; ru `ИДИОТ`, ja `イディ`/`オット` (3,3), ko `이디엇`, zh ` 傻瓜` (the word, not a transliteration, so it differs from the still-`Idiot` captions); hi/vi use the English chant. Build-checked only; no native-speaker review, same caveat as I8a/I8b.
    - I8a copied Euchre's wording with the game name kept as `Idiot` (like Euchre), inflected only where the language does: fi `Idiotia/Idiotissa/Idiotiin`, tr `Idiot'ta`/`Idiot'a` (back-vowel suffixes, unlike Euchre's `'de`), pl accusative `Idiota` and locative `Idiocie` (`w Idiocie` after "tura"/"Wygrał-"), fr `l'Idiot`. `I lost in Idiot!` isn't used (I4a: the sender is never the Idiot). No native-speaker review.
    - Re-list what's still missing with `extract_new_keys.py build/agent-dd "DeckedOut MessagesExtension/Localizable.xcstrings"` after an `xcodebuild -derivedDataPath build/agent-dd`; after I8a it reports exactly the 24 keys in I8b/I8c. `Done` is a Voice Control label alongside `Ready`; no `Swap` key is used in code (only `Swap cards, then Ready`).
    - I8b: "pile" reuses each language's `Discard pile` word family and "draw pile" the `Deck` family (ja `場札` for the shared pile to avoid clashing with `山札`); fi/pl/ru/tr write `Waiting for %@…` with a colon so the seat name needn't inflect. `Ready` and `Done` are separate words per language (they are Voice Control alternates of one button). `Play %lld cards` reads "1 cards" for one raised card in English and most languages (the source has no plural variations); `You made it out!` is rendered as "escaped/safe" (de `entkommen`, not `raus`, which means eliminated), ja `あがりです！`. No native-speaker review, same caveat as I8a.
- [ ] I9: Simulator play-through — invite, joins at 2 and 4+ seats, swaps, a reset, a burn, a pick-up, the blind phase, game over (needs 👤: Set up a way to actually send iMessage games: two simulators signed into sandbox Apple IDs with iMessage, or two real devices — same blocker already logged under Cribbage's T4b-e/T5/T8)
- I1 notes: rules decisions worth remembering: 2 = reset, 10 = burn (same player replays), four of a kind burns, no 7/8/3 variants; multi-card same-rank plays; a failed blind card is picked up with the pile; swaps are one turn per seat (n messages before play); the "win" for `WinTracker` is "not the Idiot"; first player is the holder of the lowest plain card.

## Vändtia
Notes:
- Researched (Pagat `beating/vandtia.html`, kortspel.se): Vändtia ("turning tens") is the Swedish shedding game and the probable ancestor of Shithead, i.e. the game already built as **Idiot**. Same deal (3 face-down, 3 face-up, 3 hand, swap phase), same play-equal-or-higher, 2 = playable on anything, 10 = burns the pile, four of a kind burns, pick up the pile when you can't play, last player holding cards loses. Any 2+ players (Pagat), 2-8 by some sources.
- The only real differences from `docs/idiot/SPEC.md`: (1) Pagat's version puts each face-down card *under* a face-up card and turns it face up when the card above is played, so there's no blind play (kortspel.se instead plays the hidden cards blind at the end, as Idiot does); (2) some tables don't allow a 2 as a last card (you must pick up instead); (3) 6+ players would need a second deck (Idiot caps at 5).
- A separate `GameType.vandtia` would be the same engine, UI and transcripts under a second menu card, so it isn't worth building without the owner's call. "Regional game names" (Small Fixes in `TO DO.md`) may be the intended home for "Vändtia" as the Swedish name of Idiot.
- If the owner wants a real variant: add a rule flag to `IdiotTable` (covered-blind reveal and/or the no-2-last rule), carried in the V2 payload like the Crazy 8s variants, plus a submenu toggle and rules-page text; l10n via `docs/idiot/l10n/`.
- [-] Build Vändtia as its own game via the new-game recipe (dropped: mechanically it is Idiot, so a separate game would be a duplicate; needs a product decision)
- [ ] V1: Implement whatever the owner chose for Vändtia: a Swedish regional name for Idiot, an Idiot rules variant (see Notes), or a separate game (needs 👤: Decide what Vändtia should be in the app: the Swedish name for the existing Idiot game, a rules variant of Idiot, or a separate game.)

## Scopa?
Notes:
- Spec: `docs/scopa/SPEC.md` (v1). Human vs human only, no AI. **2-4 players** (4 = two partnerships, seats s and s+2), **V2-only, no V1 payload**, even for a 1v1 chat (2-seat lobby). Capture game on the 40-card Italian deck built from a standard 52 (drop 8/9/10; J/Q/K = 8/9/10; ♦ = coins/denari, 7♦ = settebello). Round scoring: carte, denari, settebello, primiera, scope; first team to 11 wins. Same app shape as Idiot (copy `Games/Idiot/...`), but the UI is a table of face-up cards plus a 3-card hand and a two-step select-then-Play capture flow.
- Placeholders needed: `scopaArt`, `scopaTitleText`, `ScopaDefault` (PIL, like Idiot I7/I4a).
- Payload is small (a `Card` encodes as one Int; 40 cards twice); still measure in SC3.
- SC-tasks follow the project rules' new-game recipe:
- [x] SC1: Write `docs/scopa/SPEC.md`
- [x] SC2: Pure engine `ScopaEngine.swift` (`Games/Scopa/Logic/`) with a standalone harness under `docs/scopa/tools/engine-harness/` (2000-game fuzz per style and player count 2-4 passes, 51.6M checks, 0 failures; real-project build clean)
  - Notes:
    - Harness: `docs/scopa/tools/engine-harness/run.sh --games 2000` (~3 min; default 500 is faster). Compiles `CardDef.swift` + `ScopaEngine.swift` only; no `Shims.swift`/`Payload.swift` until SC3 adds the payload types. Fuzz averages: 2p ~145-165 messages/game, 3p ~180-210, 4p ~140-165, matching the SPEC §3.3 estimate.
    - Engine API as SC3+ will use it: `ScopaTable.newGame(playerCount:seed:)` returns the table already dealt (it does not emit a `.roundBegan` step; SC3 decides whether the manager fakes one). `apply(_:by:)` is `@discardableResult`. `currentSeat` is set to the next seat right after the card leaves the hand, so every step's snapshot (including `.captured`/`.trailed`) already names the next actor, and `steps.last?.after == table`.
    - `.roundOver` appears only in the snapshots of `.sweptRemaining` and `.roundScored` (`actor == nil`; hands and stock empty, `captured` still full so the results panel can read it); the next `.roundBegan`/`.gameOver` snapshot is `.playing`/`.gameOver`. If nobody captured all round, the leftover table cards stay in `tableCards` until the next round's deal (no `.sweptRemaining`), so 40-card conservation holds at every step.
    - After a round ends, the same seat can act twice in a row across the round boundary (2p: the old dealer leads again), so SC3's send gate must not assume the actor always changes: `if next.actor != mySeat { sendGameState() } else { stashMidTurn() }` already handles it.
    - Round seed for round n is `seed &+ n &* 0x9E3779B97F4A7C15`; the 3+-kings redeal continues the same stream, and the harness re-simulates the first attempt to prove redeals happen and change the table.
    - The `ScopaTeamRound`/`ScopaRoundResult` structs are `Codable` so SC3 can put `lastRound` in the payload; `ScopaTable` is fully `Codable` (harness proves a JSON round trip after every decision).
- [x] SC3: V2 payload (`ScopaV2GameState`, `ScopaGameState.swift`) and `ScopaManager` (`ScopaGameManager.swift`) per SPEC §3, payload-size measured (worst case 2582 URL chars, 2-4 seats), plus the `GameType.scopa` sites that compile without new views
  - Notes:
    - Copied from `IdiotGameManager.swift`. `TurnPhase` is `animationPhase/playPhase/idlePhase/gameEndPhase`. Selection is local: `selectedHandCard`, `selectedTableCards`; actions `tapHand(_:)` (a lone legal option is picked with it, trail = `[]`), `tapTable(_:)` (toggles; tapping another match swaps the pick; else error haptic), `confirmPlay()`, `cancelSelection()`. Derived for SC5: `legalOptionsForSelection`, `highlightedTableCards` (ids that can extend the selection), `isSelectionPlayable`, `selectionMustTrail`, `viewerTeam`, `partnerSeat`, `opponentSeats`, `displayedHand` (suit then rank), `displayPlayerHasWon`/`displayOpponentHasWon` by team. Seat naming lives in `ScopaText` (SC5a).
    - `createNewGameState` uses the table straight from `newGame` (no `.roundBegan` step), so the first view of a new game shows the deal without animating it; SC5c decides whether to fake one. Round 0's first actor is seat 1 (`dealer + 1`), not seat 0.
    - `commitStep` sounds: slap for `.trailed`/`.captured`, deal for `.roundBegan`/`.dealt`/`.sweptRemaining` (no scopa sound asset). `revealGameEndIfNeeded` records the `WinTracker` win but does NOT call `reportWin(firstWin: .firstWinScopa)` yet: the case doesn't exist until SC4a, which must add the call (a comment marks the spot).
    - MVC/menu sites done here: `GameType.scopa`, create/win/turn/join captions, `loadGameStateToMemory`, `MainMenuView` `titleTextName`/`artName` (assets don't exist until SC7), `RulesView` treats Scopa as `.unknown` until SC7. `decideTranscriptView`'s `.scopa` is the generic error until SC6; `presentGameView` has no Scopa branch until SC4a (needs `ScopaRootView`).
    - Harness now also compiles `ScopaGameState.swift` with `tests/Shims.swift` and runs `tests/Payload.swift` (URL length at every turn of 9 full games, round trips, tolerant decoding); `run.sh --games 100` passes (2.58M checks, 0 failures).
    - `StoreManager.swift` still has the same stray uncommitted `consumableHandler` WIP noted in Idiot I5b–I7; left untouched and uncommitted again.
- [x] SC4: App integration per SPEC §4 — compiling placeholder views with final init signatures
  - [x] SC4a: Non-menu sites — `presentGameView` branch, `ScopaRootView`/`ScopaGameView` placeholders, `WinTracker.totalWins`, `GameCenterManager.Achievement.firstWinScopa` + sync + `reportWin`, `DeckInviteChantGame.scopa`, placeholder `ScopaDefault` transcript image
    - Notes:
      - `ScopaDefault.png` is a generated placeholder (3♠ 4♥ 7♦ 4♣ on felt, 1080×720, PIL over the Idiot image, so a sum capture 3+4=7 is shown). Chant default `["SCOPA"]` (5 wide); English and the da/tr 4,4 leads use `[" SCO", "PA!!"]`; the non-Latin locales still use the default until SC6/SC8 size them.
      - `reportWin(firstWin: .firstWinScopa)` is wired in `ScopaManager.revealGameEndIfNeeded`; the achievement doesn't exist in App Store Connect / `GameCenterResources.gamekit` yet (HUMAN), so it's a no-op. `MainMenuView` still has no `.scopa` menu sites until SC4b.
      - `StoreManager.swift` still has the same stray uncommitted `consumableHandler` WIP noted in Idiot I5b–I7 and SC3; left untouched and uncommitted again.
  - [x] SC4b: Menu sites in `MainMenuView` (`availableGames`, submenu case, pulse/send-reminder gates)
    - Notes:
      - `scopaSubmenuView` returns `cribbageSubmenuView` (deck stack, no picker); the bubble-pulse gate learned `.scopa`; no other per-game gates exist. The menu card shows no art until SC7's `scopaArt`/`scopaTitleText`. Build-checked only.
      - `StoreManager.swift` still has the same stray uncommitted `consumableHandler` WIP; left untouched and uncommitted again.
- [x] SC5: Game UI (`Games/Scopa/UI/`) per SPEC §5, split into ordered subtasks:
  - [x] SC5a: Static table — `ScopaGameView` layout, opponents, table grid, hand, scoreboard strip, rules/skip buttons, waiting/update/win overlays, a minimal step driver
    - Notes:
      - Files in `Games/Scopa/UI/`: `ScopaGameView` (Spades-shaped: commit-then-dwell driver with the SPEC §5 durations, no flights; `hiddenPlayerCardIDs`/`hiddenTableCardIDs`/`hiddenSeatCards` and `anchors` are already plumbed for SC5c), `ScopaOpponentsView` (+ `ScopaFaceDownFan`; plate shows capture-pile count and a scopa star tally), `ScopaTableView` (stock + count on the left, table cards in `ScopaFlowLayout`, card height shrinks 84*scale → 44 to fit), `ScopaPlayerHandView` (plain 3-card row, lifts `selectedCardID`, no taps yet), `ScopaScoreBoardView` (one chip per team, viewer's first, "Round n · First to 11"), `ScopaText` (seat/team names reuse existing Cribbage/Spades string keys), `ScopaViewComponents` (`ScopaFrameSlot`, `ScopaFlowLayout`).
      - `ScopaFrameSlot`: `handCard(id)`, `tableCard(id)` (keyed by card id, not the SPEC's `Card`), `opponentSlot(seat:index:)`, `capturePile(seat:)`, `stock`. The `ScopaFlyingCard` type and overlay layer are left for SC5c.
      - Nothing is tappable yet: the utility row has a `Spacer` where SC5b's `ScopaModeBarView` goes; the hand/table taps (`game.tapHand`/`tapTable`) and highlight styling are SC5b. `.roundScored` only ticks the scoreboard and dwells 1.2s until SC5d adds the panel.
      - New unextracted strings for SC8: `Captured: %lld`, `Scopas: %lld`, `Round %lld · First to %lld`, `Score`, `Stock`, `Opponent` is reused from Cribbage. Build-checked only (no simulator state without an iMessage account); S9-style visual pass on small phones still owed, in SC9.
      - `StoreManager.swift` still has the same stray uncommitted `consumableHandler` WIP; left untouched and uncommitted again.
  - [x] SC5b: Capture selection flow — `ScopaModeBarView`, hand/table tap handling, legal-option highlighting, Play button
    - Notes:
      - `ScopaPlayerHandView` gained `onTap` (wired to `game.tapHand`); `ScopaTableView` cards tap into `game.tapTable`, a picked card lifts with a white glow and every card in some legal option glows `winYellow` (both from `ScopaManager.selectedTableCards`/`highlightedTableCards`). `ScopaModeBarView` (utility row, beside the rules button): "Pick a card" → hint ("Take the N" when every option is a single equal-value card, "Take cards that add up to N", "No capture — it stays on the table") + a Play button enabled by `isSelectionPlayable`; "Waiting for X…" otherwise. `ScopaGameView` drops a stale pick when the phase leaves `.playPhase`. Two taps (select, then Play), as the SPEC's default. Build-checked only.
      - New unextracted strings for SC8: `Pick a card`, `Waiting for %@…` (also an Idiot key), `No capture — it stays on the table`, `Take the %lld`, `Take cards that add up to %lld`, `Play` (existing key elsewhere), `Plays the raised card.`, `Confirm` (existing).
      - `StoreManager.swift` still has the same stray uncommitted `consumableHandler` WIP; left untouched and uncommitted again.
  - [x] SC5c: Step animations — `.roundBegan` deal, `.trailed`, `.captured` (with scopa flourish), `.dealt`, `.sweptRemaining`
    - Notes:
      - `ScopaGameView.animate` now flies cards (helpers `flyToTable`, `flyCapture`, `sweepRemaining`, `launchAnchor`, `pileAnchor`, `setSourceHidden`; `ScopaFlyingCard` and `ScopaTableDealEntrance` live in `ScopaViewComponents.swift`). A trail commits first (the card leaves the hand, the flight takes over, then it lands on the anchor the grid reports; `anchors[.tableCard(id)]` is cleared first so a stale slot from an earlier round is never a target). A capture hides its source, lands the played card on the first taken card, pulses the group 10%, then shrinks it all into the capturer's `capturePile` marker and commits. A sweep shrinks every table card into the pile.
      - The viewer's own captures (and a watcher's seat) have no pile marker, so those cards slide off the bottom edge; a watcher's own-seat plays rise from the bottom edge (no anchors on that fan). Add a viewer pile marker later if the visual pass wants one.
      - `.roundBegan` deals the table cards with `ScopaTableDealEntrance` (staggered grow-in, only while `isDealingTable`); `.dealt` is commit-and-dwell, relying on the hands' existing `CribbageDealEntrance` and the stock count ticking down, not stock→hand flights (hand slots don't exist until the commit). Scopa flourish: a "Scopa!" banner plus a success haptic; there is no scopa sound asset.
      - New unextracted string for SC8: `Scopa!` (banner). Build-checked only; flight positions and timing need the SC9 visual pass.
      - `StoreManager.swift` still has the same stray uncommitted `consumableHandler` WIP; left untouched and uncommitted again.
  - [x] SC5d: Round-results panel (`ScopaResultsOverlay`) for `.roundScored` and the win screen score line
    - Notes:
      - `ScopaResultsOverlay.swift` is a grid: one column per team (viewer's first, glyph + label), one row each for `Cards`, `Coins`, `Seven of coins`, `Primiera`, `Scopas`, then a `+n` round total; a cell that earned a point is bold yellow. Same behaviour as Spades' panel: tap / 2.6s dwell / VoiceOver `Next`, cleared by the following `.roundBegan` commit (or by `presentResults` before `.gameOver`). `ScopaManager.roundResultsContent(id:result:)` is in `ScopaText.swift`; each column has one spoken sentence for VoiceOver. The win screen's final-totals line already existed from SC5a.
      - New unextracted strings for SC8: `Cards`, `Coins`, `Seven of coins`, `Primiera`, `Scopas`, `%lld points` (VoiceOver; also a Hearts key), `Next` (existing). Build-checked only; the 3-team (3-player) width and small-phone fit need the SC9 visual pass.
      - `StoreManager.swift` still has the same stray uncommitted `consumableHandler` WIP; left untouched and uncommitted again.
- [x] SC6: Transcripts + invite chant (`Games/Scopa/TranscriptViews/`; `decideTranscriptView` `.scopa` branch wired; build-checked only)
  - Notes:
    - Copies of the Idiot transcript files. `ScopaTranscriptV2` shows the viewer's hand (fan, ≤ 3), the table cards as a small overlapped row (cap 8, `+n` badge, fixed 60pt height so an empty table doesn't change the bubble), and a score line composed from the existing labels rather than new keys: `"\(label) \(score)"` joined with ` · `, so four players read `Your Team 7 · Opponents 4` (watcher: `Team 1 7 · Team 2 4`), two `You 7 · Opponent 4`, three `You 7 · Left Opponent 4 · Right Opponent 5` (`lineLimit(1)` + `minimumScaleFactor(0.7)`; the 3p line is the longest, check it in SC9). To share the labels, `ScopaManager.seatName`/`teamLabel` in `ScopaText.swift` now delegate to static versions taking `playerCount` and `viewerSeat`.
    - Chant: English and the da/tr 4,4 leads already had `[" SCO", "PA!!"]` from SC4a and the default `["SCOPA"]` fits the 5-wide leads; the non-Latin locales are sized in SC8 (as Spades S8c did).
    - New unextracted strings for SC8: `Let's Play Scopa!` and the win/turn captions are MVC keys (SC3); new here are `Scopa`, `Scopa game`, `Scopa Invite`, `Scopa Game Invite`, `Scopa card game`. `Joined: %lld / %lld` is existing.
    - `StoreManager.swift` still has the same stray uncommitted `consumableHandler` WIP; left untouched and uncommitted again.
- [x] SC7: Menu card/submenu + rules pages per SPEC §7 — placeholder `scopaArt`/`scopaTitleText` imagesets, `RulesView` `.scopa` title and 4 pages
  - Notes:
    - Submenu, `availableGames`, gates and title/art names already existed from SC3/SC4b. SC7 added `RulesView` `.scopa` ("Scopa Rules" + 4 pages per SPEC §7.2; symbols `colored.square.stack.3d.up`, `hand.point.up.left.fill`, `sparkles`, `list.number`) and the placeholder imagesets `scopaTitleText` (stacked Times Bold "Scopa" + 180° copy, English only) and `scopaArt` (one large dark diamond), built with PIL; `ScopaDefault` was SC4a. Build green, only the usual "Metadata extraction skipped" notice. Not seen on a simulator. New unextracted strings for SC8: `Scopa Rules`, `Scopa!` (also the banner key from SC5c), and the four page descriptions; `Scoring` already exists in the catalog; `The Deal`/`The Play` titles already exist.
    - `StoreManager.swift` still has the same stray uncommitted `consumableHandler` WIP; left untouched and uncommitted again.
- [x] SC8: Localization across 21 languages per SPEC §8 via `docs/cribbage/tools/l10n/` (entries in `docs/scopa/l10n/`, `scNx_build.py` per batch, merge with `merge_strings.py`, rebuild) — split into ordered subtasks:
  - [x] SC8a: 5 caption keys (merged `manual`), the `Scopa` key and 4 Voice Control labels (10 keys; `docs/scopa/l10n/sc8a_build.py`)
  - [x] SC8b: 14 game-term keys: `Pick a card`, `Take the %lld`, `Take cards that add up to %lld`, `No capture — it stays on the table`, `Captured: %lld`, `Scopas: %lld`, `Round %lld · First to %lld`, `Stock`, `Scopa!`, and the results labels `Cards`, `Coins`, `Seven of coins`, `Primiera`, `Scopas` (`docs/scopa/l10n/sc8b_build.py`; extractor now reports only the 5 SC8c keys)
  - [x] SC8c: rules keys (`Scopa Rules` + the 4 page descriptions) and `DeckInviteChantGame.scopa` forms sized per lead width for the non-Latin locales; rebuild, extractor reports 0 new keys, spot-check no Scopa key missing a language
  - Notes:
    - Re-list what's still missing with `extract_new_keys.py build/agent-dd "DeckedOut MessagesExtension/Localizable.xcstrings"` after an `xcodebuild -derivedDataPath build/agent-dd`; before SC8a it reported 24 keys; the 5 manual captions never show up, so after SC8a the 19 that remain are all SC8b/SC8c. Unfiltered: `--only-path-substring Scopa` misses `RulesView.swift` keys.
    - SC8b: `Scopa!` is identical in every language (fr `Scopa !`); `Scopas` is each language's plural of the untranslated name (it `Scope`, nl `Scopa's`, sv `Scopor`) or plain `Scopa` in hi/ja/ko/ru/vi/zh; `Primiera` stays a loanword (transliterated in hi/ja/ko/ru); `Stock` reuses the catalog's `Draw pile` words; `Coins` follows the English key (it `Denari`, fr `Deniers`, es `Oros`, pt `Ouros`) and `Seven of coins` is it `Settebello`. `Take the %lld` avoids case/suffix agreement (tr `%lld olanı al`). No native-speaker review, same caveat as SC8a.
    - SC8a derived from Idiot I8a's entries (`docs/idiot/l10n/i8a_entries.json`) with the name swapped and per-language overrides where Scopa's grammar differs: fr/es take `la Scopa`, fi `Scopaa/Scopassa/Scopaan`, tr `Scopa'da/Scopa'ya`, pl feminine `Scopę/Scopie/Scopy`. The name stays `Scopa` untranslated everywhere. No native-speaker review, same caveat as I8a.
    - SC8c (`docs/scopa/l10n/sc8c_build.py`) merged `Scopa Rules` and the 4 `RulesView.swift` page descriptions (deal/values, play, scopa clearing rule, round scoring). Reused SC8a/SC8b vocabulary (`Scopa`/`Primiera` untranslated loanwords, "coins" = each language's word for diamonds/coins from `Coins`) plus Idiot/Euchre/Spades' `<game> Rules` title shape; `Scoring` (the page 4 title) already existed in the catalog from SC7, only its body was new. Also sized `DeckInviteChantGame.scopa` for the 5 non-Latin locales in `DeckInviteChant.swift`: ru `СКОПА` (transliteration, 5-wide), ja `スコーパ` (transliteration, 4-wide, matches the 4,4 lead), ko `스코파` (transliteration, 3-wide, matches the 2,3 lead), zh-Hans/zh-Hant `斯科帕` (transliteration, 3-wide) — the other Latin 5-wide leads already fit the existing `["SCOPA"]` default and needed no override; hi/vi still fall back to the English chant, as every other game does. No native-speaker review, same caveat as SC8a/SC8b — the chant transliterations especially, since (unlike the catalog's `Scopa` key, which stays an untranslated Latin loanword everywhere) these needed a phonetic guess with no prior in-catalog Scopa transliteration to confirm against. Real `xcodebuild` (Debug/iphonesimulator, `CODE_SIGNING_ALLOWED=NO`) clean rebuild, zero warnings besides the usual "Metadata extraction skipped" toolchain notice; `extract_new_keys.py` (unfiltered) now reports 0 new keys project-wide; spot-checked all 5 SC8c keys have a non-empty value in all 21 languages. This closes out SC8 (SC8a–c all merged); only SC9 (simulator verification) remains, blocked on the iMessage-send blocker.
    - `StoreManager.swift` still has the same stray uncommitted `consumableHandler` WIP noted in Idiot I5b–SC7; left untouched and uncommitted again.
- [ ] SC9: Simulator play-through verification — invite, joins at 2-4 seats, a match capture, a sum capture, a trail, a scopa, round results, next round, win screen (needs 👤: Set up a way to actually send iMessage games: two simulators signed into sandbox Apple IDs with iMessage, or two real devices — same blocker already logged under Cribbage's T4b-e/T5/T8)

## Whot
Notes:
- Spec: `docs/whot/SPEC.md` (v1). Human vs human only, no AI. **2-5 players**, everyone for themselves, shedding game on a non-standard 54-card Whot deck (5 shape-suits + 5 wild cards) researched from Pagat (`pagat.com/com/whot.html`) and Wikipedia. **V2-only, no V1 payload.** Single round, first to empty their hand wins (the classic multi-round penalty-point/elimination meta-game is explicitly cut from v1, see SPEC §0).
- **Whot does not use the shared `Card`/`Suit`/`Rank` model** (`Utility/CardDef.swift`) at all — it's the first game here that needs its own card type (`WhotCard`/`WhotSuit`, SPEC §2.1) and its own card-face rendering (`WhotCardFaceView`, SPEC §5 — drawn programmatically, no raster imageset, a deliberate v1 choice explained in SPEC §7.3). Don't copy `CardDef.swift`-based patterns (e.g. a shared `CardView`) without checking whether they assume the standard 52-card model.
- Closest sibling for the app-shape/manager pattern is Idiot (`Games/Idiot/...`, V2-only, 2-5 seats, no partnerships); closest sibling for the *rules family* (shedding, special cards, a market/stock) is Crazy 8s, but Crazy 8s uses the shared `Card` model and has both V1 and V2 payloads — Whot follows Idiot's V2-only shape, not Crazy 8s' V1/V2 split.
- Placeholders needed: `whotArt`, `whotTitleText`, `WhotDefault` (PIL, like Idiot I7/I4a) — but not card faces, see above.
- W-tasks follow the project rules' new-game recipe, adapted per SPEC:
- [x] W1: Researched Whot's rules (Pagat + Wikipedia), decided v1 scope, and wrote `docs/whot/SPEC.md`
- [x] W2: Pure engine `WhotCardDef.swift` + `WhotEngine.swift` (`Games/Whot/Logic/`) per SPEC §2, verified by a standalone harness under `docs/whot/tools/engine-harness/` (model: `docs/idiot/tools/engine-harness/`) — named scenarios and invariants per SPEC §2.5, fuzz ≥2000 games per player count 2-5 (23.0M checks, 0 failures, ~84s), determinism, JSON round trip, replay equality
  - Notes:
    - `WhotCard.canonicalDeck` and the suit helpers went in `WhotCardDef.swift` exactly per SPEC §2.1 (`xmark` for cross, no official glyph exists). `WhotEngine.swift` follows Idiot's engine shape (a `next`-copy `apply`, per-branch private mutating helpers, a final-step re-snapshot so post-effect `currentSeat`/bookkeeping lands in the returned steps).
    - Found and fixed one real bug the harness's fuzz caught during development: `play()`'s early "hand now empty, game over" return (SPEC §0/§2.4 step 2) skipped clearing `pendingPenalty`, so winning on the payoff card that answers a pending Pick Two/Three left a stale non-nil penalty on a `.gameOver` table — violates SPEC §2.5's "nil whenever phase != .playing right after .gameOver" invariant. Fixed: the win branch now sets `pendingPenalty = nil` alongside `phase`/`winningSeat` before returning.
    - Market reshuffles (`reshuffleStockIfNeeded`) don't have a persisted RNG stream to continue (the SPEC §2.3 `WhotTable` struct has no such field) — each reshuffle instead mixes `seed` with the ids of the cards actually being reshuffled, which is deterministic, replay-safe, and doesn't repeat across multiple reshuffles in the same game. Worth a second look if a future task adds a persisted stream for another reason.
    - Harness mirrors Idiot's/Scopa's shape (`run.sh`, `tests/{Support,Scenarios,Fuzz,main}.swift`) but needed new card-notation helpers (`wc(suit:number:)`, `whot(index:)`, a `table(hands:discard:...)` builder that auto-fills stock with every card not otherwise placed) since Whot doesn't use `CardDef.swift`'s `Card`/`c()`/`cs()` at all. No `Shims.swift`/`Payload.swift` yet — those cover `WhotV2GameState`/the manager, which doesn't exist until W3, matching Scopa SC2's precedent.
    - All 18 of SPEC §2.5's named scenarios are covered in `Scenarios.swift`, plus a general illegal-decision/error-path scenario and a replay-equality scenario the SPEC's list didn't call out individually but the invariants section requires ("every illegal variant... throws", "replay equality for every turn"). Fuzz (`Fuzz.swift`) plays each of 2000 games per player count 2-5 to completion with uniform-random legal decisions, checking invariants after every step, determinism (re-applying the same decision from the same table), a JSON round trip, and `WhotTable.replay` equality every turn; `maxDecisions = 6000` is the non-termination guard (generous for Hold-On chains and Pick-Two/Three volleys — no fuzz run got close).
    - Real `xcodebuild` (Debug/iphonesimulator, `CODE_SIGNING_ALLOWED=NO`) is green with zero warnings.
    - `DeckedOut MessagesExtension/Themes/StoreManager.swift` still has the same stray uncommitted `consumableHandler` WIP noted since Idiot I5b (through every game since); left untouched and uncommitted again this run. The uncommitted PNG resaves under `Assets.xcassets/CardBacks/` (present at the start of this run, larger-but-same-dimensions re-encodes, not mentioned in any prior task's notes) were also left untouched — unrelated to Whot, and their origin isn't recorded anywhere; a future run should investigate and either finish/commit or discard both.
- [x] W3: V2 payload (`WhotV2GameState`, `WhotGameState.swift`) and `WhotManager` (`WhotGameManager.swift`) per SPEC §3, payload-size measured (worst case 1757 URL chars, 2-5 seats), plus the `GameType.whot` sites that compile without new views
  - Notes:
    - Resolved SPEC §3.1's typing question by reading the real declaration (`MessagesViewController.swift`'s `BasicGameState`/`V2GameState`): `deck`/`discardPile`/`hands` are typed `[Card]`/`[[Card]]` exactly, not generic over the card type. `WhotV2GameState` keeps SPEC's empty-array workaround; `GameEngine`'s `playerHand`/`discardPile` (also `[Card]`) needed the identical workaround on `WhotManager` — confirmed by grep that nothing outside `Games/` reads either property, so both return `[]` unconditionally.
    - `WhotGameManager.swift` copies `IdiotGameManager.swift`'s shape (identity-tagged `PendingStep`, `stepsGeneration`, `newestSent` guard, mid-turn stash tagged by `turnNumber`, join key `"whot_joined_"`) with Idiot's swap-phase machinery removed: `TurnPhase` is `animationPhase/playPhase/idlePhase/gameEndPhase`. Local UI state is `selectedCard: WhotCard?`/`pendingCalledSuit: WhotSuit?`; actions are `selectCard(_:)`, `chooseCalledSuit(_:)`, `confirmPlay()`, `drawCard()`, `cancelSelection()` per SPEC §3.2. `displayedHand` sorts suit (a Whot card sorts last, `Int.max`) then number. `pendingPenaltyDescription` (SPEC §3.2) is implemented directly in the manager, not deferred to a W5 `WhotText.swift`, since the SPEC placed it there; it returns `"Draw \(amount)"` — a new unextracted string for W8.
    - `GameType.whot` added (raw value `"whot"`, before `.unknown`) and every exhaustive switch over it updated to compile: `decideTranscriptView` (`.whot` is the generic "Error loading match data." placeholder until W6), `createGame`/win-caption/turn-caption/`sendJoinMessage` (`"Let's Play Whot!"`/`"I won in Whot!"`/`"You won in Whot!"`/`"Your turn in Whot!"`/`"Joined Whot!"`, all real captions, `"WhotDefault"` image name — the actual file doesn't exist until W4a, same as every prior game's placeholder-image pattern), `loadGameStateToMemory` (`WhotManager.shared`). `MainMenuView.titleTextName`/`artName` return `"whotTitleText"`/`"whotArt"` (assets don't exist until W7). `RulesView`'s title/pages switches got `case .whot, .unknown:` (shares `.unknown`'s placeholder content until W7 gives Whot its own). `presentGameView` has no Whot branch yet (needs `WhotRootView`, that's W4a); `MainMenuView`'s `availableGames`/submenu-switch/gates are W4b (both have `default:`/no-`.whot`-required fallbacks so nothing broke).
    - `revealGameEndIfNeeded` records the `WinTracker` win but does NOT call `GameCenterManager.reportWin(firstWin: .firstWinWhot)` yet: the achievement case doesn't exist until W4a, which must add that call (a comment marks the spot) — same pattern as every prior game's manager task.
    - Engine harness extended for W3: added `tests/Shims.swift` (the `BasicGameState`/`V2GameState` stand-ins) and `tests/Payload.swift` (URL-length + round-trip/tolerant-decoding checks, modeled on Idiot's); `run.sh` now also compiles the real `Utility/CardDef.swift` (needed only because `WhotV2GameState`'s protocol conformance is typed against `Card`) and `WhotGameState.swift`. `run.sh --games 500` passes clean: 5.74M checks, 0 failures, ~21s; worst-case payload URL is 1757 chars (well under the 4000 budget) at a 5-seat table with the longest Hold-On-chain turn the harness could build.
    - Real `xcodebuild` (Debug/iphonesimulator, `CODE_SIGNING_ALLOWED=NO`) is green with zero warnings besides the usual "Metadata extraction skipped, no AppIntents.framework dependency found" toolchain notice present on every build of this target regardless of code changes.
    - `DeckedOut MessagesExtension/Themes/StoreManager.swift` still has the same stray uncommitted `consumableHandler` WIP noted since Idiot I5b (through every game since); left untouched and uncommitted again this run. The uncommitted PNG resaves under `Assets.xcassets/CardBacks/` are also left untouched, same as every run since Whot W2.
- [x] W4: App integration per SPEC §4 — compiling placeholder views with final init signatures
  - [x] W4a: Non-menu sites — `presentGameView` branch, `WhotRootView`/`WhotGameView` placeholders (`Games/Whot/UI/`), `WinTracker.totalWins`, `GameCenterManager.Achievement.firstWinWhot` + sync + `reportWin`, `DeckInviteChantGame.whot`, placeholder `WhotDefault` transcript image
    - Notes:
      - `WhotDefault.png` is a generated placeholder (4 cards on felt: Circle 4, Triangle 7, Cross 2, and a wild "WHOT" star card, 1080×720, PIL) — unlike other games' placeholders it doesn't reuse the standard `Card`/suit glyphs, since Whot has its own shape-suit deck (`WhotCardDef.swift`). Chant default `[" WHOT"]` (5-wide, centred like `" GOLF"`/`" GIN!"`); en/da/tr (4-wide leads) get the bare `["WHOT"]`, matching `GOLF`'s single-page 4-letter precedent since "WHOT" needs no split; ja/ko/ru/zh/hi/vi still fall back to the default until W8.
      - `WhotGameManager.swift`'s `revealGameEndIfNeeded` now calls `GameCenterManager.shared.reportWin(firstWin: .firstWinWhot)` (the marker comment from W3 is gone); the achievement doesn't exist in App Store Connect / `GameCenterResources.gamekit` yet (HUMAN), so it's a no-op until then. `MainMenuView` still has no `.whot` menu sites until W4b.
      - Real `xcodebuild` (Debug/iphonesimulator, `CODE_SIGNING_ALLOWED=NO`) is green with zero warnings besides the usual "Metadata extraction skipped, no AppIntents.framework dependency found" toolchain notice present on every build of this target regardless of code changes.
      - `DeckedOut MessagesExtension/Themes/StoreManager.swift` still has the same stray uncommitted `consumableHandler` WIP noted since Idiot I5b (through every game since); left untouched and uncommitted again this run. The uncommitted PNG resaves under `Assets.xcassets/CardBacks/` are also left untouched, same as every run since Whot W2.
  - [x] W4b: Menu sites in `MainMenuView` (`availableGames`, submenu case, pulse/send-reminder gates)
    - Notes:
      - Added `MenuGame(type: .whot, title: "Whot")` to `availableGames`, a `whotSubmenuView` (reuses `cribbageSubmenuView`, per SC4b/I4b precedent — no hand-size picker, seat count comes from the chat), the `.whot` case in the top-level submenu switch, and `.whot` in the `cardsAnimatedAway` pulse gate (the only such gate in the file). `titleTextName`/`artName` already had `.whot` cases from W3. Menu card shows no art yet (W7's `whotArt`/`whotTitleText`). `backButton` needed no change (generic, not per-game). Build-checked only (no simulator UI pass — that's W9, blocked on the iMessage-send blocker).
      - `xcodebuild -project DeckedOut.xcodeproj -scheme "DeckedOut MessagesExtension" -sdk iphonesimulator -configuration Debug CODE_SIGNING_ALLOWED=NO` is green with zero warnings.
      - `DeckedOut MessagesExtension/Themes/StoreManager.swift` still has the same stray uncommitted `consumableHandler` WIP noted since Idiot I5b (through every game since); left untouched and uncommitted again this run. The uncommitted PNG resaves under `Assets.xcassets/CardBacks/` are also left untouched, same as every run since Whot W2.
- [x] W5: Game UI (`Games/Whot/UI/`) per SPEC §5 — split into ordered subtasks:
  - [x] W5a: `WhotCardFaceView` (programmatic card rendering, SPEC §7.3) plus the static table — `WhotGameView` layout, `WhotOpponentsView`, `WhotTableView`, `WhotPlayerHandView`, `WhotText`, `WhotViewComponents`, rules/skip buttons, waiting/update/win overlays, a minimal step driver
    - Notes:
      - `WhotCardFaceView.swift` draws a rounded-rect front with the suit's SF Symbol large and centered plus mirrored corner numbers (a "WHOT" wordmark + small number for a wild card), one accent color per suit — no raster art, per SPEC §7.3 (final style is the HUMAN decision already logged). Card backs need no new view: opponent/stock backs reuse `CrossfadingBackImage` directly, sized like `CardView`'s own back — no `WhotCardBackView` was needed, matching the SPEC's own note.
      - `WhotOpponentsView.swift`/`WhotFaceDownFan` copy `IdiotOpponentsView`'s 1-4-seat row/2x2-grid layout verbatim, minus the face-up/face-down stacks (Whot has none): `WhotFaceDownFan` takes a bare `cardCount: Int` instead of `[Card]` since a face-down Whot card needs no per-card art. Each plate's name row adds a hand-count badge and, only on the seat a pending Pick Two/Three currently targets (`table.actor == seat && table.pendingPenalty != nil`), a red "+N" warning. Reused `IdiotSeatStyle` directly for seat colors/glyphs rather than duplicating it — it was already generic over 5 seats.
      - `WhotTableView.swift` shows the stock count badge and the discard pile's top card (`WhotCardFaceView`); a called-suit glyph badge overlays the top-right corner only when the top card is a Whot (its own face doesn't say what's legal otherwise).
      - `WhotText.swift` extends `WhotManager` with `seatName`/`relativeSeat(of:)` (copied from `IdiotText.swift`'s shape verbatim, same 2-5 seat vocabulary) plus `cardName`/`labeled`/`cardsLabel` static helpers, matching Idiot's file-per-manager-extension convention rather than a standalone enum.
      - `WhotGameView.swift`: `WhotViewComponents.swift`'s `WhotFrameSlot` (`handCard(id)`, `discardTop`, `stock`, `opponentSlot(seat:index:)`) is recorded via `anchors` but unread until W5c adds flights — there is no flying-card state at all yet (no hidden-ID sets), since nothing needs to hide a source without a flight to hide it for. The step driver commits every `WhotEvent` case then dwells per SPEC §5's duration table (`.skipped`/`.generalMarketDrawn` dwell for their per-seat total rather than staggering, since there's no visual per seat yet to stagger); `.dealt` is handled for exhaustiveness but never actually fires (the initial deal isn't an animated step, same gap as Scopa's `.roundBegan`-less first deal).
      - The utility row's mode bar is a plain `Spacer()` (W5b's `WhotModeBarView` goes there); the hand view already wires taps straight to `game.selectCard(_:)` (which raises a legal card, dimming/haptic-rejecting an illegal one) since that manager method already existed from W3 — but there's no way to confirm a play or open the Whot suit picker yet, so a raised card just sits highlighted until W5b adds the Play/Draw buttons and `WhotSuitPickerView`.
      - Win screen is the plain form SPEC §5 calls for: headline "Whot!" plus the default "You won!"/"Your opponent won!" line, no results panel, no placing lines (v1 has nothing else to score).
      - Real `xcodebuild` (Debug/iphonesimulator, `CODE_SIGNING_ALLOWED=NO`) is green with zero warnings besides the usual "Metadata extraction skipped, no AppIntents.framework dependency found" toolchain notice. Not seen on a simulator — no in-game state is reachable without the iMessage-send blocker (W9); W5b/W9 cover interaction and the visual pass.
      - `DeckedOut MessagesExtension/Themes/StoreManager.swift` still has the same stray uncommitted `consumableHandler` WIP noted since Idiot I5b (through every game since); left untouched and uncommitted again this run. The uncommitted PNG resaves under `Assets.xcassets/CardBacks/` are also left untouched, same as every run since Whot W2.
  - [x] W5b: Selection + the Whot suit picker — `WhotSuitPickerView`, `WhotModeBarView`, hand tap handling, Draw button
    - Notes:
      - Hand-tap wiring (raising a legal card into `game.selectedCard`) already existed from W5a; this task added the confirm/suit/draw path. `WhotModeBarView.swift` (utility row, replacing W5a's placeholder `Spacer`) switches on `game.phase`/`selectedCard`/`mustDrawForViewer`: "Pick a card" hint with nothing raised, a Play button once a card is raised (disabled on a raised Whot until `pendingCalledSuit` is set), a Draw button (`game.pendingPenaltyDescription ?? "Draw a card"`) when there's no legal play, and Scopa's "Waiting for %@…" pattern otherwise.
      - `WhotSuitPickerView.swift` (new) is a row of 5 circular suit-glyph buttons calling `game.chooseCalledSuit(_:)`, shown by `WhotGameView` between the utility row and the hand — not inside the utility row itself — whenever `game.selectedCard?.isWhot == true` (SPEC §5 allows either placement; the utility row is too narrow at 375pt for 5 buttons plus Play once the Rules/Skip buttons and their Voice Control text labels are showing). Each button's glyph color matches its suit's card-face accent, pulled from a new `WhotCardFaceView.accentColor(for:)` static (refactored out of the existing private `accent` computed property so both views share one color mapping).
      - `WhotGameView` also gained the Scopa-style `.onChange(of: game.phase)` that calls `game.cancelSelection()` when the phase leaves `.playPhase`, so a stale raised card/suit never lingers past the viewer's turn, and an `.animation(value: game.selectedCard)` so the suit picker's insert/remove is animated.
      - New unextracted strings for W8: `Name a shape`, `Play` (likely already exists from Scopa/Euchre — check first), `Draw a card`, `Names this shape as the next card to match.`, `Draws from the market.`; `Pick a card`/`Waiting for %@…` reuse the existing Scopa/Idiot keys. `pendingPenaltyDescription`'s `"Draw \(amount)"` string was already added at W3.
      - Real `xcodebuild` (Debug/iphonesimulator, `CODE_SIGNING_ALLOWED=NO`) is green with zero warnings besides the usual "Metadata extraction skipped, no AppIntents.framework dependency found" toolchain notice. Not seen on a simulator — no in-game state is reachable without the iMessage-send blocker (W9); W5c/W9 cover the animated flights and the visual/interaction pass.
      - `DeckedOut MessagesExtension/Themes/StoreManager.swift` still has the same stray uncommitted `consumableHandler` WIP noted since Idiot I5b (through every game since); left untouched and uncommitted again this run. The uncommitted PNG resaves under `Assets.xcassets/CardBacks/` are also left untouched, same as every run since Whot W2.
  - [x] W5c: Step animations per SPEC §5's duration table (`.played`, `.skipped`, `.generalMarketDrawn`, `.drew`, `.marketReshuffled`)
    - Notes:
      - `WhotGameView.swift` gained the Idiot-style flight-layer state (`flyingCards: [WhotFlyingCard]`, `transientID`, `hiddenPlayerCardIDs`, `hiddenSeatCards: [Int: Int]`, `flashingSeats`, `stockEffect: WhotStockEffect`) plus `flyingCardLayer`/`flyingCardView(_:)`, `newFlyingCard`/`updateFlyingCard`, `fanSlot(seat:handCount:fromEnd:)`. `WhotFlyingCard`/`WhotStockEffect` live in `WhotViewComponents.swift`. `clearTransientState()` (new) resets all of it on a driver restart, called from `restartStepDriver()` like every prior game.
      - `WhotFlyingCard` has no shared `CardView` to reuse (Whot's own note from W5a): `flyingCardView(_:)` reimplements `CardView`'s exact 3D-flip shape (`FlipOpacity` + `rotation3DEffect`) with `WhotCardFaceView` as the front instead of an `Image`, and `CrossfadingBackImage` as the back.
      - `.played`: `flyToPile` — the viewer's own card is already visible and flies face up from `.handCard(id)`; an opponent's flies face down from the fan's last slot and flips face up mid-flight (`fanSlot(fromEnd: 0)`), landing on `.discardTop`. Confirms SPEC §5.3's note that a Whot's suit picker has already closed by the time the flight starts: `confirmPlay()` already clears `selectedCard` before queuing the step (W5b), so nothing extra was needed.
      - `.skipped`: `flashSkip` sets `flashingSeats` (all named seats flash together — "can overlap" per SPEC) for the full 0.4×count dwell; `WhotOpponentsView` gained a red-fill overlay + `flashingSeats` param, `WhotFaceDownFan` gained `hiddenFromEnd: Int` (opacity-0 on the fan's trailing N slots, positions stay stable for anchors) — same technique as `IdiotFaceDownFan`'s `hiddenFromEnd`, but by opacity since `WhotFaceDownFan` only takes a `cardCount`, not real cards.
      - `.generalMarketDrawn`: `flyGeneralMarket` — since the step's `after` table already has every seat's new card, it diffs each named seat's `before`/`after` hand once (not incrementally), commits once with all arrivals hidden at their landing slots, then flies each with `delay: index * 0.5` (staggers the starts per SPEC's "0.5 per seat"), total dwell `0.5 × seats.count`.
      - `.drew`: `flyDraw` mirrors Idiot's `flyIntoHand` (diff `before`/`after` for the arriving cards, cap the flight count at 6 for a very large stacked Pick-Two/Three chain, fan multiple cards in with `delay: index * 0.08`), dwell `0.5 + 0.1×(count-1)` per SPEC.
      - `.marketReshuffled`: `reshuffleMarket` — no per-card flight (the discard pile only ever renders its single top card, so there's nothing to show the other cards moving from), just `WhotStockEffect.glow` pulsing the stock's `.brightness()` for the 0.4s SPEC dwell.
      - `WhotTableView` gained `stockEffect: WhotStockEffect = WhotStockEffect()` (default keeps every other call site compiling); `WhotOpponentsView` gained `hiddenFromEnd`/`flashingSeats` (both defaulted); `WhotPlayerHandView` gained `hiddenCardIDs: Set<Int> = []` (opacity-0, same pattern as Idiot's).
      - Real `xcodebuild` (Debug/iphonesimulator, `CODE_SIGNING_ALLOWED=NO`) is green with zero warnings besides the usual "Metadata extraction skipped, no AppIntents.framework dependency found" toolchain notice. Not seen on a simulator — no in-game state is reachable without the iMessage-send blocker (W9); the visual pass (flight positions/timing, whether the skip flash and stock shimmer read clearly) is still owed there, same caveat as every prior game's animation subtasks.
      - `DeckedOut MessagesExtension/Themes/StoreManager.swift` still has the same stray uncommitted `consumableHandler` WIP noted since Idiot I5b (through every game since); left untouched and uncommitted again this run. The uncommitted PNG resaves under `Assets.xcassets/CardBacks/` are also left untouched, same as every run since Whot W2.
  - [x] W5d: Plain win screen (no results panel — SPEC §5) (already built as part of W5a — `WhotGameView.statusOverlay`'s `.gameEndPhase` branch was already a bare `WinScreenView(playerHasWon:winMessage:)` with no results panel/placing lines, matching SPEC §5 exactly; verified against the SPEC line, confirmed with a real `xcodebuild -project DeckedOut.xcodeproj -scheme "DeckedOut MessagesExtension" -sdk iphonesimulator -configuration Debug CODE_SIGNING_ALLOWED=NO` clean rebuild, zero warnings besides the usual "Metadata extraction skipped" toolchain notice; no code changes needed)
- [x] W6: Transcripts + invite chant (`Games/Whot/TranscriptViews/`) per SPEC §6
  - Notes:
    - `WhotTranscriptInvite`/`InviteHand` copy Idiot's precedent verbatim (chant already existed from W4a). `WhotTranscriptV2`/`PlayerHand` are new: the hand fan reuses `WhotCardFaceView` (no `CardView`/`Card` for Whot, per W2's note), capped at 8 with a `+N` badge; below it, the discard pile's top card plus a called-suit badge (mirrors `WhotTableView`'s pile, scaled down), then a compact per-opponent "Cards left: %lld" row (new key, distinct from the existing `cardsLabel` VoiceOver helper). Game over: SPEC §6/§0 has no designated loser, so `playerWon` is just `table.winningSeat == seat` — same shape as Scopa/Euchre's team-vs-team win check, not Idiot's Idiot-vs-everyone-else split.
    - `WhotManager.seatName(_:)` (`WhotText.swift`) is now a thin wrapper around a new `static func seatName(_:playerCount:viewerSeat:)`, so the transcript (which has no `WhotManager` instance bound to its own `WhotV2GameState`) can name seats the same way the live game view does — same refactor Scopa did for its `seatName`/`teamLabel`.
    - `MessagesViewController.swift`'s `.whot` transcript case now decodes `WhotV2GameState` and picks `WhotTranscriptInvite` vs `WhotTranscriptV2` by `seats.contains(WhotManager.unclaimedSeat)`, replacing the W3 placeholder error text — same pattern as every prior game.
    - New unextracted strings for W8: `Cards left: %lld`; captions/Voice Control labels (`Let's Play Whot!`, `Whot`, `Whot game`, `Whot Invite`, `Whot Game Invite`, `Whot card game`, `Your turn in Whot!`, `I won in Whot!`, `You won in Whot!`) were already declared at W3/W4a but aren't in the catalog yet either — W8 covers all of it together.
    - Real `xcodebuild -project DeckedOut.xcodeproj -scheme "DeckedOut MessagesExtension" -sdk iphonesimulator -configuration Debug CODE_SIGNING_ALLOWED=NO` clean rebuild is green, zero warnings besides the usual "Metadata extraction skipped, no AppIntents.framework dependency found" toolchain notice. Not seen on a simulator — no in-game state is reachable without the iMessage-send blocker (W9).
    - The stray uncommitted `StoreManager.swift` `consumableHandler` WIP and the uncommitted `Assets.xcassets/CardBacks/` PNG resaves (both noted since Whot W2) are still present and still left untouched/uncommitted this run.
- [x] W7: Menu card/submenu + rules pages per SPEC §7 — placeholder `whotArt`/`whotTitleText`/`WhotDefault` assets (final art and the card-face style question are HUMAN decisions)
  - Notes:
    - Submenu, `availableGames`, gates and `titleTextName`/`artName` already existed from W3/W4b. W7 added `RulesView`'s `.whot` title ("Whot Rules") and 4 pages per SPEC §7.2 (page 3's symbol is `xmark`, chosen over the SPEC's placeholder `suit.spade.fill` since no official "cross" glyph exists and `xmark` doubles as a visual "can't play" cue) and the placeholder imagesets `whotTitleText.imageset` (stacked Times New Roman Bold "Whot" top-left + 180°-rotated copy, English only — no zh/ko/ru variants yet) and `whotArt.imageset` (one large dark 5-point star, mostly transparent), both 682×1023 RGBA, built with PIL. `WhotDefault.png` (from W4a) was already an adequate placeholder, not regenerated. Build-checked only, not visually checked in the running app (no simulator UI pass — that's W9, blocked on the iMessage-send blocker).
    - `DeckedOut MessagesExtension/Themes/StoreManager.swift`'s stray uncommitted `consumableHandler` WIP (noted since Idiot I5b, through every game since) and the uncommitted `Assets.xcassets/CardBacks/` PNG resaves (noted since Whot W2) are still present and still left untouched/uncommitted this run.
- [x] W8: Localization across 21 languages per SPEC §8, using `docs/cribbage/tools/l10n/` — split into ordered subtasks (translate a batch, merge with `merge_strings.py`, rebuild):
  - [x] W8a: 5 caption keys (merged `manual`), the `Whot`/`Whot!` keys, 4 Voice Control labels, the 5 shape-suit names (`Circle`, `Triangle`, `Cross`, `Square`, `Star`) and the card-name format `%@ %lld` (17 keys; `docs/whot/l10n/w8a_build.py`)
  - [x] W8b: game-term keys (8 keys: `Draw`, `Draw %lld`, `Draw a card`, `Draws from the market.`, `Name a shape`, `Names this shape as the next card to match.`, `Cards left: %lld`, `Empty`; `docs/whot/l10n/w8b_build.py`)
  - [x] W8c: rules keys (6 keys: `Whot Rules`, `Can't Play?`, and the four `RulesView.swift` page descriptions — `Special Cards`/`How to Win`/`The Deal`/`The Play` titles already exist in the catalog, reused as-is), `DeckInviteChantGame.whot` forms sized per lead width for the locales still on the default chant, rebuild, spot-check no Whot key missing a language
  - Notes:
    - W8c: "Whot Rules" follows Euchre's undeclined-proper-noun `<game> Rules` shape (fi genitive `Whotin`, tr bare `Whot Kuralları`, pl/ru undeclined `Whot`) rather than Idiot's declined Polish/Russian forms, since Whot isn't a real word there either. "Can't Play?" is a new short rhetorical-question title, distinct from (not copied from) the existing full-sentence VoiceOver hint `Can't play this card` — a heading needs different grammar than a hint sentence. The four page bodies reuse W8a's shape nouns and untranslated "Whot", and W8b's literal-per-language "market" and draw vocabulary; `pick-two`/`pick-three` are kept as literal English game-jargon in every language (parallel to how Euchre kept "euchred" untranslated inside its win-condition page). Chant: `DeckInviteChantGame.whot` gained ru ` ВОТ ` (phonetic, W→V as in "Ватт", centred in the 5-wide lead), ja `ウォット` (4-wide, matches the 4-wide lead), ko `워트` (2-wide, within 1 of the 2,3 lead), zh-Hans/zh-Hant ` 沃特` (2-char transliteration centred in the 3-wide lead); da/tr/en already had the bare `["WHOT"]` from W4a, every other Latin-script locale needed no override since the untranslated `[" WHOT"]` default (5-wide) already sits within 1 of every Latin lead's width; hi/vi still fall back to the English chant, as every other game does. Real `xcodebuild -project DeckedOut.xcodeproj -scheme "DeckedOut MessagesExtension" -sdk iphonesimulator -configuration Debug CODE_SIGNING_ALLOWED=NO -derivedDataPath build/agent-dd clean build` is green, zero warnings besides the usual "Metadata extraction skipped, no AppIntents.framework dependency found" toolchain notice. `extract_new_keys.py` (unfiltered) now reports 0 new keys project-wide — this closes out W8 (W8a–c all merged); only W9 (simulator verification) remains, blocked on the iMessage-send blocker. Spot-checked all 6 W8c keys have a non-empty value in all 21 languages. No native-speaker review, same standing caveat as every prior l10n batch — the chant transliterations (no prior in-catalog Whot transliteration to confirm against) are the most likely to want a second look.
    - `DeckedOut MessagesExtension/Themes/StoreManager.swift`'s stray uncommitted `consumableHandler` WIP (noted since Idiot I5b, through every game since) and the uncommitted `Assets.xcassets/CardBacks/` PNG resaves (noted since Whot W2) are still present and still left untouched/uncommitted this run.
    - W8b: "Market" (Whot's own name for the stock/draw pile, per SPEC/engine/manager/view) is translated literally per language — the only game here that calls its stock a market, so nothing to collide with. `Draw`/`Draw %lld`/`Draw a card` reuse the draw verb and "card" noun already established by Crazy 8s' merged keys (`Draws a card.`, `Draw from the deck`, `Draw from the discard pile`); `Draw a card` is modeled word-for-word on Idiot's `Pick up the pile` (object+verb languages keep that order, e.g. de `Karte ziehen`). `Name a shape`/`Names this shape as the next card to match.` reuse the imperative-hint phrasing from Cribbage's discard hints and Euchre's `Makes this suit trump.` pattern. `Cards left: %lld` follows the `Tricks: %lld`/`Total: %lld` noun-colon-count shape (fr space-before-colon, halfwidth colon in ja/zh). `Empty` reuses each language's bare adjective from the already-merged `Empty discard pile.`. After W8b the extractor reports only W8c's 6 rules/chant keys left. Real `xcodebuild -project DeckedOut.xcodeproj -scheme "DeckedOut MessagesExtension" -sdk iphonesimulator -configuration Debug CODE_SIGNING_ALLOWED=NO -derivedDataPath build/agent-dd clean build` is green, zero warnings besides the usual "Metadata extraction skipped, no AppIntents.framework dependency found" toolchain notice. Spot-checked all 8 W8b keys have a non-empty value in all 21 languages. No native-speaker review, same standing caveat as every prior l10n batch.
    - `DeckedOut MessagesExtension/Themes/StoreManager.swift`'s stray uncommitted `consumableHandler` WIP (noted since Idiot I5b, through every game since) and the uncommitted `Assets.xcassets/CardBacks/` PNG resaves (noted since Whot W2) are still present and still left untouched/uncommitted this run.
    - Key list found via `extract_new_keys.py build/agent-dd "DeckedOut MessagesExtension/Localizable.xcstrings"` (unfiltered — `--only-path-substring Whot` misses `RulesView.swift`/`MessagesViewController.swift` keys) after an `xcodebuild -derivedDataPath build/agent-dd`: 26 auto-extracted keys + 5 manual caption keys (never caught by the extractor, same as every prior game — `MessagesViewController.swift`'s per-game `NSLocalizedString` captions don't show up in `.stringsdata` the way `WhotText.swift`/`WhotTranscript*.swift` calls do) = 31 total, split W8a(17)/W8b(8)/W8c(6).
    - W8a: "Whot" stays untranslated everywhere per SPEC §8, treated like Euchre/Cribbage's consonant-initial forms rather than Idiot's declined Polish ("Idiota"/"Idiocie" — Idiot is a real Polish word, Whot isn't) or Euchre's vowel-eliding French ("à l'Euchre" — Whot's initial "wh" is a consonant sound, so "au Whot"/"à Whot", no elision, matching Cribbage's "au Cribbage"/"à Cribbage" pattern). Finnish/Turkish suffixes use back-vowel harmony since Whot's only vowel ("o") is back, matching Idiot's own "-t"-ending forms (Whotia/Whotissa/Whotiin, Whot'ta/Whot'a). The 5 shape-suit names are plain geometry nouns, translated for meaning (tr `Cross` → `Çarpı`, an "X-mark" word, matching `RulesView.swift`'s SF `xmark` glyph choice for the suit rather than a religious-cross or plus-sign word). `%@ %lld` (a card's spoken name, e.g. "Circle 4") is kept as plain juxtaposition in every language — no language needed positional reordering for a shape+number label. No native-speaker review, same standing caveat as every prior game's l10n batches.
    - After W8a, the extractor reports exactly 14 remaining keys, all in W8b/W8c. Real `xcodebuild -project DeckedOut.xcodeproj -scheme "DeckedOut MessagesExtension" -sdk iphonesimulator -configuration Debug CODE_SIGNING_ALLOWED=NO -derivedDataPath build/agent-dd clean build` is green, zero warnings besides the usual "Metadata extraction skipped, no AppIntents.framework dependency found" toolchain notice present on every build of this target regardless of code changes. Spot-checked all 17 W8a keys have a non-empty value in all 21 languages.
    - `DeckedOut MessagesExtension/Themes/StoreManager.swift`'s stray uncommitted `consumableHandler` WIP (noted since Idiot I5b, through every game since) and the uncommitted `Assets.xcassets/CardBacks/` PNG resaves (noted since Whot W2) are still present and still left untouched/uncommitted this run.
- [ ] W9: Simulator play-through verification (needs 👤: Set up a way to actually send iMessage games: two simulators signed into sandbox Apple IDs with iMessage, or two real devices — same blocker already logged under Cribbage's T4b-e/T5/T8)

## Yaniv?
Notes:
- Spec: `docs/yaniv/SPEC.md` (v1). Human vs human only, no AI. **2-5 players**, everyone for themselves, multi-round draw/discard game with a running score and mid-game elimination — the first game here with that shape; closest sibling is Scopa (round-based, V2-only) for the app plumbing, but nothing else has elimination. **V2-only, no V1 payload**, even for a 1v1 chat.
- Card model reuses the shared `Card`/`Suit`/`Rank` for all 52 non-joker cards plus a small new `YanivCard` wrapper (`Games/Yaniv/Logic/YanivCardDef.swift`) adding the 2 jokers. No new card-face art needed anywhere — even the jokers already have themed imagesets (`jokerRed`/`jokerBlack` + America/Enchanted variants) sitting unused in the asset catalog since some earlier theme work; every other theme falls back to the base joker art automatically via the existing `CurrentTheme` fallback logic. This is the first game needing zero placeholder card art.
- The trickiest engine piece: discard combos (single card, same-rank set, same-suit run) with jokers as wildcards, precisely defined in SPEC §0/§2.5's invariants — read that section closely before starting Y2, especially the run's "span fits in 0...12" boundary condition and the "at least one non-joker anchor" rule.
- The Asaf scoring rule (SPEC §0) deliberately follows Pagat's more literal wording (nobody but the caller gets a special 0) over the more commonly repeated paraphrase; flagged in SPEC's closing Notes as the first thing to revisit if real play feels wrong.
- Message volume is a real open question (SPEC §3.3) — measure with Y2's fuzz harness; flag a shorter elimination target (200 is the hardcoded default) as a HUMAN tuning decision if it comes back very large, same pattern as Hearts'/Scopa's/Euchre's length dials.
- Y-tasks follow the project rules' new-game recipe, adapted per SPEC:
- [x] Y1: Researched Yaniv's rules (Pagat + Wikipedia), decided v1 scope, and wrote `docs/yaniv/SPEC.md`
  - Notes:
    - Confirmed via a second, more targeted Pagat fetch that the Asaf scoring text literally says "the other players score whatever they had in their hands as points" — i.e. every non-caller scores their own hand total in both the success and Asaf cases, only the caller's own score differs (0 vs. hand+30). This is a real point of variance between sources online (many paraphrases claim the Asaf "winner" scores 0); SPEC §0 documents the choice and cites the exact quote.
    - Also confirmed from Pagat: the next round's starter is "the player with the lowest total," ties broken clockwise from the caller's left — this doubles as the only "dealer" rotation the engine needs (SPEC §2.3 deliberately has no independent dealer field).
    - Verified the existing asset catalog already has joker art (`Assets.xcassets/jokerCards/`) wired into the America/Enchanted themes' partial front-theming (`DeckTheme.swift`'s `fronts` comment literally says "only the jokers & ace of spades is themed" for America) but unused by any game logic yet — confirmed `CurrentTheme.themedFrontName(for:)` falls back to the un-themed base name when a theme has no joker variant, so no HUMAN art task is needed for jokers at all, unlike every other placeholder-art task in this file.
    - Confirmed the shared `Card`/`Suit`/`Rank` model (`Utility/CardDef.swift`) has no joker representation and no other game's logic references "Joker" (`Localizable.xcstrings`/`MainMenuView.swift`'s existing `Joker` string is for the unrelated "Joker win screen" QOL idea, not a card) — Yaniv is the first to actually need one.
- [x] Y2: Pure engine `YanivCardDef.swift` + `YanivEngine.swift` (`Games/Yaniv/Logic/`) per SPEC §2, verified by a standalone harness under `docs/yaniv/tools/engine-harness/` (model: `docs/scopa/tools/engine-harness/`) — named scenarios and invariants per SPEC §2.5, fuzz ≥2000 games per player count 2-5 (biased toward low-value discards so Yaniv calls and eliminations actually occur), determinism, JSON round trip, replay equality
  - Notes:
    - Both `YanivCardDef.swift`/`YanivEngine.swift` and the full harness (`run.sh`, `tests/{Support,Scenarios,Fuzz,main}.swift`) were already present uncommitted at the start of this run (from an earlier interrupted run) and matched SPEC §2/§2.5 closely — this task reviewed the engine line by line against the SPEC (combo validation, reshuffle-excludes-current-play, Asaf/tie scoring, 100/200/elimination thresholds, next-starter tie-break and its elimination fallback), ran the harness, and adopted it rather than redoing it. `docs/yaniv/tools/engine-harness/run.sh --games 2000` passes clean: 554.2M checks, 0 failures (~22.6 min). Every named scenario in SPEC §2.5's checklist has a matching `Scenarios.swift` case; `Fuzz.swift` covers determinism, JSON round trip, and replay equality after every turn, both a uniformly-random and a greedy (biggest-combo, call-the-moment-it's-legal) strategy across 2-5 players.
    - Message volume (SPEC §3.3): greedy (realistic-play proxy) averages 349-481 messages/game across 2-5 players, max ~481 — comparable to Hearts' measured ~600, not "very high," so no HUMAN flag for a shorter elimination target. Pure-random play is far higher (1518-1851) since it rarely calls Yaniv even when legal — not representative of real play, same caveat Euchre/Spades' fuzz notes make about their own random-bidding numbers.
    - The full MessagesExtension build (`xcodebuild -scheme "DeckedOut MessagesExtension" -sdk iphonesimulator`) stays green with these two new files present and zero new compiler warnings; they aren't referenced by anything yet (Y3 wires `GameType.yaniv` and the manager).
- [x] Y3: V2 payload (`YanivV2GameState`, `YanivGameState.swift`) and `YanivManager` (`YanivGameManager.swift`) per SPEC §3, payload-size measured (2-5 seats), plus the `GameType.yaniv` sites that compile without new views
  - Notes:
    - `YanivGameManager.swift`/`YanivGameState.swift` and the engine-harness `Shims.swift`/`Payload.swift` were already present uncommitted at the start of this run (from an earlier interrupted run), plus matching diffs to `MessagesViewController.swift`/`MainMenuView.swift`/`RulesView.swift`. Reviewed all of it line by line against SPEC §3/§4 (payload shape, tolerant decoding, send-gate, mid-turn stash, join flow, the `[Card]`-workaround properties) — it matches the Scopa/Idiot manager shape precisely and every site listed in SPEC §4 that Y3 owns (not Y4a's) was present. Adopted as-is rather than redoing it.
    - `run.sh --games 100` passes clean: 27.6M checks, 0 failures (~67s), including the new payload checks (worst-case URL 1754 chars over 2-5 seats, well under the 4000 budget; round-trip and tolerant-decoding checks all pass).
    - Real `xcodebuild -scheme "DeckedOut MessagesExtension" -sdk iphonesimulator -configuration Debug CODE_SIGNING_ALLOWED=NO clean build` is green with zero warnings besides the usual "Metadata extraction skipped, no AppIntents.framework dependency found" toolchain notice present on every build of this target regardless of code changes.
    - `presentGameView`, `GameCenterManager.Achievement.firstWinYaniv`/`reportWin`, `WinTracker.totalWins`, and `DeckInviteChantGame.yaniv` are correctly still absent — all deferred to Y4a per SPEC's own task split (matches Idiot I3/Scopa SC3/Whot W3's precedent). `revealGameEndIfNeeded` already calls `WinTracker.shared.recordWinOnce(for: "Yaniv", ...)` with the achievement call commented out until Y4a, same pattern as every prior game.
    - `DeckedOut MessagesExtension/Themes/StoreManager.swift` still has the same stray uncommitted `consumableHandler` WIP noted since Idiot I5b (through every game since, including all of Whot); left untouched and uncommitted again this run — not part of Y3's scope. The uncommitted PNG resaves under `Assets.xcassets/CardBacks/` (noted since Whot W2) are also left untouched again.
- [x] Y4: App integration per SPEC §4 — compiling placeholder views with final init signatures
  - [x] Y4a: Non-menu sites — `presentGameView` branch, `YanivRootView`/`YanivGameView` placeholders (`Games/Yaniv/UI/`), `WinTracker.totalWins`, `GameCenterManager.Achievement.firstWinYaniv` + sync + `reportWin`, `DeckInviteChantGame.yaniv`, placeholder `YanivDefault` transcript image
    - Notes:
      - `YanivRootView`/`YanivGameView` are straight copies of `WhotRootView`/`WhotGameView`'s placeholder shape (join gate, then a bare centered "Yaniv" title text, `.environmentObject`/`.id(sessionID)` wiring) — compiles against `YanivManager`'s real surface (`needsToJoin`, `isSettlingAfterJoin`, `unclaimedSeat`, `seats`, `sessionID`), no logic yet (Y5 builds the real table).
      - `YanivGameManager.swift`'s `revealGameEndIfNeeded` now calls `GameCenterManager.shared.reportWin(firstWin: .firstWinYaniv)` (the Y3 marker comment is gone).
      - `YanivDefault.png` is a generated placeholder (Ace of Spades, 2 of Hearts, 3 of Diamonds, and a Joker card on green felt, 1080×720 RGB, built with PIL, rendered with the shared `Card` suit glyphs like Scopa's/Idiot's placeholders since Yaniv reuses the standard deck — unlike Whot's own shape-suit art).
      - `DeckInviteChantGame.yaniv` added with the SPEC-given default `var yaniv = ["YANIV"]` (5 wide); also added en/da/tr overrides `[" YAN", "IV!!"]` (4-wide leads split 4,4, following Idiot's/Scopa's precedent for a 5-letter name: first 3 letters space-padded, last 2 letters + "!!"). Non-Latin locales (ru/ja/ko/zh) still fall back to the default until Y8, per SPEC §6.
      - Real `xcodebuild -project DeckedOut.xcodeproj -scheme "DeckedOut MessagesExtension" -sdk iphonesimulator -configuration Debug CODE_SIGNING_ALLOWED=NO -derivedDataPath build/agent-dd clean build` is green with zero warnings besides the usual "Metadata extraction skipped, no AppIntents.framework dependency found" toolchain notice present on every build of this target regardless of code changes.
      - `DeckedOut MessagesExtension/Themes/StoreManager.swift`'s stray uncommitted `consumableHandler` WIP (noted since Idiot I5b, through every game since) and the uncommitted `Assets.xcassets/CardBacks/` PNG resaves (noted since Whot W2) are still present and still left untouched/uncommitted this run — unrelated to Y4a.
  - [x] Y4b: Menu sites in `MainMenuView` (`availableGames`, submenu case, pulse/send-reminder gates)
    - Notes:
      - Added `MenuGame(type: .yaniv, title: "Yaniv")` to `availableGames`, a `case .yaniv: yanivSubmenuView` arm to the top-level `switch activeSubmenu`, a new `yanivSubmenuView` (returns `cribbageSubmenuView`, matching Spades/Hearts/Euchre/Idiot/Scopa/Whot's precedent — SPEC §7.1 confirms the deck stack with the hand-size picker hidden), and `.yaniv` to the single reminder-bubble pulse gate (the `activeSubmenu == .ginRummy || … || .whot` check in `deckSection`). `titleTextName`/`artName` already had `.yaniv` cases from an earlier task. No other exhaustive switch in this file needed a new case (the rest have `default:`). Real `xcodebuild … clean build` is green, zero warnings.
- [x] Y5: Game UI (`Games/Yaniv/UI/`) per SPEC §5 — split into ordered subtasks:
  - [x] Y5a: Static table — `YanivGameView` layout, `YanivOpponentsView` (score + eliminated badge), `YanivDiscardView` (fanned `lastPlay`, not just a top card), `YanivPlayerHandView` (multi-select), `YanivText`, `YanivViewComponents`, rules/skip buttons, waiting/update/win overlays, a minimal step driver
    - Notes:
      - Files in `Games/Yaniv/UI/`: `YanivGameView` (Idiot/Scopa-shaped: commit-then-dwell driver per SPEC §5's duration table — `.roundBegan` 0.9, `.discarded` 0.4+0.1/extra card, `.drew`/`.stockReshuffled` 0.4, `.roundScored` 1.2 (no panel yet, that's Y5d), `.gameOver` 0.2 — no flights; `anchors`/`hiddenPlayerCardIDs`/`hiddenDiscardCardIDs`/`hiddenSeatCards` are already plumbed for Y5c but stay empty for now), `YanivOpponentsView` (+ `YanivFaceDownFan`, copied from `IdiotOpponentsView`'s 1-4-seat row/2x2-grid layout verbatim; reuses `IdiotSeatStyle` directly like Whot did), `YanivDiscardView` (stock badge + the whole `lastPlay` fanned so both ends are visible — no per-card taps: the draw-source choice is a `YanivModeBarView` button per SPEC, not a tap on the discard, so this view is display-only even after Y5b), `YanivPlayerHandView` (Idiot's face-up-multi-select shape ported to `[YanivCard]`, `selectedCardIDs: Set<Int>`), `YanivText` (seat naming copied from `IdiotText.seatName` verbatim for 2-5 seats; `cardName` adds a fixed `Joker` string since a joker has no `Card`), `YanivViewComponents` (`YanivFrameSlot`: `handCard`/`discardCard`/`opponentSlot`/`stock`; `YanivEliminatedBadge`). No `YanivFlyingCard` type yet — left for Y5c, matching every prior game's precedent.
      - Added a small "Round n · Score n" capsule (not a SPEC-listed file — each opponent's score already lives on their own plate per SPEC, but the viewer has no plate, so this is the only place their own running score and the round number show) between the opponents row and the discard/stock area; uses the `Round %lld`/`Score: %lld` keys SPEC §8 already lists.
      - `YanivPlayerHandView`'s `onTap` and the hand's `dimmedCardIDs`/`selectedCardIDs` computation (in `YanivGameView`, checking `YanivTable.isValidCombo(selected + [card])` per card) are built but not wired to `game.toggleSelection` yet — Y5b does that (SPEC's own task split), so nothing is tappable this task, matching Scopa SC5a's precedent exactly.
      - Win screen: `showsResultLine: false` with `winMessage` itself set to "You won!"/"Your opponent won!"/(no-winner) "The game has ended", since SPEC's "plain form" wording already names those exact three headlines and repeating a second identical subtitle line would be redundant.
      - New unextracted strings for Y8 (beyond SPEC §8's own list): `Round %lld` and `Score: %lld` were already listed there; also `Selected`, `Can't play this card` (reused Idiot/Euchre keys), `The game has ended`, `Eliminated` (also SPEC-listed).
      - Real `xcodebuild -project DeckedOut.xcodeproj -scheme "DeckedOut MessagesExtension" -sdk iphonesimulator -configuration Debug CODE_SIGNING_ALLOWED=NO -derivedDataPath build/agent-dd clean build` is green, zero warnings. Not seen on a simulator — no in-game state is reachable without the iMessage-send blocker (Y9); Y5b/Y5c/Y9 cover interaction, flights, and the visual pass.
      - The stray uncommitted `StoreManager.swift` `consumableHandler` WIP and the uncommitted `Assets.xcassets/CardBacks/` PNG resaves (noted since Idiot I5b / Whot W2) are still present and were left untouched/uncommitted again this run — unrelated to Yaniv.
  - [x] Y5b: Combo selection + draw-source flow — `YanivModeBarView`, hand multi-select wired to `toggleSelection`, the Stock/Take-first/Take-last picker, the Yaniv! call button
    - Notes:
      - `YanivGameManager.swift` already had every action this task needed (`toggleSelection`, `chooseDrawSource`, `confirmDiscard`, `callYaniv`, `cancelSelection`, `pickupChoices`, `isSelectionValidCombo`, `canCallYanivForViewer`) from Y3/Y4 — this was UI-only wiring, no manager changes. `YanivPlayerHandView`'s `onTap` (already accepting a `(YanivCard) -> Void`, unwired at Y5a) now calls `game.toggleSelection` directly.
      - `YanivModeBarView.swift` (new, replaces the utility row's `Spacer` placeholder): nothing raised → "Pick cards to discard" hint + a "Yaniv!" button (disabled unless `canCallYanivForViewer`); a valid combo raised → a compact draw-source row (`Stock`, plus `Take <card>` for each end `pickupChoices` actually offers, toggled via `chooseDrawSource`) followed by a Play button gated on `pendingSource != nil`; an invalid non-empty selection → a rejection hint, no Play button; not the viewer's turn → the shared "Waiting for %@…" pattern.
      - Chose bar buttons over tapping the discard fan directly for the pickup choice: the manager's surface is a single `chooseDrawSource(_:)` entry point built around the three-way `YanivDrawSource` enum, not a per-card tap target, and every other prior game with a similar "which of a few options" choice (Euchre's trump call, Whot's suit picker) uses a utility-row bar rather than taps on the table display. `YanivDiscardView` stays display-only, matching its existing Y5a note that both ends are shown for readability.
      - `Take <card>` reuses `YanivManager.cardName(_:)` for its full localized text (e.g. "Take Queen of Hearts") rather than a shortened label, matching SPEC §8's `Take %@` vocabulary entry directly; long names shrink via `minimumScaleFactor(0.6)` — the exact fit across 2-5 seats' worth of buttons alongside the rules/skip icons still needs a visual pass in Y9 (build-checked only here, same caveat as every prior game's interaction subtasks — no in-game state is reachable without the iMessage-send blocker).
      - New unextracted strings for Y8 (beyond SPEC §8's own list): `Pick cards to discard`, `Not a valid combo`, `Calls Yaniv, ending the round.`, `Call Yaniv` (Voice Control input label); `Yaniv!`, `Take %@`, `Stock`, `Waiting for %@…`, `Play`, `Plays the raised cards.`, `Confirm` were already listed in SPEC §8 or reused verbatim from Idiot's existing key.
      - Real `xcodebuild -project DeckedOut.xcodeproj -scheme "DeckedOut MessagesExtension" -sdk iphonesimulator -configuration Debug CODE_SIGNING_ALLOWED=NO -derivedDataPath build/agent-dd clean build` is green, zero warnings besides the usual "Using the first of multiple matching destinations" xcodebuild notice (present regardless of code changes).
      - The stray uncommitted `StoreManager.swift` `consumableHandler` WIP and the uncommitted `Assets.xcassets/CardBacks/` PNG resaves (noted since Idiot I5b / Whot W2) are still present and were left untouched/uncommitted again this run — unrelated to Yaniv.
  - [x] Y5c: Step animations per SPEC §5's duration table (`.roundBegan`, `.discarded`, `.drew` from stock and from pickup, `.stockReshuffled`)
    - Notes:
      - `YanivGameView.swift` gained the Scopa/Whot-style flight-layer state (`flyingCards: [YanivFlyingCard]`, `transientID`, `stockEffect: YanivStockEffect`; `hiddenPlayerCardIDs`/`hiddenDiscardCardIDs`/`hiddenSeatCards` were already plumbed from Y5a) plus `flyingCardLayer`, `newFlyingCard`/`updateFlyingCard`, `fanSlot(seat:handCount:fromEnd:)`, `fallbackAnchor()`. `YanivFlyingCard`/`YanivStockEffect` live in `YanivViewComponents.swift`.
      - `.discarded` (`flyDiscard`): the discard fan shows only `table.lastPlay`, so a multi-card play's landing slots (keyed by card id) don't exist until the commit replaces the previous play with this one — same problem as Scopa's `flyToTable`, so this commits first (with the new slots hidden via `hiddenDiscardCardIDs`) and reads the anchor afterward. The source (hand card, or an opponent's face-down fan slot chosen by `fanSlot`) needs no explicit hiding: the commit removes it from the data model in the same `withAnimation` block that adds the flying clone, so the real view and the clone swap invisibly.
      - `.drew` (`flyDraw`): one card, either from the stock (face down, flips face up only for the viewer's own draw) or from the discard fan's picked end card (already face up; flips face down only when it's landing in an *opponent's* hand). The pickup case is the interesting one: by the time `.drew` runs, `.discarded` already buried the previous play out of `lastPlay`, so the picked card is no longer rendered anywhere — its flight origin is the anchor `YanivDiscardView` last reported for that card id while it was still on screen (a deliberately stale read, safe because card ids don't repeat within one round). The landing hand slot has the same doesn't-exist-until-commit issue as discard, so this also commits first, hides the destination, then reads the anchor.
      - `.stockReshuffled` (`reshuffleStock`): copied Whot's `reshuffleMarket` exactly — there's nothing to visibly move (the buried discard history was never rendered, only `lastPlay` is), so it's just a 0.4s brightness shimmer on the stock badge (`YanivStockEffect.glow`, wired into `YanivDiscardView`'s stock `ZStack` via `.brightness`).
      - Also added `.modifier(CribbageDealEntrance(index:))` to `YanivDiscardView`'s discard-fan cards, so the round's starting discard card deals in staggered alongside the hands (SPEC's `.roundBegan` row), matching `YanivPlayerHandView`/`YanivFaceDownFan`'s existing entrance.
      - Real `xcodebuild -project DeckedOut.xcodeproj -scheme "DeckedOut MessagesExtension" -sdk iphonesimulator -configuration Debug CODE_SIGNING_ALLOWED=NO -derivedDataPath build/agent-dd clean build` is green, zero warnings project-wide. Not seen on a simulator — no in-game state is reachable without the iMessage-send blocker (Y9); flight positions/timing need the eventual visual pass, same caveat as every prior game's animation subtasks.
      - The stray uncommitted `StoreManager.swift` `consumableHandler` WIP and the uncommitted `Assets.xcassets/CardBacks/` PNG resaves (noted since Idiot I5b / Whot W2) are still present, unrelated to Yaniv — left untouched again. (Peer Claude Desktop sessions were observed working in this same repo concurrently during this run, which likely explains that recurring WIP's origin; still not this task's to resolve.)
  - [x] Y5d: Round-results panel (`YanivResultsOverlay`) per SPEC §5 and the final win screen (including the no-winner edge case's neutral line)
    - Notes:
      - Found already implemented (uncommitted) at the start of this run, from an earlier interrupted session: `YanivResultsOverlay.swift` (new file), the `roundResultsContent(id:result:)` helper in `YanivText.swift`, and `YanivGameView.swift`'s `resultsPanelLayer`/`presentResults`/`.roundScored` wiring. Verified it matches SPEC §5's results-panel bullet and duration table (tap / 2.6s dwell / VoiceOver `Next`, cleared by the next `.roundBegan` commit or faded before `.gameOver`) and `YanivRoundResult`'s real fields (`handTotals`/`deltas`/`scoresAfter`/`newlyEliminated`/`isAsaf`/`callerSeat`), then adopted it as-is. The win screen's plain form (You won! / Your opponent won! / "The game has ended") was already built at Y5a and needed no changes. Real `xcodebuild -project DeckedOut.xcodeproj -scheme "DeckedOut MessagesExtension" -sdk iphonesimulator -configuration Debug CODE_SIGNING_ALLOWED=NO -derivedDataPath build/agent-dd clean build` is green, zero warnings project-wide. Not seen on a simulator — no in-game state is reachable without the iMessage-send blocker (Y9).
      - `StoreManager.swift`'s stray uncommitted `consumableHandler` WIP and the uncommitted `Assets.xcassets/CardBacks/` PNG resaves (both noted since Idiot/Whot, likely from a concurrent peer session per Y5c's note) are still present; left untouched and uncommitted again — unrelated to Yaniv, not this task's to resolve.
- [x] Y6: Transcripts + invite chant (`Games/Yaniv/TranscriptViews/`) per SPEC §6 (`decideTranscriptView` `.yaniv` branch wired; build-checked only)
  - Notes:
    - `YanivTranscriptInvite`/`InviteHand` are Scopa copies; `YanivTranscriptV2`/`PlayerHand` are new. The hand fan (`YanivTranscriptPlayerHand.contents`, sorted like `YanivManager.displayedHand`: suit/rank, jokers last) and the `lastPlay` fan both cap at 8 with a `+N` badge, Idiot's pattern (a Yaniv hand/discard-run can in principle exceed a fixed size, unlike Scopa's ≤3-card hand). The score line reuses `ScopaTranscriptV2`'s `"\(seatName) \(score)"` join exactly, ordered from the viewer's own seat; `YanivManager.seatName(_:)` is now a thin wrapper around a new `static func seatName(_:playerCount:viewerSeat:)` (`YanivText.swift`) so the transcript, which has no manager instance bound to its own `YanivV2GameState`, can name seats the same way the live game view does — the same refactor Scopa/Whot did for their own `seatName`.
    - Game over: `playerWon` is `table.winningSeat == seat`; the winner gets `I won in Yaniv!`, everyone else (including a watcher) `You won in Yaniv!`, and the rare no-winner edge case (every remaining seat eliminated in the same round, `winningSeat == nil`) reuses the exact neutral headline the win screen already has (`YanivGameView.swift`'s `"The game has ended"` string) rather than coining a second one. `GameOverTranscriptView(playerWon:)` only supports a binary trophy/loss icon, so the no-winner case falls back to `playerWon: false` (the loss glyph) — a minor rough edge for a rare edge case, not fixed here since it isn't SPEC's or this task's concern and no prior game had a precedent for a true 3-way transcript icon.
    - Chant: `DeckInviteChantGame.yaniv` and its Latin forms already existed from Y4a; non-Latin locales (ru/ja/ko/zh) still fall back to the default `["YANIV"]` until Y8 sizes them, per SPEC.
    - New unextracted strings for Y8: `Yaniv`, `Yaniv game`, `Yaniv Invite`, `Yaniv Game Invite`, `Yaniv card game`, `I won in Yaniv!`, `You won in Yaniv!`, `Your turn in Yaniv!`, `Let's Play Yaniv!` (MVC captions, already declared at Y3/Y4a but still uncatalogued); `The game has ended` was already added at Y5a. `Joined: %lld / %lld` is an existing key.
    - Real `xcodebuild -project DeckedOut.xcodeproj -scheme "DeckedOut MessagesExtension" -sdk iphonesimulator -configuration Debug CODE_SIGNING_ALLOWED=NO -derivedDataPath build/agent-dd clean build` is green, zero warnings besides the usual "Metadata extraction skipped, no AppIntents.framework dependency found" toolchain notice. `extract_new_keys.py` (unfiltered) reports 18 new keys project-wide (Y6's own additions plus Y5's still-uncatalogued strings) — none of this run's changes broke the extractor. Not seen on a simulator — no in-game state is reachable without the iMessage-send blocker (Y9).
    - The stray uncommitted `StoreManager.swift` `consumableHandler` WIP and the uncommitted `Assets.xcassets/CardBacks/` PNG resaves (noted since Idiot I5b / Whot W2, likely a concurrent peer session per Y5c's note) are still present; left untouched and uncommitted again — unrelated to this task.
- [x] Y7: Menu card/submenu + rules pages per SPEC §7 — placeholder `yanivArt`/`yanivTitleText`/`YanivDefault` assets (no card-face art needed, see SPEC §7.3/Y1 notes)
  - Notes:
    - Submenu, `availableGames`, gates and title/art names already existed from Y3/Y4b; `YanivDefault` was Y4a. Y7 added the `RulesView` `.yaniv` title ("Yaniv Rules") and 4 pages per SPEC §7.2, and the placeholder imagesets `yanivTitleText` (stacked Times New Roman Bold "Yaniv" + 180°-rotated copy, English only, built with PIL) and `yanivArt` (one large dark exclamation mark echoing the "Yaniv!" call, per SPEC §7.3's suggestion), both 682×1023 RGBA like every prior game's placeholders.
    - SPEC §7.2 literally wrote page 3's symbol as `.custom("suit.spade.fill")`, but `suit.spade.fill` is a real SF Symbol (used via `.system(...)` by Spades' and Euchre's own rules pages) rather than a custom multicolor asset like `colored.square.stack.3d.up` — `.custom` there reads as copy-paste drift from Whot's SPEC rather than a deliberate choice, and SPEC's own §7.2 note says the final symbol is Y7's call anyway ("pending a better icon"), so this task used `.system("suit.spade.fill")` instead, consistent with every other game's rules page using that symbol.
    - Real `xcodebuild -project DeckedOut.xcodeproj -scheme "DeckedOut MessagesExtension" -sdk iphonesimulator -configuration Debug CODE_SIGNING_ALLOWED=NO -derivedDataPath build/agent-dd clean build` is green, zero warnings besides the usual "Using the first of multiple matching destinations" and "Metadata extraction skipped, no AppIntents.framework dependency found" toolchain notices present regardless of code changes. Not seen on a simulator (no in-game state reachable without the iMessage-send blocker; doesn't apply here since this task is menu/rules-only, but the menu card itself wasn't screenshotted). New unextracted strings for Y8: `Yaniv Rules`, `Your Turn` (also used by other games — check the catalog), `Calling Yaniv`, and the four page descriptions.
    - The stray uncommitted `StoreManager.swift` `consumableHandler` WIP and the uncommitted `Assets.xcassets/CardBacks/` PNG resaves (noted since Idiot I5b / Whot W2) are still present; left untouched and uncommitted again — unrelated to this task.
- [x] Y8: Localization across 21 languages per SPEC §8, using `docs/cribbage/tools/l10n/` — split into ordered subtasks (translate a batch, merge with `merge_strings.py`, rebuild):
  - [x] Y8a: 5 caption keys (merged `manual`) and 5 Voice Control labels (`Yaniv`, `Yaniv game`, `Yaniv card game`, `Yaniv Invite`, `Yaniv Game Invite`; 10 keys; `docs/yaniv/l10n/y8a_build.py`)
    - Notes:
      - "Yaniv" stays untranslated everywhere, kept in Latin script even inside Cyrillic/Japanese/Hindi sentences, same treatment as Euchre/Scopa/Whot (confirmed by grepping their `l10n` entries, e.g. ru "Сыграем в Euchre!"/"...в Scopa!"/"...в Whot!" all keep the Latin name). Sentence templates are copied from Whot's (both names are consonant-initial: no French elision either way, undeclined in Polish/Russian) with two real grammar fixes: Finnish's suffixed forms needed no change (Yaniv's vowels still include a back "a", same harmony class as Whot's "o"), but Turkish's do — Whot's `Whot'ta`/`Whot'a` use back-vowel harmony from Whot's last vowel "o", while Turkish harmony goes by a word's *last* vowel, and Yaniv's last vowel "i" is front, so Yaniv takes `Yaniv'te`/`Yaniv'e` instead.
      - Found via `extract_new_keys.py build/agent-dd "DeckedOut MessagesExtension/Localizable.xcstrings" --only-path-substring Yaniv` after an `xcodebuild -derivedDataPath build/agent-dd`: 18 keys (unfiltered: 24, since `RulesView.swift`'s 6 keys don't have "Yaniv" in their source filename); the 5 manual MVC captions never show up in the extractor either, same as every prior game. After Y8a the extractor reports 14 remaining keys (8 for Y8b, 6 for Y8c).
      - Real `xcodebuild -project DeckedOut.xcodeproj -scheme "DeckedOut MessagesExtension" -sdk iphonesimulator -configuration Debug CODE_SIGNING_ALLOWED=NO -derivedDataPath build/agent-dd clean build` is green, zero warnings besides the usual "Using the first of multiple matching destinations" xcodebuild notice (present regardless of code changes). Spot-checked all 10 keys have a non-empty value in all 21 languages. No native-speaker review, same standing caveat as every prior l10n batch.
      - The stray uncommitted `StoreManager.swift` `consumableHandler` WIP and the uncommitted `Assets.xcassets/CardBacks/` PNG resaves (noted since Idiot I5b / Whot W2, likely a concurrent peer session per Y5c's note) are still present; left untouched and uncommitted again — unrelated to this task.
  - [x] Y8b: game-term keys (`+30 Asaf`, `Yaniv!`, `Call Yaniv`, `Calls Yaniv, ending the round.`, `Joker`, `Eliminated`, `Hand: %lld`, `Round %lld`, `Score: %lld`, `Take %@`, `Not a valid combo`, `Pick cards to discard`, `The game has ended`; 13 keys, `docs/yaniv/l10n/y8b_build.py`) — kept the code's existing "Asaf" spelling, and both call words ("Yaniv!"/"Asaf") stay untranslated loanwords in every language, same treatment "Yaniv" itself got at Y8a
    - Notes:
      - Reused established vocabulary rather than re-coining: the "hand"/"round"/"score" nouns and ": %lld" colon-label punctuation (French space before colon, etc.) come from Cribbage's `Total: %lld` and Scopa's `Round %lld · First to %lld` (source of each language's "round" word, e.g. it "Mano", fr "Manche", pt-BR "Rodada"/pt-PT "Ronda") and the existing `Score`/`Your Hand` keys. `Take %@` reuses each language's "Pick up" verb from Idiot/Whot, as an imperative/object-first construction (de "Nimm %@", ja "%@を取る", tr "%@ Al"). `Call Yaniv`/`Calls Yaniv, ending the round.` mirror Gin's `Call knock` Voice Control label and Spades' `Confirms your bid.` VoiceOver-hint sentence pattern verb-for-verb; Hindi danda / CJK fullwidth "。" only added where English has a period, matching `No cards played`'s no-punctuation precedent for the three keys with none in source (`The game has ended`, `Not a valid combo`, `Pick cards to discard`). `Pick cards to discard` pluralizes `Choose a card to discard`'s established "discard" verb.
      - New coinages with no prior catalog precedent: `Eliminated` (ja 脱落, ko 탈락, ru Выбыл — the elimination concept has no earlier game to crib from), `Joker` (loanword in most languages; it "Jolly", the real Italian card-game term; pt split BR "Coringa"/PT "Joker" per each region's actual usage), and `Not a valid combo` (first game with rank/suit-run combos, so no prior "combo" vocabulary existed). None of Y8b's translations have had native-speaker review, same standing caveat as every prior batch — the call-word loanword choice (`Yaniv!`/`Asaf` kept untranslated everywhere) is the one SPEC §8 itself flags as most worth a second opinion, since unlike a bare game name these are actually shouted in play.
      - `python3 docs/cribbage/tools/l10n/merge_strings.py ... --dry-run` reported 0 errors (all 13 keys' format specifiers and 21-language coverage matched); merged for real, then a spot-check script confirmed all 13 keys have a non-empty value in all 21 languages. Real `xcodebuild -project DeckedOut.xcodeproj -scheme "DeckedOut MessagesExtension" -sdk iphonesimulator -configuration Debug CODE_SIGNING_ALLOWED=NO -derivedDataPath build/agent-dd clean build` is green, zero warnings besides the usual "Using the first of multiple matching destinations" and "Metadata extraction skipped, no AppIntents.framework dependency found" toolchain notices present regardless of code changes.
      - The stray uncommitted `StoreManager.swift` `consumableHandler` WIP and the uncommitted `Assets.xcassets/CardBacks/` PNG resaves (noted since Idiot I5b / Whot W2) are still present; left untouched and uncommitted again this run — unrelated to Yaniv.
      - Y8c (rules keys + chant sizing) is next; Y9 remains blocked on the iMessage-send HUMAN task.
  - [x] Y8c: rules keys (`Yaniv Rules`, `Calling Yaniv`, and the 4 `RulesView.swift` page descriptions; 6 keys, `docs/yaniv/l10n/y8c_build.py`), `DeckInviteChantGame.yaniv` forms sized for ru/ja/ko/zh-Hans/zh-Hant (the locales still on the default chant; da/tr/en were already sized at Y4a; hi/vi structurally fall back to the English chant, like every other game); rebuilt, extractor reports 0 new keys project-wide, spot-checked all 6 keys have a non-empty value in all 21 languages
    - Notes:
      - `The Deal`/`Your Turn`/`How to Win` are existing catalog titles (shared with other games) and were reused as-is, not merged. "Yaniv Rules" follows Whot/Euchre's undeclined-proper-noun `<game> Rules` shape (fi genitive `Yanivin säännöt`, it `Regole del Yaniv` mirroring Whot's `del Whot`, tr bare `Yaniv Kuralları`) — not Idiot's declined Polish forms, since Yaniv isn't a real word there either. "Calling Yaniv" is a gerund/noun-phrase heading built the same way as Euchre's `Choosing Trump`/Hearts' `Passing`: each language's own gerund/infinitive/nominalized-verb convention for a page title, not a literal word-for-word translation of the English gerund (da/nb/sv/pl/ru nominalize as a noun, es/fr/nl/pt/hi keep a bare infinitive, ja/ko/vi keep a verb-ending or existing `-기` nominal form).
      - The 4 page bodies reuse established catalog vocabulary rather than re-coining: `Ace`/`Deck`/`Draw a card`/`Choose a card to discard` for the per-language ace/deck/draw/discard nouns and verbs, and Y8b's `Joker`/`Eliminated`/`Score: %lld`/`Round %lld` for joker/eliminate/score/round. "Penalty" (the 30-point Asaf penalty mentioned in the Calling Yaniv page) is a new coinage with no prior catalog precedent — each language's plain "penalty points" phrase.
      - Chant sizing: ru `" ЯНИВ"` (transliteration, 4 wide, centred with a leading space in the 5-wide lead, like `" ВОТ "`/`" ПИКИ"`); ja `"ヤニヴ"` (3 wide, within 1 of the 4-wide lead, using ヴ for the "v" sound like modern loanword practice); ko `"야니브"` (3 wide, matches the lead's 2/3-wide pages, "브" for the final "v" sound per Korean loanword convention); zh-Hant `"亞尼夫"` / zh-Hans `"亚尼夫"` (3 wide, matches the 3-wide lead exactly). No native-speaker review, same standing caveat as every prior l10n batch — the 4 body paragraphs (first real prose describing Yaniv's rules in every language) and the chant transliterations (no prior in-catalog Yaniv transliteration to confirm against) are the most likely to want a second look.
      - Real `xcodebuild -project DeckedOut.xcodeproj -scheme "DeckedOut MessagesExtension" -sdk iphonesimulator -configuration Debug CODE_SIGNING_ALLOWED=NO -derivedDataPath build/agent-dd clean build` is green, zero warnings project-wide.
      - This closes out Y8 (Y8a-c all merged); only Y9 (simulator verification) remains, blocked on the iMessage-send HUMAN task.
      - The stray uncommitted `StoreManager.swift` `consumableHandler` WIP and the uncommitted `Assets.xcassets/CardBacks/` PNG resaves (noted since Idiot I5b / Whot W2) are still present; left untouched and uncommitted again this run — unrelated to Yaniv.
- [ ] Y9: Simulator play-through verification per SPEC §9 (needs 👤: Set up a way to actually send iMessage games: two simulators signed into sandbox Apple IDs with iMessage, or two real devices — same blocker already logged under Cribbage's T4b-e/T5/T8)

## Dialects of existing languages
Notes:
- Researched whether any language already in `LANGS` (`docs/cribbage/tools/l10n/merge_strings.py`: da, de, de-CH, es, fi, fr, hi, it, ja, ko, nb, nl, pl, pt-BR, pt-PT, ru, sv, tr, vi, zh-Hans, zh-Hant) needs a further dialect split, given the ROADMAP line's own "(if necessary)" hedge.
- Measured the three dialect splits already in the catalog (`DeckedOut MessagesExtension/Localizable.xcstrings`, 556 keys) to find the bar for "necessary": de vs de-CH differ in only 18/551 shared keys, every one a pure ß→ss spelling swap (Swiss German drops ß) — a scripted transform, not independent translation. pt-BR vs pt-PT differ in 125/545 keys, mostly the tu/você formality register plus a handful of vocabulary swaps (rodada/ronda, jogar/joga-se, etc.) — still rule-based, not a from-scratch retranslation. zh-Hans/zh-Hant is a full script conversion (simplified vs traditional characters), the one case that's necessarily a distinct dataset.
- Checked whether `es` (Spain-flavored Spanish by default in most projects) actually carries Spain-only grammar a Latin American split (`es-419`) would need to fix: only 1 of ~551 keys uses `vosotros`-register grammar (the rest already use the `tú` singular shared by Spain and Latin America), and none of the classic Spain-vs-LatAm vocabulary pairs (ordenador/computadora, coger/agarrar, móvil/celular) appear anywhere in this card-game vocabulary. `es` already reads as neutral to both regions.
- No equivalent measurement exists for `fr` vs a hypothetical `fr-CA` (Québécois), but Francophone Canada is a much smaller slice of the App Store/iMessage market than the France+rest-of-Francophonie `fr` already covers, and the well-known fr-FR/fr-CA vocabulary splits (fin de semaine/weekend, courriel/email, etc.) don't appear in this catalog either.
- [-] Evaluate whether an existing language needs a dialect split, and add it if the evidence supports one (dropped: measured against the precedent set by the existing de/de-CH and pt-BR/pt-PT splits, es and fr show negligible dialect-specific divergence in this catalog's actual vocabulary — not enough to justify the added App Store locale + l10n-tooling overhead right now. No code changed. Revisit if the owner hears real complaints from a specific region, or wants a specific dialect added regardless.)

## Arabic (RTL) (requires verifying the UI still functions correctly)
Notes:
- Full plan: `docs/localization/arabic-rtl/SPEC.md`. Adds a brand-new language (`ar`) to the whole catalog (556 keys, none yet have an `ar` localization) plus an RTL layout audit — a different shape of feature from a new game (no engine, no menu integration). Hebrew (`## Hebrew (RTL)`, not yet started) is a separate future feature that should reuse every decision and tool built here.
- Key decisions (§0 of the SPEC): `ar` only, no regional split; register `ar` in `project.pbxproj`'s `knownRegions`; digits stay Western Arabic in every interpolation; every per-game view tree (the card table itself — seats, hands, piles, animated frame-slot anchors) stays pinned `.environment(\.layoutDirection, .leftToRight)` since those are spatial diagrams built on absolute geometry that would scramble under auto-mirroring, while all other chrome (menus, rules, transcripts, shop, settings) mirrors normally.
- This feature has **no human-blocked tasks** — unlike every game, its final RTL check is a static visual pass doable in Simulator via Scheme → Run → Options → App Language → Right-to-Left Pseudolanguage, no iMessage send needed. Don't add `(needs 👤: …)` to any task below.
- [x] AR1: Write `docs/localization/arabic-rtl/SPEC.md` — RTL layout-direction decision, translation batching plan (11 batches by source area), tooling plan, verification plan
- [x] AR2: Register `ar` in `DeckedOut.xcodeproj/project.pbxproj`'s `knownRegions`; build `docs/localization/arabic-rtl/tools/add_language.py` (`--list-missing [N]` and a `merge_strings.py`-style single-language merge mode, both described in SPEC §2); verify `--list-missing` reports all ~556 keys with 0 errors
  - Notes:
    - `ar` added to `project.pbxproj`'s `knownRegions` array (right after `Base`, before the rest — order there isn't alphabetical/meaningful, just appended near the top).
    - `docs/localization/arabic-rtl/tools/add_language.py` (new) mirrors `merge_strings.py`'s specifier-parity/positional-form/sortkeys-preservation logic but only ever writes the `ar` language onto a key that already exists in the catalog (errors if an entries.json key isn't already present — this tool never creates keys, unlike `merge_strings.py`). Reuses the existing compiled `docs/cribbage/tools/l10n/sortkeys` binary directly (computed relative path), not a second copy. `entries.json` shape is the SPEC's simpler `{ "<key>": "<arabic value>", ... }` (no per-key comment/manual/localizations wrapper).
    - Verified end to end on a scratch copy of the real catalog (`/tmp`, not committed): `--list-missing` reports exactly 556/556 keys missing `ar` on the untouched catalog; `--list-missing 50` chunks into 12 batches; a merge dry-run and a real merge both work (including positional-form conversion for a multi-spec key, e.g. `%@ of %@` → `%1$@ من %2$@`); a second merge without `--overwrite` skips already-`ar` keys (reports `added 0, skipped 2`); `--overwrite` replaces an existing `ar` value. An unknown key and a specifier-mismatched value both correctly fail validation with exit code 1 and no partial write.
    - The real catalog itself is untouched by this task (0 `ar` keys still) — AR3+ do the actual translation batches.
    - Real `xcodebuild -project DeckedOut.xcodeproj -scheme "DeckedOut MessagesExtension" -sdk iphonesimulator -configuration Debug CODE_SIGNING_ALLOWED=NO -derivedDataPath build/agent-dd clean build` is green, zero warnings besides the usual "Using the first of multiple matching destinations" and "Metadata extraction skipped, no AppIntents.framework dependency found" toolchain notices present regardless of code changes.
    - `DeckedOut MessagesExtension/Themes/StoreManager.swift`'s stray uncommitted `consumableHandler` WIP and the uncommitted `Assets.xcassets/CardBacks/` PNG resaves (noted since Idiot I5b / Whot W2) are still present; left untouched and uncommitted again this run — unrelated to Arabic l10n tooling.
- [ ] AR3: Translate + merge batch 1 — shared/menu/general UI keys
- [ ] AR4: Translate + merge batch 2 — Cribbage keys
- [ ] AR5: Translate + merge batch 3 — Spades keys
- [ ] AR6: Translate + merge batch 4 — Hearts keys
- [ ] AR7: Translate + merge batch 5 — Euchre keys
- [ ] AR8: Translate + merge batch 6 — Idiot keys
- [ ] AR9: Translate + merge batch 7 — Scopa keys
- [ ] AR10: Translate + merge batch 8 — Whot keys
- [ ] AR11: Translate + merge batch 9 — Yaniv keys
- [ ] AR12: Translate + merge batch 10 — Golf / Gin Rummy / Crazy 8s keys
- [ ] AR13: Translate + merge batch 11 — rules pages + any remaining stragglers; re-run `--list-missing` until it reports 0 (split into AR13b/c if a real leftover count needs it)
- [ ] AR14: Size an Arabic `DeckInviteChantGame` form per lead width for every game (same treatment every other language's l10n step got)
- [ ] AR15: Implement the §0 layout-direction pin on every `<Game>GameView`/`<Game>RootView` root (grep first for any existing `layoutDirection` handling); note the new standing rule in this file's "Adding a new card game" project rule
- [ ] AR16: RTL visual pass — walk every non-game screen (main menu, submenus, rules pages, shop, settings, transcripts, alerts) under Simulator's Right-to-Left Pseudolanguage; fix mirroring bugs found
- [ ] AR17: Final validation — `--list-missing` reports 0, spot-check one key per batch, confirm the full project build is clean with zero warnings

## Verify shared IAP entitlements
Notes:
- Human verification only.

## Verify App Store languages for CGFI
Notes:
- Human verification only.

## Game Center in iMessage (waiting on Apple)
Notes:
- Implementation is ~99% done; blocked on Apple officially supporting Game Center in iMessage-only apps.

## Game Center achievement text updates
Notes:
- Not started. (1) Remove the jacks/queens/kings explanation from the Golf master achievement text (all locales). (2) Update achievement titles/descriptions to reflect local game variants.
- Edit the metadata file locally; the App Store Connect push is a human task.

## Switch sound effects to PocketPoker's audio format
Notes:
- Not started. See `~/Documents/PocketPoker` for the format. It only matters for quickly repeating sound effects.

## Unique win screen for each game
Notes:
- Related: "Joker win screen (happy/sad)" in QOL — an expressive Joker card asset, happy/sad by outcome, with colored drop shadows.

## Lantern card back
Notes:
- Letters glow with an illumination effect.

## Queen Bee royalty card fronts (paid)
Notes:
- Unique royalty styles for the bee charity; red assets color-shifted to orange.

## White screen on first launch from the App Store
Notes:
- The app sometimes goes to a white screen and never loads when first opened after an App Store install. Unconfirmed whether it still happens.

## Opponent hand layering vs deck and drawn cards
Notes:
- The opponent hand must sit below the deck layer, but drawn cards must spawn on top to avoid clipping.

## Golf group-chat caption mismatches
Notes:
- Low priority. `GolfTranscriptV2` shows game-over captions from the viewer's perspective without checking `isFromMe`, so a losing player is told "You won in Golf!" (Legacy view and template are correct). Separately, the template's non-winning branch never emits "Last turn in Golf!" during the final go-around. Fix: pass `isFromMe` into `GolfTranscriptV2` (mirror Legacy's `isFromMe == playerWon`) and detect going-out in `sendGameMove`. Owner isn't sure this analysis is right.

## Rearrange your hand during the opponent's turn
Notes:
- Keep the draw interaction disabled while it's not your turn.

## Block improbable hand generation that results in first-turn wins (very rare, low priority)
Notes:
- About a 1 in 300,000 edge case.

## Show Numbers: card fan stacking
Notes:
- With Accessibility "Show Numbers", card fans stack vertically; they should scale left-to-right.

## Reduce Motion support
Notes:
- Disable main menu card flips and themes menu entry animations; prefer cross-fades.

## Dark felt via overlay (save 1.4 MB)
Notes:
- Replace `feltBackgroundDark` with the light felt plus a dark opacity overlay.

## Smoother card front transitions
Notes:
- Consider moving the transition out of CardView into the discard piles in game views. Cards in the opponent's hand that are already revealing should transition instantly.

## Crazy 8s: clear suit designation before +2 draw animation
Notes:
- Playing +2 on a wild: the 2 drawn cards animate before the suit designation disappears. Remove the designation first.

## Idle "Tap card to play" hint (and if accessibility settings are on)
Notes:
- Optional text with a repeating opacity animation after long main menu idle time.

## Live deck count & low-deck style
Notes:
- Update the deck's number as cards are drawn; change the visual style below 5 cards.

## Active card glow; reveal hand on your turn
Notes:
- Subtle white glow outline on active cards. Disable letter flipping; reveal the hand directly when it becomes your turn.

## Invite hands with unequal word lengths
Notes:
- Allow words of unequal length with ghosted cards at the front/end, e.g. "~LETS~" "~PLAY~" "SWITCH" → "LETS" "PLAY" "SWITCH".

## Replace `is1v1` flag with seat count?
Notes:
- Originally "deprecate `isSinglePlayer`"; that flag was later renamed `is1v1` (see `docs/cribbage/README.md`). Replace it with direct `seats.count` checks.

## Main menu submenu layout refactor
Notes:
- Reduce the dependence on opacity toggles for compact/extended layouts.

## Is `isFromMe` needed in transcripts?
Notes:
- Decide whether it can be removed or is only required for legacy transcripts. Related: Golf caption mismatch notes above.

## Local-only Game Center metadata file
Notes:
- Modify or duplicate the metadata file so it only changes the local Game Center file; the owner pushes manually after review.

## GameManager cleanup
Notes:
- Remove unnecessary `self`. Audit which properties really need `@Published` to cut objectWillChange churn.

## Background threading for game logic
Notes:
- Investigate moving core game logic computation off the main thread while keeping UI on main.

## Transcript "Join" deep-linking
Notes:
- Research whether tapping "Join" in a standard transcript can open the message layer or join the match automatically.

## Player hand init cleanup
Notes:
- Test whether default memberwise init can replace the custom `init` methods in player hand extensions.

## Unify player/opponent shadows
Notes:
- Golf player shadows live in the main game view while opponent shadows live in `OpponentHandView`.

## Group chat usernames
Notes:
- User-entered or Game Center names for group chat.

## Skip card front fade when the theme is unchanged
Notes:
- Minor performance improvement; currently there's no visible difference anyway.

## Clear stale mid-turn cloud save from another device
Notes:
- If the backend detects the game was resumed on a second device, clear the mid-turn cloud save.

## Regional game names
Notes:
- e.g. Switch vs New Zealand's "Last Card".

## Alphabetize localized game selection
Notes:
- Sort by localized name, pinning the most popular variant dead center.

## Discard animation polish
Notes:
- Low priority; the current instant response performs well.

---

# Reference

## Archive — the pre-split TO DO.md (2026-09-15)
The TO DO.md as it was before the three-file split. Checkboxes were rewritten to "(done)" / "(was open)" etc. Every open item was moved into `TO DO.md`, the Features sections above, or `TO DO_human.md`.

### Project TO DO
---

#### 🚀 Active Release Milestones

##### Update 4.0.0: 4th Game Expansion
- (was open) Test shared entitlements for IAPs
- (was open) Test if multiple languages show up in the app store for CGFI
- (was in progress) Implement Cribbage — **handoff plan: `docs/cribbage/README.md`** (spec: `docs/cribbage/SPEC.md`). Human vs human only: "Single Player" = 1v1 chat, no AI.
  - (done) Backend
    - (done) Hand-scoring engine: fifteens, pairs, runs, flush, nobs/heels, and pegging (`CribbageScorer`, exhaustively verified)
    - (done) T1: Pure game engine (`CribbageEngine`: deal/crib/cut, pegging with go/31/last card, the show, 2–4 players + partnerships) — full suite in `docs/cribbage/tools/engine-harness/` passes: named scenarios, fuzz (2000+ games x 2/3/4 players), payload size, JSON round trip. 46M checks, 0 failures.
    - (done) T2: V1 (1v1) + V2 (group chat) payloads and `CribbageManager` (replay animation queue, join flow, watchers, mid-turn stash) — implemented, compiles as part of the green build, payload encode/decode/replay covered by the engine harness
    - (done) T3: App integration (`GameType.cribbage`, MessagesViewController, WinTracker, placeholder views) — build green, every SPEC §4 site wired
  - (was in progress) Frontend
    - (was in progress) T4: Game view — opponent(s) hand, 121 point cribbage gauge, deck/starter & crib, pegging pile, rules/sort/crib buttons, player hand, show panel — SwiftUI implemented (`Games/Cribbage/UI/`); simulator verification still needed
      - (done) T4a: Booted iPhone SE (3rd gen) and iPhone 13 mini simulators (via idb, since neither existed), built+installed+launched, screenshotted the main menu Cribbage card, the deck-stack submenu, and the "New Game" invite compose (chant animating LETS→PLAY) on both devices — no clipping/crash on either
      - (was blocked) T4b: Play through the discard phase — **blocked**: tapping Send on the invite fails with "Unable to Send: The recipient cannot receive this item via satellite" for both sample contacts; this simulator has no signed-in Apple ID/iMessage account (`com.apple.madrid`/`MobileMeAccounts` defaults are empty), and rich extension content can't fall back to SMS/satellite. No in-game state is reachable without a real iMessage-capable device or a signed-in sandbox Apple ID on two paired simulators. Needs a human to set that up.
      - (was blocked) T4c: Play through pegging — **blocked**, same reason as T4b
      - (was blocked) T4d: Reach the show panel — **blocked**, same reason as T4b
      - (was blocked) T4e: Reach the win screen — **blocked**, same reason as T4b
    - (was open) T5: Transcript bubbles + invite chant *(invite chant already incidentally confirmed rendering/animating correctly during T4a; mid-game and game-over bubbles still need the same real-device/account setup as T4b–e)*
    - (was open) T6: Main menu card/submenu + rules pages (art & title text already added) — code implemented and builds green; deck-stack submenu confirmed on-device during T4a
  - (was open) T7: Localization (21 languages; 13 keys pre-translated in `docs/cribbage/l10n/`)
  - (was open) T8: Simulator play-through verification (1v1 + group join)

##### Update 5.0.0: 5th Game & Progression
- (was open) Implement Spades
  - (was open) Backend
  - (was open) Frontend

##### General Updates
- (was open) Work with Apple to make Game Center work with iMessage (99% implemented already! Need official support!)
  - (done) Achievements are implemented in ASC
  - (done) Game Center is enabled in ASC
  - (done) Entitlements are present in both the extension and parent stub
  - (done) Game Center capability is enabled as an identifier in another ASC section somewhere (cant remember where)
  - (was open) Get rid of jacks queens and kings explanation in golf master gc text (translate/upload with claude) (doesnt really matter now)
  - (was open) Change Game Center 1 & 2 win icons to be sunset and ocean
  - (was open) Update Game Center achievements titles/descriptions to reflect local variants
- (was open) Monetization Strategy
  - (was open) Add more Card Back IAPs
  - (was open) Add IAP localizations in ASC (automate w/script?)
  - (was open) Integrate Ads mechanism ($$$)
  - (was open) Roll out more localized AS listings *(Post max-conversion rate design confirmed)*
- (was open) UI Polish
  - (was open) Create a unique, better win screen for each game
- (was open) Organize and refactor project structure
- (was open) Add 3D card elements and true 3D decks?
  - (was open) Better shadows?
  - (was open) A deal at the start of a game?
    - (was open) Convert audio files to file type used in pocketpoker (only matters for quickly repeating sound effects)

##### Localization
- (was open) Dialects of already localized languages
- (was open) Polish
- (was open) Finnish
- (was open) RTL Support for:
  - (was open) Arabic
  - (was open) Hebrew
- (was open) Bengali
- (was open) Flags for Belgium, Ukraine, other European coountries, Pakistan, Nepal, Bangladesh, others?

---

#### 🃏 Game Backlog

##### Card Games
- (done) Gin Rummy
- (done) Crazy 8s
  - (done) Mau Mau Variant
  - (done) Switch Variant
  - (done) Pesten Variant
  - (was open) Others?
- (done) Golf
- (was open) Cribbage
- (was open) Spades (4 players)
- (was open) Hearts
- (was open) Euchre (4 players)
- (was open) Idiot
- (was open) Vändtia
- (was open) Scopa?
- (was open) Whot?
- (was open) Yaniv?

##### Dice Games
- (was open) Farkle?
- (was open) Yacht?

---

#### 🎨 Customization Shop & Aesthetics (IAP Roadmap)

##### Monetization Tiers & Card Backs
- (was open) **Remove Ads ($0.99):** Core functionality *(Blocker: Requires ad integration first)*
- (was open) **Premium Card Backs ($0.49 - $0.99):** *(Includes Remove Ads bundle)*
  - (was open) Lantern Card Back *(Letters glow illumination effect)*
  - (was open) Team Trees charity theme
  - (was open) Honeycomb pattern *(Bee charity theme)*
  - (was open) Animated looping backgrounds?
  - (was open) Solid Gold texture
  - (was open) **Ultra Custom ($1.99):** Photo upload capabilities
- (was open) **Card Fronts**
  - (was open) *Free Tier:* Basic regional layout variations
  - (was open) *Free Tier:* Accessibility-friendly zoomed layout
  - (was open) *Paid Tier:* Queen Bee & unique royalty styles for bee charity *(Red assets color-shifted to orange)*
- (was open) Design a unique Ace of Spades card to accompany every custom card back style

##### Additional Cosmetics
- (was open) Player Avatars
- (was open) Interactive table backgrounds / aesthetics matching card backs
- (was open) Custom card dealing animations and particle effects

---

#### 🛑 Known Issues

##### Core App & Framework Blocks
- (was open) **First Launch Hang:** Investigate why app goes to a white screen and fails to load when opened for the first time via the App Store. *(Does this still happen?)*
- (was open) **Game Center Integration:** Resolve Game Center support limitations for iMessage-only apps *(Collaborate with Apple engineering / documentation. Submitted via Feedback Assistant). *

##### UI Layout & Z-Index Artifacts
- (was open) Fix rendering hierarchy in group chat Crazy 8s: "Selected" text renders below opponent hand's Z value. 
- (was open) Refactor opponent hand Z-index layers: Must sit lower than the deck layer, but drawn cards must dynamically spawn on top to prevent clipping.
##### Accessibility Additions
- (was open) Enable Voice Control users to be able to send discard and automatically send messages the same way that discarding a card via touch does
  - *Note: This is currently not possible with the current way Apple treats the send() function. A touch interaction seems to be needed for send() to work. This issue was reported via Feedback Assistant*

##### Transcript / Caption Parity
- (was open) **Golf live vs. template caption mismatches (minor, deferred):** `GolfTranscriptV2` shows game-over captions from the *viewer's* perspective without checking `isFromMe`, so a losing player is told "You won in Golf!" (Legacy view and template are correct); separately, the template's non-winning branch never emits "Last turn in Golf!" during the final go-around, always saying "Your turn in Golf!". Fix by passing `isFromMe` into `GolfTranscriptV2` (mirror Legacy's `isFromMe == playerWon` logic) and detecting the going-out state in `sendGameMove`. <Not sure if this is correct, but this is low priority because how many people are viewing groupchat golf games with a non-live view? (basically 0%)

---

#### 🧠 Quality of Life (QOL) & UX Polish

##### Gameplay Logic & Transitions
- (was open) Only highlight melded cards *after* a complete game win (1v1 10-card Gin Rummy).
- (was open) Allow players to rearrange their hand layout during an opponent's turn (disable draw interaction).
- (was open) Block against highly improbable first-turn wins (~1 in 300,000 edge case).
- (was open) Implement auto-sorting capability for player hands.
- (was open) Add a visual drag gesture interaction to the discard pile in Gin in addition to standard taps.
- (was open) Redesign win screen using an expressive Joker card asset (happy/sad dynamically based on outcome with colored drop shadows).
- (was open) Test +2 stacking in Crazy 8 groupchats

##### Accessibility & System Preferences
- (was open) **Reduce Motion support:** Disable main menu card flips and themes menu entry animations when system flag is active *(Prefer cross-fade transitions).*
- (was open) **Differentiate Without Color support:** Revert main menu iconography back to clear white outlines when active.
- (was open) **Accessibility Show Numbers:** Fix vertical stacking behavior on card fans (should scale left-to-right).
- (was open) Dynamic card sizing: Grow card frame constraints when system accessibility text scaling is active.

##### UI & Aesthetics Polish
- (was open) Replace feltBackgroundDark with the light one & a dark opacity overlay to save 1.4 MB of space
- (was open) Look into better transitions between the card fronts. (Move out of CardView, into discard piles in game views? Cards in opponents hand should instantly transition if they are starting to reveal themselves anyway)
- (was open) Rework themes menu to add a "Preview" button. (next to price?) (can push to later)
- (was open) When swiping between main title cards, sometimes the title animates in from the wrong direction if the user is swiping fast
- (was open) Adjust colors of default deck
- (was open) When playing a +2 card on top of a wild card, the 2 cards being drawn animate before the current suit designation goes away. consider making the designation go away before the card draw animation
- (was open) Have the main menu submenus revealed instead of pulled up
- (was open) Add a Game Center rocket shortcut button directly to the main menu view.
- (was open) Investigate why the arrow replace animation fails to mimic the native SF Symbols behavior.
- (was open) Display an optional "Tap card to play" reminder layout text with repeating opacity animations if main menu idle time is high.
- (was open) Dynamically update deck UI number count based on cards remaining. Shift visual style when deck drops below 5 cards.
- (was open) Resolve menu frame physics issue: Tapping rapidly between games increases the fan's upwards animation speed unnaturally.
- (was open) Randomize discard pile scattering layout slightly instead of keeping a perfectly straight vertical stack.
- (was open) Set max-width layout restrictions for transcript views to prevent clipping/stretching on iPad layouts.
- (was open) Add subtle white glow outline on active cards. Disable letter flipping; reveal user's hand directly when it becomes their turn to move.
- (was open) Update theme titles to visually match their respective configured fonts.
- (was open) Introduce a colored deck variant specifically for Crazy 8s.
- (was open) Experiment with rotating an HStack/VStack configuration in the Crazy 8s submenu for dynamic transitions.
- (was open) Allow invite hands of unequal character counts where cards on the front and end are ghosted. "\~LETS\~" \~PLAY\~" "SWITCH" -> "LETS" PLAY" "SWITCH"

---

#### ⚙️ Refactoring & Code Optimization

##### Architecture & Modernization
- (was open) Look into deprecating the `isSinglePlayer` flag globally across views and replacing it with direct `seats.count` checks.
- (was open) Refactor and organize main menu submenu layouts (minimize current dependency on opacity toggles for compact/extended view logic).
- (was open) Evaluate the exact utility of `isFromMe` in transcript views; evaluate if it can be stripped or if it is strictly required for legacy transcripts.
- (was open) Modify or duplicate the metadata file to just modify the local game center file, then we push manually after reviewing it
- (was open) Clean up `GameManager`: Audit and remove unnecessary occurrences of `self` for cleaner syntax.
- (was open) Review `GameManager` state variables: Identify exactly which properties require `@Published` attributes to optimize object-will-change cycles.
- (was open) Investigate background threading optimization for core game logic computation vs. keeping UI renders isolated to the Main Thread.
- (was open) Research transcript deep-linking behavior: Determine if tapping "Join" inside a standard transcript window can invoke a message layer or join active matches automatically.

##### Component Cleans
- (was open) **Gin Rummy:** Look into removing explicit `cardHeight` parameter requirements passed directly to individual card subviews from the opponent hand layout.
- (was open) **Golf:** Review backend and remove `handRotation` properties if confirmed redundant (Golf hands are never rotated).
- (was open) Clean up player hand extensions by testing if default initialization structures can safely replace custom `init` methods.
- (was open) Consolidate shadow modifiers: Golf player shadows reside in the main game view while opponent shadows reside in `OpponentHandView`. Unify for layout consistency.
- (was open) Address differences in animation completion handlers for draw actions between Gin and Crazy 8s.
- (was open) Optimize state bindings: Check out the `.constant` binding logic implementation inside `ginPlayerView`.
- (was open) Implement groupchat configuration features to support user-entered usernames. (Custom or Game Center?)
- (was open) Check if the fade between different deck fronts still happens if the theme is the same between them. currently there is no detectable visual difference. minor performance improvement

##### Minor Fixes & Data Optimization
- (was open) Shrink shipped Joker cards for storage optimization
- (was open) Review sound manager warning. It's init should still probably be on a background thread to keep main clear.
- (was open) Add an interface onboarding notice clarifying that Aces are not high cards in Gin Rummy.
- (was open) Force invite views to pause/wait when a "GIN!" state is declared.
- (was open) Add an immediate restart action path directly within the game win view overlay.
- (was open) Design an animation block handling deck reshuffling sequences when counts strike 0.
- (was open) Add a resume action item if a user exits out back to the main menu view mid-game.
- (was open) Polish discard transition speed/animations (Low priority—current instant response is highly performant).
- (was open) Investigate native behavior of `didCancelSending` to see if an Easter egg putting cards back on the deck is viable.
- (was open) Audit view hierarchy lifecycle: Confirm if an explicit `ginRootView` wrapper layer is required, or if direct initialization of `gameView` is sufficient.
- (was open) Check `presentView` logic to ensure active pop-up window dismissals are fully unlinking.
- (was open) Build handling logic to clear a mid-turn cloud save instance if the backend detects the user resumed the game state on a secondary device.
- (was open) Investigate local localization naming structures across card games (e.g., Switch vs. New Zealand's "Last Card").
- (was open) Internationalization: Alphabetize the game selection view dynamically according to localized strings, pinning the most popular variant dead center.
- (was open) Fix frame layout jitter bugs visible inside the invite transcript card layout.
- (was open) Verify why yellow win shadows are not properly animating into view on Gin and Crazy 8s end states.
- (was open) Clean up initialization code: Move custom `init` logic inside `PlayerHandView` out of the extension and into the main declaration body wrapper.
- (was open) Debug audio layer warning: Trace and eliminate the "audio session failure" print statement occurring in console streams.
- (was open) Does "isFaceUp" need to be a passed variable?




