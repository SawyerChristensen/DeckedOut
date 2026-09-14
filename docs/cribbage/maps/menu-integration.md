# Cribbage integration map: everything outside `Games/Cribbage/`

**Absolute paths.** `EXT` = `/Users/sawyerchristensen/Documents/DeckedOut/DeckedOut MessagesExtension`
- `EXT/MessagesViewController.swift` (MVC), `EXT/Views/MainMenuView.swift`, `EXT/Views/RulesView.swift`, `EXT/Views/ViewComponents/DeckInviteChant.swift`, `EXT/Utility/WinTracker.swift`, `EXT/Utility/GameCenterManager.swift`, `EXT/Localizable.xcstrings`, `EXT/Assets.xcassets/gameCardArtElements/`, `EXT/Assets.xcassets/transcript/`
- `/Users/sawyerchristensen/Documents/DeckedOut/GameCenterResources.gamekit/gameCenterResources.json`, `/Users/sawyerchristensen/Documents/DeckedOut/scripts/metadata.json`, `/Users/sawyerchristensen/Documents/DeckedOut/scripts/verify_achievements.py`

**Ground rules**
- **No project-file edits.** The extension folder is a `PBXFileSystemSynchronizedRootGroup` (project.pbxproj:57-71), so new `.swift` files and imagesets are picked up automatically.
- **The raw value is permanent.** `GameType.rawValue` is sent in the `gameType` URL query item (MVC:469/494/597), so `"cribbage"` can't change once shipped. Older clients decode it as `.unknown` (MVC:673) and show "New game! Update your app to play!" (MVC:336). Nothing to do there.
- **Tags used below.** **[COMPILER]** means an exhaustive switch stops the build once `case cribbage` exists. **[SILENT]** means a `default:`, an if-chain or a string list: a missed site still compiles and misbehaves.
- **Current scaffold.** `CribbageManager: ObservableObject, GameEngine` is not `GroupChatCapable`. It has `onTurnCompleted` but no `onJoinCompleted`, and `createNewGameState` returns `nil` unless `seats.count == 2`.

## 1. Every site that must change

### A. MessagesViewController.swift
1. **`enum GameType`** (MVC:732-737: `case ginRummy`, `crazy8s`, `golf`, `unknown`). Add `case cribbage`.
2. **`decideTranscriptView(for:stateData:isFromMe:localParticipantID:)`**, MVC:168-343; golf is 282-334. [COMPILER — the switch is over `GameType?`, and `.ginRummy, .none` share one case.] The Golf pattern:
   - Try `GolfV2GameState` first. If `seats.contains(GolfManager.unclaimedSeat)`, show `GolfTranscriptInvite(gameState:onHeightChange:)`; otherwise `GolfTranscriptV2(gameState:localParticipantID:onHeightChange:)`.
   - Otherwise decode `GolfGameState`. If `turnNumber == 0`, show `GolfTranscriptInvite(inviterCardBackOverride: decodedState.senderCardBack, onHeightChange:)`; otherwise `GolfTranscriptLegacy(gameState:isFromMe:onHeightChange:)`.
   - Otherwise `Text("Error loading match data.").padding()`.

   Every branch ends like this:
   ```swift
   onHeightChange: { [weak self] height in
       self?.transcriptHeight = height
   }
   )
   .onTapGesture {
       self.requestPresentationStyle(.expanded)
   }
   ```
   Add the same `case .cribbage:` block and keep the V2-first order. Only the legacy branch applies until V2 exists.
3. **`presentGameView()`**, MVC:365-389; golf is 379-381. [SILENT — an if/else-if cast chain ending in `else { return }`.]
   ```swift
   } else if let golfManager = engine as? GolfManager {
       if self.children.first is UIHostingController<GolfRootView> { return }
       gameViewController = UIHostingController(rootView: GolfRootView(game: golfManager))
   ```
   Add a `CribbageManager` / `CribbageRootView(game:)` branch. Without it the expanded game view never appears.
4. **`createGame(conversation:gameType:handSize:)`**, MVC:424-486; golf is 445-448. [COMPILER]
   ```swift
   case .golf:
       self.activeGameEngine = GolfManager.shared
       templateLayout.image = UIImage(named: "GolfDefault")
       templateLayout.caption = NSLocalizedString("Let's Play Golf!", comment: "Golf invite caption/summary")
   ```
   Cribbage uses `CribbageManager.shared`, `"CribbageDefault"` and `NSLocalizedString("Let's Play Cribbage!", comment: "Cribbage invite caption/summary")`. `handSize` is only used by Gin (MVC:434).

   **Flag:** in a group chat `createNewGameState` returns nil. MVC:461-464 then prints and returns before `self.activeGameEngine = nil` (MVC:485). That leaves a stale engine, which `willTransition` (MVC:137) treats as a loaded game, and the menu animation still plays. Either hide Cribbage when `!viewModel.is1v1` or ship V2 first.
5. **`sendGameMove(gameType:stateData:)`** [COMPILER, two switches]
   - Win switch, MVC:514-540; golf is 532-537. The image stays the generic `"CardGameWon"` (MVC:512).
     ```swift
     case .golf:
         if activeGameEngine?.playerHasWon == true {
             templateLayout.caption = NSLocalizedString("I won in Golf!", comment: "Golf template win caption/summary")
         } else {
             templateLayout.caption = NSLocalizedString("You won in Golf!", comment: "Golf template win caption/summary")
         }
     ```
   - Turn switch, MVC:547-559; golf is 554-556: `UIImage(named: "GolfDefault")` plus `NSLocalizedString("Your turn in Golf!", comment: "Golf template message caption")`.
   - Cribbage's `discardPile` is always empty, so `summaryText` falls back to the caption (MVC:561-565).
6. **`sendJoinMessage(...)`**, MVC:593-633; golf is 611-613. [SILENT — `default:` gives "Joined the game!" and CardGamesDefault.] When V2 lands, add `"CribbageDefault"` and `NSLocalizedString("Joined Cribbage!", comment: "Cribbage join caption/summary")`.
7. **`loadGameStateToMemory(...)`**, MVC:687-713; golf is 695-696. [COMPILER] Currently `case .golf: self.activeGameEngine = GolfManager.shared`.
8. `setupEngineListener()` (MVC:715-728) needs no change: it casts `as? any GroupChatCapable`, so a 1v1-only engine is fine.

### B. MainMenuView.swift
9. **`availableGames`** (47-51). [SILENT] Add `MenuGame(type: .cribbage, title: "Cribbage")`.
   - `title` is the stable English key for localization and WinTracker (doc at 1838-1840).
   - `MenuCardWheel` indexes modulo `games.count` (MenuCardWheel.swift:103-109), so neither it nor `MenuFlipCard` needs changes.
10. **Body submenu switch** (161-170). [SILENT — `default: EmptyView()`.] Add `case .cribbage: cribbageSubmenuView`. Without it, tapping the card hides the menu and shows nothing.
11. **`MenuGame` asset names.** `titleTextName` (1855-1868) [COMPILER]: `"golfTitleText"` becomes `"cribbageTitleText"`. `artName` (1873-1880) [COMPILER]: `"golfArt"` becomes `"cribbageArt"`. `displayTitle` (1845-1850) uses `default:` → `String(localized: String.LocalizationValue(title))`, which needs a manual catalog key (section 4).
12. **Submenu designs** (1189-1435, shared parts 1438-1652). Every submenu is wrapped the same way (condensed):
    ```swift
    ZStack { if isExpanded { xExpandedSubmenu.transition(.opacity) } else { xCompactSubmenu.transition(.opacity) } }
    .frame(maxWidth: .infinity, maxHeight: .infinity)          // C8s & Golf only
    .animation(.easeInOut(duration: 0.25).speed(motionSpeed), value: isExpanded)
    .transition(.offset(y: UIScreen.main.bounds.height / 2))
    ```

    **Design 1: deck stack (`deckSection`, 1476-1529), used by Gin and Crazy 8s**
    - **Layout.** A joker (`Image(jokerCardName)`, height 150 compact / 200 expanded) sits under five card backs (`Image(cardBackSelection.selectedName)`, offset `-i*3`).
    - **Fly-away.** Card `i` flies off when `i >= 5 - cardsAnimatedAway`: rotation 45° and offset `(225, -450)`, or `(400, 300)` on iPad. It goes invisible when `i >= 5 - hiddenAnimatedAwayCards`.
    - **Send reminder.** `bubble.left.fill` (50pt) plus `arrow.up.circle.fill` (30pt, palette white / `.systemBlue`, offset `(40, -80/-85)`). It appears at `cardsAnimatedAway >= 6` and starts a `repeatForever` pulse at `== 7`, but only when `activeSubmenu == .ginRummy || activeSubmenu == .crazy8s` (line 1501, [SILENT]).
    - **Gin compact** (1204-1223): `ZStack(alignment: .topLeading) { backButton.padding(.leading, 30); HStack { Spacer(); deckSection.zIndex(999).padding(.top, 40); Spacer(); VStack(spacing: 20) { startButton; handSizePicker }.padding(.trailing, 10) } }`
    - **Gin expanded** (1225-1238): `VStack { backButton.rotationEffect(.degrees(-90)).padding(.vertical); startButton; Spacer(); deckSection; Spacer(); handSizePicker; Spacer(); Spacer() }`
    - **Crazy 8s compact** (1259-1281) is the same except:
      - the deck gets `.padding(.top, 50).rotationEffect(.degrees(-10), anchor: .top)`, and the bubble counter-rotates via `activeSubmenu == .crazy8s ? 10 : 0` (1496);
      - the start button gets `startButton.offset(x: 0, y: 100)`;
      - `handSizePicker.hidden()` only reserves space. **Crazy 8s shows no picker, so the hand-size picker is effectively Gin-only.** Crazy 8s expanded (1283-1296) has no picker either.
    - **`handSizePicker`** (1600-1616): a "Hand Size:" header over `cardOption(selectedHandSize: 7/10, …, tilt: ∓8)`, with a random suit on each appear. The selected card gets `scaleEffect(1.1)`, `offset(y: -15)` and a white glow; the other gets `offset(y: 15)` and `brightness(-0.2)`. It writes `@State handSize` (default 7).

    **Design 2: grid (`golfDeckGrid`, 1356-1435), used by Golf**
    - **Layout.** A 3×2 grid of 150pt card backs, with spacing 20 vertical and 25 horizontal.
    - **Order.** `@State golfAnimationOrder = [0, 1, 2, 3, 5].shuffled() + [4]` (line 25) always sends cell 4 (bottom-middle) last. The joker and bubble render under the cell with `animationRank == 5`.
    - **Fly-away.** Each card with `animationRank < cardsAnimatedAway` converges toward the centre (iPad offset is `(500, 250)`):
      ```swift
      let convergeX = CGFloat(1 - col) * (cardWidth + horizontalSpacing)
      let convergeY = CGFloat(0.5 - Double(row)) * (cardHeight + verticalSpacing)
      let verticalShiftToCenter = -(UIScreen.main.bounds.height / 2)
      let targetRotation = Double(col - 1) * -45.0
      ```
    - **Send reminder.** Appears at `>= 7` and pulses at `== 8`, gated on `activeSubmenu == .golf` (1394).
    - **Compact** (1322-1339): reserves `compactSubmenuBodyHeight = 290` (1320) with `Color.clear.frame(maxWidth: .infinity, maxHeight: 290).overlay(alignment: .top) { ZStack(alignment: .top) { golfDeckGrid.zIndex(999).padding(.top, 80); startButton } }`. The button floats over the grid.
    - **Expanded** (1341-1354): `VStack { Spacer(); backButton.rotationEffect(.degrees(-90)); Spacer(); startButton; Spacer(); golfDeckGrid; Spacer(); Spacer() }`

    **`startButton` (1531-1598, shared).** Every tap inserts another game into the conversation:
    ```swift
    DispatchQueue.global(qos: .userInitiated).async {
        let selectedGameType = availableGames[activeGameIndex].type
        onStartGame(selectedGameType, handSize)
        DispatchQueue.main.async {
            withAnimation(.spring(duration: 0.8)) { cardsAnimatedAway += 1 } // intentionally not speed-scaled
            if cardsAnimatedAway <= 5 { SoundManager.instance.playCardDeal() }
            if (activeSubmenu == .golf && cardsAnimatedAway == 6) { SoundManager.instance.playCardDeal() }
            // then after 0.7s/speed: hiddenAnimatedAwayCards += 1
    ```
    - The "New Game" label pulses until `cardsAnimatedAway >= (activeSubmenu == .golf ? 8 : 7)` (1569).
    - Pattern: with N layout cards, the deal sound plays on taps 1…N, the bubble appears at N+1, and the pulse stops at N+2.
    - The Golf checks at 1394/1544/1569 and the Gin/Crazy 8s check at 1501 [SILENT] must all learn `.cribbage`, whichever layout it uses.

    **`backButton` (1439-1474).** About 0.2s after closing it resets `cardsAnimatedAway = 0; hiddenAnimatedAwayCards = 0; jokerIsRed = Bool.random(); golfAnimationOrder = …`. Any new Cribbage animation state must be reset here too.

    **Entry (`userSelectedGame`, 996-1021).** Sets `activeSubmenu` inside `.spring(response: 0.6, dampingFraction: 0.7)`, which must match `MenuCardWheel.selectionAnimation`. The title bar fades after 0.12s, and the wheel is hidden after 0.3s. The wheel's offset is `isExpanded ? (isInSubmenu ? -175 : 5) : 40` (964).
13. **Rules overlay** (202-211) passes the active `type`, so no change is needed.

### C. RulesView.swift
14. **`title`** (116-126) [COMPILER]: `case .golf: return "Golf Rules"`. Add `"Cribbage Rules"`.
15. **`pages`** (128-180; golf is 167-173) [COMPILER]. Each page is a `(symbol: SymbolType, title: LocalizedStringKey, description: LocalizedStringKey)` tuple:
    ```swift
    (.custom("colored.rectangle.grid.3x2"), "The Layout", "Each player gets 6 cards ..."),
    (.system("arrow.trianglehead.2.clockwise.rotate.90"), "Your Turn", "..."),
    (.system("figure.golf"), "Scoring", "..."),
    (.system("crown.fill"), "How to Win", "...")
    ```
    - All games use 4 pages: Deal/Layout, then "Your Turn", then a game-specific page, then `crown.fill` "How to Win".
    - Reusing existing titles ("The Deal", "Your Turn", "Scoring", "How to Win") reuses their translations.
    - `.custom(name)` resolves to `Image(name)` from the asset catalog.
    - In-game call: `RulesView(gameType: .golf, isExpanded: true, onDismiss: { showRules = false })` (GolfGameView.swift:108).

### D. Wins, Game Center, invite chant
16. **`WinTracker.totalWins`** (WinTracker.swift:48-51) [SILENT]: `let gameTitles = ["Gin Rummy", "Crazy 8s", "Golf"]`. Add `"Cribbage"`.
    - The storage key becomes `cribbage_wins` via `key(for:)` (line 15).
    - `totalWins` also drives theme win-locks (Sunset needs 1, Ocean needs 2; MainMenuView 57/1069/1085/1130) and the review prompt (WinScreenView.swift:81).
    - Win recording idiom (GolfGameManager.swift:716-717, GolfTranscriptLegacy.swift:71-72, GolfTranscriptV2.swift:83-84):
      `WinTracker.shared.recordWinOnce(for: "Cribbage", sessionID: …)` then `GameCenterManager.shared.reportWin(firstWin: .firstWinCribbage)`.
17. **`GameCenterManager.Achievement`** (28-54): `case firstWinGolf = "deckedout.first_win.golf" /// 10 pts`. Add `case firstWinCribbage = "deckedout.first_win.cribbage"`, keeping the flat naming (line 54 notes ASC keys are immutable).
18. **`syncAchievementsWithWinCounts()`** (214-233) [SILENT]. It sums games itself rather than using `totalWins`:
    ```swift
    let golfWins    = WinTracker.shared.getWinCount(for: "Golf")
    let total = Double(ginWins + crazy8sWins + golfWins)
    ...
    if golfWins    > 0 { self.report(.firstWinGolf) }
    ```
    Add `cribbageWins` in both places. `reportWin(firstWin:)` (200-210) uses `totalWins`, so it needs no change.
19. **`DeckInviteChant`** [COMPILER once the enum case is added]. The Cribbage invite hand calls `DeckInviteChant.words(for: .cribbage)`, as GolfTranscriptInviteHand.swift:14 does for Golf. Edits:
    - `enum DeckInviteChantGame { case golf, gin, crazy8s }` (43-45)
    - the `words(for:)` switch (54-58)
    - `ChantForm` defaults (79-84, e.g. `var golf = [" GOLF"]`)
    - `english` (86: `golf: ["GOLF"], gin: ["GIN!"]`)
    - locale overrides (97-126)

    Constraints from the header comment (10-38):
    - one glyph per card;
    - every page within one character of the lead's width (4 wide for en/da/tr, 5 wide for most others);
    - Latin pages must be unaccented ASCII plus "!";
    - "CRIBBAGE" is 8 letters, so it has to be split, e.g. `["CRIB", "BAGE"]`.

### E. Data files (details in sections 2-4)
20. `gameCardArtElements/cribbageArt.imageset` and `cribbageTitleText.imageset`.
21. `transcript/CribbageDefault.imageset`.
22. Localizable.xcstrings keys.
23. `.gamekit` and `metadata.json` (depend on App Store Connect).

**No change needed:** MenuCardWheel.swift, MenuFlipCard.swift, InfoPlist.xcstrings (only `CFBundleDisplayName`/`CFBundleName`), project.pbxproj, JoinGameView.

**Gotcha:** `CaptionTextView.isFinal` is `altText.contains("won")` (CaptionTextView.swift:24). The English win-caption keys must contain "won" (e.g. "I won in Cribbage!"), or pass `isFinalOverride:`.

## 2. Menu card assets
- **Sizes.** Every `gameCardArtElements` PNG is **682×1023 RGBA**. Transcript templates are **1080×720 RGB with no alpha**.
- **`blankCard.png`**: a white rounded-rectangle card with a thin black outline and transparent corners. It is the shared base.
- **`golfArt.imageset/golfArtOverlay.png`** (not localized): a vintage colour-lithograph golfer mid-swing in plaid knickerbockers and flat cap. It is centred on transparency (about 80% of pixels fully transparent) and leaves the left and right edge strips clear.
- **`golfTitleText.imageset/golfTitleTextEnglish.png`**: about 99% transparent. Black blackletter (Fraktur) letters "G o l f" are stacked vertically in the top-left corner, with a 180°-rotated copy in the bottom-right, like a card index. Gin's version stacks "Gin" over "Rummy" the same way.
- **Localized title text** is handled by the asset catalog, not code:
  ```json
  { "filename": "golfTitleTextChineseS.png", "idiom": "universal", "locale": "zh-Hans" },
  ...
  "properties": { "localizable": true }
  ```
  Golf ships zh-Hans, zh-Hant, ko, ru and vi, with English as the default. Gin ships zh, fr, ko, ru and vi.
- **Compositing** (`GameLogoCard`, MainMenuView.swift:1894-1929):
  - Draws `[blankCard, artName, titleTextName]` bottom-to-top into one `UIGraphicsImageRenderer` at the base image's size and scale, with `opaque = false`.
  - Caches the result by `titleTextName`.
  - Uses `compactMap { UIImage(named:) }`, so **a missing layer is silently skipped** (no crash).
  - `MenuFlipCard.face` (87-97) draws `Image(uiImage: game.logoImage).resizable().aspectRatio(0.7, contentMode: .fit)` on the face-up card only.
- **Cribbage needs:**
  - `cribbageArt.imageset/cribbageArtOverlay.png`: 682×1023 RGBA, a centred vintage illustration with clear edge strips.
  - `cribbageTitleText.imageset/cribbageTitleTextEnglish.png`: 682×1023 RGBA, blackletter "Cribbage" as a top-left stack plus a 180° copy bottom-right (taller than Golf's), with localized variants for non-Latin scripts.
  - `transcript/CribbageDefault.imageset/CribbageDefault.png`: 1080×720, green felt with red card backs. For reference, GolfDefault is a 3×2 grid of backs, GinDefault is 3 fanned backs over cards lettered G-I-N, and CardGamesDefault has "PLAY CARD" lettering over "GAMES" cards.
  - The win template already uses the generic `CardGameWon`.

## 3. Game Center
- **Local declaration.** `GameCenterResources.gamekit/gameCenterResources.json` (`meta.version "2024-11-15"`); the extension scheme sets `enableGameKitDebugMode = "YES"` (xcscheme:56). It has three sections:
  - `achievements[]`: `{"activityProperties": {}, "archived": false, "points": 10, "referenceName": "First Win Golf", "repeatable": false, "showBeforeEarned": true, "vendorIdentifier": "deckedout.first_win.golf"}`
  - `achievementLocalizations["deckedout.first_win.golf"]`: 18 entries like `{afterEarnedDescription: "You won your first game of Golf!", beforeEarnedDescription: "Win your first game of Golf.", locale: "en-US", localID: "deckedout.first_win.golf-en-US", name: "Tee Off"}`. Locales: da, de-DE, en-US, es-ES, fr-FR, hi, it, ja, ko, nl-NL, no, pt-BR, ru, sv, tr, vi, zh-Hans, zh-Hant.
  - `achievementImages["deckedout.first_win.golf-en-US"]`: `[{localID, url: "en-US/AchievementImage-deckedout.first_win.golf-en-US.png"}]`, each a 512×512 PNG in a per-locale folder.
- **Existing set:** 16 achievements worth 275 points in total.
- **`scripts/metadata.json`** has `achievements["deckedout.first_win.golf"] = {_default_image: "achievement_images/first_win_golf.png", title, before_earned_description, after_earned_description}`, with per-locale values and `_max_chars` of 30 and 256.
  - `upload_metadata.py` writes these to App Store Connect.
  - `verify_achievements.py` only reads, but exits non-zero on "NOT FOUND in App Store Connect". **Adding a Cribbage entry to metadata.json before it exists in App Store Connect will make verification fail.**
- **FLAG (App Store Connect):** `deckedout.first_win.cribbage` has to be created in App Store Connect. IDs must match and can't be changed (GameCenterManager.swift:11-13). That is outside the code work. The code side is just: the enum case, the sync line, and the `reportWin` call.
- **FLAG (runtime):** Game Center is proven impossible inside the extension. `authenticate()` and `syncAchievementsWithWinCounts()` are already commented out (MVC:66-69), so reports queue in `pendingReports` and never send. Wire the calls for consistency only, and don't retry spoofing.

## 4. Localization
- **Catalog.** `sourceLanguage "en"`, `version "1.3"`, 231 keys, Xcode formatting (`"key" : {`).
  - **Languages (22 including English):** da, de, de-CH, es, fi, fr, hi, it, ja, ko, nb, nl, pl, pt-BR, pt-PT, ru, sv, tr, vi, zh-Hans, zh-Hant. pbxproj `knownRegions` also lists `en`, `Base` and `zh`.
  - **`en` entries** exist only for positional-format strings (`state "new"`, e.g. `"%1$@ column %2$@ row"`) and plurals.
  - **States in use:** `translated`, `machine_translated`, `new`.
  - **Plurals** use `"variations": {"plural": {"one": {"stringUnit": …}, "other": {…}}}` (see `%lld cards`).
- **Which API where**
  - **SwiftUI views:** `Text("literal", comment: "…")`, auto-extracted. Accessibility comments use an en dash: `"VoiceOver accessibility label – …"`, `"Voice Control input label – …"`. When a key repeats, Xcode joins the comments with `\n`.
  - **UIKit code in MVC:** `NSLocalizedString("Let's Play Golf!", comment: "Golf invite caption/summary")` (the reason is noted at MVC:437).
  - **Interpolated strings outside views:** `String(localized: "Let's Play \(name)!", comment: "… %@ is the game/variant name")`.
  - **`LocalizedStringKey` literals in RulesView** are extracted with **no comment** ("Golf Rules" and "The Layout" have none).
  - **Dynamic keys can't be extracted** and are hand-added with `"extractionState" : "manual"`. This covers `MenuGame.displayTitle` (`String(localized: String.LocalizationValue(title))`) and `CaptionTextView` (`Text(LocalizedStringKey(altText))`). Examples: "Golf", "Gin Rummy" and "Crazy 8s" (comment `"Game title for X, displayed in the main menu"`), plus "Last turn in Golf!" and "You won in Golf!" (no comment).
  - **`Text(verbatim:)`** for strings that are already localized.
- **Golf keys to mirror:** "Golf", "Golf Rules", "Let's Play Golf!", "Your turn in Golf!", "I won in Golf!", "You won in Golf!", "Last turn in Golf!", "Joined Golf!", "Golf game", "Golf card game", "Golf Invite", "Golf Game Invite", plus the rules page strings.
- **Entry shape.** "Golf" with all 21 translations; each locale is expanded over several lines in the real file:
```json
"Golf" : {
  "comment" : "Game title for Golf, displayed in the main menu",
  "extractionState" : "manual",
  "localizations" : {
    "da" : { "stringUnit" : { "state" : "translated", "value" : "Golf" } },
    "de" : { "stringUnit" : { "state" : "translated", "value" : "Golf" } },
    "de-CH" : { "stringUnit" : { "state" : "translated", "value" : "Golf" } },
    "es" : { "stringUnit" : { "state" : "translated", "value" : "Golf" } },
    "fi" : { "stringUnit" : { "state" : "machine_translated", "value" : "Golf" } },
    "fr" : { "stringUnit" : { "state" : "translated", "value" : "Golf" } },
    "hi" : { "stringUnit" : { "state" : "translated", "value" : "गोल्फ" } },
    "it" : { "stringUnit" : { "state" : "translated", "value" : "Golf" } },
    "ja" : { "stringUnit" : { "state" : "translated", "value" : "ゴルフ" } },
    "ko" : { "stringUnit" : { "state" : "translated", "value" : "골프" } },
    "nb" : { "stringUnit" : { "state" : "translated", "value" : "Golf" } },
    "nl" : { "stringUnit" : { "state" : "translated", "value" : "Golf" } },
    "pl" : { "stringUnit" : { "state" : "machine_translated", "value" : "Golf" } },
    "pt-BR" : { "stringUnit" : { "state" : "translated", "value" : "Golfe" } },
    "pt-PT" : { "stringUnit" : { "state" : "translated", "value" : "Golfe" } },
    "ru" : { "stringUnit" : { "state" : "translated", "value" : "Гольф" } },
    "sv" : { "stringUnit" : { "state" : "translated", "value" : "Golf" } },
    "tr" : { "stringUnit" : { "state" : "translated", "value" : "Golf" } },
    "vi" : { "stringUnit" : { "state" : "translated", "value" : "Bài Golf" } },
    "zh-Hans" : { "stringUnit" : { "state" : "translated", "value" : "高尔夫纸牌" } },
    "zh-Hant" : { "stringUnit" : { "state" : "translated", "value" : "高爾夫紙牌" } }
  }
},
```
  Auto-extracted entries simply leave out `extractionState`, e.g. `"Let's Play Golf!" : { "comment" : "Golf invite caption/summary", "localizations" : { … } }`.

## 5. Sound and haptics
- **`SoundManager.instance`** (Audio/SoundManager.swift):
  - `playCardDeal()`: CardDeal.aac at volume 0.3
  - `playCardSlap()`: CardSlap.aac at 0.15
  - `playGameEnd(didWin: Bool)`: GameWin.mp3 or GameLoss.mp3 at 0.3
  - `startBackgroundMusic(owner:)` / `stopBackgroundMusic(owner:)`: MVC only (MVC:99/388 and 41/111/358). Games must not call these.
- **`HapticManager.instance`** (Utility/HapticManager.swift): `playCardSlap()` (medium impact), `playCardReorder()` (selection), `playErrorFeedback()` (`.error` notification).
- **Idioms**
  - When a card is played, the manager calls `SoundManager.instance.playCardSlap(); HapticManager.instance.playCardSlap()` (GolfGameManager.swift:180-181).
  - At game end: `SoundManager.instance.playGameEnd(didWin: playerHasWon)` (679/708).
  - In views, draws call `SoundManager.instance.playCardDeal()` and invalid actions call `HapticManager.instance.playErrorFeedback()` (GolfGameView.swift:218/224).
  - Hand reordering calls `playCardReorder()` (Gin and Crazy 8s).
  - The menu uses UIKit directly: `UIImpactFeedbackGenerator(style: .medium).impactOccurred()`, `UINotificationFeedbackGenerator().notificationOccurred(.success/.error)`, and `.sensoryFeedback(.selection, trigger:)`.
  - `CribbageGameManager.swift` already calls `playCardSlap` and `playGameEnd`.