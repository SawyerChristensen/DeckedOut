# Project TO DO
---

## 🚀 Active Release Milestones

### Update 4.0.0: 4th Game Expansion
- [ ] Test shared entitlements for IAPs
- [ ] Test if multiple languages show up in the app store for CGFI
- [~] Implement Cribbage — **handoff plan: `docs/cribbage/README.md`** (spec: `docs/cribbage/SPEC.md`). Human vs human only: "Single Player" = 1v1 chat, no AI.
  - [x] Backend
    - [x] Hand-scoring engine: fifteens, pairs, runs, flush, nobs/heels, and pegging (`CribbageScorer`, exhaustively verified)
    - [x] T1: Pure game engine (`CribbageEngine`: deal/crib/cut, pegging with go/31/last card, the show, 2–4 players + partnerships) — full suite in `docs/cribbage/tools/engine-harness/` passes: named scenarios, fuzz (2000+ games x 2/3/4 players), payload size, JSON round trip. 46M checks, 0 failures.
    - [x] T2: V1 (1v1) + V2 (group chat) payloads and `CribbageManager` (replay animation queue, join flow, watchers, mid-turn stash) — implemented, compiles as part of the green build, payload encode/decode/replay covered by the engine harness
    - [x] T3: App integration (`GameType.cribbage`, MessagesViewController, WinTracker, placeholder views) — build green, every SPEC §4 site wired
  - [~] Frontend
    - [~] T4: Game view — opponent(s) hand, 121 point cribbage gauge, deck/starter & crib, pegging pile, rules/sort/crib buttons, player hand, show panel — SwiftUI implemented (`Games/Cribbage/UI/`); simulator verification still needed
      - [x] T4a: Booted iPhone SE (3rd gen) and iPhone 13 mini simulators (via idb, since neither existed), built+installed+launched, screenshotted the main menu Cribbage card, the deck-stack submenu, and the "New Game" invite compose (chant animating LETS→PLAY) on both devices — no clipping/crash on either
      - [-] T4b: Play through the discard phase — **blocked**: tapping Send on the invite fails with "Unable to Send: The recipient cannot receive this item via satellite" for both sample contacts; this simulator has no signed-in Apple ID/iMessage account (`com.apple.madrid`/`MobileMeAccounts` defaults are empty), and rich extension content can't fall back to SMS/satellite. No in-game state is reachable without a real iMessage-capable device or a signed-in sandbox Apple ID on two paired simulators. Needs a human to set that up.
      - [-] T4c: Play through pegging — **blocked**, same reason as T4b
      - [-] T4d: Reach the show panel — **blocked**, same reason as T4b
      - [-] T4e: Reach the win screen — **blocked**, same reason as T4b
    - [ ] T5: Transcript bubbles + invite chant *(invite chant already incidentally confirmed rendering/animating correctly during T4a; mid-game and game-over bubbles still need the same real-device/account setup as T4b–e)*
    - [ ] T6: Main menu card/submenu + rules pages (art & title text already added) — code implemented and builds green; deck-stack submenu confirmed on-device during T4a
  - [ ] T7: Localization (21 languages; 13 keys pre-translated in `docs/cribbage/l10n/`)
  - [ ] T8: Simulator play-through verification (1v1 + group join)

### Update 5.0.0: 5th Game & Progression
- [ ] Implement Spades
  - [ ] Backend
  - [ ] Frontend

### General Updates
- [ ] Work with Apple to make Game Center work with iMessage (99% implemented already! Need official support!)
  - [x] Achievements are implemented in ASC
  - [x] Game Center is enabled in ASC
  - [x] Entitlements are present in both the extension and parent stub
  - [x] Game Center capability is enabled as an identifier in another ASC section somewhere (cant remember where)
  - [ ] Get rid of jacks queens and kings explanation in golf master gc text (translate/upload with claude) (doesnt really matter now)
  - [ ] Change Game Center 1 & 2 win icons to be sunset and ocean
  - [ ] Update Game Center achievements titles/descriptions to reflect local variants
- [ ] Monetization Strategy
  - [ ] Add more Card Back IAPs
  - [ ] Add IAP localizations in ASC (automate w/script?)
  - [ ] Integrate Ads mechanism ($$$)
  - [ ] Roll out more localized AS listings *(Post max-conversion rate design confirmed)*
- [ ] UI Polish
  - [ ] Create a unique, better win screen for each game
- [ ] Organize and refactor project structure
- [ ] Add 3D card elements and true 3D decks?
  - [ ] Better shadows?
  - [ ] A deal at the start of a game?
    - [ ] Convert audio files to file type used in pocketpoker (only matters for quickly repeating sound effects)

### Localization
- [ ] Dialects of already localized languages
- [ ] Polish
- [ ] Finnish
- [ ] RTL Support for:
  - [ ] Arabic
  - [ ] Hebrew
- [ ] Bengali
- [ ] Flags for Belgium, Ukraine, other European coountries, Pakistan, Nepal, Bangladesh, others?

---

## 🃏 Game Backlog

### Card Games
- [x] Gin Rummy
- [x] Crazy 8s
  - [x] Mau Mau Variant
  - [x] Switch Variant
  - [x] Pesten Variant
  - [ ] Others?
- [x] Golf
- [ ] Cribbage
- [ ] Spades (4 players)
- [ ] Hearts
- [ ] Euchre (4 players)
- [ ] Idiot
- [ ] Vändtia
- [ ] Scopa?
- [ ] Whot?
- [ ] Yaniv?

### Dice Games
- [ ] Farkle?
- [ ] Yacht?

---

## 🎨 Customization Shop & Aesthetics (IAP Roadmap)

### Monetization Tiers & Card Backs
- [ ] **Remove Ads ($0.99):** Core functionality *(Blocker: Requires ad integration first)*
- [ ] **Premium Card Backs ($0.49 - $0.99):** *(Includes Remove Ads bundle)*
  - [ ] Lantern Card Back *(Letters glow illumination effect)*
  - [ ] Team Trees charity theme
  - [ ] Honeycomb pattern *(Bee charity theme)*
  - [ ] Animated looping backgrounds?
  - [ ] Solid Gold texture
  - [ ] **Ultra Custom ($1.99):** Photo upload capabilities
- [ ] **Card Fronts**
  - [ ] *Free Tier:* Basic regional layout variations
  - [ ] *Free Tier:* Accessibility-friendly zoomed layout
  - [ ] *Paid Tier:* Queen Bee & unique royalty styles for bee charity *(Red assets color-shifted to orange)*
- [ ] Design a unique Ace of Spades card to accompany every custom card back style

### Additional Cosmetics
- [ ] Player Avatars
- [ ] Interactive table backgrounds / aesthetics matching card backs
- [ ] Custom card dealing animations and particle effects

---

## 🛑 Known Issues

### Core App & Framework Blocks
- [ ] **First Launch Hang:** Investigate why app goes to a white screen and fails to load when opened for the first time via the App Store. *(Does this still happen?)*
- [ ] **Game Center Integration:** Resolve Game Center support limitations for iMessage-only apps *(Collaborate with Apple engineering / documentation. Submitted via Feedback Assistant). *

### UI Layout & Z-Index Artifacts
- [ ] Fix rendering hierarchy in group chat Crazy 8s: "Selected" text renders below opponent hand's Z value. 
- [ ] Refactor opponent hand Z-index layers: Must sit lower than the deck layer, but drawn cards must dynamically spawn on top to prevent clipping.
### Accessibility Additions
- [ ] Enable Voice Control users to be able to send discard and automatically send messages the same way that discarding a card via touch does
  - *Note: This is currently not possible with the current way Apple treats the send() function. A touch interaction seems to be needed for send() to work. This issue was reported via Feedback Assistant*

### Transcript / Caption Parity
- [ ] **Golf live vs. template caption mismatches (minor, deferred):** `GolfTranscriptV2` shows game-over captions from the *viewer's* perspective without checking `isFromMe`, so a losing player is told "You won in Golf!" (Legacy view and template are correct); separately, the template's non-winning branch never emits "Last turn in Golf!" during the final go-around, always saying "Your turn in Golf!". Fix by passing `isFromMe` into `GolfTranscriptV2` (mirror Legacy's `isFromMe == playerWon` logic) and detecting the going-out state in `sendGameMove`. <Not sure if this is correct, but this is low priority because how many people are viewing groupchat golf games with a non-live view? (basically 0%)

---

## 🧠 Quality of Life (QOL) & UX Polish

### Gameplay Logic & Transitions
- [ ] Only highlight melded cards *after* a complete game win (1v1 10-card Gin Rummy).
- [ ] Allow players to rearrange their hand layout during an opponent's turn (disable draw interaction).
- [ ] Block against highly improbable first-turn wins (~1 in 300,000 edge case).
- [ ] Implement auto-sorting capability for player hands.
- [ ] Add a visual drag gesture interaction to the discard pile in Gin in addition to standard taps.
- [ ] Redesign win screen using an expressive Joker card asset (happy/sad dynamically based on outcome with colored drop shadows).
- [ ] Test +2 stacking in Crazy 8 groupchats

### Accessibility & System Preferences
- [ ] **Reduce Motion support:** Disable main menu card flips and themes menu entry animations when system flag is active *(Prefer cross-fade transitions).*
- [ ] **Differentiate Without Color support:** Revert main menu iconography back to clear white outlines when active.
- [ ] **Accessibility Show Numbers:** Fix vertical stacking behavior on card fans (should scale left-to-right).
- [ ] Dynamic card sizing: Grow card frame constraints when system accessibility text scaling is active.

### UI & Aesthetics Polish
- [ ] Replace feltBackgroundDark with the light one & a dark opacity overlay to save 1.4 MB of space
- [ ] Look into better transitions between the card fronts. (Move out of CardView, into discard piles in game views? Cards in opponents hand should instantly transition if they are starting to reveal themselves anyway)
- [ ] Rework themes menu to add a "Preview" button. (next to price?) (can push to later)
- [ ] When swiping between main title cards, sometimes the title animates in from the wrong direction if the user is swiping fast
- [ ] Adjust colors of default deck
- [ ] When playing a +2 card on top of a wild card, the 2 cards being drawn animate before the current suit designation goes away. consider making the designation go away before the card draw animation
- [ ] Have the main menu submenus revealed instead of pulled up
- [ ] Add a Game Center rocket shortcut button directly to the main menu view.
- [ ] Investigate why the arrow replace animation fails to mimic the native SF Symbols behavior.
- [ ] Display an optional "Tap card to play" reminder layout text with repeating opacity animations if main menu idle time is high.
- [ ] Dynamically update deck UI number count based on cards remaining. Shift visual style when deck drops below 5 cards.
- [ ] Resolve menu frame physics issue: Tapping rapidly between games increases the fan's upwards animation speed unnaturally.
- [ ] Randomize discard pile scattering layout slightly instead of keeping a perfectly straight vertical stack.
- [ ] Set max-width layout restrictions for transcript views to prevent clipping/stretching on iPad layouts.
- [ ] Add subtle white glow outline on active cards. Disable letter flipping; reveal user's hand directly when it becomes their turn to move.
- [ ] Update theme titles to visually match their respective configured fonts.
- [ ] Introduce a colored deck variant specifically for Crazy 8s.
- [ ] Experiment with rotating an HStack/VStack configuration in the Crazy 8s submenu for dynamic transitions.
- [ ] Allow invite hands of unequal character counts where cards on the front and end are ghosted. "\~LETS\~" \~PLAY\~" "SWITCH" -> "LETS" PLAY" "SWITCH"

---

## ⚙️ Refactoring & Code Optimization

### Architecture & Modernization
- [ ] Look into deprecating the `isSinglePlayer` flag globally across views and replacing it with direct `seats.count` checks.
- [ ] Refactor and organize main menu submenu layouts (minimize current dependency on opacity toggles for compact/extended view logic).
- [ ] Evaluate the exact utility of `isFromMe` in transcript views; evaluate if it can be stripped or if it is strictly required for legacy transcripts.
- [ ] Modify or duplicate the metadata file to just modify the local game center file, then we push manually after reviewing it
- [ ] Clean up `GameManager`: Audit and remove unnecessary occurrences of `self` for cleaner syntax.
- [ ] Review `GameManager` state variables: Identify exactly which properties require `@Published` attributes to optimize object-will-change cycles.
- [ ] Investigate background threading optimization for core game logic computation vs. keeping UI renders isolated to the Main Thread.
- [ ] Research transcript deep-linking behavior: Determine if tapping "Join" inside a standard transcript window can invoke a message layer or join active matches automatically.

### Component Cleans
- [ ] **Gin Rummy:** Look into removing explicit `cardHeight` parameter requirements passed directly to individual card subviews from the opponent hand layout.
- [ ] **Golf:** Review backend and remove `handRotation` properties if confirmed redundant (Golf hands are never rotated).
- [ ] Clean up player hand extensions by testing if default initialization structures can safely replace custom `init` methods.
- [ ] Consolidate shadow modifiers: Golf player shadows reside in the main game view while opponent shadows reside in `OpponentHandView`. Unify for layout consistency.
- [ ] Address differences in animation completion handlers for draw actions between Gin and Crazy 8s.
- [ ] Optimize state bindings: Check out the `.constant` binding logic implementation inside `ginPlayerView`.
- [ ] Implement groupchat configuration features to support user-entered usernames. (Custom or Game Center?)
- [ ] Check if the fade between different deck fronts still happens if the theme is the same between them. currently there is no detectable visual difference. minor performance improvement

### Minor Fixes & Data Optimization
- [ ] Shrink shipped Joker cards for storage optimization
- [ ] Review sound manager warning. It's init should still probably be on a background thread to keep main clear.
- [ ] Add an interface onboarding notice clarifying that Aces are not high cards in Gin Rummy.
- [ ] Force invite views to pause/wait when a "GIN!" state is declared.
- [ ] Add an immediate restart action path directly within the game win view overlay.
- [ ] Design an animation block handling deck reshuffling sequences when counts strike 0.
- [ ] Add a resume action item if a user exits out back to the main menu view mid-game.
- [ ] Polish discard transition speed/animations (Low priority—current instant response is highly performant).
- [ ] Investigate native behavior of `didCancelSending` to see if an Easter egg putting cards back on the deck is viable.
- [ ] Audit view hierarchy lifecycle: Confirm if an explicit `ginRootView` wrapper layer is required, or if direct initialization of `gameView` is sufficient.
- [ ] Check `presentView` logic to ensure active pop-up window dismissals are fully unlinking.
- [ ] Build handling logic to clear a mid-turn cloud save instance if the backend detects the user resumed the game state on a secondary device.
- [ ] Investigate local localization naming structures across card games (e.g., Switch vs. New Zealand's "Last Card").
- [ ] Internationalization: Alphabetize the game selection view dynamically according to localized strings, pinning the most popular variant dead center.
- [ ] Fix frame layout jitter bugs visible inside the invite transcript card layout.
- [ ] Verify why yellow win shadows are not properly animating into view on Gin and Crazy 8s end states.
- [ ] Clean up initialization code: Move custom `init` logic inside `PlayerHandView` out of the extension and into the main declaration body wrapper.
- [ ] Debug audio layer warning: Trace and eliminate the "audio session failure" print statement occurring in console streams.
- [ ] Does "isFaceUp" need to be a passed variable?




