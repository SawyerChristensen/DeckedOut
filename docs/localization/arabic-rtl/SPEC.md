# Arabic (RTL) rollout: plan

Repo: `/Users/sawyerchristensen/Documents/DeckedOut`. Catalog: `DeckedOut MessagesExtension/Localizable.xcstrings` (source language `en`, 556 keys as of this writing, 21 existing target languages: da, de, de-CH, es, fi, fr, hi, it, ja, ko, nb, nl, pl, pt-BR, pt-PT, ru, sv, tr, vi, zh-Hans, zh-Hant).

This is a different shape of feature from a new game: there is no engine, no new `GameType`, no menu integration. It's (1) translating the *entire existing catalog* into a brand-new language, `ar`, and (2) an RTL layout audit, since Arabic is the app's first right-to-left language. Hebrew (also `[ ] Hebrew (RTL)` in the ROADMAP) is a separate future feature that should reuse every decision and tool built here.

## 0. Scope and decisions

- **Language code: `ar`** (Modern Standard Arabic, no regional split). Consistent with the "Dialects of existing languages" research finding (dropped — not enough evidence to justify a regional split for es/fr); don't pre-split ar into ar-SA/ar-EG/etc. without an actual complaint.
- **Register `ar` in the Xcode project's `knownRegions`** (`DeckedOut.xcodeproj/project.pbxproj`, the same array `en`/`fr`/`de`/… already live in) — required for Arabic to appear as a language the app can be run/previewed in and for the App Store to associate a localization with the listing. Adding the App Store *listing* text itself is separate, already-tracked human work (`TO DO.md` → "More localized App Store listings").
- **Digits stay Western Arabic (0123…) in every `%lld`/`%d`/`%f` interpolation.** Do not attempt Eastern Arabic-Indic digits (٠١٢٣…) — the catalog's translation pipeline (`merge_strings.py`-style scripts) just substitutes plain text into `LocalizedStringResource`, it doesn't run values through a `Locale`-aware `NumberFormatter`, so producing Arabic-Indic digits would require a much bigger change for a convention plenty of Arabic-language software skips anyway. Revisit only if real user feedback says it reads wrong.
- **Layout-direction split — this is the one Arabic-specific engineering decision, and it applies to every game, not just existing ones:**
  - **Every per-game view tree (the card table itself)** — seat/opponent layout, hand fans, the discard/trick pile, and every animated "frame slot" anchor system (`CribbageSpace`, `SpadesFrameSlot`, `EuchreFrameSlot`, `IdiotFrameSlot`, etc.) — **stays pinned to `.environment(\.layoutDirection, .leftToRight)`**. These are spatial diagrams (which seat sits where, which way a card flies to land in a pile), built on absolute `CGPoint`/anchor geometry that does not auto-mirror under SwiftUI's RTL handling and would scramble flight animations and seat ordering if left to flip. Physical seating around a table doesn't rotate because the player's language changed.
  - **Everything else mirrors normally**: main menu, submenus, rules pages, settings, the customization shop, transcript bubbles, alerts/overlays, and all in-game *text* (labels, buttons, VoiceOver strings) — ordinary reading-order UI, left as SwiftUI's default `.leading`/`.trailing`-based RTL handling.
  - Apply this by adding one `.environment(\.layoutDirection, .leftToRight)` at each `<Game>GameView`'s / `<Game>RootView`'s root (the same site in each game), not by hunting down individual `.leading`/`.trailing` modifiers inside.
  - This is the standing rule for every new game too, so it picks it up from the start instead of needing a retrofit. Don't put `.leading`/`.trailing` geometry in a card (`CardFace` pins itself), and outside a table use `chevron.backward`/`.forward`, not `.left`/`.right`.
- **No native-speaker review of any translation** — same standing caveat as every other language's rollout in this project. Flag for a future pass, especially given Arabic's grammatical gender/number agreement (dual, not just singular/plural) is more complex than most languages already in the catalog and is the thing most likely to need a native speaker's fix.
- **This feature has no human-blocked tasks.** Unlike every game (which ends on a simulator play-through that needs a working iMessage send), Arabic's own final verification — does the UI actually mirror correctly — is a static/visual check doable entirely in the iOS Simulator via Xcode's Scheme → Run → Options → "App Language" → **Right-to-Left Pseudolanguage** (or Base International (Right to Left)), which force-mirrors the UI regardless of which language is actually active, no iMessage account or send needed. Don't add a `(needs 👤: …)` tag to the RTL-audit tasks below.

## 1. Translation batching plan

556 keys is far bigger than any single game's l10n step (Cribbage's was ~78 across 6 sub-batches). Batch by source area, roughly mirroring the size of each game's own l10n batches (~15-60 keys per task):

1. Shared/menu/general UI keys (main menu, settings, shop, common card/VoiceOver vocabulary not already covered by a specific game)
2. Cribbage
3. Spades
4. Hearts
5. Euchre
6. Idiot
7. Scopa
8. Whot
9. Yaniv
10. Golf / Gin Rummy / Crazy 8s (the pre-Cribbage games, translated as one pass since each is smaller)
11. Rules pages + any remaining stragglers (re-run the listing tool until 0 keys are missing `ar`)

Exact key lists per batch aren't hardcoded here — they drift as the catalog grows. Regenerate the current missing-`ar` list with AR2's tool before starting each batch (see below); if a batch's actual key count runs much larger than ~60, split it further (e.g. Cribbage into two) rather than stretching one task past a comfortable single-run size, matching how Cribbage's own T7 split into T7a-g.

## 2. Tooling (AR2)

`merge_strings.py` is shaped for adding *new keys* across all 21 *existing* languages at once (its `LANGS` constant is exactly those 21, and it errors on both an unknown language and a key missing any of them). Adding one *new* language to the *entire existing* catalog is the opposite shape, so it needs its own small script, not a `LANGS` edit to the existing one (touching that constant would break every other in-flight game's l10n batches, which assume exactly those 21).

Build `docs/localization/arabic-rtl/tools/add_language.py`:
- `--list-missing [N]`: print every catalog key that has no `ar` localization yet (all 556 initially), optionally chunked into groups of `N` for planning the next batch.
- Merge mode: usage `add_language.py "<catalog>" entries.json [--dry-run] [--overwrite]`, where `entries.json` is `{ "<key>": "<arabic value>", ... }` (simpler than `merge_strings.py`'s per-language-dict shape, since this only ever writes `ar`). Validates format-specifier parity between each key and its Arabic value (reuse `merge_strings.py`'s `specifiers`/`positional` logic), refuses to touch a key that already has `ar` unless `--overwrite`, preserves Xcode's exact formatting/key order via the existing `sortkeys` binary in `docs/cribbage/tools/l10n/`, and reports added/skipped counts plus any validation errors, matching `merge_strings.py`'s output shape and safety (dry-run, no partial writes on error).

## 3. Verification

- After each translation batch: the tool's own validation reports 0 errors, and `xcodebuild` (Debug/iphonesimulator) stays green with zero new warnings.
- After all batches (0 keys missing `ar`): RTL layout-direction audit — implement the §0 pin, then walk every screen (main menu, each submenu, all 11 games' in-game views + transcripts + rules pages, the shop, settings, invite chant, alerts) under Simulator's Right-to-Left Pseudolanguage and fix any mirroring bug found. Split into two tasks if needed: one for landing the `.environment` pins (and confirming no game already sets `layoutDirection` some other way — grep first), one for the broader visual walk.
- `DeckInviteChantGame` needs an Arabic chant form sized to its lead width, same treatment every other language's l10n step already gave it (see any game's `…8c` notes for the pattern — pick the per-language word/short phrase, check width against the lead, fall back to the default only if nothing reasonable fits).
- Final task: re-run `--list-missing` to confirm it reports 0, spot-check one key from each batch renders correctly (no mangled specifiers, no fallback to English), and confirm the full project build is clean with zero warnings.
