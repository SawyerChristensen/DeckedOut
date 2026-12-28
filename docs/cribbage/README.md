# Cribbage (Update 4.0.0): Implementation Handoff

> **Superseded in part (December 2026).** Cribbage now runs on the shared table base (`Utility/SeatedTable.swift`,
> `Utility/TableSession.swift`), like every seated game. There is one payload, `SeatedEnvelope<CribbageTable>`
> (`CribbageV2GameState`), for two-person chats and group chats alike; the V1 sender/receiver payload,
> `CribbageTranscriptLegacy` and the manager's own loading, joining and sending code are gone. Where this folder
> describes V1, a "legacy" loader or the manager contract (README T2/T5, SPEC §3, §6.1 and amendments A3, A4, A6,
> A8–A12), the base is the truth. The rules (SPEC §2), the scorer and the UI sections still describe the game.
> Checks: `tools/engine-harness/run.sh` (engine, payload sizes, malformed tables) and
> `docs/testing/table-harness/run.sh cribbage` (whole games through the real manager).

This folder has everything an agent needs to build Cribbage as the 4th game in Card Games for iMessage. **Start here, then read `SPEC.md` (v1 sections + binding Amendments A1–A25).**

## Ground truth
- **iMessage-only, human vs human.** There is no AI opponent anywhere in the app and none should be built.
  - "Single Player" in `TO DO.md` means the 1v1 chat mode. The old `isSinglePlayer` flag became `is1v1`.
- **Tables:**
  - 1v1 chat: 2 players, V1 sender/receiver payload.
  - Group chat, 3 participants: three-hand.
  - Group chat, 4+ participants: 4 players in partnerships, seats 0+2 vs 1+3. Extra members watch.
- **New `.swift` files and imagesets under `DeckedOut MessagesExtension/` are picked up automatically** (synchronized folder). Don't edit `project.pbxproj`.
- **Match house style.** See the maps for idioms: `motionSpeed`, accessibility label and input-label patterns, `comment:` on every string, and so on.

## Current state (as of this handoff)
| Piece | State |
|---|---|
| `Games/Cribbage/Logic/CribbageScorer.swift` | **Done and verified.** 77 hand-worked cases, exhaustive over all 12,994,800 hands, 6.9M pegging fuzz. **Do not modify.** Suite: `tools/scorer-harness/` |
| `Games/Cribbage/Logic/CribbageEngine.swift` | **Draft, untested.** Typechecks and passes the smoke test in `tools/engine-harness/`. Follows SPEC §2 + A1/A2. Task T1 hardens it. |
| Menu art, title text (en/zh/ko/ru), `CribbageDefault` template | **Done** (owner-provided art and title text). Asset names: `cribbageArt`, `cribbageTitleText`, `CribbageDefault`. Don't regenerate them. |
| `reference/CribbageGameManager.draft.swift.txt` | An earlier planning session's draft. **Superseded; do not restore.** It auto-picked the other human's crib cards and cut the starter before both players had discarded. It was moved out of the app target because it referenced `GameType.cribbage` and broke the build. |
| Translations | 13 fixed keys, 21 languages: `l10n/stable_translations.json`. The global cluster (hi, ja, ko, ru, vi, zh) was reviewed. **The European cluster is unreviewed** (see T7). Not merged into the catalog yet. |
| Everything else | Not started: manager, app wiring, UI, transcripts, menu/rules, remaining localization. |

## Files in this folder
- `SPEC.md`: the binding design. §2 engine, §3 payloads/manager, §4 integration sites, §5 UI, §6 transcripts, §7 menu/rules/assets, §8 l10n, §9 verification, then Amendments A1–A25.
- `review-findings.md`: raw adversarial review of spec v1. The Amendments already fold these in; read it for rationale.
- `maps/`: maps of the existing codebase, with file:line references.

  | Map | Use it for |
  |---|---|
  | `manager-contract.md` | GameEngine/GroupChatCapable contract, V1/V2 loading, join flow, where Golf/Gin/C8 differ |
  | `game-view-layer.md` | Game-view anatomy, card rendering, animation idioms, accessibility idioms |
  | `crazy8s-animation-pipeline.md` | Turn-action replay model plus 12 pitfalls to avoid |
  | `transcripts.md` | Bubble views, MVC routing, invite chant, captions |
  | `menu-integration.md` | Every registration site (compiler-caught vs silent), submenu designs, assets, catalog conventions |
  | `rules-and-scorer.md` | ACC rules spec for 2/3/4 players and scorer contract notes |

- `tools/`:
  - `engine-harness/run.sh`: compiles CardDef + Scorer + Engine with `tests/*.swift` and runs it.
  - `scorer-harness/run.sh`: the scorer suite (`--fuzz-play`, `--exhaustive`).
  - `l10n/extract_new_keys.py <DerivedData> <Localizable.xcstrings> [--only-path-substring Cribbage]`: lists compiler-extracted keys (from `*.stringsdata`) missing from the catalog.
  - `l10n/merge_strings.py <Localizable.xcstrings> entries.json [--dry-run]`: merges translations with Xcode's exact formatting and key order (`localizedStandardCompare`). Validates `%` specifiers. A no-op merge is byte-identical.
    - entries.json shape: `{ "<key>": { "comment": "...", "manual": true|false, "localizations": { "<lang>": "<value>", ... all 21 ... } } }`
    - Languages: da, de, de-CH, es, fi, fr, hi, it, ja, ko, nb, nl, pl, pt-BR, pt-PT, ru, sv, tr, vi, zh-Hans, zh-Hant.

## Commands
```bash
# Build (from repo root). build/ is gitignored.
xcodebuild -project DeckedOut.xcodeproj -scheme "DeckedOut MessagesExtension" -configuration Debug -destination 'generic/platform=iOS Simulator' -derivedDataPath build/agent-dd CODE_SIGNING_ALLOWED=NO build
# Engine tests
docs/cribbage/tools/engine-harness/run.sh
# Simulator run: builds signed-for-simulator, installs, opens Messages (has two sample conversations to play in)
xcodebuild -project DeckedOut.xcodeproj -scheme "DeckedOut MessagesExtension" -configuration Debug -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -derivedDataPath build/sim-dd build
xcrun simctl install booted "build/sim-dd/Build/Products/Debug-iphonesimulator/DeckedOut.app" && xcrun simctl launch booted com.apple.MobileSMS
```
The only known pre-existing build warning is the appintentsmetadataprocessor "No AppIntents.framework dependency" notice. Ignore it.

## Tasks
Order: T1 → T2 → T3 → {T4, T5, T6 in parallel} → T7 → T8. Every task ends with a green `xcodebuild`. T2 onward also needs the engine harness to stay green.

### T1: Harden the engine
- **Files:** `Games/Cribbage/Logic/CribbageEngine.swift` and `tools/engine-harness/tests/*.swift`.
- **Do:**
  - Replace the smoke test with the full suite in SPEC §2.4 + A23: named scenarios for 2/3/4 players, heels/pegging/show/crib wins, go and last-card rules, discard order and first actor, a fuzz of 2000+ games per player count with all invariants, determinism, JSON round trip, and replay equality for every turn.
  - Add the payload size check from A5 once T2's state types exist. Until then, measure two tables plus decisions.
  - Fix any engine bug found. Keep it Foundation-only.
- **Done when:** `run.sh` passes, and any rule question is answered from `maps/rules-and-scorer.md` §1.

### T2: Payloads and `CribbageManager`
- **File:** `Games/Cribbage/Logic/CribbageGameManager.swift` (new).
- **Do:**
  - Implement SPEC §3 exactly, with A3, A4, A6, A8–A14 and A20's `lastMoveSummary`: `CribbageGameState` (V1) and `CribbageV2GameState` (V2); `CribbageManager: ObservableObject, GameEngine, GroupChatCapable`; the step queue with `PendingStep` ids and `stepsGeneration`; loaders with replay; join flow (key `cribbage_joined_`); watchers; mid-turn stash; sending via `Task { @MainActor }`; win reveal via `WinTracker.shared.recordWinOnce(for: "Cribbage", sessionID:)`.
  - Copy the structure of `Games/Golf/Logic/GolfGameManager.swift`, but apply the Amendments where Golf's code is wrong for cribbage.
- **Done when:** it compiles as part of T3's build. Suggested extra test: a small harness that encodes a V1 turn message, decodes it and asserts replay is non-empty.

### T3: App integration, making `.cribbage` exist and build
- **Do:**
  - Add `case cribbage` to `GameType` (MessagesViewController.swift). Fill every site in SPEC §4 and `maps/menu-integration.md` §1: decideTranscriptView, presentGameView (**silent**), createGame, sendGameMove (both switches, plus the A21 summary), sendJoinMessage (**silent**), loadGameStateToMemory. Add `"Cribbage"` to `WinTracker.totalWins` (**silent**).
  - For the compiler-flagged switches in RulesView, MainMenuView (`titleTextName` → `"cribbageTitleText"`, `artName` → `"cribbageArt"`) and DeckInviteChant, add real minimal cases so it builds. T5/T6 complete them.
  - Create compiling placeholder views with the **final init signatures** so T4 and T5 can run in parallel:
    - `CribbageRootView(game:)`
    - `CribbageGameView()`
    - `CribbageTranscriptInvite(gameState:inviterCardBackOverride:onHeightChange:)`
    - `CribbageTranscriptLegacy(gameState:isFromMe:onHeightChange:)`
    - `CribbageTranscriptV2(gameState:localParticipantID:onHeightChange:)`
  - Apply A22's `WaitingOverlayView.verticalOffset` and A21's `WinScreenView.detail` (both defaulted, so no behaviour change for other games).
- **Done when:** the build is green and the other three games behave exactly as before.

### T4: Game UI
- **Folder:** `Games/Cribbage/UI/`.
- **Do:** implement SPEC §5 with A6, A7, A10, A11 and A15–A22:
  - `CribbageRootView` and `CribbageGameView` (layout, step driver, flying overlay, callouts, show panel, rules, sort and crib buttons, skip capsule)
  - `CribbagePlayerHandView` (two-step play, crib selection)
  - `CribbageOpponentsView` (1v1 fan and group arc with seat names and glyphs)
  - `CribbageScoreBoardView` (A20)
  - `CribbageTableCenterView` (deck with starter, pile with count, crib)
  - `CribbageShowOverlay`
- Reference `Games/Gin/UI/GinGameView.swift` and `GinPlayerHandView.swift` for idioms. Read the pitfalls in `maps/crazy8s-animation-pipeline.md` §8 before writing the driver.
- **Done when:**
  - Simulator screenshots of discard, pegging (with a callout), show panel and win screen, in 1v1.
  - Layout checked on iPhone SE (3rd gen) and iPhone 13 mini simulators.
  - No clipped hand or overlapping gauge.

### T5: Transcripts and invite chant
- **Folder:** `Games/Cribbage/TranscriptViews/`.
- **Do:** implement SPEC §6.1 + A24: Invite, InviteHand, Legacy, V2, PlayerHand. Add the `DeckInviteChant` `.cribbage` case and per-locale words (§6.2, with ru = `[" КРИБ", " БИДЖ"]`). MVC routing already exists from T3.
- **Done when:** the build is green, and simulator bubbles for invite, mid-game and game over render with the correct captions.

### T6: Menu and rules
- **Do:**
  - `MainMenuView`: add the `availableGames` entry, the submenu (deck-stack design, no picker, per SPEC §7.1), and `.cribbage` in every silent gate (the send-reminder gate at about line 1501, and the Crazy 8s-style gates).
  - `RulesView`: title plus the 4 pages in §7.2.
- **Done when:** the build is green. The menu wheel shows the Cribbage card with the owner's art, the submenu starts a game, and the rules pages fit the 350×350 card without clipping at default text size.

### T7: Localization
- **Do:**
  1. Build, then run `extract_new_keys.py build/agent-dd "DeckedOut MessagesExtension/Localizable.xcstrings" --only-path-substring Cribbage`.
  2. Add the manual keys that the compiler can't extract: "Cribbage" (menu title), "Your turn in Cribbage!", "I won in Cribbage!", "You won in Cribbage!" (CaptionTextView strings). Mark them `"manual": true`.
  3. Translate every new key into all 21 languages, matching the analogous Golf/Gin strings' tone. Use the fixed local names in SPEC §6.3.
  4. Start from `l10n/stable_translations.json`. **Have a reviewer pass over its European languages first**; that review never ran.
  5. Merge with `merge_strings.py`.
- **Done when:** the merge validates with no errors, the build is green, and no Cribbage key is missing a language.

### T8: Verification and wrap-up
- **Do:**
  - Play full 1v1 games in the simulator's Messages sample conversations: invite → discard → play (including a go) → show → next deal → win.
  - Smoke-test a group invite and join if possible.
  - Update `TO DO.md` checkboxes.
- **Report** anything not verified on device, especially the `selectedMessage`-after-send behaviour flagged in `review-findings.md` (sync-lifecycle, "Collapsing mid-animation").

## Known risks and open questions
- **Message volume.** A 2-player game is about 70–90 messages; that's inherent to cribbage. The turn batching in SPEC §3.3 already saves one message per hand.
- **Forked session.** If `selectedMessage` still points at the opponent's message after `send`, a collapse and re-expand could let a player replay turn N and fork the session. The other games share this risk. Verify on device; the review suggests persisting the last outgoing payload.
- **Game Center** is out of scope (A25). It can't work in the extension, and a new achievement needs App Store Connect.
