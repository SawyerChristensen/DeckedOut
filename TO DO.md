# DeckedOut — To Do

`[ ]` not started · `[~]` in progress · `[x]` done (delete when you like)
🤖 agent = open tasks in `TO DO_agent.md` · 👤 human = open tasks for you in `TO DO_human.md`
Auto-dev works top to bottom. It never starts anything in 💡 Ideas; move an item into a section above to queue it.

---
- [x] Upload new header video to asc
  - [ ]  Poster frame as first frame
  - [ ] Localized for every local with menu card assetsm

## 🚀 Update 4.0.0 — Cribbage
- [~] Cribbage — 🤖 agent · 👤 human
- [~] Verify shared IAP entitlements — 👤 human
- [~] Verify App Store languages for CGFI — 👤 human
- [ ] Marketing URL `https://owlorchard.com/cardgamesforimessage` on every locale of 4.0.0 — 🤖 agent
  - 3.8.0's is empty in all 23 locales, and a live version's links can't be changed, so it goes in once 4.0.0 exists in App Store Connect (the API's `marketingUrl` on each `appStoreVersionLocalization`). The address is a redirect on owlorchard.com to the Card Games page, as `/hexchess` is Hex Chess's (Sawyer, 12 December 2026). The support URL is still the old GitHub Pages one; the site's is `owlorchard.com/support.html#card-games`.

## 🚀 Update 5.0.0 — Spades
- [~] Spades (4 players) — 🤖 agent · 👤 human

## 🃏 Game Backlog
- [x] Gin Rummy
- [x] Crazy 8s
  - [x] Mau Mau Variant
  - [x] Switch Variant
  - [x] Pesten Variant
  - [~] Others? — 👤 human
- [x] Golf
- [~] Cribbage *(in progress — Update 4.0.0)*
- [~] Spades (4 players) *(in progress — Update 5.0.0)*
- [~] Hearts — 🤖 agent · 👤 human
- [~] Euchre (4 players) — 🤖 agent · 👤 human
- [~] Idiot — 🤖 agent · 👤 human
- [~] Vändtia — 🤖 agent · 👤 human
- [~] Scopa? — 🤖 agent · 👤 human
- [~] Whot? — 🤖 agent · 👤 human
- [~] Yaniv? — 🤖 agent · 👤 human

## 🌍 Localization
- [x] Dialects of existing languages (if neccesary)
- [x] Polish
- [x] Finnish
- [~] Arabic (RTL) (requires verifying the UI still functions correctly) — 🤖 agent
- [ ] Hebrew (RTL) (requires verifying the UI still functions correctly)
- [ ] Bengali
- [ ] More flags (Belgium, Ukraine, Pakistan, Nepal, Bangladesh, …)


#### Do not cross this line before completing every task above it
---

## 🧭 General
- [~] Game Center in iMessage (waiting on Apple) — 👤 human
- [ ] Game Center achievement text updates
- [~] Game Center win icons (sunset & ocean) — 👤 human
- [ ] IAP localizations
- [ ] Ads integration?
- [~] More localized App Store listings — 👤 human
- [ ] Unique win screen for each game?
- [ ] Organize and refactor project structure
- [ ] Switch sound effects to PocketPoker's audio format

## 🎨 Customization Shop
- [ ] Backs
  - [ ] Lantern card back
  - [ ] Team Trees charity card back
  - [ ] Honeycomb bee charity card back
  - [ ] Solid Gold card back
  - [ ] Ultra Custom photo card back ($1.99)
- [ ] Fronts
  - [ ] Regional card front layouts (free)
  - [ ] Accessibility zoomed card fronts (free)
  - [ ] Queen Bee royalty card fronts (paid)
  - [ ] Matching Ace of Spades for each card back
- [ ] Player avatars

## 🛑 Known Issues
- [ ] White screen on first launch from the App Store
- [ ] Crazy 8s group chat: "Selected" text drawn under the opponent hand
- [ ] Opponent hand layering vs deck and drawn cards
- [~] Voice Control can't send discards (Apple limitation) — 👤 human
- [ ] Golf group-chat caption mismatches

## ✨ QOL & Polish
- [ ] Gin: highlight melds only after a full game win
- [ ] Rearrange your hand during the opponent's turn
- [ ] Block improbable hand generation that results in first-turn wins (very rare, low priority)
- [x] Auto-sort hands
- [ ] Gin: drag to the discard pile
- [ ] Joker win screen (happy/sad)
- [~] Test +2 stacking in Crazy 8s group chats — 👤 human
- [ ] Reduce Motion support
- [ ] Show Numbers: card fan stacking
- [ ] Larger cards with larger accessibility text
- [ ] Dark felt via overlay (save 1.4 MB)
- [ ] Smoother card front transitions
- [x] Theme preview button
- [ ] Main menu title animating from the wrong side on fast swipes
- [ ] Adjust default deck colors
- [ ] Crazy 8s: clear suit designation before +2 draw animation
- [ ] Reveal main menu submenus instead of pulling them up
- [ ] Game Center shortcut on the main menu
- [ ] SF Symbols-style arrow replace animation
- [ ] Idle "Tap card to play" hint (and if accessibility settings are on)
- [ ] Live deck count & low-deck style
- [ ] Rapid menu taps speeding up the fan animation
- [ ] Scattered discard pile
- [ ] Max transcript width on iPad
- [ ] Active card glow; reveal hand on your turn
- [ ] Theme titles in their own fonts
- [ ] Colored deck for Crazy 8s
- [ ] Rotating stack transition in the Crazy 8s submenu
- [ ] Invite hands with unequal word lengths

## ⚙️ Refactoring
- [ ] Replace `is1v1` flag with seat count?
- [ ] Main menu submenu layout refactor
- [ ] Is `isFromMe` needed in transcripts?
- [ ] Local-only Game Center metadata file
- [ ] GameManager cleanup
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
- [ ] Regional game names
- [ ] Alphabetize localized game selection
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
