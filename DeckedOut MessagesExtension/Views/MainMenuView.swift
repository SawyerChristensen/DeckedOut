//
//  MainMenuView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 12/3/25.
//

import SwiftUI
import Messages

struct MainMenuView: View {
    @Environment(\.colorScheme) var colorScheme //for light/dark theme detection
    //@Environment(\.locale) var locale //for language detection
    @Environment(\.accessibilityShowButtonShapes) private var showButtonShapes
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize //how wide the game's title is drawn (`titleFit`)
    @Environment(\.dismiss) private var dismiss
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.tablePose) private var pose
    @ObservedObject var viewModel: MenuViewModel
    private var isExpanded: Bool { viewModel.presentationStyle == .expanded }
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    
    var onStartGame: (GameType, Int) -> Void //triggers createGame in MessagesViewController
    
    @State private var handSize = 7 //full game is normally 10, but 7 is quicker and better suited for mobile
    @State private var cardsAnimatedAway = 0
    @State private var golfAnimationOrder: [Int] = [0, 1, 2, 3, 5].shuffled() + [4]
    @State private var hiddenAnimatedAwayCards = 0
    @State private var isPulsating = false //for the "state game" text
    @State private var isBubblePulsating = false //for the joker's reminder bubble
    @State private var jokerBaseName = "jokerBlack" //set as the last card over it leaves (see startButton)
    @State private var card7Image: String = "7Spades"
    @State private var card10Image: String = "10Clubs"
    let suits = ["Hearts", "Diamonds", "Clubs", "Spades"]

    /// Joker shown when the deck animates away. Matched to the equipped theme's fronts the same
    /// way playing-card fronts are (e.g. `jokerRed` → `jokerRedEnchanted`), black and red by turns with
    /// the jokers the theme picker shows (`MenuJoker`).
    private var jokerCardName: String {
        cardBackSelection.themedFrontName(for: jokerBaseName)
    }
    
    @State private var titleTransitionEdge: Edge = .trailing
    @State private var themeTitleTransitionEdge: Edge = .trailing
    @State private var activeGameIndex: Int = 0
    /// Where along the wheel the title's game is, and the title's identity. There are few enough games for one
    /// fast swipe to come round to a game whose title is still sliding out: under the game's index the two were
    /// one title, which turned round and came back in from the side it was leaving by.
    @State private var activeGamePosition: Int = 0
    @State private var activeThemeIndex: Int = MainMenuView.initialSelectedThemeIndex()
    @State private var selectedThemeIndex: Int = MainMenuView.initialSelectedThemeIndex()
    @StateObject private var cardBackSelection = CurrentTheme.shared
    @StateObject private var store = StoreManager.shared
    @State private var availableGames: [MenuGame] = MainMenuView.gamesFromMostPlayed()
    /// Every game in the menu, in no order that shows (`gamesFromMostPlayed` sorts them).
    private static let games: [MenuGame] = [
        MenuGame(type: .ginRummy, title: "Gin Rummy"),
        MenuGame(type: .crazy8s, title: "Crazy 8s"),
        MenuGame(type: .golf, title: "Golf"),
        MenuGame(type: .cribbage, title: "Cribbage"),
        // Held back until each has its own release. Everything else for them (engines, views,
        // transcripts, rules, strings) stays in place; restoring a game is uncommenting its line here
        // and moving its art and title text from Unreleased.xcassets to the same folder of Assets.xcassets.
        // Release builds leave Unreleased.xcassets out: a game still in it has a blank card there, though not in Debug.
        // MenuGame(type: .spades, title: "Spades"),
        // MenuGame(type: .hearts, title: "Hearts"),
        // MenuGame(type: .euchre, title: "Euchre"),
        // MenuGame(type: .idiot, title: "Idiot"), // also the only way into Vändtia
        // MenuGame(type: .scopa, title: "Scopa"),
        // MenuGame(type: .whot, title: "Whot"),
        // MenuGame(type: .yaniv, title: "Yaniv")
    ]

    /// The games in alphabetical order round the wheel, by the titles the player reads in their own language and
    /// region, starting from the one they have played most, as the menu opens on the first of them: Gin Rummy
    /// until another has been played more.
    private static func gamesFromMostPlayed() -> [MenuGame] {
        let sorted = games.sorted { $0.displayTitle.localizedStandardCompare($1.displayTitle) == .orderedAscending }
        var first = sorted.firstIndex { $0.type == .ginRummy } ?? 0
        var most = timesPlayed(sorted[first])
        for (index, game) in sorted.enumerated() where timesPlayed(game) > most {
            (first, most) = (index, timesPlayed(game))
        }
        return Array(sorted[first...] + sorted[..<first])
    }

    /// Every win was a game played too, so the wins stand in for the games from before they were counted
    /// (`PlayTracker`), and for those on the player's other devices.
    private static func timesPlayed(_ game: MenuGame) -> Int {
        max(PlayTracker.gamesPlayed(game.type), WinTracker.shared.getWinCount(for: game.title))
    }

    private static var themes: [DeckTheme] { DeckTheme.available }
    private var themes: [DeckTheme] { DeckTheme.available }
    /// The theme on show in the picker.
    private var activeTheme: DeckTheme { themes[activeThemeIndex] }

    /// A position the menu measures but never draws from: read only as an animation starts, to aim it.
    /// It's kept in a reference rather than in `@State` because it's written whenever the title moves —
    /// every frame of a theme's title sliding in, of the picker turning over, of the sheet being dragged —
    /// and a `@State` write there re-ran this whole body on every one of those frames, which is most of
    /// what made the theme picker hitch (Instruments, 2026-11-29).
    private final class Measurement {
        var y: CGFloat?
    }
    private var isThemeSelected: Bool { activeThemeIndex == selectedThemeIndex }
    private var isActiveThemeWinLocked: Bool {
        guard let required = activeTheme.requiredWins else { return false }
        return WinTracker.shared.totalWins < required
    }
    /// True while the theme picker is open and displaying the American Flag theme — drives the eagle flyover.
    private var isAmericaThemeActive: Bool {
        showingThemes && activeTheme.logoCard == "cardBackAmerica"
    }
    // Eagle flyover (American Flag theme) — a one-shot pass across the screen, not a fly-in-and-rest:
    // starts off-screen right, flies left, and exits off-screen left. It doesn't cross flat: a single
    // linear 0->1 progress drives `EagleGlide`, which drops it in a very shallow swoop — a little high
    // coming in, level with the title's band dead center, climbing again as it leaves. If the theme
    // changes mid-flight, the glide is left to keep running while opacity fades it out wherever it is.
    @State private var isEagleFlying = false
    @State private var eagleProgress: Double = 0
    @State private var eagleOpacity: Double = 1
    @State private var eagleFlightGeneration = 0 //bumped on each new flight so stale completion timers can no-op instead of clobbering a newer flight
    private let eagleCrossingDuration: Double = 1.75 //for the eagle to cross the screen's width; the flight adds only the little it spends hidden at each side
    private var eagleFlightDuration: Double {
        let width = max(titleSpaceWidth, 1)
        return eagleCrossingDuration * Double((width + 2 * EagleGlide.sideMargin) / width)
    }

    /// True while the theme picker is open and displaying the Spiderweb theme — drives the spider drop.
    private var isSpiderThemeActive: Bool {
        showingThemes && activeTheme.logoCard == "cardBackWeb"
    }
    // Spider drop (Spiderweb theme) — a round trip rather than the eagle's one-way pass: the spider
    // descends upside down from off-screen top until it covers the 🕸️ that ends the theme's title, holds
    // for a beat, rights itself, then climbs back up and out. Unlike the eagle it rides *inside* the title
    // view, so it inherits that emoji's font and scaling and a trailing alignment parks it right on it.
    @State private var isSpiderDropping = false
    @State private var spiderOffsetY: CGFloat = 0
    @State private var spiderRotation: Double = 0
    @State private var spiderOpacity: Double = 1
    @State private var spiderDropGeneration = 0 //bumped on each new drop so stale completion timers can no-op instead of clobbering a newer drop
    @State private var spiderStart = Measurement() //how far above the web the spider parks off-screen, once the title's position in the menu is measured
    private var spiderStartOffsetY: CGFloat { spiderStart.y ?? -500 }
    private static let menuSpace = "MainMenu" //the coordinate space of the whole menu, which is all of it that shows
    private let spiderDescentDuration: Double = 1.5
    private let spiderHoldDuration: Double = 1.0
    private let spiderSpinDuration: Double = 0.6
    private let spiderClimbDuration: Double = 0.6 //quicker back up than down: once it's turned it scurries off

    /// True while the theme picker is open and displaying the Koi theme — drives the koi's leap.
    private var isKoiThemeActive: Bool {
        showingThemes && activeTheme.logoCard == "cardBackKoi"
    }
    // Koi leap (Koi theme) — two halves of a single jump whose apex sits off the top of the screen: the
    // fish swims in level from the left edge, banks upward and leaps out over the top, then re-enters
    // the top further right nose-down, levels out as it hits the water again and swims off the right
    // edge. Like the eagle it rides below the title rather than inside it, so it has the full width of
    // the screen to cross. A single linear 0->1 progress drives both arcs; `KoiArc` turns that into a
    // position and a heading, so the fish always points the way it's travelling.
    @State private var isKoiLeaping = false
    @State private var koiProgress: Double = 0
    @State private var koiOpacity: Double = 1
    @State private var koiLeapGeneration = 0 //bumped on each new leap so stale completion timers can no-op instead of clobbering a newer leap
    @State private var koiExit = Measurement() //how far above the waterline the fish clears the screen, once its on-screen position is measured
    @State private var koiExitOffsetY: CGFloat = -200 //`koiExit`, taken as each leap starts
    private let koiLeapDuration: Double = 3.0

    /// The theme on show whose title ends in a shapeshifting emoji, or nil while the picker is closed or
    /// showing any other theme. Keyed by the theme rather than a plain on/off, so moving straight from
    /// Tarot to Enchanted (they sit side by side) restarts the cycle with the new theme's emoji.
    private var activeTitleShapeshift: TitleShapeshift? {
        showingThemes ? TitleShapeshift.of(activeTheme.logoCard) : nil
    }
    // Title shapeshift (Enchanted and Tarot) — the only one of these that loops instead of playing once: the
    // emoji ending the title (Enchanted's 🦊, Tarot's 🔮) shrinks away and another grows back in its place,
    // over and over, for as long as the theme is showing. It always opens on the title's own emoji, then runs
    // the others (see ``TitleShapeshift``): the fox comes back between passes, the crystal ball doesn't. Like the spider it rides inside the title, so
    // it inherits that emoji's font and scaling; unlike the spider it *replaces* the glyph rather than
    // covering it — the title is split around the emoji, so there's nothing left underneath for a narrower
    // one to leave peeking out.
    @State private var titleShapes: [String] = []
    @State private var titleShapesCard = "" //the logoCard `titleShapes` was dealt for, so no other theme's title ever shows them
    @State private var titleShapeIndex = 0
    @State private var titleShapeOpacity: Double = 1
    @State private var titleShapeScale: Double = 1
    @State private var titleShapeGeneration = 0 //bumped on each new cycle so stale completion timers can no-op instead of clobbering a newer cycle
    private let titleShapeHoldDuration: Double = 1.1
    private let titleShapeSwapDuration: Double = 0.35

    /// True while the theme picker is open and displaying the Prism theme — drives the light through the title.
    private var isPrismThemeActive: Bool {
        showingThemes && activeTheme.logoCard == "cardBackPrism"
    }
    // Prism light (Prism theme) — the card back acted out by the title. A short pulse of white light shoots
    // in from the side of the screen and vanishes into the start of the name; a band of spectrum crosses the
    // letters as if the word were the prism; and where it leaves the word it bursts out as six fanning
    // stripes, which then stream on off the side of the screen, their back end following the front. Only
    // once the last of them has gone does the 🌈 grow in. Until then the title is the word alone, centered:
    // the 🌈 and the space before it are lifted out of the title (as the fox is) and open up only as the
    // rainbow arrives, pushing the word left to make room. Plays once.
    private static let prismRainbow = "🌈"
    @State private var isPrismShining = false //the lights are drawn only while this is set
    @State private var isPrismRainbowShown = false
    @State private var prismRainbowWidth: CGFloat = 0 //the 🌈 and the space before it, as laid out — the room the title opens up for them
    @State private var prismBeamProgress: Double = 0 //the pulse's front, from the side of the screen (0) to the word (1), then on until its back has gone in too
    @State private var prismSweep: Double = 0 //the spectrum's pass through the letters, 0 (left of them) ... 1 (right)
    @State private var prismBurstProgress: Double = 0 //the stripes' front shooting out of the word (0...1), then their back following it off the screen (1...2)
    @State private var prismLightOpacity: Double = 1 //every light at once, for a stop part-way through
    @State private var prismShineGeneration = 0 //bumped on each new shine so stale timers can no-op instead of clobbering a newer one
    @State private var prismWordSize: CGSize = .zero //the word as laid out, before the title's scaleEffects
    @State private var prismBurstReach: CGFloat = 0 //from the word's end to just past the side of the screen, taken as each shine starts
    private let prismPulseLength: CGFloat = 70 //points of white light in the beam
    private let prismBeamDuration: Double = 0.45 //for the pulse's front to reach the word; its back follows at the same speed
    private let prismSweepDelay: Double = 0.4 //just before the front lands, so the light is already in the letters as the beam goes in
    private let prismSweepDuration: Double = 0.8
    private let prismBurstDelay: Double = 1.0 //as the spectrum reaches the end of the word
    private let prismBurstDuration: Double = 0.6
    private let prismRunOffDelay: Double = 1.9 //a beat with the whole burst lit, then its back end streams off after the front
    private let prismRunOffDuration: Double = 0.65 //ends as the back end crosses the side of the screen, and the 🌈 grows in

    private static func initialSelectedThemeIndex() -> Int {
        let name = CurrentTheme.shared.selectedName
        return themes.firstIndex(where: { $0.logoCard == name })
            ?? themes.firstIndex(where: { $0.logoCard == CurrentTheme.defaultName })
            ?? 0
    }
    @State private var activeSubmenu: GameType? = nil
    private var isInSubmenu: Bool { activeSubmenu != nil }
    @State private var isTitleBarHidden: Bool = false
    @State private var isCardWheelHidden: Bool = false
    @State private var showingRules: Bool = false
    @State private var containerWidth: CGFloat = 375 //the menu's width, replaced once laid out; what a title may fill (`titleFit`)
    /// 1 in a sheet that stands upright, as every iPhone's does until it's on its side, and 0 in a wide one that's no
    /// taller than the menu needs: there the title and the buttons keep higher, out of the large hand's way.
    @State private var uprightness: CGFloat = 1
    @State private var crease: CGRect? // a half folded iPhone Duo's, where it runs across the menu
    /// An iPhone, or a shut iPhone Duo, held on its side. Messages mostly calls the sheet compact there, though it's as tall
    /// as the screen.
    private var isOnSide: Bool { verticalSizeClass == .compact }
    private var titleDrop: CGFloat { isExpanded ? 6 + 14 * uprightness : isOnSide ? -8 : 0 }
    @State private var showingThemes: Bool = false
    @State private var showingRestore: Bool = false
    /// How long "Restore Purchases" keeps the price line, untapped, before the price takes it back.
    private let restoreOfferDuration: Duration = .seconds(4)
    /// The full deck the picker's hand is turned over into, or nil while it shows the themes.
    @State private var deckPreview: DeckPreview?
    /// Whether the previewed deck's cards are enlarged, as the arrows in Select's place switch. Each preview
    /// opens on the artwork, which is what it's there to show off, though games deal enlarged cards. Only the
    /// preview follows the arrows: the pick a hand's own switch keeps for the deck (`CardSizeButton`) is left
    /// alone.
    @State private var previewEnlarged = false
    /// The full decks whose "Tap to preview" has had its turn on the price line since the menu opened: the deck
    /// was tapped, or its hint stayed up until it rolled into the price. Each comes up on its price from then on.
    @State private var previewHintsSpent: Set<String> = []
    private var isShowingPreviewHint: Bool { showsPreviewHint(for: activeTheme) }
    private func showsPreviewHint(for theme: DeckTheme) -> Bool {
        theme.isFullDeck && !previewHintsSpent.contains(theme.logoCard)
    }
    private let previewHintDuration: Duration = .seconds(1.5)
    /// Which price line the picker is on: a new one, sliding in as the last slides out, each time it moves to a
    /// theme whose line says another kind of thing (`PriceLineKind`).
    @State private var priceLineRevision = 0
    @State private var isRestoring: Bool = false
    @AppStorage("hasCompletedMainMenuOnboarding") private var hasCompletedOnboarding: Bool = false
    @State private var hasDraggedCards: Bool = false //session-only flag; flips on first wheel movement to advance the onboarding subtitle
    @ScaledMetric(relativeTo: .title) private var scaledButtonUnit: CGFloat = 10
    private var buttonSize: CGFloat { (isExpanded ? scaledButtonUnit * 7 : scaledButtonUnit * 4) * roomScale }
    @ScaledMetric(relativeTo: .headline) private var compactButtonLabelSize: CGFloat = 19
    /// The words beside the menu's two icons: a touch over .title expanded and .headline compact, and growing
    /// with the player's text size as those do. The next styles up are too wide for the longest translations.
    private var menuButtonFont: GrowingFont {
        GrowingFont(size: (isExpanded ? scaledButtonUnit * 3.1 : compactButtonLabelSize) * roomScale, weight: .semibold, design: .default)
    }
    /// The line under the title: .headline expanded and .subheadline compact.
    @ScaledMetric(relativeTo: .headline) private var expandedSubtitleSize: CGFloat = 17
    @ScaledMetric(relativeTo: .subheadline) private var compactSubtitleSize: CGFloat = 15
    /// How much larger than on an iPhone the title, the line under it and the two buttons are drawn, in a sheet with
    /// the width for it: an open iPhone Duo's, or a shut one's on its side. An upright iPhone's, a shut Duo's and a
    /// half-open one's are all under 515 points, and stay as they are. An open Duo's drawer and its expanded sheet
    /// both reach the most it can be, so nothing changes size twice between them.
    private var roomScale: CGFloat { min(max(containerWidth / 515, 1), 1.34) }
    /// The menu's width in the points of what's drawn `roomScale` larger with the title: what flies across it.
    private var titleSpaceWidth: CGFloat { containerWidth / roomScale }
    /// White lettering with a small shadow straight below it, for the menu's title, the line under it and its two
    /// buttons. It's part of the lettering, so it goes along as a word slides, shrinks or turns over.
    private static func lettering(shadow: CGFloat) -> some ShapeStyle {
        Color.white.shadow(.drop(color: letteringShade, radius: shadow, y: shadow))
    }
    private static let letteringShade = Color.black.opacity(0.33)
    private static let menuIconShade = Color.black.opacity(0.25) //lighter: an icon's shadow is broader than a letter's
    /// How far each one's shadow falls, and how soft it is.
    private static let titleShadow: CGFloat = 3
    private static let subtitleShadow: CGFloat = 1.5
    private static let menuButtonShadow: CGFloat = 3.5 //the icons', at the size they're drawn, before they're scaled to `buttonSize`
    private var menuButtonWords: some ShapeStyle {
        Self.lettering(shadow: Self.menuButtonShadow * buttonSize / (scaledButtonUnit * 7))
    }

    /// Sizes one of the two buttons' icons for the menu and gives it its shadow. Both are drawn into one picture,
    /// kept until the icon changes: a live shadow is blurred again on every frame the cards flip.
    private struct MenuIconShadow: ViewModifier {
        let drawnSize: CGFloat
        let size: CGFloat

        func body(content: Content) -> some View {
            content
                .shadow(color: menuIconShade, radius: menuButtonShadow, x: menuButtonShadow, y: menuButtonShadow)
                .scaleEffect(size / drawnSize)
                .frame(width: size, height: size)
                .padding(size / 2) //the picture cuts off what's past its edge: the shadow, or the icon as it bounces
                .drawingGroup()
                .padding(-size / 2)
        }
    }
  
    // MARK: - Top Level Parent View
    var body: some View {
        ZStack {
            switch activeSubmenu {
            case .ginRummy:
                ginSubmenuView
            case .crazy8s:
                crazy8sSubmenuView
            case .golf:
                golfSubmenuView
            case .cribbage:
                cribbageSubmenuView
            case .spades:
                spadesSubmenuView
            case .hearts:
                heartsSubmenuView
            case .euchre:
                euchreSubmenuView
            case .idiot:
                idiotSubmenuView
            case .scopa:
                scopaSubmenuView
            case .whot:
                whotSubmenuView
            case .yaniv:
                yanivSubmenuView
            default:
                EmptyView()
            }

            //Hidden from VoiceOver behind a submenu. (These were `accessibilityRepresentation`s of themselves,
            //which built each section twice over on every update of the menu.)
            VStack {// Main view
                topSection
                    .accessibilityHidden(while: isInSubmenu)

                midSection
                    .accessibilityHidden(while: isInSubmenu)

                bottomSection
                    .accessibilityHidden(while: isInSubmenu)
            }
        }
        .rulesSheet(isPresented: $showingRules, for: availableGames[activeGameIndex].type, showsGinKnockRules: viewModel.is1v1)
        .background(FeltBackgroundView())
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { containerWidth = $0 }
        .onGeometryChange(for: CGFloat.self) { $0.size.width > 515 ? min(max(($0.size.height - 700) / 100, 0), 1) : 1 } action: { uprightness = $0 }
        .onGeometryChange(for: CGRect?.self) { $0.crease } action: { newCrease in
            withAnimation(.default.speed(motionSpeed)) { crease = newCrease }
        }
        //The menu's own space: what the spider must clear to be out of sight is the top of the menu, which
        //draws nothing outside itself, not the top of the screen — in Messages' compact sheet that's half
        //the screen further up.
        .coordinateSpace(.named(Self.menuSpace))
        //In Messages' drawer the menu is centered in the whole of it. A shut iPhone Duo keeps a column at one side of
        //the screen for the camera and the status, and only the expanded sheet reaches up beside it: expanding, the
        //menu moves over to the middle of what that leaves, on the sheet's own animation.
        .ignoresSafeArea(.container, edges: isExpanded ? [] : .horizontal)
        .onAppear {
            preloadWins()
            preloadThemeArtwork()
            GameLogoCard.prepare(availableGames)
        }
        .onReceive(NotificationCenter.default.publisher(for: WinTracker.didChange)) { _ in
            preloadWins() // wins have come in from another of the player's devices
        }
        .task {
            await store.start()
        }
        .accessibilityAction(.escape) {
            if deckPreview != nil { // Turns the deck preview back over, onto the themes menu
                closeDeckPreview()
            } else if showingThemes { // Closes the themes menu
                closeThemes()
            } else if isInSubmenu { // Exits the active game submenu
                withAnimation(.default.speed(motionSpeed)) {
                    activeSubmenu = nil
                }
            } else { // Nothing is open to close, so let the system dismiss the whole view
                dismiss()
            }
        }
    }
    
    
    // MARK: - Top Section
    private var topSection: some View {
        VStack(spacing: isExpanded ? 15 : (showButtonShapes ? 0 : 6)) {
            
            mainTitle
                .accessibilityRepresentation {
                    //The label of the face on show and nothing else: the face itself, built again here, was a
                    //second title — spider, fitting and all — on every update of the menu.
                    showingThemes ? themeTitleAccessibilityLabel : gameTitleAccessibilityLabel
                }

            mainSubtitle
                .accessibilityRepresentation {
                    //if !isInSubmenu {
                    Group {
                        if showingThemes {
                            //Not `priceFace`, which read out the hint and the price both: the preview the hint is
                            //about is an action on the hand (`MenuCardWheel`). And only what has the line, or the
                            //"Restore Purchases" waiting off it is read out too.
                            priceText
                                .environment(\.showsOnlyCurrentSwap, true)
                        } else {
                            winCounterFace
                        }
                    }
                    .frame(maxWidth: .infinity) //in the middle, where it's drawn: the line has the menu's whole width (`movesInOnePiece`)
                    //} else {
                    //    EmptyView()
                    //}
                }
    
            Divider()
                .opacity(0)
            
            Divider() //a teensy bit silly
                .opacity(0)
            
        }
        .scaleEffect(isExpanded ? 1.2 : 1)
        .scaleEffect(roomScale, anchor: .top) //down from the top, into the room over the hand
        .padding(.top, titleDrop) //the title and the line under it sit down into a full sheet's height, and the buttons below share what's left
        .background(TitleHaze())
        .wipedAway(byHandLifted: isInSubmenu, isHandLarge: isHandLarge) //by the cards themselves, not on a timer beside them
        .accessibilityHidden(while: isTitleBarHidden)
    }
    
    private var mainTitle: some View {
        ZStack {
            gameTitleFace

            themeTitleFace
        }
        .padding(.top, isExpanded ? 24 : 0) //pretty sure spacing doesnt include safearea - first element. more than the line under it: drawn larger about its middle, the title takes some of it back, and the two gaps come out even
        .scaleEffect(isExpanded ? 1.2 : 1)
        .turnsWithMiddleCard(showsThemes: showingThemes, showsPreview: deckPreview != nil)
        //eagleOverlay is attached after the 3D flip so it never rotates with the title, and as an
        //overlay it takes up no layout space of its own — it can't push the title/price apart.
        //offset drops it below the title's bottom edge, into the gap before the price text.
        .overlay(eagleOverlay.offset(y: isExpanded ? 27 : 18), alignment: .bottom)
        //koiOverlay rides in the same band as the eagle, and for the same reasons — outside the 3D flip
        //so it never rotates with the title, and as an overlay so it can leave the title's bounds freely.
        .overlay(koiOverlay.offset(y: isExpanded ? 27 : 18), alignment: .bottom)
        .onChange(of: isAmericaThemeActive) { _, isActive in
            if isActive {
                startEagleFlight()
            } else {
                stopEagleFlightAndFade()
            }
        }
        .onChange(of: isSpiderThemeActive) { _, isActive in
            if isActive {
                startSpiderDrop()
            } else {
                stopSpiderDropAndFade()
            }
        }
        .onChange(of: isKoiThemeActive) { _, isActive in
            if isActive {
                startKoiLeap()
            } else {
                stopKoiLeapAndFade()
            }
        }
        .onChange(of: activeTitleShapeshift?.logoCard) {
            if let shapeshift = activeTitleShapeshift {
                startTitleShapeshift(shapeshift)
            } else {
                stopTitleShapeshift()
            }
        }
        .onChange(of: isPrismThemeActive) { _, isActive in
            if isActive {
                startPrismShine()
            } else {
                stopPrismShineAndFade()
            }
        }
    }
    
    // MARK: Title fit
    //
    // The game and theme titles sit on one line at one size, and the expanded sheet draws them 1.2 × 1.2
    // larger still (`mainTitle` and `topSection` each scale by 1.2) — a scale layout never sees, so a long
    // title used to run off both sides of the screen there, and wrap onto two lines in the compact sheet.
    // Now each is measured on one line and drawn at its usual size right out to `titleEdgeMargin` from the
    // screen's edges; only a title that would run off the screen shrinks, and only just enough to fit.

    /// How close to the screen's edges a title may come before it shrinks.
    private static let titleEdgeMargin: CGFloat = 4
    /// How much larger than laid out the top section draws its titles.
    private var titleDrawScale: CGFloat { (isExpanded ? 1.2 * 1.2 : 1) * roomScale }

    /// What a title is scaled by so it never runs off the screen: 1 — its usual size — for every title that
    /// fits, which is nearly all of them. `text` is the whole title, emoji included, measured from its text
    /// rather than read back from layout: it's right in the title's first frame, and it holds still while an
    /// animation opens the 🌈 or swaps the fox for another animal.
    private func titleFit(_ text: String) -> CGFloat {
        let drawn = TitleMetrics.width(of: text, at: dynamicTypeSize) * titleDrawScale
        let room = containerWidth - 2 * Self.titleEdgeMargin
        return drawn > room ? room / drawn : 1
    }

    private var gameTitleFace: some View {
        Text(verbatim: availableGames[activeGameIndex].displayTitle)
            .font(.largeTitle)
            .fontWeight(.semibold)
            .fontDesign(.serif)
            .fixedSize() //one line, at its full width: `titleFit` shrinks it rather than letting it wrap
            .foregroundStyle(Self.lettering(shadow: Self.titleShadow))
            .scaleEffect(titleFit(availableGames[activeGameIndex].displayTitle))
            .id(activeGamePosition)
            .transition(.asymmetric(
                insertion: .move(edge: titleTransitionEdge).combined(with: .opacity),
                removal: .move(edge: titleTransitionEdge == .trailing ? .leading : .trailing).combined(with: .opacity)
            ))
            .animation(.easeInOut.speed(motionSpeed), value: activeGameIndex)
            .modifier(FlipOpacity(rotation: showingThemes ? 180 : 0))
            .accessibilityLabel(gameTitleAccessibilityLabel)
            .accessibilityHidden(showingThemes)
    }

    private var gameTitleAccessibilityLabel: Text {
        Text("Selected game: \(availableGames[activeGameIndex].displayTitle)", comment: "VoiceOver accessibility label that announces the currently selected game, e.g. 'Selected game: Crazy 8s'")
    }

    private var themeTitleAccessibilityLabel: Text {
        Text("Selected theme: \(themeName)", comment: "VoiceOver accessibility label that announces the currently selected card-back theme, e.g. 'Selected theme: Sunset'")
    }

    /// The active theme's name in the player's language. The catalogs hold the name alone; its emoji comes
    /// from ``DeckTheme/emoji``.
    private var themeName: String {
        String(localized: String.LocalizationValue(activeTheme.title))
    }

    /// The whole title as drawn, emoji included — what ``titleFit(_:)`` measures.
    private var themeTitleString: String {
        themeName + (activeTheme.emoji.map { " " + $0 } ?? "")
    }

    /// The active theme's name with its emoji after it — on its left in Arabic and Hebrew, where the menu lays out
    /// right to left. The emoji is its own view, so Enchanted's and Tarot's can shapeshift and the spider
    /// can find the web.
    @ViewBuilder
    private var themeTitleText: some View {
        let theme = activeTheme
        if let parts = prismTitleParts {
            prismTitle(parts)
        } else if let shapeshift = TitleShapeshift.of(theme.logoCard) {
            HStack(spacing: 0) {
                Text(verbatim: themeName + " ")
                titleShapeView(shapeshift)
            }
            .shadow(color: shapeshift.glow, radius: 5) //words and emoji alike, since it's one shadow over the whole title
        } else if let emoji = theme.emoji {
            HStack(spacing: 0) {
                Text(verbatim: themeName + " ")
                Text(verbatim: emoji)
            }
        } else {
            Text(verbatim: themeName)
        }
    }

    private var themeTitleFace: some View {
        themeTitleText
            //Attached before .font so the spider inherits it, and before the 3D flip below so the flip's
            //180° cancels the parent's -180° for the spider exactly as it does for the title text.
            .overlay(alignment: .trailing) { spiderOverlay }
            .font(.largeTitle)
            .fontWeight(.semibold)
            .fontDesign(.serif)
            .fixedSize() //one line, at its full width: `titleFit` shrinks it rather than letting it wrap
            .foregroundStyle(Self.lettering(shadow: Self.titleShadow))
            .scaleEffect(titleFit(themeTitleString))
            .id(activeThemeIndex)
            .transition(.asymmetric(
                insertion: .move(edge: themeTitleTransitionEdge).combined(with: .opacity),
                removal: .move(edge: themeTitleTransitionEdge == .trailing ? .leading : .trailing).combined(with: .opacity)
            ))
            .animation(.easeInOut.speed(motionSpeed), value: activeThemeIndex)
            .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
            .modifier(FlipOpacity(rotation: showingThemes ? 0 : 180))
            .accessibilityLabel(themeTitleAccessibilityLabel)
            .accessibilityHidden(!showingThemes)
    }

    /// Eagle emoji that flies across the screen while the American Flag theme is showing: right to left, or
    /// left to right in a right-to-left language, where SwiftUI mirrors the pass (`EagleGlide`).
    private var eagleOverlay: some View {
        Text("🦅")
            .font(.system(size: isExpanded ? 40 : 30))
            //.shadow(color: .black.opacity(0.25), radius: 5)
            .flipsForRightToLeftLayoutDirection(true) //🦅 is drawn facing left: turned to face the way it flies where its pass is mirrored
            .modifier(EagleGlide(progress: eagleProgress, screenWidth: titleSpaceWidth))
            .opacity(isEagleFlying ? eagleOpacity : 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            //A new eagle for each flight: the one before takes its animations with it, where an eagle kept
            //on would go on running them underneath the new flight (see startEagleFlight).
            .id(eagleFlightGeneration)
    }

    private func startEagleFlight() {
        eagleFlightGeneration += 1
        let generation = eagleFlightGeneration //stamps this flight so stale timers below can recognize they've been superseded

        //Snaps the eagle back without animating it there. That alone doesn't end a flight still under way:
        //SwiftUI keeps the old animation running and adds what's left of it to the new one, so a restarted
        //glide set out from far beyond the screen at several times its speed. What ends it is eagleOverlay's
        //id, this flight's generation: a restart gets a new eagle, with nothing in flight.
        var resetTransaction = Transaction()
        resetTransaction.disablesAnimations = true
        withTransaction(resetTransaction) {
            eagleProgress = 0 //snap back off-screen right, at the high end of the swoop
            eagleOpacity = 1
            isEagleFlying = true
        }

        //Linear on purpose: the crossing holds one steady speed the whole way, and the swoop is shaped
        //inside EagleGlide rather than by easing this — easing here would slow the horizontal pass too.
        withAnimation(.linear(duration: eagleFlightDuration).speed(motionSpeed)) {
            eagleProgress = 1 //glide off-screen left
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + eagleFlightDuration / motionSpeed) {
            guard generation == eagleFlightGeneration else { return } //a newer flight has since started — leave its state alone
            isEagleFlying = false //flight finished naturally; reset for next time
        }
    }

    private func stopEagleFlightAndFade() {
        guard isEagleFlying else { return }
        let generation = eagleFlightGeneration //the flight being stopped, not a new one — stopping never starts a fresh generation
        //leave eagleProgress's animation running so the eagle keeps drifting while it fades, rather than
        //snapping to a stop — it just fades out wherever that motion happens to be.
        withAnimation(.easeOut(duration: 0.3).speed(motionSpeed)) {
            eagleOpacity = 0
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3 / motionSpeed) {
            guard generation == eagleFlightGeneration else { return } //a new flight started before this fade finished
            isEagleFlying = false
        }
    }

    /// Spider that lowers onto the 🕸️ ending the Spiderweb title. It deliberately sets no font of its
    /// own: attached inside the title, it inherits the title's, so it renders at the same size as that web
    /// emoji and trailing-aligns onto exactly the glyph it's aiming for — in any language, at any Dynamic
    /// Type size, and through the title's scaleEffects — without any of it having to be measured.
    private var spiderOverlay: some View {
        Text("🕷️")
            .rotationEffect(.degrees(spiderRotation))
            .offset(y: spiderOffsetY)
            //Measures how far up the spider must travel to clear the top of the menu. Taken outside the
            //spider's own rotation and offset, so it's where the spider rests on the web, wherever the
            //drop has it.
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.menuSpace)) } action: { frame in
                updateSpiderStartOffset(from: frame)
            }
            .opacity(isSpiderDropping ? spiderOpacity : 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .id(spiderDropGeneration) //a new spider for each drop, as the eagle is for each flight
    }

    /// Where the spider parks when off-screen, as an offset from the web it hangs above. `frame` is the
    /// spider's *layout* position, which ignores the title's scaleEffects — under those this offset renders
    /// larger than it's computed here, which only ever carries the spider further off-screen.
    private func updateSpiderStartOffset(from frame: CGRect) {
        guard frame.height > 0 else { return } //nothing laid out yet — keep the placeholder
        spiderStart.y = -(frame.maxY + frame.height * 0.25) //just clear of the top, so it shows as soon as it starts down
    }

    private func startSpiderDrop() {
        spiderDropGeneration += 1
        let generation = spiderDropGeneration //stamps this drop so stale timers below can recognize they've been superseded

        //As the eagle's reset: snapped back without animating, and spiderOverlay's id ends whatever the
        //last drop still had running, which would otherwise be added to this one.
        var resetTransaction = Transaction()
        resetTransaction.disablesAnimations = true
        withTransaction(resetTransaction) {
            spiderOffsetY = spiderStartOffsetY //snap off-screen top
            spiderRotation = 180 //comes down upside down, as if lowering head-first on a thread
            spiderOpacity = 1
            isSpiderDropping = true
        }

        //Out: it drops in at once on its thread and slows as it reaches the web, rather than easing out of
        //rest above the menu where nothing of it shows.
        withAnimation(.easeOut(duration: spiderDescentDuration).speed(motionSpeed)) {
            spiderOffsetY = 0 //trailing alignment already sits it on the web, so zero offset covers the emoji outright
        }

        let spinDelay = (spiderDescentDuration + spiderHoldDuration) / motionSpeed //descend, then hold on the web for a beat
        DispatchQueue.main.asyncAfter(deadline: .now() + spinDelay) {
            guard generation == spiderDropGeneration, isSpiderDropping else { return } //a newer drop (or a fade-out) has since taken over
            withAnimation(.easeInOut(duration: spiderSpinDuration).speed(motionSpeed)) {
                spiderRotation = 360 //turns upright in place, ready to climb back the way it came — 360 rather than 0 so the half turn runs clockwise
            }
        }

        let climbDelay = spinDelay + spiderSpinDuration / motionSpeed
        DispatchQueue.main.asyncAfter(deadline: .now() + climbDelay) {
            guard generation == spiderDropGeneration, isSpiderDropping else { return }
            withAnimation(.easeIn(duration: spiderClimbDuration).speed(motionSpeed)) {
                spiderOffsetY = spiderStartOffsetY //back up and off the top of the screen
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + climbDelay + spiderClimbDuration / motionSpeed) {
            guard generation == spiderDropGeneration else { return }
            isSpiderDropping = false //round trip finished naturally; reset for next time
        }
    }

    private func stopSpiderDropAndFade() {
        guard isSpiderDropping else { return }
        let generation = spiderDropGeneration //the drop being stopped, not a new one — stopping never starts a fresh generation
        //leave spiderOffsetY's animation running so the spider keeps moving while it fades, rather than
        //snapping to a stop — it just fades out wherever that motion happens to be.
        withAnimation(.easeOut(duration: 0.3).speed(motionSpeed)) {
            spiderOpacity = 0
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3 / motionSpeed) {
            guard generation == spiderDropGeneration else { return } //a new drop started before this fade finished
            isSpiderDropping = false
        }
    }

    /// Koi that leaps over the top of the screen while the Koi theme is showing.
    private var koiOverlay: some View {
        Text("🐟")
            .font(.system(size: isExpanded ? 40 : 30))
            //🐟 is drawn facing left and the whole leap travels right, so it's mirrored once here,
            //underneath KoiArc, leaving that free to rotate it into the direction of travel as normal.
            .scaleEffect(x: -1)
            .flipsForRightToLeftLayoutDirection(true) //and mirrored back where the leap is mirrored too, and travels left
            .modifier(KoiArc(progress: koiProgress,
                             screenWidth: titleSpaceWidth,
                             exitY: koiExitOffsetY))
            //Measures how far up the fish must travel to clear the top of the screen. Taken outside
            //KoiArc, so it's where the fish rests rather than wherever the leap has carried it — measured
            //inside, the arc's height fed back into itself on every frame of the leap.
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                updateKoiExitOffset(from: frame)
            }
            .opacity(isKoiLeaping ? koiOpacity : 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .id(koiLeapGeneration) //a new fish for each leap, as the eagle is for each flight
    }

    /// How far above the waterline the koi has to be to clear the top of the screen, as an offset from
    /// where it rests. Measured like the spider's: `frame` is the fish's *layout* position, so it ignores
    /// the title's scaleEffects — under those this offset renders larger than it's computed here, which
    /// only ever carries the fish further off-screen.
    private func updateKoiExitOffset(from frame: CGRect) {
        guard frame.height > 0 else { return } //nothing laid out yet — keep the placeholder
        koiExit.y = -(frame.maxY + frame.height)
    }

    private func startKoiLeap() {
        koiLeapGeneration += 1
        let generation = koiLeapGeneration //stamps this leap so stale timers below can recognize they've been superseded

        //As the eagle's reset: snapped back without animating, and koiOverlay's id ends whatever the last
        //leap still had running, which would otherwise be added to this one.
        var resetTransaction = Transaction()
        resetTransaction.disablesAnimations = true
        //Not from the very start of the arc but from just off the left edge, already swimming: the arc's
        //first stretch is the fish easing out of rest where none of it shows.
        let entry = KoiArc.entryProgress(screenWidth: titleSpaceWidth)
        withTransaction(resetTransaction) {
            koiProgress = entry //snap back off-screen left, at the waterline
            koiExitOffsetY = koiExit.y ?? koiExitOffsetY //held for the whole leap, so the arc never changes shape mid-flight
            koiOpacity = 1
            isKoiLeaping = true
        }

        //Linear on purpose: the burst out of the water and the fall back into it are eased separately
        //inside KoiArc, which one curve spanning both of them couldn't express. The rest of the leap keeps
        //the whole one's pace.
        let duration = koiLeapDuration * (1 - entry)
        withAnimation(.linear(duration: duration).speed(motionSpeed)) {
            koiProgress = 1
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration / motionSpeed) {
            guard generation == koiLeapGeneration else { return } //a newer leap has since started — leave its state alone
            isKoiLeaping = false //leap finished naturally; reset for next time
        }
    }

    private func stopKoiLeapAndFade() {
        guard isKoiLeaping else { return }
        let generation = koiLeapGeneration //the leap being stopped, not a new one — stopping never starts a fresh generation
        //leave koiProgress's animation running so the fish keeps swimming while it fades, rather than
        //snapping to a stop — it just fades out wherever that motion happens to be.
        withAnimation(.easeOut(duration: 0.3).speed(motionSpeed)) {
            koiOpacity = 0
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3 / motionSpeed) {
            guard generation == koiLeapGeneration else { return } //a new leap started before this fade finished
            isKoiLeaping = false
        }
    }

    /// The emoji standing in for `shapeshift`'s own right now — its own whenever the running cycle was dealt
    /// for another theme (the neighbor it was just swiped in from) or none has run yet.
    private func titleShape(of shapeshift: TitleShapeshift) -> String {
        guard titleShapesCard == shapeshift.logoCard, titleShapes.indices.contains(titleShapeIndex) else { return shapeshift.lead }
        return titleShapes[titleShapeIndex]
    }

    /// The shapeshifting emoji spliced into the title in place of its own. Like the spider it deliberately
    /// sets no font of its own: sitting inside the title, it inherits the title's, so it renders at exactly
    /// the size — in any language, at any Dynamic Type size, through the title's scaleEffects — that the
    /// emoji it replaced would have.
    private func titleShapeView(_ shapeshift: TitleShapeshift) -> some View {
        let isCycling = titleShapesCard == shapeshift.logoCard
        return Text(verbatim: titleShape(of: shapeshift))
            .scaleEffect(isCycling ? titleShapeScale : 1)
            .opacity(isCycling ? titleShapeOpacity : 1)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func startTitleShapeshift(_ shapeshift: TitleShapeshift) {
        titleShapeGeneration += 1
        let generation = titleShapeGeneration //stamps this cycle so stale timers below can recognize they've been superseded

        //Same reasoning as the eagle's reset: a plain assignment would retarget a still-running animation
        //rather than cut it off, so a restarted cycle would open blended with the previous one's leftover fade.
        var resetTransaction = Transaction()
        resetTransaction.disablesAnimations = true
        withTransaction(resetTransaction) {
            titleShapes = shapeshift.cycle()
            titleShapesCard = shapeshift.logoCard
            titleShapeIndex = 0 //the title's own emoji always leads
            titleShapeOpacity = 1
            titleShapeScale = 1
        }
        scheduleTitleShapeSwap(shapeshift, generation: generation)
    }

    /// Holds the emoji on screen for a beat, shrinks it away, swaps the next one in behind the cover of
    /// that gap and grows it back — then queues itself again, so the cycle runs until the theme changes.
    private func scheduleTitleShapeSwap(_ shapeshift: TitleShapeshift, generation: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + titleShapeHoldDuration / motionSpeed) {
            guard generation == titleShapeGeneration else { return } //a newer cycle (or a stop) has since taken over
            withAnimation(.easeIn(duration: titleShapeSwapDuration).speed(motionSpeed)) {
                titleShapeOpacity = 0
                titleShapeScale = 0.6 //shrinks out rather than simply fading, so the swap reads as a transformation
            }

            DispatchQueue.main.asyncAfter(deadline: .now() + titleShapeSwapDuration / motionSpeed) {
                guard generation == titleShapeGeneration else { return }
                advanceTitleShape(shapeshift) //swapped while it's invisible, so the two are never on screen together
                withAnimation(.easeOut(duration: titleShapeSwapDuration).speed(motionSpeed)) {
                    titleShapeOpacity = 1
                    titleShapeScale = 1
                }
                scheduleTitleShapeSwap(shapeshift, generation: generation)
            }
        }
    }

    /// Steps to the next emoji, dealing a fresh pass at the end of one: reshuffled and back through the fox for
    /// Enchanted, the four suits again (no crystal ball) for Tarot.
    private func advanceTitleShape(_ shapeshift: TitleShapeshift) {
        let next = titleShapeIndex + 1
        if next < titleShapes.count {
            titleShapeIndex = next
        } else {
            titleShapes = shapeshift.cycle(opening: false)
            titleShapeIndex = 0
        }
    }

    /// Stops the cycle wherever it stands. Nothing is reset here — the title is already animating away, and
    /// ``startTitleShapeshift(_:)`` puts the title's own emoji back before the next one arrives.
    private func stopTitleShapeshift() {
        titleShapeGeneration += 1
    }

    /// The Prism title split into the word, the 🌈 with the space before it, and anything after — or nil for
    /// every other theme. The space goes with the 🌈, so the word alone is what's centered. Were the theme ever
    /// to lose its emoji, the light would still pass through the word, with nothing to reveal.
    private var prismTitleParts: (word: String, rainbow: String?, after: String)? {
        let theme = activeTheme
        guard theme.logoCard == "cardBackPrism" else { return nil }
        return (themeName, theme.emoji.map { " " + $0 }, "")
    }

    /// How far the beam runs in to the word. The title is centered, so half the width always reaches the
    /// side of the screen; the title's scaleEffects only carry the end further out.
    private var prismBeamReach: CGFloat { containerWidth / 2 + 30 }

    /// How far, in the word's own points, its end lies from the side of the screen, plus a little so the
    /// burst's back end is wholly out of sight as it finishes. The word sits centered on its own until the 🌈
    /// arrives, and is drawn scaled by `titleFit` and the top section's two scaleEffects about the screen's
    /// middle — so half the screen, back in the word's points, less half the word.
    private var measuredPrismBurstReach: CGFloat {
        let scale = titleFit(themeTitleString) * titleDrawScale
        guard prismWordSize.width > 0, scale > 0 else { return containerWidth / 2 + 30 } //not laid out yet: half the screen past the word is off it anyway
        return containerWidth / 2 / scale - prismWordSize.width / 2 + 6
    }

    /// How far into the word's last letter the burst starts, so it comes out of the letter rather than off a
    /// visible edge beside it: past the letter's side bearing and into its last stroke.
    private var prismBurstTuck: CGFloat { prismWordSize.height * 0.1 }

    /// The pulse of white light going into the start of the word: drawn behind it, from the far side of the
    /// screen up to its leading edge, climbing slightly as it comes in, as on the card.
    private var prismBeam: some View {
        PrismLightBand(from: -prismBeamReach, to: 0,
                       top: -0.045, bottom: 0.045, topSlope: -0.15, bottomSlope: -0.15,
                       progress: prismBeamProgress, pulse: Double(prismPulseLength / prismBeamReach))
            .fill(.white)
            .flipsForRightToLeftLayoutDirection(true) //the light reads in from the side the title starts on
            .opacity(prismLightOpacity)
    }

    /// The six stripes bursting out of the end of the word, drawn behind the 🌈 that replaces them. Each
    /// edge drops a little more steeply than the one above it, so the band fans out as it goes.
    private var prismBurst: some View {
        ZStack {
            ForEach(Self.prismSpectrumColors.indices, id: \.self) { index in
                let band = 0.42 / CGFloat(Self.prismSpectrumColors.count) //the stripes' share of the title's height, top to bottom
                PrismLightBand(from: -prismBurstTuck, to: prismBurstReach, //starts behind the last letter, which hides its back edge
                               top: Self.prismBurstTop + band * CGFloat(index),
                               bottom: Self.prismBurstTop + band * CGFloat(index + 1) + 0.01, //a hair over the next stripe, so no seam shows between them
                               topSlope: Self.prismBurstSlope(index),
                               bottomSlope: Self.prismBurstSlope(index + 1),
                               progress: prismBurstProgress, pulse: 1) //a whole run long: lit back to the word until the front reaches the end
                    .fill(Self.prismSpectrumColors[index])
            }
        }
        .flipsForRightToLeftLayoutDirection(true)
        .opacity(prismLightOpacity)
    }

    /// How steeply the edge between stripes `edge - 1` and `edge` falls: barely at the top, most at the
    /// bottom, so the burst fans downward like the card's spectrum without reaching the price below.
    /// Where the burst's top edge leaves the word, as a fraction of the title's height above its middle:
    /// level with the top of the lowercase letters, so none of it shows above the last one.
    private static let prismBurstTop: CGFloat = -0.14

    private static func prismBurstSlope(_ edge: Int) -> CGFloat { 0.02 + 0.025 * CGFloat(edge) }

    /// The spectrum in the word itself: the stripes laid top to bottom across the letters, seen only
    /// through a soft window that crosses the word as the light passes through it.
    private func prismSweepView(_ text: String) -> some View {
        GeometryReader { proxy in
            let window = proxy.size.width * 0.6
            LinearGradient(stops: Self.prismSpectrumStops,
                           startPoint: UnitPoint(x: 0.5, y: 0.24), endPoint: UnitPoint(x: 0.5, y: 0.76))
                .mask(alignment: .leading) {
                    LinearGradient(colors: [.clear, .black, .black, .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: window)
                        .offset(x: -window + prismSweep * (proxy.size.width + window))
                        .flipsForRightToLeftLayoutDirection(true)
                }
        }
        .mask(Text(verbatim: text).foregroundStyle(.white)) //the letters alone, without their shadow
        .opacity(prismLightOpacity)
    }

    /// The colors of the card's spectrum, red at the top.
    private static let prismSpectrumColors: [Color] = [
        Color(red: 255/255, green: 0/255, blue: 0/255),
        Color(red: 255/255, green: 128/255, blue: 0/255),
        Color(red: 255/255, green: 240/255, blue: 0/255),
        Color(red: 58/255, green: 181/255, blue: 74/255),
        Color(red: 0/255, green: 114/255, blue: 188/255),
        Color(red: 128/255, green: 90/255, blue: 163/255),
    ]
    /// The same colors as hard-edged stripes for a gradient.
    private static let prismSpectrumStops: [Gradient.Stop] = prismSpectrumColors.indices.flatMap { index in
        let count = Double(prismSpectrumColors.count)
        return [Gradient.Stop(color: prismSpectrumColors[index], location: Double(index) / count),
                Gradient.Stop(color: prismSpectrumColors[index], location: Double(index + 1) / count)]
    }

    /// The 🌈 (with the space before it) that ends the Prism title. Hidden, it takes no room at all, so the
    /// word sits centered on its own; shown, it opens to its full width and pushes the word left. Like the
    /// fox it sets no font of its own, so it's exactly the glyph the title would have drawn.
    private func prismRainbowView(_ slot: String) -> some View {
        Text(verbatim: slot)
            .fixedSize()
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { prismRainbowWidth = $0 }
            .scaleEffect(isPrismRainbowShown ? 1 : 0.4, anchor: UnitPoint(x: 0.7, y: 0.5)) //grows from the emoji, not the space
            .opacity(isPrismRainbowShown ? 1 : 0)
            .frame(width: isPrismRainbowShown ? prismRainbowWidth : 0, alignment: .leading)
    }

    /// The Prism title, its 🌈 lifted out, with the lights drawn round the word while they shine.
    private func prismTitle(_ parts: (word: String, rainbow: String?, after: String)) -> some View {
        HStack(spacing: 0) {
            Text(verbatim: parts.word)
                .onGeometryChange(for: CGSize.self) { $0.size } action: { prismWordSize = $0 }
                .overlay {
                    //New lights for each shine, as the eagle is new for each flight: a shine restarted while
                    //the last still ran would otherwise have that one's motion added to its own.
                    if isPrismShining { prismSweepView(parts.word).id(prismShineGeneration) }
                }
                .background(alignment: .leading) {
                    if isPrismShining { prismBeam.id(prismShineGeneration) }
                }
                .background(alignment: .trailing) {
                    //Anchored on the word's end, where the light leaves it. A point wide, not zero: a view with
                    //no area isn't drawn at all, even though the stripes all lie outside its frame.
                    if isPrismShining { prismBurst.frame(width: 1).id(prismShineGeneration) }
                }
            if let rainbow = parts.rainbow {
                prismRainbowView(rainbow)
            }
            Text(verbatim: parts.after)
        }
    }

    private func startPrismShine() {
        prismShineGeneration += 1
        let generation = prismShineGeneration //stamps this shine so stale timers below can recognize they've been superseded

        //As the eagle's reset: snapped back without animating, and the lights' ids (in prismTitle) end
        //whatever the last shine still had running, which would otherwise be added to this one.
        var resetTransaction = Transaction()
        resetTransaction.disablesAnimations = true
        withTransaction(resetTransaction) {
            prismBeamProgress = 0
            prismSweep = 0
            prismBurstProgress = 0
            prismLightOpacity = 1
            isPrismRainbowShown = false
            //Taken now and held for the whole shine: the stripes' ends are fixed in their shapes, so a reach
            //that changed part-way through would make them jump.
            prismBurstReach = measuredPrismBurstReach
            isPrismShining = true
        }

        //Linear: light travels at one speed. The pulse runs on past the word by its own length, so its back
        //goes in too — over the same time per point, so the front reaches the word at prismBeamDuration.
        let pulse = Double(prismPulseLength / prismBeamReach)
        withAnimation(.linear(duration: prismBeamDuration * (1 + pulse)).speed(motionSpeed)) {
            prismBeamProgress = 1 + pulse
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + prismSweepDelay / motionSpeed) {
            guard generation == prismShineGeneration, isPrismShining else { return }
            withAnimation(.linear(duration: prismSweepDuration).speed(motionSpeed)) {
                prismSweep = 1 //through the letters
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + prismBurstDelay / motionSpeed) {
            guard generation == prismShineGeneration, isPrismShining else { return }
            withAnimation(.easeOut(duration: prismBurstDuration).speed(motionSpeed)) {
                prismBurstProgress = 1 //bursts out fast and slows as it reaches the side of the screen
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + prismRunOffDelay / motionSpeed) {
            guard generation == prismShineGeneration, isPrismShining else { return }
            withAnimation(.linear(duration: prismRunOffDuration).speed(motionSpeed)) {
                prismBurstProgress = 2 //the back end runs out to where the front stopped, well past the side of the screen
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + (prismRunOffDelay + prismRunOffDuration) / motionSpeed) {
            guard generation == prismShineGeneration, isPrismShining else { return }
            isPrismShining = false //every light is gone; the title keeps its rainbow
            withAnimation(.spring(response: 0.45, dampingFraction: 0.8).speed(motionSpeed)) {
                isPrismRainbowShown = true //opens its room, pushing the word left, and grows in where the burst left the word
            }
        }
    }

    private func stopPrismShineAndFade() {
        let generation = prismShineGeneration //the shine being stopped, not a new one — stopping never starts a fresh generation
        //The rainbow goes with the lights: the title is already turning or sliding away, and the next
        //showing of Prism has to open on the word alone. As the picker closes the title waits for the middle
        //card before it turns, so they wait with it rather than go while it's still facing the player.
        let wait = showingThemes ? 0 : MenuCardWheel.middleTurnDelay(reduceMotion: reduceMotion)
        withAnimation(.easeOut(duration: 0.3).speed(motionSpeed).delay(wait)) {
            prismLightOpacity = 0
            isPrismRainbowShown = false
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + wait + 0.3 / motionSpeed) {
            guard generation == prismShineGeneration else { return } //a new shine started before this fade finished
            isPrismShining = false
        }
    }
    

    private var mainSubtitle: some View {
        ZStack {
            winCounterFace

            priceFace
        }
        .modifier(GrowingFont(size: isExpanded ? expandedSubtitleSize : compactSubtitleSize, weight: .medium, design: .default))
        .geometryGroup() //the crown and the count move as one
        .padding(.top, isExpanded ? 6 : 0)
        .animation(.spring(response: 0.3, dampingFraction: 0.7).speed(motionSpeed), value: isExpanded)
        .scaleEffect(isExpanded ? 1.2 : 1)
        .turnsWithMiddleCard(showsThemes: showingThemes, showsPreview: deckPreview != nil)
        .task(id: previewHintDeck) {
            guard let deck = previewHintDeck else { return }
            try? await Task.sleep(for: previewHintDuration)
            guard !Task.isCancelled else { return } //swiped on to another theme, or out of the picker: the hint gets its full turn next time
            withAnimation(.snappy.speed(motionSpeed)) {
                _ = previewHintsSpent.insert(deck)
            }
        }
        // Here rather than on `priceLine`, whose identity changes with the kind of label (`priceLineRevision`).
        .task(id: showingRestore && !isRestoring) {
            guard showingRestore, !isRestoring else { return }
            try? await Task.sleep(for: restoreOfferDuration)
            guard !Task.isCancelled else { return } //tapped, or already put away by a swipe or leaving the picker
            withAnimation(.snappy.speed(motionSpeed)) {
                showingRestore = false
            }
        }
        .onChange(of: showingThemes) { _, isShowing in
            if !isShowing, !isRestoring { showingRestore = false } //a restore under way keeps its spinner
        }
    }

    /// The full deck on show in the open picker, whose hint is counting down — or nil.
    private var previewHintDeck: String? {
        showingThemes && isShowingPreviewHint ? activeTheme.logoCard : nil
    }
    
    private var winCounterFace: some View {
        ZStack {
            if hasCompletedOnboarding {
                winCountContent
                    .transition(.opacity)
            } else {
                onboardingSubtitle
                    .transition(.opacity)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .modifier(FlipOpacity(rotation: showingThemes ? 180 : 0))
        .accessibilityHidden(while: showingThemes)
    }

    private var winCountContent: some View {
        HStack(spacing: 4) { // Adjust spacing to move the crown closer/further from the text
            WinCrown()

            // Rolls only the letters that change — the count, and a plural's "s" — as PocketPoker's does.
            RollingCaption(text: String(localized: "\(availableGames[activeGameIndex].wins) Wins"),
                           animation: .snappy.speed(motionSpeed))
                .foregroundStyle(Self.lettering(shadow: Self.subtitleShadow))
        }
        .accessibilityElement(children: .ignore) //dont count the crown as a seperate element
        .accessibilityLabel(Text("\(availableGames[activeGameIndex].displayTitle) win count: \(availableGames[activeGameIndex].wins)", comment: "VoiceOver accessibility label that announces the win count for a specific game, e.g. 'Crazy 8s win count: 5'"))
    }

    private var onboardingSubtitle: some View {
        Text(hasDraggedCards ? "Tap a card to select a game" : "Drag the cards left or right")
            .foregroundStyle(Self.lettering(shadow: Self.subtitleShadow))
            .id(hasDraggedCards ? "onboarding.tap" : "onboarding.drag") //distinct id so SwiftUI animates the swap
            .transition(.asymmetric(
                insertion: .move(edge: .bottom).combined(with: .opacity),
                removal: .move(edge: .top).combined(with: .opacity)
            ))
            .accessibilityLabel(hasDraggedCards
                ? Text("Tap a card to select a game", comment: "VoiceOver accessibility label – onboarding hint shown after the user has dragged cards")
                : Text("Drag the cards left or right", comment: "VoiceOver accessibility label – initial onboarding hint to drag the card carousel"))
    }
    
    private var priceFace: some View {
        priceLine
            .foregroundStyle(Self.lettering(shadow: Self.subtitleShadow))
            .fixedSize(horizontal: true, vertical: false)
            .id(priceLineRevision) //a new identity only for a new kind of line, so nothing slides for a price that rolls or a label that's the same
            .transition(.asymmetric(
                insertion: .move(edge: themeTitleTransitionEdge).combined(with: .opacity),
                removal: .move(edge: themeTitleTransitionEdge == .trailing ? .leading : .trailing).combined(with: .opacity)
            ))
            .animation(.easeInOut.speed(motionSpeed), value: activeThemeIndex) //animates only on theme swipes — internal state toggles snap
            .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
            .modifier(FlipOpacity(rotation: showingThemes ? 0 : 180))
            .accessibilityHidden(!showingThemes)
            /*.accessibilityRepresentation {
                if showingThemes {
                    priceText // Feed VoiceOver the buttons only when the menu is actually open
                } else {
                    EmptyView() // Feed VoiceOver nothing. It cannot read what isn't there.
                }
            }*/
    }
    
    
    // MARK: - Mid Section
    private var midSection: some View {
        Spacer()
            .frame(maxWidth: .infinity)
            .overlay {
                GeometryReader { proxy in
                    let height = proxy.crease?.minY ?? proxy.size.height //half folded, an iPhone Duo has them over its crease
                    menuButtons(in: CGSize(width: proxy.size.width, height: height))
                }
                .wipedAway(byHandLifted: isInSubmenu, isHandLarge: isHandLarge)
                .accessibilityHidden(while: isTitleBarHidden)
            }
    }

    /// Whether Rules and Themes are level on one row, by the width the player's text size needs: past 515 points
    /// at the usual one, every language fits.
    private var buttonsShareRow: Bool { !isExpanded || containerWidth > 515 * scaledButtonUnit / 10 }

    /// Rules and Themes, placed from the size of the gap the title and the hand actually leave
    /// between them — never from the device. Messages hands an iPad extension a card that has
    /// nothing to do with the screen it's on (a phone-sized popover on an 11" and a 13" alike, in
    /// either orientation), so anything keyed off the idiom or `UIScreen` is only ever right on the
    /// one iPad it was tuned on. Everything here is a fraction of `size` instead, pinned so that on
    /// the phone it was designed for it lands a few points below where the old fixed paddings put it.
    ///
    /// Compact keeps the two buttons level on one row, and so does an expanded sheet with the width for
    /// it (an open iPhone Duo's). On a phone's they're too wide to share one, and are staggered: Rules
    /// above on the left, Themes below on the right.
    private func menuButtons(in size: CGSize) -> some View {
        let isStaggered = !buttonsShareRow
        //Staggered, both buttons hug a phone-width column, so a wide container centres them over the hand
        //rather than stranding one at each edge. It widens as they and the title grow.
        let column = isStaggered ? min(size.width, 440 * roomScale) : size.width
        let inset = isStaggered ? column * 0.1866 //75pt on a 402pt phone
            : isExpanded ? column * 0.06 : (showButtonShapes ? 10 : 25)
        //How far apart the two sit vertically, and how far the pair rides above the gap's centre (or, in
        //compact, hangs below it, clear of the line under the title). Only an offset: it never moves the hand.
        //The floor keeps them from ever stacking on top of each other in a very short container.
        let stagger = isStaggered ? max(size.height * 0.344, 85) : 0
        let lift = isStaggered ? -size.height * 0.034 : isExpanded ? -8 * (1 - uprightness) : (showButtonShapes ? 12 : 4)

        return ZStack {
            rulesButton
                .frame(maxWidth: .infinity, alignment: .leading)
                .geometryGroup() //the word on its way out goes along with the icon as the drawer moves (`movesInOnePiece`)
                .offset(y: lift - stagger / 2)

            customizationButton
                .frame(maxWidth: .infinity, alignment: .trailing)
                .geometryGroup()
                .offset(y: lift + stagger / 2)
        }
        .padding(.horizontal, inset)
        .frame(width: column)
        .frame(width: size.width, height: size.height)
    }

    private var rulesButton: some View {
        Button(action: {
            let impact = UIImpactFeedbackGenerator(style: .medium)
            impact.impactOccurred()
            if deckPreview != nil {
                closeDeckPreview() //back a step at a time: the deck to the themes, then the themes to the games
            } else if showingThemes {
                closeThemes()
            } else {
                showingRules = true
            }
        }) {
            HStack { // Groups the icon and text
                let currentIcon = showingThemes ? Image(systemName: "chevron.backward") : Image("colored.text.book.closed")
                let iconRenderSize = scaledButtonUnit * 7 // fixed render size; scaleEffect handles compact/expanded sizing
                currentIcon
                    .font(.system(size: iconRenderSize, weight: showingThemes ? .medium : .regular))
                    .frame(width: iconRenderSize, height: iconRenderSize)
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(
                        .white,            // Primary (Layer 1)
                        Color(white: 0.3), // Secondary (Layer 2)
                        Color.bookBrown // Tertiary (Layer 3)
                    )
                    .contentTransition(.symbolEffect(.replace))
                    .applyGradientSymbolColor()
                    .modifier(MenuIconShadow(drawnSize: iconRenderSize, size: buttonSize))

                ZStack(alignment: .leading) {
                    if showingThemes {
                        Text("Back")
                            .modifier(menuButtonFont)
                            .foregroundStyle(menuButtonWords)
                            .transition(
                                // Slides in from the right while fading
                                .move(edge: .trailing)
                                .combined(with: .opacity)
                            )
                    } else {
                        Text("Rules")
                            .modifier(menuButtonFont)
                            .foregroundStyle(menuButtonWords)
                            .transition(
                                // Slides out to the left and shrinks
                                .move(edge: .leading)
                                .combined(with: .opacity)
                                .combined(with: .scale(scale: 0.5, anchor: .leading))
                            )
                    }
                }
            }
            .fixedSize(horizontal: true, vertical: false)
            .padding(showButtonShapes ? (isExpanded ? EdgeInsets(top: 14, leading: 20, bottom: 14, trailing: 20) : EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16)) : EdgeInsets())
            .background(
                Group {
                    if showButtonShapes {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(.ultraThinMaterial)
                    }
                }
            )
            .contentShape(.rect) //the gap between the icon and the word takes taps too
        }
        .buttonStyle(.plain) //turns off the accessibility background showing the button shape we do this manually
        .accessibilityLabel(showingThemes
            ? Text("Back", comment: "VoiceOver accessibility label – back button to leave themes mode")
            : Text("Rules", comment: "VoiceOver accessibility label – opens the rules of the selected game"))
        .accessibilityAddTraits(.isButton)
    }
    
    private var customizationButton: some View {
        Button(action: {
            if !showingThemes { // Opening the themes menu
                let impact = UIImpactFeedbackGenerator(style: .medium)
                impact.impactOccurred()
                activeThemeIndex = selectedThemeIndex
                withAnimation(MenuCardWheel.handTurn.speed(motionSpeed)) {
                    showingThemes = true
                }
                Task { await store.loadProductsIfMissing() } // prices that failed to load get another try

            } else if deckPreview != nil { // Looking through a deck: shrink or enlarge its cards, as in a game
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                previewEnlarged.toggle()

            } else { // In themes mode: equip the active theme (handles win-lock, ownership, purchase, and already-selected)
                selectTheme(at: activeThemeIndex)
            }
        }) {
            HStack(spacing: 16) {
                ZStack(alignment: .leading) {
                    if !showingThemes {
                        Text("Themes")
                            .modifier(menuButtonFont)
                            .foregroundStyle(menuButtonWords)
                            .transition(
                                // Slides out from the left while fading
                                .move(edge: .leading)
                                .combined(with: .opacity)
                                .combined(with: .scale(scale: 0.5, anchor: .leading))
                            )
                    } else if deckPreview != nil {
                        previewSizeLabel
                            .modifier(menuButtonFont)
                            .foregroundStyle(menuButtonWords)
                            .transition(
                                .move(edge: .trailing)
                                .combined(with: .opacity)
                            )
                    } else {
                        Text("Select")
                            .modifier(menuButtonFont)
                            .foregroundStyle(menuButtonWords)
                            .transition(
                                // Slides out from the left while fading
                                .move(edge: .trailing)
                                .combined(with: .opacity)
                            )
                    }
                }
                
                
                let iconRenderSize = scaledButtonUnit * 7 // fixed render size; scaleEffect handles compact/expanded sizing
                Image(systemName: customizationIcon)
                    .font(.system(size: iconRenderSize, weight: showingThemes ? .semibold : .regular))
                    .frame(width: iconRenderSize, height: iconRenderSize)
                    .symbolRenderingMode(.multicolor)
                    .foregroundStyle(.white) //the preview's arrows have no color of their own, and would be black in light mode
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: selectedThemeIndex)
                    .applyGradientSymbolColor()
                    .modifier(MenuIconShadow(drawnSize: iconRenderSize, size: buttonSize))
                    .saturation(showingThemes && deckPreview == nil && (isThemeSelected || isActiveThemeWinLocked) ? 0 : 1) //after the shadow: inside its picture, the gray wears off
                
            }
            .fixedSize(horizontal: true, vertical: false)
            .padding(showButtonShapes ? (isExpanded ? EdgeInsets(top: 14, leading: 20, bottom: 14, trailing: 20) : EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16)) : EdgeInsets())
            .background(
                Group {
                    if showButtonShapes {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(.ultraThinMaterial)
                    }
                }
            )
            .contentShape(.rect) //the gap between the icon and the word takes taps too
        }
        .buttonStyle(.plain) //turns off the accessibility background showing the button shape
        .accessibilityLabel(deckPreview != nil
            ? previewSizeLabel
            : showingThemes
            ? Text("Select", comment: "VoiceOver accessibility label – confirm the highlighted theme selection")
            : Text("Themes", comment: "VoiceOver accessibility label – opens the theme picker"))
        .accessibilityAddTraits(.isButton)
    }
    
    
    private var customizationIcon: String {
        guard showingThemes else { return "paintpalette.fill" }
        guard deckPreview != nil else { return "checkmark.circle.fill" }
        // `CardSizeButton`'s: arrows in to shrink enlarged cards, arrows out to enlarge shrunk ones.
        return previewEnlarged ? "arrow.up.right.and.arrow.down.left" : "arrow.down.left.and.arrow.up.right"
    }

    /// What a tap on the preview's arrows does.
    private var previewSizeLabel: Text {
        CardSizeButton.tapText(enlarged: previewEnlarged)
    }


    // MARK: - Bottom Section
    private var bottomSection: some View {
        // One hand of cards, serving both carousels. Opening the theme picker turns it over in
        // place; it is never swapped for, or stacked on top of, a second set of cards.
        menuCardWheel
        //.zIndex(999) //keep the cards on top
        .frame(minWidth: 0, maxWidth: .infinity) //dont let the cards expand the zstack when they fan out — takes the container's width, NOT the screen's: on iPad Messages hosts us in a card far narrower than the screen, and sizing to the screen laid the whole menu out that wide behind it
        .scaleEffect(cardWheelScale)
        .offset(y: isExpanded ? (isInSubmenu ? -175 : 5) : 40) //40: in compact main menu
        .padding(isHandLarge ? EdgeInsets(top: 70, leading: 0, bottom: 30, trailing: 0) : EdgeInsets(top: 0, leading: 0, bottom: isOnSide ? 10 : 0, trailing: 0)) //a scale takes up no room: the top is how far up a large hand grows, which the buttons over it make way for, and the bottom keeps as much of its middle card on screen as an iPhone's
        .opacity(isCardWheelHidden ? 0 : 1)
        .accessibilityHidden(while: isCardWheelHidden)
    }

    /// Whether the hand has the height of a second row of buttons to itself: an expanded sheet's, with the width for
    /// them to share one. At an iPhone's size it was lost in the middle of an open iPhone Duo's.
    private var isHandLarge: Bool { isExpanded && buttonsShareRow }
    private var cardWheelScale: CGFloat { isExpanded ? (isHandLarge ? 2.1 : 1.4) : isOnSide ? 1.5 : 1.1 }

    private var menuCardWheel: some View {
        MenuCardWheel(
            games: availableGames,
            themes: themes,
            showingThemes: showingThemes,
            selectedThemeIndex: selectedThemeIndex,
            preview: deckPreview,
            previewEnlarged: previewEnlarged,
            visibleWidth: containerWidth / cardWheelScale,
            onActiveGameChange: { newIndex, newPosition, direction in // handle real-time mid-swipe updates
                if activeGameIndex != newIndex {
                    titleTransitionEdge = direction
                    withAnimation(.easeInOut(duration: 0.2).speed(motionSpeed)) {
                        activeGameIndex = newIndex
                        activeGamePosition = newPosition
                    }
                    if !hasCompletedOnboarding && !hasDraggedCards {
                        withAnimation(.easeInOut(duration: 0.4).speed(motionSpeed)) {
                            hasDraggedCards = true
                        }
                    }
                }
            },
            onActiveThemeChange: { newIndex, direction in
                if activeThemeIndex != newIndex {
                    themeTitleTransitionEdge = (direction == .trailing) ? .leading : .trailing
                    withAnimation(.easeInOut(duration: 0.2).speed(motionSpeed)) {
                        // One price rolls over into the next where it stands, and a line that says the same
                        // stays put. Anything else slides out for the next, as the titles do: "Tap to preview"
                        // for a price or a price for it, "Owned" for either. "Restore Purchases" too, whatever's
                        // next: rolled away part way through a swipe, it wobbled as the line centred itself again.
                        let offersRestore = showingRestore && !isRestoring
                        if offersRestore || priceLineKind(of: activeTheme) != priceLineKind(of: themes[newIndex]) { priceLineRevision += 1 }
                        if offersRestore { showingRestore = false }
                        activeThemeIndex = newIndex
                    }
                }
            },
            userSelectedGame: { index in // handle selecting a game
                // Must match `MenuCardWheel.selectionAnimation`. `hasSelectedGame` is
                // `activeSubmenu != nil`, so its binding has *already* set this in the same update,
                // inside the wheel's selection spring — this write only re-asserts it against the
                // wheel's own index. Two writes to one piece of state in one update means whichever
                // transaction the subtree ends up carrying decides how fast the hand lifts, and an
                // in-flight settle spring is enough to change which one that is. With a shorter
                // animation here the hand rose in 0.2s after a flick and 0.6s from rest, so the
                // fixed delay the title-bar fade then had (tuned for the slow case) left the menu
                // elements still on screen after the cards had swiped past them. Same animation
                // both sides, one speed either way. (The title is wiped by the hand itself now,
                // `HandWipe`, and has no delay to get wrong.)
                withAnimation(.spring(response: MenuCardWheel.riseResponse, dampingFraction: 0.7).speed(motionSpeed).startingFresh) {
                    activeSubmenu = availableGames[index].type
                }
                withAnimation(.linear(duration: 0.05).delay(0.12).speed(motionSpeed)) { //out of VoiceOver's reach a moment in. What's seen of the title going is `wipedAway`'s
                    isTitleBarHidden = true
                    if !hasCompletedOnboarding {
                        hasCompletedOnboarding = true
                    }
                }
                let speed = motionSpeed
                Task {
                    try? await Task.sleep(for: .seconds(MenuCardWheel.riseResponse / 2 / speed)) // half the rise's response, by when the hand is all but gone (scaled for reduce motion)
                    isCardWheelHidden = true //hide AFTER the animation to render the cards invisible so they dont clip in when transitioning between compact and expanded in the subview
                }
            },
            onThemeSelected: { selectedIndex in
                // Routes through the same endpoint as the Select button so activating the carousel
                // (VoiceOver) can't bypass the win-lock / ownership / purchase checks.
                selectTheme(at: selectedIndex)
            },
            onDeckPreviewed: { index in
                openDeckPreview(themes[index])
            },
            hasSelectedGame: Binding(
                get: { activeSubmenu != nil },
                set: { newValue in
                    if newValue {
                        activeSubmenu = availableGames[activeGameIndex].type
                    } else {
                        activeSubmenu = nil
                    }
                }
            )
        )
    }

    
    // MARK: - Menu helper functions

    /// Warms the asset cache for the theme picker's card backs.
    ///
    /// A card in the hand only builds its theme artwork once it has turned past edge-on, which is
    /// what keeps the picker's images out of memory until they're wanted — but it would otherwise
    /// put every first-time decode on the main thread at the exact midpoint of the flip, which is
    /// the one frame that can least afford it. Touching them once when the menu appears makes that
    /// midpoint a cache hit instead.
    private func preloadThemeArtwork() {
        let names = themes.map(\.logoCard)
        Task.detached(priority: .utility) {
            for name in names { _ = UIImage(named: name) }
        }
    }

    private func preloadWins() {
        for index in availableGames.indices {
            let title = availableGames[index].title
            availableGames[index].wins = WinTracker.shared.getWinCount(for: title)
        }
    }

    /// What a theme's price line says, for whether the next theme's line takes its place or carries it on
    /// (`priceLineRevision`). By what it says at the time: a full deck's hint and the price it rolls into are
    /// one line (`priceLine`), but it's the one showing that the next theme's has to follow.
    private enum PriceLineKind: Equatable {
        case previewHint, price, owned, winLock(Int), loading
    }

    private func priceLineKind(of theme: DeckTheme) -> PriceLineKind {
        if showsPreviewHint(for: theme) { return .previewHint }
        if let required = theme.requiredWins, WinTracker.shared.totalWins < required { return .winLock(required) }
        guard let productID = theme.productID, !store.isOwned(productID) else { return .owned }
        return store.displayPrice(for: productID) == nil ? .loading : .price
    }

    /// Single entry point for equipping a theme, shared by the Select button and VoiceOver
    /// activation. Enforces win-locks and IAP ownership before committing, and kicks off a
    /// purchase when the theme is paid and not yet owned.
    private func selectTheme(at index: Int) {
        let theme = themes[index]

        // Win-locked: reject with an error haptic.
        if let required = theme.requiredWins, WinTracker.shared.totalWins < required {
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            return
        }

        // Already the equipped theme: nothing to do.
        if index == selectedThemeIndex {
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            return
        }

        // Owned (or free — nil productID reads as owned): equip immediately.
        if store.isOwned(theme.productID) {
            commitThemeSelection(index: index)
            return
        }

        // Paid and not yet owned: purchase, then equip on success.
        if let productID = theme.productID {
            Task {
                let success = await store.purchase(productID)
                if success, themes[index].productID == productID {
                    commitThemeSelection(index: index)
                }
            }
        }
    }

    /// Leaves the theme picker without equipping anything, turning the menu back over onto the games.
    ///
    /// `activeThemeIndex` is deliberately reset *after* the flip rather than inside its transaction.
    /// The title is one ZStack holding both faces, rotated as a single plane, and both faces stay in
    /// the layout the whole time — ``FlipOpacity`` only changes what is drawn. So the plane's width is
    /// `max(game title, previewed theme title)`. Changing the previewed theme mid-turn therefore does
    /// two visible things at once: it retriggers ``themeTitleFace``'s sliding `.id` transition, and it
    /// resizes the rotating plane, which moves both the `.center` anchor the rotation turns about and
    /// the vanishing point `rotation3DEffect` derives from that size. The title reads as shoved
    /// sideways and lunging toward the viewer. Equipping a theme never showed this because
    /// ``commitThemeSelection(index:)`` moves `selectedThemeIndex` onto `activeThemeIndex`, so the
    /// previewed title never changes and the plane keeps one size for the whole turn.
    ///
    /// Waiting for the flip costs nothing: the theme face is cut at 90° of turn, so by the time this
    /// runs there is nothing on screen to see the swap. The same applies to the price line under the
    /// title, which flips with the same plane and resizes with the same index.
    ///
    /// The completion is guarded on `showingThemes` still being false when it actually runs. Without
    /// that, a fast reopen-and-preview before this spring has settled races it: this closure
    /// is scheduled once, at a fixed delay, against whatever `selectedThemeIndex` was at *call* time —
    /// it has no idea the user came back in and is now previewing a different card. It would land after
    /// that preview and silently overwrite `activeThemeIndex` back to the equipped theme, reading as the
    /// new preview flashing in and then reverting. Checking `showingThemes` at fire time (not just
    /// capturing it) makes the stale completion from an already-superseded close a no-op instead.
    private func closeThemes() {
        withAnimation(MenuCardWheel.handTurn.speed(motionSpeed)) {
            showingThemes = false
        } completion: {
            if !showingThemes {
                activeThemeIndex = selectedThemeIndex
            }
        }
    }

    /// Turns the picker's hand over into the deck's own cards, its card back in the middle into the joker.
    private func openDeckPreview(_ theme: DeckTheme) {
        guard deckPreview == nil else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        let preview = DeckPreview(of: theme)
        preview.preload()
        previewEnlarged = false //on the artwork, whatever a game would deal
        withAnimation(.spring(response: 0.6, dampingFraction: 0.8).speed(motionSpeed)) {
            deckPreview = preview
            previewHintsSpent.insert(theme.logoCard) //taken up: this deck's price has the line from here
        }
    }

    /// Turns the hand back over onto the themes, the previewed deck's still in the middle.
    private func closeDeckPreview() {
        withAnimation(.spring(response: 0.6, dampingFraction: 0.8).speed(motionSpeed)) {
            deckPreview = nil
        }
    }

    private func commitThemeSelection(index: Int) {
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
        withAnimation(.easeInOut(duration: 0.2).speed(motionSpeed)) {
            selectedThemeIndex = index
        }
        cardBackSelection.selectedName = themes[index].logoCard

        withAnimation(MenuCardWheel.handTurn.speed(motionSpeed)) { //send the user back to the main menu
            showingThemes = false
        }

    }

    /// The line under a theme's name: its price, which the first time on a full deck waits a moment behind "Tap to preview".
    /// The hint rolls up and out and the price up into its place, as the menu's captions do (`RollingCaption`),
    /// each about the line's middle (`RollingSwap`).
    private var priceLine: some View {
        RollingSwap(showsFirst: isShowingPreviewHint) {
            Button {
                openDeckPreview(activeTheme)
            } label: {
                Text("Tap to preview", comment: "Shown for a moment under a full deck's name in the theme picker, before its price: tapping its card turns the hand over into the deck's own cards")
            }
            .buttonStyle(.plain)
        } second: {
            priceText
        }
    }

    @ViewBuilder
    private var priceText: some View {
        let theme = activeTheme
        let isWinLocked = (theme.requiredWins.map { WinTracker.shared.totalWins < $0 }) ?? false
        let isOwned = !isWinLocked && (theme.productID == nil || store.isOwned(theme.productID!))
        Group {
            if isWinLocked, let required = theme.requiredWins {
                HStack(spacing: 4) {
                    Image(systemName: "lock.fill")
                    // Rolls only what differs between the two: "Win" and "game" stay put.
                    RollingCaption(text: required == 1 ? String(localized: "Win a game") : String(localized: "Win two games"),
                                   animation: .snappy.speed(motionSpeed))
                }
            } else if isOwned {
                Text("Owned") //single branch covers both free themes and paid-but-owned themes so SwiftUI sees no structural change between them
            } else if let productID = theme.productID {
                // The price rolls up into "Restore Purchases", that into its spinner and the spinner back
                // into the price, each as "Tap to preview" does into the price (`priceLine`).
                RollingSwap(showsFirst: !showingRestore) {
                    if let price = store.displayPrice(for: productID) {
                        let line = theme.isFullDeck ? String(localized: "\(price) - Full Deck") : String(localized: "\(price) - Card Back")
                        Button {
                            withAnimation(.snappy.speed(motionSpeed)) {
                                showingRestore = true
                            }
                        } label: {
                            // From one theme's price to the next, only what differs rolls: the 2 of "$2.99" into
                            // a 1, and "Full Deck" into "Card Back".
                            RollingCaption(text: line, animation: .snappy.speed(motionSpeed), byWord: true)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(verbatim: line)) //whole, however the caption is cut as it rolls
                    } else {
                        Text(verbatim: "—") // products still loading or fetch failed
                    }
                } second: {
                    RollingSwap(showsFirst: !isRestoring) {
                        Button {
                            let speed = motionSpeed
                            Task {
                                withAnimation(.snappy.speed(speed)) {
                                    isRestoring = true
                                }
                                await store.restore()
                                withAnimation(.snappy.speed(speed)) {
                                    showingRestore = false
                                } completion: {
                                    // Not before it has rolled off, or the spinner is the button again on its way.
                                    isRestoring = false
                                }
                            }
                        } label: {
                            Text("Restore Purchases").underline()
                        }
                        .buttonStyle(.plain)
                    } second: {
                        ProgressView()
                            .progressViewStyle(.circular)
                            .tint(.white)
                            .frame(height: 0) //drawn past it: a spinner is taller than the text, and would make the line so
                    }
                }
            }
        }
    }
    
    
    // MARK: - Submenu Pages
    //
    // One set of views for each game, compact and expanded: `SubmenuLayout` moves them from where they sit in
    // Messages' drawer to where they sit in the full sheet and back, on the animation the sheet's own change of
    // style is made in (`MessagesViewController.willTransition`).

    /// A game's page, coming up from below as the hand lifts off it.
    private func submenuPage<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(.offset(y: HostScreen.shared.sizeOrPhone.height / 2))
    }

    /// The back button: beside the page in the drawer, and turned to point down at it at the top of the sheet.
    private var submenuBackButton: some View {
        backButton
            .rotationEffect(.degrees(isExpanded ? -90 : 0))
            .submenuRole(.back)
    }

    /// Holds the picker's room in the compact page of a game that has no hand size to pick, and draws nothing.
    private var hiddenHandSizePicker: some View {
        handSizePicker
            .hidden()
            .submenuRole(.picker)
    }


    // MARK: - Gin Submenu
    private var ginSubmenuView: some View {
        submenuPage {
            SubmenuLayout(compact: .besidePicker, isExpanded: isExpanded, crease: crease, pose: pose) {
                submenuBackButton
                deckSection
                    .padding(.top, isExpanded ? 0 : 40)
                    .zIndex(999)
                    .submenuRole(.deck)
                startButton
                    .submenuRole(.start)
                handSizePicker
                    .submenuRole(.picker)
            }
        }
    }


    // MARK: - Crazy 8s Submenu
    private var crazy8sSubmenuView: some View {
        submenuPage {
            SubmenuLayout(compact: .besideDeck, isExpanded: isExpanded, crease: crease, pose: pose) {
                submenuBackButton
                deckSection
                    .padding(.top, isExpanded ? 0 : 50)
                    .rotationEffect(.degrees(isExpanded ? 0 : -10), anchor: .top)
                    .zIndex(999)
                    .submenuRole(.deck)
                startButton
                    .submenuRole(.start)
                hiddenHandSizePicker
            }
        }
    }


    // MARK: - Cribbage Submenu
    // No deck: New Game is centered, at the height it has beside the other games' decks, over a cradle of cards along the bottom.
    private var cribbageSubmenuView: some View {
        submenuPage {
            ZStack {
                SubmenuLayout(compact: .startAlone, isExpanded: isExpanded, crease: crease, pose: pose) {
                    submenuBackButton
                    startButton
                        .submenuRole(.start)
                    hiddenHandSizePicker
                }

                cardCradle(cardHeight: isExpanded ? 185 : 150, radius: isExpanded ? 300 : 262,
                           step: isExpanded ? 13 : 14, sunk: isExpanded ? 72 : 62)
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
        }
    }

    /// Five card backs hanging in an arc under New Game: the middle one lowest and upright, the others rising
    /// to each side and leaning in toward the button. `sunk` is how much of the middle card is below the bottom
    /// of the page, and `step` the degrees from one card to the next. They leave from the outside in, the
    /// middle one last, with the joker under it.
    private func cardCradle(cardHeight: CGFloat, radius: CGFloat, step: Double, sunk: CGFloat) -> some View {
        let dealOrder = [0, 4, 1, 3, 2]

        return ZStack {
            ZStack {
                Image(jokerCardName)
                    .resizable()
                    .aspectRatio(0.7, contentMode: .fit)
                    .frame(height: cardHeight)
                    .opacity(cardsAnimatedAway < 5 ? 0 : 1) //only the cards over it show until the last of them leaves
                    .animation(nil, value: cardsAnimatedAway) //there at once, under the card that is leaving

                sendBubble
            }

            ForEach(0..<5) { i in
                let rank = dealOrder.firstIndex(of: i) ?? 0
                let isAway = rank < cardsAnimatedAway
                let angle = Double(i - 2) * step
                let radians = angle * .pi / 180

                Image(cardBackSelection.selectedName)
                    .resizable()
                    .aspectRatio(0.7, contentMode: .fit)
                    .cardFoil(cardBackSelection.selectedName)
                    .frame(height: cardHeight)
                    .rotationEffect(.degrees(isAway ? angle : -angle))
                    .offset(x: isAway ? 0 : sin(radians) * radius,
                            //the distance sets the speed, as the time is fixed: this has a card off the compact page in about 0.3s, as in Golf
                            y: isAway ? -max(530, HostScreen.shared.sizeOrPhone.height * 0.6) : -(1 - cos(radians)) * radius)
                    .shadow(radius: 4, y: 3)
                    .opacity(rank < hiddenAnimatedAwayCards ? 0 : 1)
                    .zIndex(Double(-abs(i - 2))) //the middle card in front, as in the hand of games
            }
            .zIndex(1)
        }
        .offset(y: sunk)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(deckAccessibilityLabel)
        .accessibilityAddTraits(.isImage)
    }


    // MARK: - Deck Submenu
    // The page most games share: the deck-stack design, like Crazy 8s but upright. There's no hand-size picker; the hidden one only reserves its space.
    private var deckSubmenuView: some View {
        submenuPage {
            SubmenuLayout(compact: .besideDeck, isExpanded: isExpanded, crease: crease, pose: pose) {
                submenuBackButton
                deckSection
                    .padding(.top, isExpanded ? 0 : 40)
                    .zIndex(999)
                    .submenuRole(.deck)
                startButton
                    .submenuRole(.start)
                hiddenHandSizePicker
            }
        }
    }


    // MARK: - Spades Submenu
    // The upright deck stack: 4 players and 13 cards are fixed, so there's no hand-size picker.
    private var spadesSubmenuView: some View {
        deckSubmenuView
    }


    // MARK: - Hearts Submenu
    // Same upright deck stack as Spades: 4 players and 13 cards are fixed, so there's no hand-size picker.
    private var heartsSubmenuView: some View {
        deckSubmenuView
    }


    // MARK: - Euchre Submenu
    // Same upright deck stack as Spades and Hearts: 4 players and 5 cards are fixed, so there's no hand-size picker.
    private var euchreSubmenuView: some View {
        deckSubmenuView
    }


    // MARK: - Idiot Submenu
    // Same upright deck stack as Spades, Hearts and Euchre: the seat count comes from
    // the chat, not a hand-size picker, so there's nothing to pick.
    private var idiotSubmenuView: some View {
        deckSubmenuView
    }


    // MARK: - Scopa Submenu
    // Same upright deck stack as the other seat-count games: 2-4 players come from the chat, and
    // the 3-card hand is fixed, so there's nothing to pick.
    private var scopaSubmenuView: some View {
        deckSubmenuView
    }


    // MARK: - Whot Submenu
    // Same upright deck stack as the other seat-count games: 2-5 players come from the chat, and
    // the hand size is fixed, so there's nothing to pick.
    private var whotSubmenuView: some View {
        deckSubmenuView
    }


    // MARK: - Yaniv Submenu
    // Same upright deck stack as the other seat-count games: 2-5 players come from the chat, and
    // the starting hand size is fixed, so there's nothing to pick.
    private var yanivSubmenuView: some View {
        deckSubmenuView
    }


    // MARK: - Golf Submenu
    private var golfSubmenuView: some View {
        submenuPage {
            SubmenuLayout(compact: .startOverDeck, isExpanded: isExpanded, crease: crease, pose: pose) {
                submenuBackButton
                golfDeckGrid
                    .padding(.top, isExpanded ? 0 : 80)
                    .zIndex(999)
                    .submenuRole(.deck)
                startButton
                    .submenuRole(.start)
            }
        }
    }

    private var golfDeckGrid: some View {
        let verticalSpacing: CGFloat = 20
        let horizontalSpacing: CGFloat = 25
        
        return VStack(spacing: verticalSpacing) {
            ForEach(0..<2, id: \.self) { row in
                HStack(spacing: horizontalSpacing) {
                    ForEach(0..<3, id: \.self) { col in
                        
                        let i = (row * 3) + col
                        let animationRank = golfAnimationOrder.firstIndex(of: i) ?? 0
                        let isAnimated = animationRank < cardsAnimatedAway
                        let isHidden = animationRank < hiddenAnimatedAwayCards
                        
                        ZStack {
                            if animationRank == 5 {
                                Image(jokerCardName)
                                    .resizable()
                                    .aspectRatio(0.7, contentMode: .fit)
                                    .frame(height: 150)
                                
                                Group {
                                    Image(systemName: "bubble.left.fill")
                                        .font(.system(size: 50))
                                        .offset(x: 40, y: -80)
                                        .foregroundColor(.white)
                                        .shadow(radius: 5)
                                    
                                    Image(systemName: "arrow.up.circle.fill")
                                        .font(.system(size: 30))
                                        .offset(x: 40, y: -85)
                                        .symbolRenderingMode(.palette)
                                        .foregroundStyle(.white, Color(uiColor: .systemBlue))
                                }
                                .opacity(cardsAnimatedAway < 7 ? 0 : 1)
                                .scaleEffect(isBubblePulsating ? 1.05 : 1.0)
                                .onChange(of: cardsAnimatedAway) { _, newValue in
                                    if newValue == 8 {
                                        if (activeSubmenu == .golf) {
                                            withAnimation(.easeInOut(duration: 0.8).speed(motionSpeed).repeatForever(autoreverses: true)) {
                                                isBubblePulsating = true
                                            }
                                        }
                                    }
                                }
                                .onDisappear {
                                    isBubblePulsating = false // resets the state so it can animate again next time!
                                }
                            }
                            
                            let cardHeight: CGFloat = 150
                            let cardWidth: CGFloat = cardHeight * 0.7

                            // Math to collapse the 3x2 grid inward to a single central point
                            // Col 0 moves right, Col 2 moves left. Row 0 moves down, Row 1 moves up.
                            let convergeX = CGFloat(1 - col) * (cardWidth + horizontalSpacing)
                            let convergeY = CGFloat(0.5 - Double(row)) * (cardHeight + verticalSpacing)

                            // Calculate the general upward shift to hit the middle of the screen
                            let verticalShiftToCenter = -(HostScreen.shared.sizeOrPhone.height / 2)
                            let targetRotation = Double(col - 1) * -45.0
                            
                            // The animating card back
                            Image(cardBackSelection.selectedName)
                                .resizable()
                                .aspectRatio(0.7, contentMode: .fit)
                                .frame(height: cardHeight)
                                .rotationEffect(isAnimated ? Angle(degrees: targetRotation) : Angle(degrees: 0))
                                .offset(
                                    x: isAnimated ? convergeX : 0,
                                    y: isAnimated ? verticalShiftToCenter + convergeY : 0
                                )
                                .shadow(radius: 4, y: 3)
                                .opacity(isHidden ? 0 : 1)
                        }
                    }
                }
            }
        }
    }
    
    
    // MARK: - Submenu Layout Components
    private var backButton: some View {
        Button(action: {
            isCardWheelHidden = false
            withAnimation(.easeInOut(duration: 0.2).speed(motionSpeed)) {
                activeSubmenu = nil
            }
            withAnimation(.linear(duration: 0.05).delay(0.1).speed(motionSpeed)) { // Back in VoiceOver's reach. The hand shows the title again on its way down (`wipedAway`)
                isTitleBarHidden = false
            }
            let speed = motionSpeed
            Task {
                try? await Task.sleep(nanoseconds: UInt64(200_000_000.0 / speed))
                cardsAnimatedAway = 0
                hiddenAnimatedAwayCards = 0
                golfAnimationOrder = [0, 1, 2, 3, 5].shuffled() + [4]
            }
        }) {
            Image(systemName: "chevron.backward")
                .font(.title3.weight(.bold))
                .foregroundColor(.primary)
                .padding(14)
                .background(.ultraThinMaterial, in: Circle()) // Liquid glass effect!
                .shadow(color: .black.opacity(0.15), radius: 5, x: 0, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Back", comment: "VoiceOver accessibility label – back button to return to the main menu"))
        .accessibilityAddTraits(.isButton)
        .accessibilityInputLabels([
            Text("Back", comment: "Voice Control input label – back button"),
            Text("Back to main menu", comment: "Voice Control input label – back button alternative phrasing"),
            Text("Dismiss", comment: "Voice Control input label – back / dismiss button"),
            Text("Exit", comment: "Voice Control input label – back / exit button"),
            Text("Left Arrow", comment: "Voice Control input label – the chevron icon on the back button"),
        ])
    }
    
    /// The joker's reminder to press Messages' Send button, once a few games have been made past the last card.
    private var sendBubble: some View {
        Group {
            Image(systemName: "bubble.left.fill")
                .font(.system(size: 50))
                .offset(x: 40, y: -80)
                .foregroundColor(.white)
                .shadow(radius: 5)

            Image(systemName: "arrow.up.circle.fill")
                .font(.system(size: 30))
                .offset(x: 40, y: -85)
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, Color(uiColor: .systemBlue))
        }
        .rotationEffect(.degrees(activeSubmenu == .crazy8s ? 10 : 0), anchor: .top)
        .opacity(cardsAnimatedAway < 6 ? 0 : 1)
        .scaleEffect(isBubblePulsating ? 1.05 : 1.0)
        .onChange(of: cardsAnimatedAway) { _, newValue in
            if newValue == 7 {
                if (activeSubmenu == .ginRummy || activeSubmenu == .crazy8s || activeSubmenu == .cribbage || activeSubmenu == .spades || activeSubmenu == .hearts || activeSubmenu == .euchre || activeSubmenu == .idiot || activeSubmenu == .scopa || activeSubmenu == .whot || activeSubmenu == .yaniv) {
                    withAnimation(.easeInOut(duration: 0.8).speed(motionSpeed).repeatForever(autoreverses: true)) {
                        isBubblePulsating = true
                    }
                }
            }
        }
        .onDisappear {
            isBubblePulsating = false // resets the state so it can animate again next time!
        }
    }

    private var deckAccessibilityLabel: Text {
        cardsAnimatedAway >= 5
            ? Text("Joker card", comment: "VoiceOver accessibility label for the joker card image revealed after the deck animates away")
            : Text("Deck of cards", comment: "VoiceOver accessibility label for the deck-of-cards image in the submenu")
    }

    private var deckSection: some View {
        ZStack {
            Image(jokerCardName)
                .resizable()
                .aspectRatio(0.7, contentMode: .fit)
                .frame(height: viewModel.presentationStyle == .expanded ? 200 : 150)
            
            sendBubble
            
            ForEach(0..<5) { i in
                Image(cardBackSelection.selectedName)
                    .resizable()
                    .aspectRatio(0.7, contentMode: .fit)
                    .cardFoil(cardBackSelection.selectedName)
                    .frame(height: viewModel.presentationStyle == .expanded ? 200 : 150) // Make cards bigger in expanded!
                    .rotationEffect(i >= 5 - cardsAnimatedAway ? Angle(degrees: 45) : Angle(degrees: 0))
                    .offset(x: i >= 5 - cardsAnimatedAway ? 225 : CGFloat(-i) * 3,
                            y: i >= 5 - cardsAnimatedAway ? -450 : CGFloat(-i) * 3)
                    .shadow(radius: i == 0 ? 8 : 4, y: 3) // 0 is the bottom card
                    .opacity(i >= 5 - hiddenAnimatedAwayCards ? 0 : 1)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(deckAccessibilityLabel)
        .accessibilityAddTraits(.isImage)
    }
    
    /// The New Game button, or in its place what the game needs when this conversation is too small for it.
    @ViewBuilder
    private var startButton: some View {
        if availableGames[activeGameIndex].type.minimumChatSize > viewModel.chatSize {
            playersNeededNotice
        } else {
            newGameButton
        }
    }

    /// Spades, Hearts and Euchre seat four: in a smaller conversation there is nobody to fill the table.
    private var playersNeededNotice: some View {
        Text("Needs 4 players", comment: "Shown in place of the New Game button for a four-player game (Spades, Hearts, Euchre) when the conversation has fewer than four people")
            .modifier(GrowingFont(size: isExpanded ? 40 : 28, weight: .bold))
            .foregroundColor(.white.opacity(0.7))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 15).fill(Color.black.opacity(0.3)))
            .overlay(RoundedRectangle(cornerRadius: 15).stroke(Color.white.opacity(0.15), lineWidth: 2))
            .accessibilityHint(Text("Start this game in a group conversation.", comment: "VoiceOver accessibility hint for the notice that a game needs four players"))
    }

    private var newGameButton: some View {
        Button(action: {
            let speed = motionSpeed
            DispatchQueue.global(qos: .userInitiated).async {
                let selectedGameType = availableGames[activeGameIndex].type
                onStartGame(selectedGameType, handSize)
                DispatchQueue.main.async {
                    if cardsAnimatedAway == (activeSubmenu == .golf ? 5 : 4) { //the last card over the joker is about to leave
                        jokerBaseName = MenuJoker.next()
                    }
                    //`startingFresh`, or a tap soon after the page opens throws the card off the deck at once: the spring the page came
                    //up on is still settling, long after it looks still, and the throw would carry on from its clock.
                    withAnimation(.spring(duration: 0.8).startingFresh) { //animaiton ignores speed modifier. the game being created in the text field does not slow down
                        cardsAnimatedAway += 1
                    }
                    if cardsAnimatedAway <= 5 {
                        SoundManager.instance.playCardDeal()
                    }
                    if (activeSubmenu == .golf && cardsAnimatedAway == 6) {
                        SoundManager.instance.playCardDeal()
                    }
                    Task { //wait exactly 0.7 seconds then hide the card instantly at the destination so we dont see it animating away
                        try? await Task.sleep(nanoseconds: UInt64(700_000_000.0 / speed))
                        await MainActor.run {
                            hiddenAnimatedAwayCards += 1
                        }
                    }
                }
            }
        }) {
            Text("New Game")
                .modifier(GrowingFont(size: isExpanded ? 40 : 28, weight: .bold))
                .multilineTextAlignment(.center) //two lines in a language too long for the room beside the deck
                .foregroundColor(.white)
                .scaleEffect(isPulsating ? 1.05 : 1.0)
                .animation(cardsAnimatedAway < 7
                           ? .easeInOut(duration: 0.8).speed(motionSpeed).repeatForever(autoreverses: true)
                           : .default,
                    value: isPulsating
                )
                .onAppear {
                    isPulsating = true
                }
                .onChange(of: cardsAnimatedAway) { _, newValue in
                    if newValue >= (activeSubmenu == .golf ? 8 : 7) {
                        isPulsating = false
                    }
                }
                .onDisappear {
                    isPulsating = false
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .background(
                    ZStack {
                        RoundedRectangle(cornerRadius: 15).fill(Color.black.opacity(0.3)).offset(y: 4) //depth layer
                        RoundedRectangle(cornerRadius: 15).fill(LinearGradient(colors: [Color(white: 0.3), Color(white: 0.1)], startPoint: .top, endPoint: .bottom)) //main button body
                    }
                )
                .overlay(RoundedRectangle(cornerRadius: 15).stroke(Color.white.opacity(0.2), lineWidth: 2))
                .shadow(color: .black.opacity(0.2), radius: 5, x: 5, y: 5)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("New Game", comment: "VoiceOver accessibility label – button that starts a new game and attaches it to the message"))
        .accessibilityInputLabels([
            Text("New Game", comment: "Voice Control input label – new game button"),
            Text("New", comment: "Voice Control input label – new game button shorthand"),
            Text("Create Game", comment: "Voice Control input label – new game button alternative phrasing"),
            Text("Start Game", comment: "Voice Control input label – new game button alternative phrasing"),
            Text("Play", comment: "Voice Control input label – new game button shorthand"),
        ])
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(Text("Attaches the game to your message so you can send it.", comment: "VoiceOver accessibility hint describing what the New Game button does"))
    }
    
    private var handSizePicker: some View {
        VStack(spacing: 40) {
            Text("Hand Size:")
                .modifier(GrowingFont(size: isExpanded ? 30 : 20, weight: .semibold))
                .foregroundStyle(Self.lettering(shadow: Self.subtitleShadow))
                .accessibilityAddTraits(.isHeader)
            
            HStack(spacing: 30) {
                cardOption(selectedHandSize: 7, imageName: card7Image, tilt: -8) //left card
                cardOption(selectedHandSize: 10, imageName: card10Image, tilt: 8) //right card
            }
        }
        .onAppear {
            card7Image = "7\(suits.randomElement() ?? "Hearts")"
            card10Image = "10\(suits.randomElement() ?? "Spades")"
        }
    }
    
    @ViewBuilder
    private func cardOption(selectedHandSize: Int, imageName: String, tilt: Double) -> some View {
        let isSelected = (handSize == selectedHandSize)
        let suit = imageName.replacingOccurrences(of: String(selectedHandSize), with: "") //for edge case accessibility addressing
        
        Group {
            if cardBackSelection.drawsFronts, let card = Card(imageName: imageName) {
                FittedCardFace(card: card, style: .of(back: cardBackSelection.selectedName))
                    .frame(height: 150)
            } else {
                Image(cardBackSelection.themedFrontName(for: imageName))
                    .resizable()
                    .aspectRatio(0.7, contentMode: .fit)
                    .frame(height: 150)
                    .cornerRadius(8)
            }
        }
            .shadow(color: isSelected ? .white.opacity(0.5) : .black.opacity(0.3), radius: isSelected ? 15 : 5)
            .rotationEffect(.degrees(tilt))
            .offset(x: tilt * -2)
            // ANIMATION LOGIC:
            .scaleEffect(isSelected ? 1.1 : 1) // Selected is bigger, non-selected is shorter
            .zIndex(isSelected ? 2 : 1)
            .offset(y: isSelected ? -15 : 15)     // Selected goes up, non-selected goes down
            .brightness(isSelected ? 0 : -0.2)    // Dim the non-selected card slightly
            .onTapGesture {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.6).speed(motionSpeed)) {
                    handSize = selectedHandSize
                }
            }
            // ACCESSIBILITY MODIFIERS:
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore) // Ignore default image reading
            .accessibilityLabel(Text("\(selectedHandSize) cards", comment: "VoiceOver accessibility label for a hand-size option card, e.g. '7 cards'")) // What VoiceOver reads
            .accessibilityInputLabels([
                Text("\(selectedHandSize)"),
                Text("\(selectedHandSize) cards", comment: "Voice Control input label – hand-size option, e.g. '7 cards'"),
                Text("\(selectedHandSize) of \(suit)", comment: "Voice Control input label – hand-size option matching the displayed card, e.g. '7 of Hearts'"),
            ]) // What Voice Control listens for
            .accessibilityAddTraits(.isButton) // Tells the system it's clickable
            .accessibilityAddTraits(isSelected ? .isSelected : []) // Announces the visual state
    }
}

/// Places the eagle along its pass: turns one 0-to-1 progress into a position on a very shallow swoop —
/// in from off the right a little above the band it crosses, down to that band dead center, then back up
/// and out the left. Only the height is shaped here; progress maps straight onto the horizontal travel,
/// so the eagle crosses at one constant speed however the swoop is tuned.
///
/// Each half is a parabola, and both meet the center flat, so the dip bottoms out smoothly instead of
/// creasing. Their sizes are written as the height the eagle sits at while crossing the *edge of the
/// screen*, not at the ends of its travel: the travel runs a little past each edge, so the tallest,
/// steepest part of each parabola is always off-screen and the numbers here would overstate the swoop
/// if they were read as its extremes.
private struct EagleGlide: GeometryEffect {
    var progress: Double
    let screenWidth: CGFloat

    /// Heights, in points, at which the eagle crosses each edge of the screen. Small on purpose — the
    /// swoop should read as a drift rather than a dive. The exit sits a little above the entrance so the
    /// pass finishes climbing away, instead of just returning to the height it came in at.
    private static let entryRise: CGFloat = 10
    private static let exitRise: CGFloat = 14

    /// How far past each side of the screen the pass starts and ends: just enough to hide the eagle, so it
    /// shows up as soon as its flight begins and is gone as soon as it ends.
    static let sideMargin: CGFloat = 40
    /// Half the horizontal travel: from just off the right edge to center.
    private var travelExtent: CGFloat { screenWidth / 2 + Self.sideMargin }
    /// Where the edge of the screen falls along that travel, as a fraction of it.
    private var edgeFraction: CGFloat { (screenWidth / 2) / travelExtent }

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let position = 1 - 2 * CGFloat(progress) //+1 off the right at the start, -1 off the left at the end
        let rise = position > 0 ? Self.entryRise : Self.exitRise //taller half on the way out
        let edges = position / edgeFraction //1 as it crosses an edge of the screen, 0 dead center
        return ProjectionTransform(CGAffineTransform(
            translationX: position * travelExtent,
            y: -rise * edges * edges //negative is up: highest at the ends, level with the band in the middle
        ))
    }
}

/// One straight band of light for the Prism title — the beam going into the word, or one stripe of the
/// burst coming out of it — cut square at both ends.
///
/// It's laid out on the word and draws outside that frame: the band runs left to right from `from` to `to`,
/// points from the frame's leading edge. Its edges are measured at that edge as fractions of the title's
/// height below its middle, and drop `slope` points per point travelled. `progress` is where the front of
/// the light has got to along the run (0 at `from`, 1 at `to`); the light is `pulse` runs long, so its back
/// trails that far behind — animating `progress` from 0 to `1 + pulse` sends a pulse all the way through,
/// while a `pulse` past 1 keeps the band lit right back to where it started.
private struct PrismLightBand: Shape {
    let from: CGFloat
    let to: CGFloat
    let top: CGFloat
    let bottom: CGFloat
    let topSlope: CGFloat
    let bottomSlope: CGFloat
    var progress: Double
    let pulse: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let head = min(progress, 1)
        let tail = min(max(progress - pulse, 0), 1)
        guard head > tail else { return path }
        let start = rect.minX + from
        let end = rect.minX + to
        func x(_ t: Double) -> CGFloat { start + CGFloat(t) * (end - start) }
        func y(_ edge: CGFloat, _ slope: CGFloat, _ x: CGFloat) -> CGFloat {
            rect.midY + edge * rect.height + slope * (x - rect.minX)
        }
        let back = x(tail), front = x(head)
        path.move(to: CGPoint(x: back, y: y(top, topSlope, back)))
        path.addLine(to: CGPoint(x: front, y: y(top, topSlope, front)))
        path.addLine(to: CGPoint(x: front, y: y(bottom, bottomSlope, front)))
        path.addLine(to: CGPoint(x: back, y: y(bottom, bottomSlope, back)))
        path.closeSubpath()
        return path
    }
}

/// Places the koi along its leap: turns one 0-to-1 progress into a position and the heading to match, so
/// the fish banks into each curve rather than sliding along it flat.
///
/// The jump is two quadratic Beziers with the apex between them, off the top of the screen: the first
/// carries the fish from the left edge up and out, the second brings it back in further right and down
/// to the waterline, where it swims off to the right. Progress arrives linear and is eased *inside* each
/// arc — decelerating on the way up, accelerating on the way down — which is what makes the two halves
/// read as one thrown arc rather than two unrelated passes.
private struct KoiArc: GeometryEffect {
    var progress: Double
    let screenWidth: CGFloat
    /// Offset that puts the fish clear of the top of the screen — negative, i.e. upwards.
    let exitY: CGFloat

    private static let gapShare: Double = 0.02  //coasting over the apex, entirely off-screen
    private static let leapShare: Double = (1 - gapShare) / 2 //the climb and the dive split the rest evenly
    private static var diveStart: Double { leapShare + gapShare }
    /// How sharply each arc eases. Kept mild on purpose: the steeper the ease, the more of the run the
    /// fish spends crawling through the off-screen ends of its arcs instead of visibly crossing the screen.
    private static let easeExponent: Double = 1.4
    /// How far past the side of the screen each arc starts and ends, so the fish is fully hidden there.
    private static let sideMargin: CGFloat = 35
    /// How far *past* the center each arc carries before it turns around, as a fraction of the screen
    /// width. The two arcs therefore overlap horizontally, above the top edge where none of it shows.
    /// What the eye tracks isn't where an arc ends but where the fish crosses that edge, and the two
    /// move in opposite directions as this grows: the climb goes out further right, the dive comes back
    /// further left.
    ///
    /// Those two crossings coincide at about 0.05 — the fish then vanishes and returns on the same spot.
    /// Above that they trade places, so it returns to the *left* of where it left: at the value set here
    /// that's a ~105pt backwards step, taken at the very top of the screen. That's the deliberate trade —
    /// a wider, later exit and an earlier entrance, bought with that step — and it buys no extra
    /// on-screen time, so this constant is purely about where the crossings sit.
    ///
    /// Far enough out that the arcs now intersect *below* the top edge rather than above it, which is
    /// what makes the visible shape an X rather than a peak: the fish leaves the frame still climbing
    /// and comes back already falling, so the apex it's arcing over is never actually on screen.
    private static let apexOverlap: CGFloat = 0.20
    /// How far along each arc its control point sits. High, so the fish tracks the waterline on the way
    /// in and then whips up steeply as it leaves, rather than drifting across on a lazy diagonal.
    private static let controlBias: CGFloat = 0.70

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    /// Where along the leap the fish's center is `margin` points short of the left edge: a leap starts
    /// there so the fish is in sight at once, already moving, rather than setting out from rest off-screen.
    static func entryProgress(screenWidth: CGFloat, margin: CGFloat = 26) -> Double {
        let arc = KoiArc(progress: 0, screenWidth: screenWidth, exitY: 0).leapArc //its x doesn't depend on the height
        let target = -screenWidth / 2 - margin
        var low: CGFloat = 0, high: CGFloat = 1
        for _ in 0..<30 { //the climb only ever moves right, so halving finds the crossing
            let mid = (low + high) / 2
            if arc.point(at: mid).x < target { low = mid } else { high = mid }
        }
        return pow(Double(low), 1 / easeExponent) * leapShare //undoes the climb's easing in `segment`
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let (arc, t) = segment(at: progress)
        let position = arc.point(at: t)
        //A GeometryEffect's transform is applied in the view's own space, whose origin is its top-left
        //corner, so the rotation is sandwiched between a move to the fish's center and back — otherwise
        //it would swing the fish around that corner instead of turning it in place.
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let transform = CGAffineTransform.identity
            .translatedBy(x: position.x, y: position.y)
            .translatedBy(x: center.x, y: center.y)
            .rotated(by: arc.heading(at: t))
            .translatedBy(x: -center.x, y: -center.y)
        return ProjectionTransform(transform)
    }

    /// Which arc the fish is on at `progress`, and how far along it is once eased. The coast over the
    /// apex parks it at the end of the climb, which is already off-screen, so nothing shows during it.
    ///
    /// The easing runs the way it does because the apex is off-screen: what's actually on screen is the
    /// fish powering up out of the water and, later, hitting it again and gliding away. So the climb
    /// accelerates and the descent slows, and the projectile's own deceleration into the apex and fall
    /// back out of it happen out of frame, in the arcs' eased ends.
    private func segment(at progress: Double) -> (Bezier, CGFloat) {
        if progress < Self.leapShare {
            let u = progress / Self.leapShare
            return (leapArc, CGFloat(pow(u, Self.easeExponent))) //builds speed as it drives up and out
        }
        if progress < Self.diveStart {
            return (leapArc, 1)
        }
        let u = min((progress - Self.diveStart) / (1 - Self.diveStart), 1)
        return (diveArc, CGFloat(1 - pow(1 - u, Self.easeExponent))) //sheds it again against the water
    }

    /// Up and out: enters level with the water off the left edge, banks upward, and crosses the top of
    /// the screen dead center, carrying a little past it before the arc ends. The control point sits back
    /// at the waterline so the fish swims in flat before the curve lifts it — the bend *is* the leap.
    private var leapArc: Bezier {
        let start = CGPoint(x: -screenWidth / 2 - Self.sideMargin, y: 0)
        let end = CGPoint(x: screenWidth * Self.apexOverlap, y: exitY)
        return Bezier(start: start,
                      control: CGPoint(x: start.x + (end.x - start.x) * Self.controlBias, y: 0),
                      end: end)
    }

    /// Down and away: starts back past center, comes down through the top edge dead center nose-first,
    /// then flattens out into the water and swims off the right edge. Point for point `leapArc` run
    /// backwards — mirrored endpoints, same control bias measured from the far end — so the two together
    /// are one symmetric jump, and the fish reappears exactly where it went out.
    private var diveArc: Bezier {
        let start = CGPoint(x: -screenWidth * Self.apexOverlap, y: exitY)
        let end = CGPoint(x: screenWidth / 2 + Self.sideMargin, y: 0)
        return Bezier(start: start,
                      control: CGPoint(x: end.x - (end.x - start.x) * Self.controlBias, y: 0),
                      end: end)
    }

    /// Quadratic Bezier — one smooth bend, and cheap enough to differentiate for the heading every frame.
    private struct Bezier {
        let start: CGPoint
        let control: CGPoint
        let end: CGPoint

        func point(at t: CGFloat) -> CGPoint {
            let inverse = 1 - t
            return CGPoint(
                x: inverse * inverse * start.x + 2 * inverse * t * control.x + t * t * end.x,
                y: inverse * inverse * start.y + 2 * inverse * t * control.y + t * t * end.y
            )
        }

        /// Angle of the curve's tangent in radians — the direction the fish is actually travelling.
        func heading(at t: CGFloat) -> CGFloat {
            let dx = 2 * (1 - t) * (control.x - start.x) + 2 * t * (end.x - control.x)
            let dy = 2 * (1 - t) * (control.y - start.y) + 2 * t * (end.y - control.y)
            return atan2(dy, dx)
        }
    }
}

// MARK: - Init & Helper structs/classes
class MenuViewModel: ObservableObject { //tracks presentation style and chat type
    @Published var presentationStyle: MSMessagesAppPresentationStyle
    @Published var is1v1: Bool //true in a 1-on-1 chat (or when texting yourself for testing); false in a group chat
    @Published var chatSize: Int //how many people are in the conversation, the player included (2 when texting yourself): a game that needs more isn't offered

    init(presentationStyle: MSMessagesAppPresentationStyle, is1v1: Bool = true, chatSize: Int = 2) {
        self.presentationStyle = presentationStyle
        self.is1v1 = is1v1
        self.chatSize = chatSize
    }
}

/// The width a menu title takes on one line in the menu's title font (`.largeTitle`, semibold, serif) at a
/// Dynamic Type size. Worked out from the text with UIKit rather than read back from SwiftUI's layout, so
/// ``MainMenuView``'s title fit is known before the title's first frame, with no frame drawn at the wrong
/// size. Each title is measured once per text size.
@MainActor
private enum TitleMetrics {
    private static var widths: [String: CGFloat] = [:]

    static func width(of text: String, at size: DynamicTypeSize) -> CGFloat {
        let key = "\(size)|\(text)"
        if let width = widths[key] { return width }
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(size))
        let pointSize = UIFont.preferredFont(forTextStyle: .largeTitle, compatibleWith: traits).pointSize
        let semibold = UIFont.systemFont(ofSize: pointSize, weight: .semibold)
        let font = semibold.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: pointSize) } ?? semibold
        let width = ceil((text as NSString).size(withAttributes: [.font: font]).width)
        widths[key] = width
        return width
    }
}

/// The haze at the top of the menu, fading out below the title: pale in light mode, darker in dark mode.
///
/// It's a painted fade, not a material. The felt under it never moves, and blurred it's one flat color, so
/// these are the colors `.ultraThinMaterial` makes of it. The material itself would be worked out again on
/// every frame that something moves over it, as the title does when the cards flip.
private struct TitleHaze: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let haze = colorScheme == .dark
            ? Color(red: 40/255, green: 99/255, blue: 75/255)
            : Color(red: 109/255, green: 168/255, blue: 144/255)
        LinearGradient(colors: [haze, haze.opacity(0)], startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
    }
}

/// A theme whose title ends in an emoji that keeps turning into others while the theme is on show in the
/// picker, and glows a color of its own: Enchanted's fox into woodland animals, Tarot's crystal ball into
/// the four tarot suits.
private struct TitleShapeshift {
    let logoCard: String
    /// The emoji the title is written with; every pass opens on it.
    let lead: String
    let others: [String]
    /// Whether each pass runs `others` in a fresh random order rather than as listed.
    let shuffles: Bool
    /// Whether the title's own emoji comes back between passes (Enchanted's fox) or only opens the first
    /// one (Tarot's crystal ball, after which the four suits go round on their own).
    let leadReturns: Bool
    let glow: Color

    /// One pass of the shapeshift: the title's own emoji first — on the opening pass always, after that
    /// only if it `leadReturns` — then the others.
    func cycle(opening: Bool = true) -> [String] {
        (opening || leadReturns ? [lead] : []) + (shuffles ? others.shuffled() : others)
    }

    static func of(_ logoCard: String) -> TitleShapeshift? {
        [enchanted, tarot].first { $0.logoCard == logoCard }
    }

    static let enchanted = TitleShapeshift(
        logoCard: "cardBackEnchanted",
        lead: "🦊",
        others: {
            var animals = ["🦡", "🦌", "🐺", "🦫", "🦉", "🦆", "🐻", "🦝", "🐰", "🦨"]
            if #available(iOS 17.4, *) { animals.append("🫎") } //the moose glyph only ships from 17.4 on; older systems would draw a missing-glyph box instead
            return animals
        }(),
        shuffles: true,
        leadReturns: true,
        glow: Color(red: 255/255, green: 209/255, blue: 89/255).opacity(0.8)) //golden yellow

    static let tarot = TitleShapeshift(
        logoCard: "cardBackTarot",
        lead: "🔮",
        others: ["🪄", "🏆", "⚔️", "🪙"], //the suits in their tarot order: wands, cups, swords, pentacles
        shuffles: false,
        leadReturns: false,
        glow: Color(red: 180/255, green: 110/255, blue: 255/255).opacity(0.9)) //violet; a touch stronger than the gold's 0.8, since violet is the darker color
}

struct MenuGame: Identifiable {
    let id = UUID()
    var type: GameType
    /// Stable English identifier — used as the localization key and as the WinTracker/Game Center
    /// key. NOT for display; use ``displayTitle`` for anything shown to the player.
    var title: String
    var wins: Int = 0
    /// The rules a Crazy 8s message is played by, where the card stands for that message (`UpdateNoticeView`)
    /// rather than for the player's own region.
    var crazy8sVariant: Crazy8sVariant? = nil

    /// The player-facing title. For Crazy 8s and Idiot this follows the region's rule variant
    /// (Crazy 8s / Mau-Mau / Switch, Idiot / Vändtia); other games resolve their localized `title`.
    var displayTitle: String {
        switch type {
        case .crazy8s: return (crazy8sVariant ?? .forCurrentRegion()).displayName
        case .idiot:   return IdiotVariant.forCurrentRegion().displayName
        // "Hearts" and "Spades" as catalog keys are the suits' words in card names, which many languages inflect
        // or number differently from the game ("Cœur" against "Cœurs", "Пик" against "Пики").
        case .hearts:  return HeartsManager.gameName
        case .spades:  return SpadesManager.gameName
        default:       return String(localized: String.LocalizationValue(title))
        }
    }

    /// The localized title-text overlay for this card. Localization is handled inside the asset
    /// catalog, so the asset name is fixed per game type. Crazy 8s and Idiot additionally swap the
    /// text image to match the region's rule variant (Crazy 8s also swaps ``artName``).
    var titleTextName: String {
        switch type {
        case .ginRummy: return "ginRummyTitleText"
        case .golf:     return "golfTitleText"
        case .cribbage: return "cribbageTitleText"
        case .spades:   return "spadesTitleText"
        case .hearts:   return "heartsTitleText"
        case .euchre:   return "euchreTitleText"
        case .idiot:    return IdiotVariant.forCurrentRegion() == .vandtia ? "vandtiaTitleText" : "idiotTitleText"
        case .scopa:    return "scopaTitleText"
        case .whot:     return "whotTitleText"
        case .yaniv:    return "yanivTitleText"
        case .crazy8s:
            switch crazy8sVariant ?? .forCurrentRegion() {
            case .crazy8s:     return "crazy8sTitleText"
            case .mauMau:      return "mauMauTitleText"
            case .irishSwitch: return "switchTitleText"
            case .pesten:      return "pestenTitleText"
            }
        case .unknown:  return ""
        }
    }

    /// The art overlay for this card. Gin Rummy and Golf always use their single art. Crazy 8s swaps
    /// to the knight art whenever the creator's region plays a non–Crazy 8s variant (Mau-Mau in the
    /// German-speaking regions and Brazil, Switch in the UK/Ireland) and uses the spider art otherwise.
    var artName: String {
        switch type {
        case .ginRummy: return "ginRummyArt"
        case .golf:     return "golfArt"
        case .cribbage: return "cribbageArt"
        case .spades:   return "spadesArt"
        case .hearts:   return "heartsArt"
        case .euchre:   return "euchreArt"
        case .idiot:    return "idiotArt"
        case .scopa:    return "scopaArt"
        case .whot:     return "whotArt"
        case .yaniv:    return "yanivArt"
        case .crazy8s:  return (crazy8sVariant ?? .forCurrentRegion()) == .crazy8s ? "crazy8sSpiderArt" : "crazy8sKnightArt"
        case .unknown:  return ""
        }
    }

    /// The composited logo card — `blankCard` base + art overlay + localized title text, baked once
    /// into a single flattened bitmap (see ``GameLogoCard``) and cached.
    var logoImage: UIImage { GameLogoCard.image(for: self) }
}

/// Bakes each game's main-menu title card from separate asset-catalog layers — a shared `blankCard`
/// base, a game-specific art overlay, and a localized title-text overlay — into one flattened `UIImage`.
///
/// This keeps the asset catalog small: one shared base, one art layer, and one localizable text layer
/// per game, instead of a fully pre-rendered card image for every supported language. Flattening the
/// layers up front also means SwiftUI draws a single bitmap rather than compositing a `ZStack` of
/// images on the GPU every frame while the card wheel animates.
enum GameLogoCard {
    /// Baked cards keyed by title-text asset name (unique per game). The region-resolved art and the
    /// locale-resolved title are both fixed for the life of the session, so caching by game is stable.
    private static var cache: [String: UIImage] = [:]

    /// The shared, un-localized base layer every card is drawn on top of.
    private static let baseCardName = "blankCard"

    static func image(for game: MenuGame) -> UIImage {
        if let cached = cache[game.titleTextName] { return cached }
        let baked = bake(artName: game.artName, titleTextName: game.titleTextName)
        cache[game.titleTextName] = baked
        return baked
    }

    /// Bakes the cards of `games` that haven't been yet, off the main thread, so they're ready before a swipe
    /// brings them round. Baked as it comes to the middle, a card holds up the frame it's first on.
    @MainActor static func prepare(_ games: [MenuGame]) {
        let missing = games.filter { cache[$0.titleTextName] == nil }
        Task.detached(priority: .userInitiated) {
            for game in missing {
                let baked = bake(artName: game.artName, titleTextName: game.titleTextName)
                await MainActor.run {
                    if cache[game.titleTextName] == nil { cache[game.titleTextName] = baked }
                }
            }
        }
    }

    private static func bake(artName: String, titleTextName: String) -> UIImage {
        // Bottom-to-top draw order: base card, art overlay, then the localized title text on top.
        let layerNames = [baseCardName, artName, titleTextName]
        let layers = layerNames.compactMap { UIImage(named: $0) }

        // All layers are authored at the same pixel dimensions, so the base defines the canvas.
        guard let base = layers.first else { return UIImage() }

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = base.scale   // preserve the source artwork's native scale
        format.opaque = false       // cards have rounded, transparent corners

        let renderer = UIGraphicsImageRenderer(size: base.size, format: format)
        return renderer.image { _ in
            let rect = CGRect(origin: .zero, size: base.size)
            for layer in layers {
                layer.draw(in: rect)
            }
        }
    }
}
