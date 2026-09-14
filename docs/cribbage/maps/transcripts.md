# Cribbage transcript map: bubble views and MessagesViewController routing

All paths below are relative to `/Users/sawyerchristensen/Documents/DeckedOut/DeckedOut MessagesExtension/`. MVC means `MessagesViewController.swift`.

## 0. What already exists for Cribbage (affects the transcript work)

- **Manager.** `Games/Cribbage/Logic/CribbageGameManager.swift` is untracked. It contains:
  - **V1 state:** `struct CribbageGameState: Codable, BasicGameState` (l.14-31) with fields `senderHand`, `receiverHand`, `crib`, `starter: Card?`, `dealerIsSender`, `senderDiscardedToCrib`, `receiverDiscardedToCrib`, `senderScore`, `receiverScore`, `senderCardBack: String?`.
  - **Engine:** `class CribbageManager: ObservableObject, GameEngine` (l.34). It is **not** `GroupChatCapable`, and there is no V2 state. `createNewGameState` does `guard seats.count == 2` (l.81).
  - **Other details:**
    - `static let winningScore = 121`.
    - `discardPile` is always `[]`.
    - The invite state has `turnNumber: 0`.
    - `resolveGameEnd` already calls `WinTracker.shared.recordWinOnce(for: "Cribbage", ...)`.
- **It won't compile yet.** l.219 calls `onTurnCompleted?(data, .cribbage)`, but `enum GameType` (MVC l.732-737) has no `cribbage` case.
- **No transcript views, chant entry, xcstrings keys (0 keys contain "ribbage") or template imageset exist yet.**

---

## 1. Transcript views, one by one

### Scaffold shared by every transcript view

**Height reporting.** MVC keeps `private var transcriptHeight: CGFloat = 200` (l.16). `contentSizeThatFits` (l.103-105) returns `CGSize(width: size.width, height: transcriptHeight)`. Every root `VStack` measures itself and reports back:
```swift
.background( //for measuring & reporting the view height
    GeometryReader { geometry in
        Color.clear
            .onAppear { onHeightChange?(geometry.size.height) }
            .onChange(of: geometry.size.height) { _, newHeight in onHeightChange?(newHeight) }
    }
)
.background(FeltBackgroundView())
```

**Routing.** MVC wires each view as `onHeightChange: { [weak self] height in self?.transcriptHeight = height }` plus `.onTapGesture { self.requestPresentationStyle(.expanded) }`. The call chain is:
1. `willBecomeActive` computes `isFromMe = !conversation.remoteParticipantIdentifiers.contains(message.senderParticipantIdentifier)` (l.91).
2. When `presentationStyle == .transcript`, it calls `presentTranscriptView` (l.93-94, l.161-165).
3. `presentTranscriptView` wraps `decideTranscriptView` (l.167-343) in a `UIHostingController`.

**Layout.** A 150pt top slot (hand, invite fan or game-over icon) sits above `CaptionTextView`.

**Accessibility tail, identical everywhere:**
```swift
.accessibilityElement(children: .ignore)
.accessibilityAddTraits(.isButton)
.accessibilityLabel(Text("Golf", comment: "VoiceOver accessibility label for the Golf game transcript bubble"))
.accessibilityInputLabels([ Text("Golf", comment: "..."), Text("Card Game", comment: "..."), ..., Text("Open card game", comment: "...") ])
```

**`CaptionTextView`** (`Views/Transcript/CaptionTextView.swift`):
- **Signature:** `let isWaiting: Bool`, `let altText: String`, `var altTextIsLocalized: Bool = false`, `var isFinalOverride: Bool? = nil`.
- **Final detection:** `isFinal = isFinalOverride ?? altText.contains("won")`, which only works on the raw English key.
- **Waiting text:** when `isWaiting && !isFinal`, it shows an animated "Waiting for opponent…" (0.6s dot timer), using `ViewThatFits` to switch between the single-line and multi-line versions.
- **Otherwise:** `Text(LocalizedStringKey(altText))`, or `Text(verbatim:)` when `altTextIsLocalized` is set.
- **Extraction gotcha:** because `altText` is a `String` variable, the string catalog does **not** extract it automatically. Captions that only appear in transcripts must be added by hand. Example: `"Last turn in Golf!"` has `extractionState: manual`.
- **Crazy 8s variant:** passes `String(localized: "Let's Play \(name)!")` with `altTextIsLocalized: true, isFinalOverride: opponentWon || playerWon`.

**`GameOverTranscriptView(playerWon: Bool)`** (`Views/Transcript/GameOverTranscriptView.swift`):
- **Win:** `trophy.fill` (size 80) with a yellow gradient and a `Color.winYellow` glow rotating under `TimelineView(.animation)`.
- **Loss:** `xmark` (size 90) with a red gradient and a `Color.lossRed` shadow.
- **Frame:** both use `.padding(.top, 10).frame(height: 150)`.
- The colors are colorsets in `Assets.xcassets/customColors/`.

### Golf

| View | Init | Renders | Caption | Card backs / isFromMe / game over |
|---|---|---|---|---|
| `GolfTranscriptInvite` (`Games/Golf/TranscriptViews/GolfTranscriptInvite.swift`) | `var gameState: GolfV2GameState? = nil`, `var inviterCardBackOverride: String? = nil`, `var onHeightChange` (l.11-13) | `GolfTranscriptInviteHand(cardBackName:)` `.offset(y: 40).frame(height: 150)`; the "Joined" overlay is covered in §3 | `CaptionTextView(isWaiting: false, altText: "Let's Play Golf!")` (l.43) | `inviterCardBack` (l.21-26): uses the override first; otherwise `seatCardBacks[joinedPlayerCount - 1]` if in bounds, else `nil` (falls back to the viewer's own back) |
| `GolfTranscriptInviteHand` | `var cardBackName: String? = nil` | Fanned `LetterCardView`s cycling `DeckInviteChant.words(for: .golf)`; see §2 | none | Passes `cardBackName` to every letter card |
| `GolfTranscriptLegacy` | `let gameState: GolfGameState`, `let isFromMe: Bool`, `var onHeightChange` (l.11-13) | If `gameOver`: `GameOverTranscriptView(playerWon:)`. Otherwise `GolfTranscriptPlayerHand(cards:faceUpIndices:)` `.offset(y: 6).frame(height: 150)` | l.66: `CaptionTextView(isWaiting: isFromMe, altText: gameOver ? winMessage : (senderAllFaceUp ? "Last turn in Golf!" : "Your turn in Golf!"))` | `playersHand = isFromMe ? senderHand : receiverHand` (l.15). Captions are written in the **sender's voice**: `isFromMe == playerWon ? "I won in Golf!" : "You won in Golf!"` (l.50). `.onAppear` records the win (l.69-74). No theme override, so the viewer's own back is used |
| `GolfTranscriptPlayerHand` | `let cards: [Card]`, `let faceUpIndices: Set<Int>` | 3x2 grid of `CardView(frontImage:backLetter:rotation:)` at 77x110; `rotation` is `0` if face up, else `180`; `backLetter` is `nil`; the timer is commented out | — | — |
| `GolfTranscriptV2` | `let gameState: GolfV2GameState`, `let localParticipantID: UUID`, `var onHeightChange` (l.11-13) | `gameOver` → `GameOverTranscriptView`; `else if playersHand != []` → hand; `else` → `Color.clear.frame(height: 150)` ("should never trigger") | l.79: `CaptionTextView(isWaiting: !isMyTurn, altText: gameOver ? winMessage : (isLastRound ? "Last turn in Golf!" : "Your turn in Golf!"))` | `winMessage = playerWon ? "I won…" : "You won…"`. This is the **viewer's** voice, because V2 has no `isFromMe`. Win recording in `.onAppear` as in Legacy. Uses `lastMover = (currentSeatIndex - 1 + seats.count) % seats.count` (l.28) |

The win-recording idiom used in both Golf views:
```swift
.onAppear {
    if playerWon {
        WinTracker.shared.recordWinOnce(for: "Golf", sessionID: gameState.sessionID)
        GameCenterManager.shared.reportWin(firstWin: .firstWinGolf)
    }
}
```

### Gin

| View | Differences from Golf |
|---|---|
| `GinTranscriptInvite` | Same structure. Uses `GinRummyV2GameState?` and `GinRummyManager.unclaimedSeat`, `altText: "Let's Play Gin!"` (l.43), and adds "Gin Rummy …" input labels |
| `GinTranscriptInviteHand` | Identical to Golf except `.gin` |
| `GinTranscriptLegacy` (init l.11-13, same shape as Golf) | **No `GameOverTranscriptView`**. It always renders `Color.clear.frame(height: 150).overlay { GinTranscriptPlayerHand(...) .offset(y: opponentWon ? -30 : 50) }`. The overlay stops the fan's width from widening the VStack. When the opponent won it shows the opponent's hand with their back: `opponentCardBack: isFromMe ? gameState.receiverCardBack : gameState.senderCardBack` (l.55). `winCaption` switches on `roundWinType`: `.knock` → "I won by knock in Gin!", `.undercut` → "You won by undercut in Gin!", default → "I won in Gin!" (l.36-45). Caption at l.59: `isWaiting: isFromMe`. No transcript win recording; the manager does it |
| `GinTranscriptPlayerHand` | Takes `cards`, `playerWon`, `opponentWon`, and `var opponentCardBack: String? = nil`. Renders `CardView(frontImage:, backLetter:, backImageName: opponentWon ? opponentCardBack : nil, rotation:)`. Spacing and centering are hard-coded for 7 or 10 cards. Card backs spell G/I/N/"!" (Chinese: 金拉米, picked via `Locale.current.language.languageCode == "zh"`). Shadow is `lossRed`/`winYellow`. A 5s timer flips the cards, then expands the fan (`handleAnimationTriggers`, l.157-173) |
| `GinTranscriptV2` | `winningOpponentSeatIndex` / `winningOpponentCardBack` come from `gameState.seatCardBacks[idx]` (l.29-39). Caption at l.52: `CaptionTextView(isWaiting: !isMyTurn, altText: opponentWon \|\| playerWon ? "I won in Gin!" : "Your turn in Gin!")` |

### Crazy 8s (V2 and Invite, reference only)

- **Invite** adds `var legacyVariant: Crazy8sVariant? = nil`. The name resolves as `gameState?.variant ?? legacyVariant ?? .forCurrentRegion()`, and the caption is pre-localized.
- **Accessibility label:** `Text(verbatim: variant.displayName)`.
- **Invite hand:** timer 3.0s and sleep 2.8s (Golf/Gin use 2.5s and 1.5s). Words come from `variant.titleWords` (`Crazy8sManager.swift` l.150-164), which returns `DeckInviteChant.words(for: .crazy8s)` for the plain variant.
- **V2** uses `GameOverTranscriptView` when anyone wins; otherwise the overlay-hand idiom.

---

## 2. Invite flow

### When the invite shows (MVC `decideTranscriptView`)

- **V2 payload:** if it decodes and `v2State.seats.contains(XManager.unclaimedSeat)`, show `XTranscriptInvite(gameState: v2State, onHeightChange:)`.
- **Legacy payload:** if `decodedState.turnNumber == 0`, show `XTranscriptInvite(inviterCardBackOverride: decodedState.senderCardBack, onHeightChange:)`.

### Invite hand (Golf, l.42-97)

```swift
HStack(spacing: spacing) {           // spacing = -25 - max(0, charCount-4)*5
  ForEach(0..<charCount, id: \.self) { index in   // charCount = words.map(\.count).max()
    let frontChar = getChar(from: words[currentWordIndex], at: index)        // pads tail with " "
    let backChar  = getChar(from: words[(currentWordIndex + 1) % words.count], at: index)
    let center = Double(charCount - 1) / 2.0
    LetterCardView(frontChar: frontChar, backChar: backChar, isFlipped: isFlipped, cardBackName: cardBackName)
      .frame(width: 84, height: 120).zIndex(Double(index))
      .rotationEffect(.degrees((Double(index) - center) * 5))
      .offset(y: abs((Double(index) - center) * 8))
      .animation(.spring(response: 0.6, dampingFraction: 0.88).delay(Double(index) * 0.2), value: isFlipped)
```

`cycleWords()` sets `isFlipped = true`, sleeps 1.5s, then does the reset inside a `withTransaction` with `disablesAnimations = true`: `currentWordIndex += 1` and `isFlipped = false`.

### `LetterCardView` (`Views/ViewComponents/LetterCardView.swift`)

- **Card:** `LetterCardView(frontChar:backChar:isFlipped:cardBackName:)` is a ZStack of two `LetterCardImage(character:overrideCardBackName:)` using `FlipOpacity` (l.179-199).
- **Base image:** `effectiveName = CurrentTheme.existingBackName(overrideCardBackName ?? cardBackSelection.selectedName)`. The base image is `effectiveName + "Base"` if that asset exists and `character != " "`.
- **Letter color:** `DeckTheme.theme(forLogoCard:)?.textColor`.
- **Fonts:** per-back fonts come from the `cardBackStyles` dictionary (l.59-84), e.g. `cardBackRed/Blue/Purple` use Holtzschue at 33. `zh-Hans` / `zh-Hant` get forced fonts (l.88-102).
- **"!" special case:** on Holtzschue backs, `"!"` renders the artwork `Image("!Card")`.

### `DeckInviteChant` (`Views/ViewComponents/DeckInviteChant.swift`)

**API** (l.43-59):
```swift
enum DeckInviteChantGame { case golf, gin, crazy8s }
enum DeckInviteChant {
    static func words(for game: DeckInviteChantGame) -> [String] {
        let form = forms[localeKey] ?? english
        switch game {
        case .golf:    return form.lead + form.golf
        case .gin:     return form.lead + form.gin
        case .crazy8s: return form.lead + form.crazy8s
        }
    }
```

- **`localeKey`** (l.67-77) is the bare language code from `Locale.Language(identifier: Locale.preferredLanguages.first)`. Chinese is the exception: it becomes `"zh-\(script ?? "Hans")"` via `maximalIdentifier`. So `de-CH` maps to `de`, and `pt-BR` / `pt-PT` map to `pt`.

**Table structure** (l.79-126):
```swift
private struct ChantForm {
    let lead: [String]              // the "let's play" pages
    var golf    = [" GOLF"]         // 5-wide leads centre the 4-letter name; 4,4 leads override with ["GOLF"]
    var gin     = [" GIN!"]
    var crazy8s = ["CRAZY", "EIGHT"]
}
private static let english = ChantForm(lead: ["LETS", "PLAY"], golf: ["GOLF"], gin: ["GIN!"])
private static let forms: [String: ChantForm] = [
    "en": english,
    "de": ChantForm(lead: ["SPIEL", " MIT "]),
    "da": ChantForm(lead: ["SPIL",  " MED"], golf: ["GOLF"], gin: ["GIN!"], crazy8s: ["OLSEN"]),
    ...
    "ja": ChantForm(lead: ["みんなで", "あそぼう"], golf: ["ゴルフ"], gin: ["ジンラミー"], crazy8s: ["クレイジー", " エイト"]),
```

- **Latin locales (5-wide leads):** de, nl, nb, sv, fi, pt, fr, it, pl; es is 4,5.
- **4,4 leads:** en, da, tr.
- **Non-Latin locales:** ru, ja, ko, zh-Hant, zh-Hans. They supply every name explicitly.
- **hi and vi are absent** and fall back to English.

**Constraints from the header (l.10-38):**
1. **One glyph per card, and the fan is as wide as the longest page.** Short pages trail off into blank cards. Every page of a game's chant must be within one character of every other page. A lead word shorter than the fan is padded with spaces on both sides to centre it (`" MED "`). A 4-letter name in a 5-wide fan gets a leading space (`" GOLF"`).
2. **The deck fonts are ASCII-only.** Holtzschue (the default `cardBackRed`) and Kingthings Widow cover only A-Z, a-z and 0-9. Latin chants therefore carry no diacritics. `"!"` is safe on every deck; `"?"` and `"'"` are not.
3. **Each card is one `Character` of `Array(word)`,** so scripts that need separate combining marks are excluded (that is why hi and vi fall back to English).

### What to add for Cribbage

1. **Enum:** `case cribbage` in `DeckInviteChantGame` (l.44).
2. **Switch:** `case .cribbage: return form.lead + form.cribbage` in `words(for:)` (l.54-58).
3. **`ChantForm` field:** `var cribbage = [...]`, declared **after** `crazy8s`. Swift's memberwise init takes arguments in declaration order, so the existing `ChantForm(lead:…, crazy8s:)` calls keep compiling.
   - "CRIBBAGE" is 8 characters, which breaks constraint 1.
   - **Suggested default:** `["CRIB!"]` (5, matching the 5-wide leads).
   - **4,4 leads:** override `en`, `da`, `tr` (l.86, 101, 111) with `cribbage: ["CRIB"]`.
   - **Alternative:** a two-page split, `[" CRIB", " BAGE"]` / `["CRIB", "BAGE"]`.
4. **Non-Latin overrides are mandatory,** otherwise they inherit the Latin default. These suggestions need native verification:
   - **ru:** `["КРИБ", "БЕДЖ"]` (4,4 against a 5,5 lead).
   - **ja:** `["クリベッジ"]` (5 against a 4,4 lead).
   - **ko:** `["크리", "비지"]` (lead is 2/3).
   - **zh-Hant / zh-Hans:** a 3-4 character name against the 3-character lead.
5. **Header comment** (l.6-7): add `CribbageTranscriptInviteHand` to the list of hands.

---

## 3. V2 (group) transcript

- **No seat list is drawn anywhere.** Group state shows up in two places only:
  - **"Joined" overlay (Invite only):** shown while `gameState != nil && joinedPlayerCount < totalPlayerCount`, with `joinedPlayerCount = gameState?.seats.filter { $0 != XManager.unclaimedSeat }.count ?? 0`:
    ```swift
    .overlay(alignment: .top) {
        if isWaitingForPlayers {
            Text("Joined: \(joinedPlayerCount) / \(totalPlayerCount)")
                .font(.system(.headline, design: .serif, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.top)
        }
    }
    ```
    The xcstrings key `"Joined: %lld / %lld"` already exists with all 22 localizations (positional `%1$lld / %2$lld`) and no comment.
  - **Whose turn:** only through the caption. `mySeatIndex = gameState.seats.firstIndex(of: localParticipantID)`, `isMyTurn = gameState.currentSeatIndex == idx`, and `CaptionTextView(isWaiting: !isMyTurn, …)` shows "Waiting for opponent…" whenever it is not the viewer's turn.
- **Hand shown:** only the local seat's hand, `gameState.hands[idx]`, guarded by `idx < gameState.hands.count`.
- **Routing:** once no seat is unclaimed, MVC routes to `XTranscriptV2(gameState:localParticipantID:onHeightChange:)`, passing `conversation.localParticipantIdentifier`.

---

## 4. Template captions, summaryText and images (MVC)

The live layout is always `MSMessageLiveLayout(alternateLayout: templateLayout)`.

| Function | Image | Caption | summaryText |
|---|---|---|---|
| `createGame` (l.424-486) | Default `"CardGamesDefault"` (l.430), then per game: `"GinDefault"` (436), `"Crazy8sDefault"` (443), `"GolfDefault"` (447) | `NSLocalizedString("Let's Play Golf!", comment: "Golf invite caption/summary")` (448). The comment at l.437 explains that `NSLocalizedString` is used because this code is outside SwiftUI | `= templateLayout.caption` (l.454) |
| `sendGameMove`, game over (l.511-542) | `"CardGameWon"` (l.512; the file is `CardGamesWon.png`) | Gin switches on `ginManager.currentRoundWinType` (515-529). Golf (532-537): `activeGameEngine?.playerHasWon == true ? "I won in Golf!" : "You won in Golf!"`. `.unknown` → "I won!" | `= caption` (l.542) |
| `sendGameMove`, normal move (l.544-566) | `"CardGamesDefault"`, then `"GinDefault"` (549), `"Crazy8sDefault"` (552), `"GolfDefault"` (555) | `"Your turn in Gin!"` (550), `"Your turn in Golf!"` (556) | l.561-565: `String(localized: "Discarded \(rank.localizedName) of \(suit.localizedName)")` if `discardPile.last` exists, else the caption. **Cribbage's `discardPile` is always empty, so it falls back to the caption** |
| `sendJoinMessage` (l.593-633) | `"GinDefault"` (606), `"Crazy8sDefault"` (609), `"GolfDefault"` (612); `default:` → `"CardGamesDefault"` | `"Joined Gin!"` (607), `"Joined Golf!"` (613); `default:` → `"Joined the game!"` (616) | `= caption` (l.618) |

**Template image assets** live in `Assets.xcassets/transcript/<Name>.imageset`:
- `GinDefault` is `"localizable": true` with `GinGameInviteChinese.png` for `"locale": "zh"`.
- `Crazy8sDefault` has `Crazy8sDefaultChineseS.png` for `zh-Hans`.
- `GolfDefault`, `CardGameWon` and `CardGamesDefault` are single universal PNGs.

**Unknown game types.** Older clients map `GameType(rawValue:) ?? .unknown` (l.673) and show "New game! \nUpdate your app to play!" (l.335-341). That makes the rawValue `"cribbage"` a permanent wire format.

---

## 5. Cribbage checklist

### New files in `Games/Cribbage/TranscriptViews/`

1. **`CribbageTranscriptInvite.swift`**
   - **Copy:** `GolfTranscriptInvite.swift` verbatim.
   - **Changes:**
     - `var gameState: CribbageV2GameState? = nil`. Omit it until a V2 state exists, but keep `inviterCardBackOverride` and `onHeightChange`.
     - Use `CribbageManager.unclaimedSeat`, which requires `GroupChatCapable`.
     - Hand: `CribbageTranscriptInviteHand(cardBackName:)`.
     - Caption: `altText: "Let's Play Cribbage!"`, the same key as in `createGame`, so it gets extracted.
     - Accessibility: "Cribbage", "Cribbage game", "Cribbage Invite", "Cribbage Game Invite", "Cribbage card game", plus the shared "Card Game" and "Open card game".
2. **`CribbageTranscriptInviteHand.swift`**
   - **Copy:** `GolfTranscriptInviteHand.swift`.
   - **Change:** only `DeckInviteChant.words(for: .cribbage)`. Keep the 2.5s timer and 1.5s sleep.
3. **`CribbageTranscriptLegacy.swift`**
   - **Copy:** `GolfTranscriptLegacy.swift` for the structure (`GameOverTranscriptView`, `.onAppear` win recording).
   - **Fields:** `let gameState: CribbageGameState`, `let isFromMe: Bool`.
   - **Derived values:**
     - `playersHand = isFromMe ? senderHand : receiverHand`.
     - `gameOver = senderScore >= CribbageManager.winningScore || receiverScore >= …`.
     - `playerWon` uses the viewer's score, `isFromMe ? senderScore : receiverScore`.
   - **Win caption in the sender's voice:** `gameState.senderScore >= CribbageManager.winningScore ? "I won in Cribbage!" : "You won in Cribbage!"`. This mirrors the MVC template caption, which follows `playerHasWon` (Golf pattern, not Crazy 8s' "I won" only).
   - **Normal caption:** `CaptionTextView(isWaiting: isFromMe, altText: gameOver ? winCaption : "Your turn in Cribbage!")`.
   - **Hand slot:** use Gin/Crazy 8s' `Color.clear.frame(height: 150).overlay { hand }`, because a 6- or 4-card fan is wide.
   - **Win recording:** `recordWinOnce(for: "Cribbage", …)` is keyed per session, so the manager (l.190) and the transcript can both call it safely.
   - **Game Center:** there is no `.firstWinCribbage` case (`Utility/GameCenterManager.swift` l.30-32), and Game Center doesn't work in the extension. Skip `reportWin` or decide deliberately.
4. **`CribbageTranscriptPlayerHand.swift`**
   - **Copy:** `Crazy8sTranscriptPlayerHand.swift`. It handles any card count (`centerOffset = Double(cards.count - 1) / 2`, dynamic spacing); Gin hard-codes 7/10 cards and Golf is a 3x2 grid.
   - **Add** Gin's `var opponentCardBack: String? = nil` and `backImageName: opponentWon ? opponentCardBack : nil` if the loser's view shows the opponent's hand.
   - **`backLetter` letters** must follow the ASCII / one-glyph rules, e.g. C/R/I/B.
5. **`CribbageTranscriptV2.swift`** (blocked on `CribbageV2GameState` and `GroupChatCapable`)
   - **Copy:** `GolfTranscriptV2.swift` (game-over icon, `Color.clear` fallback, `.onAppear` win recording).
   - **Fields:** `let gameState: CribbageV2GameState`, `let localParticipantID: UUID`, `var onHeightChange`.
   - **Per-seat card back:** Gin V2's `seatCardBacks` idiom (l.36-39).

### MessagesViewController edits

Exhaustive switches produce compile errors when a case is missing; the others fail silently.

| Line(s) | Where | Add | Compiler catches? |
|---|---|---|---|
| 732-737 | `enum GameType` | `case cribbage`, needed for `CribbageGameManager.swift` l.219 to compile | — |
| 169 / insert before 335 | `decideTranscriptView` switch (takes `GameType?`) | `case .cribbage:` copying the `.golf` block (l.282-334): try V2 first, then `CribbageGameState` with `turnNumber == 0` → `CribbageTranscriptInvite(inviterCardBackOverride: decodedState.senderCardBack, …)`, else `CribbageTranscriptLegacy(gameState:isFromMe:onHeightChange:)`, else `Text("Error loading match data.")`. Until V2 exists, the block is the legacy branch only | yes |
| 371-385 | `presentGameView` if-chain | `else if let cribbageManager = engine as? CribbageManager { if self.children.first is UIHostingController<CribbageRootView> { return }; gameViewController = UIHostingController(rootView: CribbageRootView(game: cribbageManager)) }` | **no** |
| 432-451 | `createGame` switch | `case .cribbage: self.activeGameEngine = CribbageManager.shared; templateLayout.image = UIImage(named: "CribbageDefault"); templateLayout.caption = NSLocalizedString("Let's Play Cribbage!", comment: "Cribbage invite caption/summary")`. In group chats `createNewGameState` returns `nil`, so l.461-464 prints an error and returns | yes |
| 514-540 | `sendGameMove` win switch | `case .cribbage:` using the Golf `playerHasWon` pattern with "I won in Cribbage!" / "You won in Cribbage!" | yes |
| 547-559 | `sendGameMove` normal-move switch | `case .cribbage: image "CribbageDefault", caption "Your turn in Cribbage!"` | yes |
| 561-565 | summaryText | Optional: a Cribbage-specific summary; the empty `discardPile` currently falls back to the caption | no |
| 604-617 | `sendJoinMessage` switch (has `default`) | `case .cribbage: "CribbageDefault"`, `NSLocalizedString("Joined Cribbage!", comment: "Cribbage join caption/summary")` | **no** |
| 690-700 | `loadGameStateToMemory` switch | `case .cribbage: self.activeGameEngine = CribbageManager.shared` | yes |
| 719 | `setupEngineListener` | Nothing; join wiring works once `CribbageManager` adopts `GroupChatCapable` | — |

### Other touch points

- **`DeckInviteChant.swift` edits:** l.44, l.54-58, l.79-84, l.86 plus locale rows l.101 and 111, the non-Latin rows l.116-125, and the header l.6-7.
- **Template image:** `Assets.xcassets/transcript/CribbageDefault.imageset`, optionally with `"localizable": true` and a `zh` variant like `GinDefault`.
- **`Localizable.xcstrings`:** 22 languages, i.e. `en` source plus da, de, de-CH, es, fi, fr, hi, it, ja, ko, nb, nl, pl, pt-BR, pt-PT, ru, sv, tr, vi, zh-Hans, zh-Hant.
  - **New keys:** "Let's Play Cribbage!", "Your turn in Cribbage!", "I won in Cribbage!", "You won in Cribbage!", "Joined Cribbage!", plus the "Cribbage…" accessibility labels.
  - **Transcript-only captions** such as a "Last hand in Cribbage!" need manual entries (`extractionState: manual`).
  - **Already present:** "Waiting for opponent", "Joined: %lld / %lld", "Card Game", "Open card game", "Error loading match data.".
- **`Utility/WinTracker.swift` l.49:** add "Cribbage" to `let gameTitles = ["Gin Rummy", "Crazy 8s", "Golf"]` in `totalWins`.
- **Compiler-flagged `GameType` switches outside my area:** `Views/RulesView.swift` l.123, 167 and `Views/MainMenuView.swift` l.50 (MenuGame list), 166, 1394, 1858, 1876.