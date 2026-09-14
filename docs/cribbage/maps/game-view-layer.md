# DeckedOut in-game view layer map (Golf, Gin, shared components)

Paths below are relative to `DeckedOut MessagesExtension/`. Format is `File.swift:line`.

## 0. Hosting facts the views depend on

- **Presenting a game.** `MessagesViewController.presentGameView()` (`MessagesViewController.swift:365-389`) sets `engine.extensionWidth = self.view.bounds.width`, then picks a root view per manager:
  ```swift
  } else if let golfManager = engine as? GolfManager {
      if self.children.first is UIHostingController<GolfRootView> { return }
      gameViewController = UIHostingController(rootView: GolfRootView(game: golfManager))
  ```
  Cribbage needs a new branch here.
- **Width updates.** `viewWillLayoutSubviews` (`:43-49`) keeps `engine.extensionWidth` current.
- **Compact vs expanded.** Game views only ever appear in `.expanded`. In compact the controller always shows the menu (`willTransition`, `:146-157`). So game views have no compact layout, and `RulesView` is always given `isExpanded: true`.
- **GameType.** `enum GameType` (`MessagesViewController.swift:732`) has only `ginRummy, crazy8s, golf, unknown`. `RulesView.title` and `RulesView.pages` switch on it exhaustively (`RulesView.swift:116-180`).
- **No shared-element animation.** `matchedGeometryEffect` and `@Namespace` are not used anywhere in the extension (grep confirmed). All flying cards use global-frame capture plus `.offset` (see section 4).
- **Colors.** `Color.winYellow`, `Color.lossRed` and `Color.salmonRed` are asset-catalog colors (`Assets.xcassets/customColors/*.colorset`).
- **Singletons.** `GolfManager.shared`, `GinRummyManager.shared`, `CribbageManager.shared`.

---

## 1. Per-file responsibilities

### Root views: `Games/Golf/UI/GolfRootView.swift` and `Games/Gin/UI/GinRootView.swift` (identical, 33 lines)
```swift
@ObservedObject var game: GolfManager
init(game: GolfManager) { self.game = game }
var body: some View {
    if game.needsToJoin || game.isSettlingAfterJoin {
        JoinGameView(game: game, needsToJoin: game.needsToJoin,
                     currentPlayers: game.seats.filter { $0 != GolfManager.unclaimedSeat }.count,
                     maxPlayers: game.seats.count)
    } else {
        GolfGameView().environmentObject(game)
            .id(game.sessionID) // Rebuild the whole game subtree when a new session loads
    }
}
```

### `GolfGameView.swift` (609 lines): orchestrator
- **Init:** none; uses `@EnvironmentObject var game: GolfManager`.
- **Header idiom (same in every game view):**
  ```swift
  @Environment(\.accessibilityShowButtonShapes) private var showButtonShapes
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 }
  @ObservedObject private var cardBackSelection = CurrentTheme.shared
  @ScaledMetric(relativeTo: .largeTitle) var rulesButtonSize: CGFloat = 36
  ```
- **@State:**
  - Frames: `deckFrame`, `discardFrame`, `playerSlotFrames: [Int: CGRect]`, `overlayCenter`.
  - Draw state: `lastDrawSource: DrawSource`, `showRules`.
  - Hovering card: `isDraggingFromSource`, `dragLocation`, `hoveringCardOffset`, `wobblePhase`, `hoveringFlipRotation`, `hoveringShadowRadius = 20`.
  - Placement: `departingIndex`, `departingOffset`, `isAnimatingPlacement`.
  - Opponent deck-to-discard overlay: `deckToDiscardCard/Offset/Rotation/ShadowRadius`, `hideTopDiscard`.
  - Win: `winGlowRadius`.
- **Reads:** `phase`, `discardPile`, `deck.last`, `opponentDeckCardBack`, `isJoiningPhase`, `seats`, `is1v1`, `playerHasWon`, `playerScore`, `opponentScore`, `turnNumber`, `isAnimatingOpponentTurn`, `indexReplaced`, `drewFromDeck`, `hoveringCard`, `hasPerformedInitialLoad`, `playerFaceUpIndices`. Bindings: `$game.playerHand`, `$game.discardCrossfadeFromBack`.
- **Calls:** `drawFromDeck()`, `drawFromDiscard()`, `discardDrawnCard()`, `replaceCard(at:)`, `opponentReplaceCard()`. **Writes:** `game.opponentDepartingFromIndex`, `game.hasPerformedInitialLoad`.

### `GolfPlayerHandView.swift` (253 lines): 2×3 grid of the player's cards
- **Properties** (used through the synthesized memberwise init, `GolfGameView:390-410`): `@Binding var cards: [Card]`, `faceUpIndices: Set<Int>`, `discardPileZone: CGRect?`, `deckZone: CGRect?`, `let lastDrawSource: DrawSource`, `departingIndex: Int?`, `departingOffset: CGSize`.
- **Callbacks:** `onDragChanged((Card, CGPoint))`, `onDragEnded((Card, CGPoint))`, `onCardTapped((Int))`, `onSlotFrameChanged((Int, CGRect))`.
- **Constant-binding init** in an extension (`:240-252`): `init(cards:faceUpIndices:discardPileZone:deckZone:lastDrawSource:)`, using `self._cards = .constant(cards)`.
- **@State:** `draggedCard`, `dragOffset`, `animatingCard`, `animationOffset`, `animationRotationCorrection`, `flipRotation`, `displayedCancelled`.
- **Reads:** `game.playerCancelledIndices`. It defers that update by 50 ms so the cancel animation doesn't capture the reset transaction (`:141-147`).
- **Constants:** `cardWidth 91`, `cardHeight 130`, `gridSpacingH 24`, `gridSpacingV 12`; frame height is `cardHeight*2 + gridSpacingV`.

### `GolfOpponentHandView.swift` (210 lines): one opponent's grid, animated swap
- **Init:** `init(cards: [Card], faceUpIndices: Set<Int>, discardPileZone: CGRect, deckZone: CGRect, sizeScale: CGFloat = 1.0, handRotation: Double = 0, cardBackName: String = "cardBackRed")`.
- **@State:** `slotFrames`, `departing{Index,Offset,Rotation,Scale,CardImage}`, `arriving{Card,TargetIndex,Offset,Rotation,Scale}`, `winGlowRadius`.
- **Reads:** `opponentHasWon`, `playerHasWon`, `opponentCancelledIndices`, `opponentDepartingFromIndex`, `drewFromDeck`, `deck.last`, `discardPile.last`.
- **Calls:** `game.opponentReplaceCard()`, then sets `game.opponentDepartingFromIndex = nil`.

### `GolfOpponentsSectionView.swift` (204 lines): 1v1 hand or multi-opponent grid
- **Init (memberwise):** `let discardPileZone: CGRect`, `let deckZone: CGRect`.
- **Reads:** `is1v1`, `seats`, `mySeatIndex`, `opponentHand`, `opponentFaceUpIndices`, `opponentCardBack`, `cardBack(forSeat:)`, `extensionWidth`, `phase`, `isAnimatingOpponentTurn`, `opponentHasWon`, `animatingOpponentSeat`, `allHands`, `allFaceUpIndices`, `isGameOver`.

### `GinGameView.swift` (465 lines): orchestrator
- **Header:** same idiom, plus `@ScaledMetric(relativeTo: .largeTitle) var buttonSize: CGFloat = 36` and `iconSize = showButtonShapes ? buttonSize * 0.7 : buttonSize`.
- **@State:** `deckFrame`, `discardFrame`, `lastDrawSource`, `isHoveringDiscard`, `showRules`, `handShadowRadius = 5`, `cardSortState` (0 = original, 1 = suit/rank, 2 = rank).
- **Reads:** `phase`, `extensionWidth`, `opponentDeckCardBack`, `discardPile.last`, `$game.discardCrossfadeFromBack`, `canPlayerKnock`, `isKnockArmed`, `shouldShowKnockRules`, `playerHasWon`, `turnNumber`, `isAnimatingOpponentTurn`, `opponentDrewFromDeck`, `hasPerformedInitialLoad`.
- **Calls:** `drawFromDeck()`, `drawFromDiscard()`, `sortPlayerHand(sortState:)`, `requestKnock()`, `discardCard(card:)`, `opponentDrawFromDeck()`, `opponentDrawFromDiscard()`.
- **Also defines** `enum DrawSource { case deck, discard, none }` (`:461-465`), which Golf uses too.

### `GinPlayerHandView.swift` (295 lines): fanned hand with drag-reorder and drag-discard
- **Properties:** `@Binding var cards`, `discardPileZone`, `deckZone`, `let lastDrawSource`, `onDragChanged`, `onDragEnded`. Constant-binding init at `:287-294`.
- **@State:** `draggedCard`, `dragOffset`, `predictedDropIndex`, `animatingCard`, `animationOffset`, `animationRotationCorrection`, `flipRotation`, `voiceDiscardingCard/Offset/Rotation`.
- **Behavior:** mutates `cards.move(fromOffsets:toOffset:)` through the binding (`:194-197`). Calls `game.discardCard(card:)` from the Voice Control path (`:263`).

### `GinOpponentHandView.swift` (216 lines)
- **Init:** `init(cards:discardPileZone:deckZone:sizeScale:handRotation:cardBackName:)`, all defaults as in Golf.
- **Layout:** uses `RotatedHandLayout`, which is defined in `Games/Crazy 8s/UI/Crazy8sOpponentHandView.swift:197`.
- **Reads:** `indexDrawnTo`, `indexDiscardedFrom`, `opponentDrewFromDeck`, `phase`, `opponentHasWon`. **Calls:** `game.opponentDiscardCard(card:)`.

### `GinOpponentsArcView.swift` (163 lines)
- **Init (memberwise):** `let discardPileZone: CGRect`, `let deckZone: CGRect`. Lays opponents on an elliptical arc (section 5).

### Shared components
| Component | Signature / API |
|---|---|
| `CardView` (`Views/ViewComponents/CardView.swift:10`) | `frontImage: String = ""`, `frontUIImage: UIImage?`, `backLetter: String?`, `backImageName: String?`, `cardHeight: CGFloat = 150`, `rotation: Double = 0`, `validatesAssetNames = true`, `themesFront = true` |
| `CrossfadingBackImage` (`:107`) | `CrossfadingBackImage(name:)`, 0.4 s dissolve when `name` changes |
| `CrossfadingDiscardCard` (`:158`) | `(frontImage:, crossfadeFromBack: Binding<String?>, cardHeight: = 150)`, one-shot trigger that nils itself |
| `FeltBackgroundView` | `FeltBackgroundView(inGame: true)`: dark felt in dark mode or increased contrast; `.ignoresSafeArea()`, `.accessibilityHidden(true)` |
| `WaitingOverlayView` | `(joinedCount: Int?, totalCount: Int?, is1v1: Bool)`: 0.3 black dim, animated dots, `"Joined: %lld / %lld"` |
| `WinScreenView` | `(playerHasWon: Bool, winMessage: String)` |
| `JoinGameView` | `(game: any GroupChatCapable, needsToJoin: Bool, currentPlayers: Int, maxPlayers: Int)`; `JoinGameButton(game:isJoining:)` calls `game.joinGame(shouldBroadcast: true)` |
| `HapticManager.instance` | `playCardSlap()` (medium impact), `playCardReorder()` (selection), `playErrorFeedback()` (error notification) |
| `SoundManager.instance` (`Audio/SoundManager.swift`) | `playCardDeal()`, `playCardSlap()`, `playGameEnd(didWin:)` |
| `CurrentTheme.shared` | `selectedName`, `selectedColor`, `textColor`, `frontName(for:)`, `themedFrontName(for:)`, `static imageExists(_:)`, `static existingBackName(_:)`, `static defaultName` |
| `DeckTheme` | `DeckTheme.theme(forLogoCard:)` returns `.fronts` (suffix) and `.rulesColor` |
| `FlipOpacity` (`Views/ViewComponents/LetterCardView.swift:179`) | `AnimatableModifier`: opacity is 1 when `abs(rotation.remainder(dividingBy: 360)) < 90` |

---

## 2. Screen layout anatomy

### GolfGameView body (`:55-129`)
```swift
ZStack {
    VStack {
        opponentsHand          // GolfOpponentsSectionView, .allowsHitTesting(false).zIndex(2)
        Spacer()
        deckAndDiscard         // zIndex(1)
        Spacer()
        playerHand.padding(.bottom, 20)   // zIndex(2)
    }
    hoveringCardOverlay        // zIndex(3)
    if let card = deckToDiscardCard { CardView(...).frame(width: 91, height: 130)...zIndex(4) }
}
.background(FeltBackgroundView(inGame: true))
.background(GeometryReader { ... overlayCenter = CGPoint(x: frame.midX, y: frame.midY) })
.overlay { if phase == .idlePhase { WaitingOverlayView } else if phase == .gameEndPhase { WinScreenView } }
.accessibilityHidden(showRules)
.overlay { if showRules { RulesView(...) } }
.onChange(of: game.turnNumber) {...}
.onChange(of: game.opponentDepartingFromIndex) {...}
.task {...}
```
- **`deckAndDiscard` (`:133-151`):** `HStack { Spacer×2, theDeck, Spacer, rulesButtonSection.padding(.horizontal), Spacer, discardPile, Spacer×2 }`. The Rules button sits between deck and discard, inside `ZStack(alignment: .bottom)` with `.padding(.top, 55)` and `.frame(height: 130)`.
- **Golf has no sort button.**

### GinGameView body (`:32-85`)
```swift
VStack {
    opponentsHand      // GinOpponentsArcView .padding(.top, 25).zIndex(2)
    Spacer().frame(maxWidth: UIDevice.current.userInterfaceIdiom == .pad ? game.extensionWidth : UIScreen.main.bounds.width)
    deckAndDiscard     // HStack Spacer×3, deck, Spacer×2, discard, Spacer×3
    utilityButtonSection
    playersHand        // .padding(.bottom, 40).zIndex(1)
}
```
The same overlay stack follows. `utilityButtonSection` (`:196-211`):
```swift
Spacer().frame(maxWidth: ...same idiom...)
    .overlay(
        HStack(spacing: showButtonShapes ? buttonSize/3 : buttonSize/2) {
            rulesButton; sortButton; knockButton.padding(.leading, showButtonShapes ? 0 : 5); Spacer()
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.7), value: game.canPlayerKnock)
        .padding(.top, 10).padding(.horizontal, showButtonShapes ? 8 : 40))
```

### Sizing, width, safe area
- **Card sizes are fixed constants.** No GeometryReader drives card size.
  - Golf: 91×130 for deck, discard and player grid.
  - Gin: 105×150 (with the comment `// 105 = 150 * 0.7`).
- **The only width idiom** is `UIDevice.current.userInterfaceIdiom == .pad ? game.extensionWidth : UIScreen.main.bounds.width`. It is used for Gin's Spacers and for the opponent section/arc `.frame(width: screenWidth, ...)`.
- **GeometryReaders only capture global frames:** `deckFrame`, `discardFrame`, slot frames, `overlayCenter`. The pattern:
  ```swift
  .background(GeometryReader { geo in Color.clear
      .onAppear { discardFrame = geo.frame(in: .global) }
      .onChange(of: geo.frame(in: .global)) { _, newFrame in discardFrame = newFrame } })
  ```
- **Deck stack** (`Golf:157-184`, `Gin:115-142`):
  - `ForEach(0..<5)` of `ZStack { CrossfadingBackImage(name: cardBackSelection.selectedName).opacity(isMyTurn ? 1 : 0); CrossfadingBackImage(name: game.opponentDeckCardBack).opacity(isMyTurn ? 0 : 1) }`.
  - Each layer: `.frame(height: 130)`, `.offset(x: -i*3, y: -i*3)`, `.shadow(radius: i == 4 ? 1 : 8)`.
  - `.animation(cardBackSelection.selectedName == game.opponentDeckCardBack ? nil : .easeInOut(duration: 0.4).speed(motionSpeed), value: isMyTurn)`.
  - The frame is captured only on `i == 4`, then corrected by `calculateProperDeckZone`: Golf `(-12, -12)`; Gin `x -8, y -36`.
- **Discard ghost:** `Color.clear.frame(width: 91, height: 130)` reserves space so the Spacers don't collapse. The empty state is `RoundedRectangle(cornerRadius: 8).strokeBorder(Color.white.opacity(0.2), lineWidth: 2)`.
- **Safe area:** game views don't handle it explicitly. Content respects it by default. The background layers (`FeltBackgroundView`, and the dim layers of `WaitingOverlayView`, `WinScreenView`, `RulesView`) call `.ignoresSafeArea()`.

---

## 3. Card rendering

### CardView internals (`CardView.swift:70-99`)
```swift
ZStack {
    backImage.frame(height: cardHeight)
        .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
        .modifier(FlipOpacity(rotation: rotation + 180))
    ZStack { Image(resolvedFrontName).resizable().aspectRatio(0.7, contentMode: .fit) }
        .frame(height: cardHeight).modifier(FlipOpacity(rotation: rotation))
}
.rotation3DEffect(.degrees(rotation), axis: (x: 0.0, y: 1.0, z: 0.0))
```
- **Face state:** face-up is `rotation: 0` (or 360); face-down is `180` or `-180`. Animate `rotation` to flip.
- **Aspect ratio:** 0.7, so width = height × 0.7.
- **Sizing without `cardHeight`:** the Golf player hand passes no `cardHeight` (default 150) and relies on the outer `.frame(width: 91, height: 130)` plus aspect-fit. Scaled static hands pass `cardHeight: cardH`.
- **Theming:**
  - `backImageName == nil` means the local user's back (`CurrentTheme.shared.selectedName`) and local front theme.
  - Passing `backImageName` (opponent cards) derives the front theme from that back's `DeckTheme.fronts`.
  - Names are validated with `CurrentTheme.imageExists` so a peer on a newer version can't cause blank cards.
- **Accessibility:** `CardView` has none; parents add it.

### Shadows used
- Hovering card: `.shadow(color: .black.opacity(0.6), radius: hoveringShadowRadius)`, animates 20 → 0 on landing.
- Opponent overlay card: `.black.opacity(0.25)`, radius 10 → 0.
- Gin opponent cards: `.black.opacity(0.25)`, radius 20.
- Golf static opponent cards: `.black.opacity(0.25)`, radius 4.
- Win glow on the player hand:
  - Golf uses a double shadow: `.shadow(color: game.playerHasWon ? Color.winYellow : .clear, radius: winGlowRadius)`, repeated with `winYellow.opacity(0.5)`.
  - Gin: `.shadow(color: game.playerHasWon ? Color.winYellow : .black.opacity(0.25), radius: handShadowRadius, x: (handShadowRadius - 5) / 2)`, radius 5 → 15.
  - Both animate `.linear(duration: 0.67)` or `1.0` in `onAppear` if already won, and `0.33` in `onChange(of: playerHasWon)`.
- Opponent loss glow uses `Color.lossRed`.
- Gin discard drop target: `.shadow(color: isHovering ? .white : .black.opacity(0.2), radius: isHovering ? 15 : 5)` with `.scaleEffect(1.05)`.

### Fan math
- **Gin player hand (`GinPlayerHandView:49-60`):** `HStack(spacing: -66)`, `centerOffset = (count-1)/2`.
  ```swift
  let angle = Angle.degrees((Double(visualIndex) - centerOffset) * 4)
  let yOffset = abs((Double(visualIndex) - centerOffset) * 5)
  let xOffset = CGFloat(visualIndex - index) * (cardWidth + spacing) // live reorder preview
  ```
  - `.zIndex(Double(visualIndex))`.
  - A dragged card straightens via `calculateDragRotation` (fully straight at 250 pt of drag height).
  - A dragged card scales to 1.1.
- **Gin opponent hand:** angle is `(idx - center) * -4` (mirrored). `RotatedHandLayout` uses `baseY = -abs((i - center) * 5 * sizeScale)`, an upward arc rotated by `handRotation`.
- **Golf grid:** `VStack(spacing: 12) { HStack(spacing: 24) {...} }` with `index = row * 3 + col`.

---

## 4. Animation choreography

### Universal mechanics (no namespaces)
1. Capture global rects.
2. Set an initial offset without animation: `zone.midX - frame.midX`, `zone.midY - frame.midY`.
3. Animate on the next run loop: `DispatchQueue.main.async { withAnimation(.spring(response: 0.5, dampingFraction: 0.7).speed(motionSpeed)) {...} }`.
4. Commit to the manager after a sleep: `Task { @MainActor in try? await Task.sleep(nanoseconds: UInt64(550_000_000.0 / motionSpeed)); game.commit(); reset }`.

Every `withAnimation` gets `.speed(motionSpeed)`, and every sleep is divided by `motionSpeed`.

### Initial load and incoming turn (identical in Golf, Gin and Crazy 8s)
```swift
.onChange(of: game.turnNumber) { lastTurn, newTurn in
    Task { if game.phase == .animationPhase || game.isAnimatingOpponentTurn { await animateOpponentsTurn() } }
}
.task { //triggers the first time the view is presented
    if !game.hasPerformedInitialLoad {
        do { try await Task.sleep(nanoseconds: 500_000_000) } catch { } // 0.5s
    }
    await animateOpponentsTurn()
}
```

### Golf opponent turn
- **View trigger, `animateOpponentsTurn` (`:434-450`):**
  - If `indexReplaced != nil`: set `hideTopDiscard = !drewFromDeck`, then `game.opponentDepartingFromIndex = replaceIndex`.
  - Else, if `deck.last` exists: call `animateDeckToDiscard(card:)` (overlay card flips −180 → 0, deck → discard, 550 ms, then `game.opponentReplaceCard()`).
  - Then sleep 0.8 s and set `game.hasPerformedInitialLoad = true`.
- **Opponent hand, `onChange(of: game.opponentDepartingFromIndex)` (`:129-194`):** runs two cards at once.
  - The departing card goes slot → discard, rotation → 0, scale 1 → `1/sizeScale`.
  - The arriving card goes source → slot, flip −180 → 0 if drawn from deck, scale `1/sizeScale` → 1.
  - After 550 ms: `game.opponentReplaceCard(); game.opponentDepartingFromIndex = nil`, with a cleanup pass in the next `DispatchQueue.main.async`.
  - Rotated hands convert offsets with `toLocalOffset(_:)` (`:201-209`).
- **Manager, `opponentReplaceCard()` (`GolfGameManager.swift:225-287`):**
  - Mutates the hands, appends to the discard pile, sets `discardCrossfadeFromBack = cardBack(forSeat: animatingOpponentSeat)`, and plays `SoundManager.playCardSlap()` plus `HapticManager.playCardSlap()`.
  - Then flips the phase: 1v1 goes to `.drawPhase` (or `resolveGameEnd`). A spectator gets `isAnimatingOpponentTurn = false` after 1 s. A group player whose turn it is goes to `.drawPhase`.

### Gin opponent turn
- **View (`GinGameView:410-422`):** calls `game.opponentDrawFromDeck()` or `opponentDrawFromDiscard()`, which inserts the card at `indexDrawnTo`. It then sleeps 1.3 s and sets `hasPerformedInitialLoad = true`.
- **`GinOpponentHandView.onChange(of: cards)` (`:108-144`):**
  - Detects that the hand grew, sets `cardWaitingToAnimate = card` (opacity 0), and waits one `DispatchQueue.main.async` so the slot frames update.
  - `animateDraw` (700 ms; flip 180 → 180, scale `1/sizeScale` → 1, rotation to fan angle) calls its completion.
  - `animateDiscard` (500 ms; flip −180 → 0, rotation back to 0) then calls `game.opponentDiscardCard(card:)`.
  - The manager (`GinGameManager.swift:751-791`) sets the phase to `.drawPhase` or `.gameEndPhase`, or clears `isAnimatingOpponentTurn` after 1 s.

### Player's own actions (Golf)
- **Draw (`handleDeckTap`, `:208-226`):**
  ```swift
  hoveringCardOffset = CGSize(width: deckFrame.midX - overlayCenter.x, height: deckFrame.midY - overlayCenter.y + 75)
  hoveringFlipRotation = -180
  game.drawFromDeck()       // sets hoveringCard, phase = .placementPhase
  lastDrawSource = .deck
  SoundManager.instance.playCardDeal()
  withAnimation(.spring(response: 0.4, dampingFraction: 0.8).speed(motionSpeed)) { hoveringCardOffset = .zero; hoveringFlipRotation = 0 }
  ```
- **Hovering card (`:356-380`):** scale 1.1, ±2° wobble (`.easeInOut(duration: 1).repeatForever`), raised 75 pt, `.transition(.scale(scale: 0.8).combined(with: .opacity))`.
- **Place (`animatePlacement(at:)`, `:519-556`):**
  - Guarded by `isAnimatingPlacement`.
  - The hovering card springs (0.35/0.85) to the slot while the slot card springs to discard via `departingIndex`/`departingOffset` passed into `GolfPlayerHandView`.
  - After 350 ms: `game.replaceCard(at:)`. The manager plays the slap sound and haptic, then calls `endTurn()`, which sets `phase = .idlePhase` and calls `sendLegacyGameState()` or `sendV2GameState()`, which fire `onTurnCompleted`.
  - Discarding the drawn card instead uses `animateDiscard()`: 350 ms, then `game.discardDrawnCard()`.
- **Drag-draw:** `handleSourceDrag` and `handleSourceDragEnd` (`:558-607`) hit-test `discardFrame` and `playerSlotFrames`.

### Player's own actions (Gin)
- **Drag discard:** the drop on `discardFrame` calls `game.discardCard(card:)` immediately (`GinGameView:445-457`). The manager (`:258-297`) sets the phase and calls `sendGameStateSwitch()`.
- **Voice Control discard:** `voiceDiscard` animates for 450 ms, then calls `discardCard`.
- **Player draw-in:** the last-index card's `.onAppear` runs `animateDraw` from `lastDrawSource`'s zone (500 ms).

### End reveal
- **Golf opponent:** `.animation(.spring(response: 0.6, dampingFraction: 0.7).delay(Double(index) * 0.1).speed(motionSpeed), value: revealAll)`.
- **Gin opponent:** `rotation = game.phase == .gameEndPhase ? 360 : normalRotation`. The code comment explains that gating on the win flags would reveal the cards before the closing turn animates.

---

## 5. Group-chat variants

- **1v1 branch (both games):** `if game.is1v1 || game.seats.count <= 2` renders a single full-size hand with `cardBackName: game.is1v1 ? game.opponentCardBack : game.cardBack(forSeat: opponentSeat)`.
- **Seat order:** `opponentSeats` is `(mySeatIndex + i) % seats.count` for `i in 1..<seats.count`.
- **Live vs static hands:**
  ```swift
  let showAnimatedActive = (game.phase == .animationPhase || game.isAnimatingOpponentTurn ||
                            game.phase == .gameEndPhase && game.opponentHasWon)   // Gin also includes .drawPhase
  let isActive = showAnimatedActive && seatIndex == game.animatingOpponentSeat
  ```
  - The active seat gets the live `...OpponentHandView(cards: game.opponentHand, sizeScale: handScale, handRotation:)`.
  - The others get `staticOpponentHand(cards: game.allHands[seatIndex], ...)`.
  - `.zIndex(isActive ? 1 : 0)`.
- **Golf grid (`GolfOpponentsSectionView:80-124`):**
  - Rows of 2 with `Divider().frame(width: 2).overlay(Color.white.opacity(0.3))` between columns and a horizontal divider between rows.
  - `handScale` is 0.5 for ≤4 opponents, 0.35 for 5–6, 0.2 otherwise.
  - `.frame(width: screenWidth, height: frameHeight)`, using the formula at `:46-57`.
- **Gin arc (`GinOpponentsArcView:56-132`):**
  - `handScale = 1/sqrt(n)`, `frameHeight = 100/handScale + 20`.
  - Placement is an ellipse: `maxAngle` is 60 for 2 opponents and 90 for 3+; `rx = screenWidth/2 - scaledCardHeight/2 - 30`; `ry = 70/handScale`.
  - Returns `(x, y, rotation: thetaDegrees)`. Static hands take `.rotationEffect`; the live hand takes `handRotation:`.
- **Spectating:**
  - When it isn't the user's turn, the manager sets `phase = .idlePhase; isAnimatingOpponentTurn = hasVisualsToAnimate` (`GolfGameManager.swift:523-529`).
  - Views animate on `phase == .animationPhase || isAnimatingOpponentTurn`. The `WaitingOverlayView` (0.3 black) stays on top while the spectated turn plays underneath.
  - No view reads `isSpectating`.
- **Joining:**
  - The root swaps to `JoinGameView` while `needsToJoin || isSettlingAfterJoin`.
  - In game, `WaitingOverlayView(joinedCount: game.isJoiningPhase ? game.seats.filter { $0 != GolfManager.unclaimedSeat }.count : nil, totalCount: game.isJoiningPhase ? game.seats.count : nil, is1v1: game.is1v1)`.
  - `JoinGameView` shows a retry message when `game.joinWasOverwritten`.

---

## 6. Game end

```swift
else if game.phase == .gameEndPhase {
    WinScreenView(playerHasWon: game.playerHasWon,
                  winMessage: String(localized: "You: \(game.playerScore)\nBest: \(game.opponentScore)", comment: "Win screen message for Golf"))
        .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
}
```
- **Per-game messages:**
  - Gin: `String(localized: "Gin Rummy!", comment: "Win screen message for Gin Rummy")`.
  - Crazy 8s: `"Out!"`.
  - Catalog keys: `"You: %lld\nBest: %lld"` (`Localizable.xcstrings:29355`) and `"Gin Rummy!"` (`:13707`).
- **WinScreenView supplies itself:**
  - Trophy with a gold or red gradient.
  - The subtitle `"You won!"` / `"Your opponent won!"`.
  - An `.ultraThinMaterial` card, tap-to-dismiss via the `dismissed` state, and a spring-in.
  - `requestReview()` if the player won and `WinTracker.shared.totalWins >= 2`.
- **Manager-side work:** the end sound (`SoundManager.instance.playGameEnd(didWin:)`) and win recording are done by the manager, not the view. `CribbageManager.resolveGameEnd` already does both.

---

## 7. Rules, sort, knock, haptics and sound

- **Rules button (`Gin:248-289`; Golf `:316-350` has no text label):**
  ```swift
  Button(action: {
      let impact = UIImpactFeedbackGenerator(style: .light)
      impact.impactOccurred()
      withAnimation(.easeInOut(duration: 0.2).speed(motionSpeed)) { showRules = true }
  }) { HStack { Image(systemName: "text.book.closed").font(.system(size: iconSize))
                  .frame(width: iconSize, height: iconSize, alignment: .center)
               if showButtonShapes { Text("Rules").font(.headline).fontWeight(.semibold).lineLimit(1).minimumScaleFactor(0.8) } }
      .foregroundStyle(.white.opacity(showButtonShapes ? 1.0 : 0.5))
      .padding(showButtonShapes ? EdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10) : EdgeInsets())
      .background(Group { if showButtonShapes { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.ultraThinMaterial) } })
  }.buttonStyle(.plain)
  ```
- **Presenting RulesView:**
  - `.accessibilityHidden(showRules)` sits between the phase overlay and the rules overlay.
  - `RulesView(gameType: .golf, isExpanded: true, onDismiss: { showRules = false }).frame(maxWidth: UIScreen.main.bounds.width).transition(.opacity.animation(.easeInOut(duration: 0.2).speed(motionSpeed)))`.
  - Pages are `[(symbol: SymbolType, title: LocalizedStringKey, description: LocalizedStringKey)]` built with `.system("figure.golf")` or `.custom("colored.rectangle.grid.3x2")`.
- **Sort button (`Gin:291-333`):**
  - `withAnimation(.spring(response: 0.5, dampingFraction: 1)) { cardSortState = (cardSortState + 1) % 3; game.sortPlayerHand(sortState: cardSortState) }`.
  - Icons `"arrow.left.arrow.right"` / `"arrow.up.right"` / `"arrow.right"` with `.contentTransition(.symbolEffect(.replace))`; button-shape labels `"Sort"` / `"Suit/Rank"` / `"Rank"`.
  - The manager keeps an `originalPlayerHandOrder` snapshot and calls `HapticManager.instance.playCardReorder()`.
- **Knock button (`:335-386`):**
  - Wrapped in `@ViewBuilder if game.canPlayerKnock`, with `.transition(.scale.combined(with: .opacity))`.
  - Custom symbol assets `"hand.knocking"` / `"hand.knocking.primed"`.
  - When armed, the background gets a `Color.green.opacity(0.35)` overlay.
- **Haptic and sound call sites:**
  - Views:
    - `HapticManager.instance.playErrorFeedback()` on any tap in the wrong phase.
    - `SoundManager.instance.playCardDeal()` on the player's draw.
    - `HapticManager.instance.playCardReorder()` when `predictedDropIndex` changes (`GinPlayerHandView:182`).
    - An inline `UIImpactFeedbackGenerator(style: .light)` for utility buttons.
  - Managers: the `SoundManager.instance.playCardSlap(); HapticManager.instance.playCardSlap()` pair on every discard, replace or opponent discard, plus `playGameEnd(didWin:)`.

---

## 8. Accessibility idioms

- **Pile or deck as one button (`Golf:195-205`):**
  ```swift
  .accessibilityElement(children: .ignore)
  .accessibilityLabel(Text("Deck", comment: "Voice Control label for drawing a card from the deck"))
  .accessibilityHint(Text("Draws a card.", comment: "Context for VoiceOver users"))
  .accessibilityInputLabels([Text("Deck", comment: "Voice Control input label"), Text("the deck", ...), Text("Draw from the deck", ...), Text("Draw from deck", ...)])
  .accessibilityAddTraits([.isImage, .isButton])
  .accessibilityAction { handleDeckTap() }
  ```
- **Card in hand (`GinPlayerHandView:88-94`):** `.contentShape(Rectangle()).accessibilityElement(children: .ignore).accessibilityLabel(Text(accessibilityLabel(for: card))).accessibilityInputLabels(accessibilityInputLabels(for: card)).accessibilityAddTraits(.isButton).accessibilityAction { voiceDiscard(...) }`.
- **Card name builder (`:222-243`):**
  ```swift
  String(format: String(localized: "%@ of %@", comment: "Voice Control card name, e.g. Queen of Hearts"), card.rank.localizedName, card.suit.localizedName)
  // input labels: Text(verbatim: base), Text("the \(base)", comment: ...), Text(verbatim: "\(rank) \(suit)")
  ```
  Golf adds position labels: `"Row \(row) column \(col)"`, plus ordinal forms from `ordinal(_:)` (`GolfPlayerHandView:199-237`).
- **Hint:** `.accessibilityHint(Text("Cycles between the original order, sorted by suit and rank, and sorted by rank.", comment: "VoiceOver hint for the sort button"))`. The knock hint is dynamic, based on `isKnockArmed`.
- **Sort priority is not used.** `accessibilitySortPriority` is commented out at `GinPlayerHandView:90` with the note "does not affect numbers at present".
- **Grouping is not used either:** there is no `.accessibilityElement(children: .contain/.combine)`. Opponent hands carry no accessibility modifiers, and Golf's opponent section is `.allowsHitTesting(false)`.
- **Hiding:** `.accessibilityHidden(showRules)` on the game; `FeltBackgroundView` is `.accessibilityHidden(true)`.
- **Other adaptations:**
  - `accessibilityShowButtonShapes` switches buttons to material backgrounds with text labels.
  - Reduce Motion goes through `motionSpeed`.
  - `@ScaledMetric` sizes the buttons.
- **String comments:** every `Text` or `String(localized:)` has a `comment:`, which the strings catalog (22 languages) relies on.

---

## 9. Checklist for building CribbageGameView

### Reuse as-is
- `CardView` (flip with `rotation`, and `backImageName:` for opponent cards), `CrossfadingBackImage` for the deck stack.
- `CrossfadingDiscardCard` only if you add a pile with a `@Published var ...CrossfadeFromBack: String?` trigger, for example for the starter or the pegging pile.
- `FeltBackgroundView(inGame: true)`, `WaitingOverlayView(joinedCount:totalCount:is1v1:)`, `WinScreenView(playerHasWon:winMessage:)`.
- `JoinGameView` and `JoinGameButton`; these need `CribbageManager: GroupChatCapable`.
- `HapticManager.instance`, `SoundManager.instance`, `FlipOpacity`.
- `RotatedHandLayout`, which lives in `Crazy8sOpponentHandView.swift`. Consider moving it to `ViewComponents` only if the user agrees.
- `Color.winYellow` and `Color.lossRed`.

### Copy the patterns verbatim
- The root-view shape, including `.environmentObject(game).id(game.sessionID)`.
- The env and `motionSpeed` header, and the `CurrentTheme.shared` observation.
- The overlay order: `.background(Felt)`, then the phase overlay (idle or gameEnd), then `.accessibilityHidden(showRules)`, then the rules overlay.
- `.task` with the `hasPerformedInitialLoad` 0.5 s delay, plus `.onChange(of: game.turnNumber)`.
- The five-card deck stack with `calculateProperDeckZone`, and the GeometryReader global-frame capture.
- The rules button and the button-shapes styling.
- The win-glow `onAppear`/`onChange` pair, and the staggered opponent reveal.
- The accessibility label builders and the deck/pile a11y block.
- The "view animates first, then calls the manager commit, which flips the phase" contract.

### Must be new
1. **`GameType.cribbage`** and a `presentGameView()` branch (`UIHostingController<CribbageRootView>` dedupe guard).
2. **RulesView:** `title` and `pages` cases for Cribbage.
3. **xcstrings keys** in all 22 languages: win message, crib button labels and hints, count labels.
4. **`CribbageRootView`.**
5. **`CribbageGameView`.** Layout:
   - Opponent hand on top.
   - Deck plus starter card in the middle (cut flip with rotation −180 → 0).
   - Crib stack (face-down, owner's back via `isDealer`).
   - Scoreboard or peg track for `playerScore`/`opponentScore` to 121.
   - Utility row: rules, sort, and a "send to crib" button gated on `game.canConfirmCribDiscard` that calls `game.confirmCribDiscard()`, styled like the knock button.
   - Win message such as `"You: \(playerScore)\nOpponent: \(opponentScore)"` with a new comment.
6. **`CribbagePlayerHandView`.** A Gin-style fan, fixed 150 pt since the hand is only 6 or 4 cards.
   - Tap to select, calling `game.toggleCribSelection(card)` and raising cards in `game.selectedForCrib` with an offset or glow.
   - Use Golf's `onCardTapped` callback pattern plus `.accessibilityAction`.
   - Needs a pegging-play tap path for `.playPhase`.
7. **`CribbageOpponentHandView`.** Animates two cards to the crib zone, mirroring Gin's `animateDiscard` with the discard zone swapped for a crib zone, and later a pegging card to the play area.
8. **Pegging play area** for `.playPhase`: played-card row plus running count to 31.
9. **Group-chat opponent view** (grid or arc), only if Cribbage becomes group-capable.

### Manager gaps the copied view code will expect
Currently `CribbageManager` (`Games/Cribbage/Logic/CribbageGameManager.swift`) is 1v1 only.

- **Missing:** `opponentDeckCardBack`, `cardBack(forSeat:)`, `isAnimatingOpponentTurn`, `seats`, `mySeatIndex`, `animatingOpponentSeat`, `allHands`, `isJoiningPhase`, `isSettlingAfterJoin`, `needsToJoin`, `joinWasOverwritten`, `static unclaimedSeat`, `onJoinCompleted`, `joinGame(shouldBroadcast:)`.
- **No animation trigger state yet:** there is nothing like `indexReplaced` / `opponentDepartingFromIndex`. `confirmCribDiscard()` runs `opponentDiscardToCrib()` and `cutStarter()` synchronously, then sets `.playPhase`, so there is nothing to animate. To match Golf and Gin, the manager should load the pre-animation state plus indices in `.animationPhase`, and expose an `opponent...()` commit method that the view calls after its sleep. That method should flip the phase and play `SoundManager.playCardSlap()` plus `HapticManager.playCardSlap()`.