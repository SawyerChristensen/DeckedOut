# DeckedOut — To Do

`[ ]` not started · `[~]` in progress · `[x]` done (delete when you like)
👤 human = only you can do it: art, App Store Connect, a real phone, a decision
Auto-dev works top to bottom. It never starts anything in 💡 Ideas or 🤷 Maybe; move an item into a section above to queue it.

---
- [x] Upload new header video to asc
  - [x] Poster frame as first frame
  - [x] Localized for every local with menu card assets
    - [x] including uk english because it has a crazy 8s variant
- [x] remove the Game Center entitlement?
- [x] listing graphics for Hebrew, Thai, Indonesian, and Malay, and Cribbage on slide 2 and in every description
  - Made 28 December 2026 (`~/DeckedOutCollection/ASC Listing`, `scripts/metadata.json`). In the 4.0 draft since the same day.
- [x] remove hilma and the test from being included assets if we arent submitting them as IAPs?
- [x] review the parent chinese local. do we still need it?
- [x] review if we can exclude assets from unreleased games (see: transcript images)
## 🚀 Update 4.0.0 — Cribbage
- [~] Cribbage — 👤 human
- [~] Verify shared IAP entitlements — 👤 human
  - Buy one with a sandbox account.
- [~] Verify App Store languages for CGFI — 👤 human
- [x] Marketing URL `https://owlorchard.com/card-games-for-imessage` on every locale of 3.9.0
  - Set on the 3.9.0 draft in all 27 locales, with the dashes: the page's own address (Sawyer, 23 December 2026). The support and privacy URLs moved off GitHub Pages at the same time, to `owlorchard.com/support#card-games` and `owlorchard.com/privacy-card-games`. 3.8.0 keeps the GitHub ones until 3.9.0 is live, so those pages stay up until then.
- [x] Add cribbage keyword
  - In the 4.0 draft since 28 December 2026 with the new What's New, in all 27 languages. What was dropped for it: `scripts/keyword_history.json`.
- [x] Gin, Crazy 8s, Golf: the 20 fixes from the audit (`docs/audit/released-games.md`)
- [x] Update notice for the games 4.1.0 rebuilds, and for any game this version doesn't have
- [ ] The update notice names a Mau-Mau, Switch or Pesten game right: look for the variant in `table` too (`docs/engines-4.1/README.md`)
- [ ] On a phone: the update notice's bubble, sending, and Cribbage (`docs/audit/per-game-checks.md`) — 👤 human

## 🚀 Update 4.1.0 — Gin, Crazy 8s and Golf on the new engine
Next to the old ones, not in their place: a game goes on with the engine that started it. The new ones are sent under the names 4.0.0 already knows (`GameType.rebuiltGame`: `ginRummy2`, `crazy8s2`, `golf2`), so 4.0.0 asks for the update by the game's name; 3.9.0 and older only say "New game!". The plan, with five decisions to make first: `docs/engines-4.1/README.md`.
- [ ] Crazy 8s
- [ ] Golf
- [ ] Gin Rummy

## 🚀 Update 5.0.0 — Spades
- [~] Spades (4 players) — 👤 human

## 👀 To Review
Unreleased games that work 1v1 and in groups, most popular first. What to check in each: `docs/audit/per-game-checks.md`
- [ ] 1. Cribbage (2–4 players) — 👤 human
- [ ] 2. Scopa (2–4 players) — 👤 human
- [ ] 3. Idiot + Vändtia (2–5 players) — 👤 human
- [ ] 4. Whot (2–5 players) — 👤 human
- [ ] 5. Yaniv (2–5 players) — 👤 human

## 🃏 Game Backlog
**Adding a new game:** its bubble moves when it appears. Deal the hands in with `TranscriptDeal` (`Views/Transcript/TranscriptDeal.swift`), and give table cards, scores and win or loss marks an entrance too.
- [ ] Bubble, every game: an entrance for the win trophy, loss X and watcher's flag (and perhaps the update notice)
- [x] Gin Rummy
- [x] Crazy 8s
  - [x] Mau Mau Variant
  - [x] Switch Variant
  - [x] Pesten Variant
  - [~] Others? — 👤 human
- [x] Golf
- [~] Cribbage *(in progress — Update 4.0.0)*
  - [ ] Bubble: an entrance for a watcher's starter, count cards and scores
- [~] Spades (4 players) *(in progress — Update 5.0.0)*
  - [ ] Bubble: an entrance for the spade mark shown to a watcher before any card is played (played cards already deal in)
- [~] Hearts — 👤 human
  - House rules to confirm, such as the game length (100 points is about 600 messages): `docs/audit/per-game-checks.md`
  - [ ] Bubble: an entrance for a watcher's score totals
- [~] Euchre (4 players) — 👤 human
  - House rules to confirm, such as "stick the dealer" and playing to 10 or 5: `docs/audit/per-game-checks.md`
  - [ ] Bubble: an entrance for the trump mark and the score line (cards on the felt already deal in)
- [~] Idiot — 👤 human
  - [ ] Bubble: an entrance for the pile card and its counts (Vändtia too)
- [~] Vändtia — 👤 human
- [~] Scopa? — 👤 human
  - [ ] Bubble: an entrance for the table cards and scores
- [~] Whot? — 👤 human
  - [ ] Bubble: an entrance for the pile card and opponent card counts
- [~] Yaniv? — 👤 human
  - [ ] Bubble: an entrance for the last play, call line and scores
- [ ] iPhone Duo, half folded upright and shut on its side: Spades, Hearts, Euchre, Idiot, Scopa, Whot and Yaniv (low priority; put off 28 December 2026)
  - Cribbage and the released games come first. The deck and the pile should be as large as the player's own cards, with no large empty felt.
- [ ] Final art for Spades, Hearts, Euchre, Idiot, Scopa, Whot and Yaniv: menu art, title text (with its other languages) and transcript picture; for Vändtia, just the title — 👤 human
  - All placeholders today. Sizes and the full list: `docs/audit/assets.md`, section 7.
  - [ ] Whot: keep the card faces drawn in code, or illustrate them?
  - [ ] Scopa: keep French suits with ♦ as coins, or draw Italian cards?

## 🌍 Localization
- [x] Dialects of existing languages (if neccesary)
- [x] Polish
- [x] Finnish
- [~] Arabic (RTL) (requires verifying the UI still functions correctly)
  - [ ] The invite's letter cards still spell in English: Arabic letters join up, so one letter per card needs a design first
- [ ] Hebrew (RTL) (requires verifying the UI still functions correctly)
- [ ] Bengali
- [ ] More flags (Belgium, Ukraine, Pakistan, Nepal, Bangladesh, …)


#### Do not cross this line before completing every task above it
---

## 🧭 General
- [ ] IAP localizations
- [ ] Ads integration?
- [~] More localized App Store listings — 👤 human
  - Once the best-converting design is settled.
- [ ] Unique win screen for each game?
- [ ] Organize and refactor project structure
- [ ] Switch sound effects to PocketPoker's audio format (only matters for sounds that repeat quickly)

## 🎨 Customization Shop
- [ ] Backs
  - [ ] Lantern card back (the letters glow)
  - [ ] Team Trees charity card back
  - [ ] Honeycomb bee charity card back
  - [ ] Solid Gold card back
  - [ ] Ultra Custom photo card back ($1.99)
- [ ] Fronts
  - [ ] Regional card front layouts (free)
  - [ ] Accessibility zoomed card fronts (free)
  - [ ] Queen Bee royalty card fronts (paid; for the bee charity, with the reds turned orange)
  - [ ] Matching Ace of Spades for each card back
- [ ] Player avatars

## 🛑 Known Issues
- [ ] White screen on first launch from the App Store (does it still happen?)
- [ ] Crazy 8s group chat: "Selected" text drawn under the opponent hand
- [ ] Opponent hand layering vs deck and drawn cards
  - The hand belongs under the deck, but the cards it draws belong on top.
- [~] Voice Control can't send discards (Apple limitation) — 👤 human
  - `send()` seems to need a real touch. Reported in Feedback Assistant; follow up there.
- [ ] Golf group-chat caption mismatches
  - `GolfTranscriptV2` doesn't check who sent the bubble, so someone who lost can read "You won in Golf!". Pass it `isFromMe`, as `GolfTranscriptLegacy` has.
  - The template caption never says "Last turn in Golf!".

## ✨ QOL & Polish
- [ ] Gin: highlight melds only after a full game win
- [ ] Rearrange your hand during the opponent's turn
- [ ] Block improbable hand generation that results in first-turn wins (about 1 in 300,000, low priority)
- [x] Auto-sort hands
- [ ] Gin: drag to the discard pile
- [ ] Joker win screen (happy/sad, with colored drop shadows)
- [~] Test +2 stacking in Crazy 8s group chats — 👤 human
- [ ] Reduce Motion support
- [ ] Show Numbers: card fan stacking (the numbers stack up; they should run left to right)
- [ ] Larger cards with larger accessibility text
- [ ] Dark felt via overlay (save 1.4 MB)
- [ ] Smoother card front transitions
  - Maybe move them out of `CardView` into the discard piles. Cards already turning over in the opponent's hand should change at once.
- [x] Theme preview button
- [ ] Main menu title animating from the wrong side on fast swipes
- [ ] Adjust default deck colors
- [ ] Crazy 8s: clear suit designation before +2 draw animation
- [ ] Reveal main menu submenus instead of pulling them up
- [ ] SF Symbols-style arrow replace animation
- [ ] Idle "Tap card to play" hint (and if accessibility settings are on)
- [ ] Live deck count & low-deck style (below 5 cards)
- [ ] Rapid menu taps speeding up the fan animation
- [ ] Scattered discard pile
- [ ] Max transcript width on iPad
- [ ] Active card glow; reveal hand on your turn (without the letters flipping)
- [ ] Theme titles in their own fonts
- [ ] Colored deck for Crazy 8s
- [ ] Rotating stack transition in the Crazy 8s submenu
- [ ] Invite hands with unequal word lengths (ghost cards at the ends of the short words)

## ⚙️ Refactoring
- [ ] Replace `is1v1` flag with seat count?
- [ ] Main menu submenu layout refactor
- [ ] Is `isFromMe` needed in transcripts?
- [ ] GameManager cleanup (needless `self`, and which properties really need `@Published`)
- [ ] Background threading for game logic
- [ ] Transcript "Join" deep-linking
- [ ] Gin: drop `cardHeight` from opponent hand
- [ ] Golf: remove `handRotation`
- [ ] Player hand init cleanup
- [ ] Unify player/opponent shadows
- [ ] Align Gin/Crazy 8s draw completion handlers
- [ ] Gin: `.constant` binding in `ginPlayerView`
- [ ] Group chat usernames
- [ ] Skip card front fade when the theme is unchanged
- [x] Port PocketPoker's Messages fit to phones — its screens are laid out at 375×812 / 375×280 and scaled to any sheet (iPhone, iPhone Duo, iPad); DeckedOut's `MessagesViewController` only scales on iPad
  - [x] First the phone-wide fit and host screen (PocketPoker `2a74d89`, Oct 7) and the scale held while the sheet is dragged (`c62ba09`), then check every game's layout on a smaller iPhone and a Duo
  - [x] Then the fit drawn right from a change's first frame (`0cc5b4c`, Nov 15): no overshoot expanding on a Duo, settled sheet sizes kept between launches, no menu left shrunk after a launch

## 🔧 Small Fixes
- [ ] Shrink Joker card assets
- [ ] Sound manager init off the main thread
- [ ] Gin: onboarding note that Aces are low
- [ ] Pause invite views on "GIN!"
- [ ] Restart button on the win screen
- [ ] Deck reshuffle animation
- [ ] Resume mid-game from the main menu
- [ ] Discard animation polish
- [ ] `didCancelSending` easter egg
- [ ] `ginRootView` wrapper audit
- [ ] `presentView` dismissal audit
- [ ] Clear stale mid-turn cloud save from another device
- [ ] Regional game names (New Zealand calls Switch "Last Card")
- [ ] Alphabetize localized game selection (the most popular one stays in the middle)
- [ ] Invite transcript layout jitter
- [ ] Yellow win shadows not animating (Gin, Crazy 8s)
- [ ] Move `PlayerHandView` init into the main declaration
- [ ] "audio session failure" console warning
- [ ] Is `isFaceUp` needed as a parameter?

## 💡 Ideas
- [ ] 3D cards and true 3D decks?
  - [ ] Better shadows?
  - [ ] A deal at the start of a game?
- [ ] Animated looping card backs

## 🤷 Maybe
Very low priority: only possible if Apple adds Game Center for iMessage games.
- [~] Game Center in iMessage (waiting on Apple) — 👤 human
- [ ] First-win achievements for the eight new games, in App Store Connect and `GameCenterResources.gamekit` — 👤 human
  - The code reports them for all but Cribbage.
- [ ] Game Center achievement text updates
  - Golf master: drop the explanation of jacks, queens and kings. Titles and descriptions: match the local variants.
- [~] Game Center win icons (sunset & ocean), for 1 and 2 wins — 👤 human
- [ ] Game Center shortcut on the main menu
- [ ] Local-only Game Center metadata file (review it, then push by hand)

Only if a player reports it.
- [ ] Group chats: keep your seat after a reinstall or on a second device
  - Seats are held by Messages' `localParticipantIdentifier`, which changes with a reinstall and is another one on each device. A game in progress then opens as a spectator's, and stops at that player's turn; a lobby offers them a second seat (`docs/audit/host.md`, finding 9). One-to-one games go by who sent the message and are fine (checked 29 December 2026, in the code).
  - Fix: keep the ids this player has had in the iCloud key-value store the app already uses, and look for the seat under any of them. Pocket Poker has the same.
