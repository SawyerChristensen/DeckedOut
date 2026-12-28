//
//  MenuCardWheel.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 2/17/26.
//

import SwiftUI

/// The main menu's hand of cards — one hand, serving both carousels.
///
/// There are 21 card slots and they never move, are never rebuilt, and are never swapped for another
/// set. Scrolling changes which content each slot carries; opening the theme picker turns the whole
/// hand over (see ``MenuFlipCard``) and changes which *carousel* the slots read from. That is the
/// whole model.
///
/// This used to be two wheels — this one and a `ThemeCardWheel` — stacked in a `ZStack`, each with
/// its own 21 cards, its own centre index, its own drag gesture and its own settle spring, with the
/// transition done by fading one out and the other in at the halfway point of a shared rotation.
/// Three things were wrong with that and none of them were fixable by tuning:
///
/// * Two hands with different item counts and different centre indices fan out differently, so the
///   card you were looking at was never quite where its replacement appeared. They could not be made
///   to line up, because they were not the same cards.
/// * Which artwork was on screen depended on a wheel-level opacity cutoff, two more inside every
///   card, and 21 rotations all crossing 90° on the same frame. Anything left mid-flight by a swipe
///   broke that agreement and put the wrong face on screen.
/// * Re-centring the theme carousel on the equipped theme meant *moving* a wheel, which had to be
///   hidden inside the flip, which is what made the cards either side of a swipe misbehave.
///
/// With one hand, the first is impossible by construction, the second lives inside a single
/// `Animatable` card, and the third is an integer (`themeOffset`) rather than a movement.
struct MenuCardWheel: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection
    private var motionSpeed: Double { Self.motionSpeed(reduceMotion: reduceMotion) }
    private static func motionSpeed(reduceMotion: Bool) -> Double { reduceMotion ? 0.4 : 1.0 } //animations run at 40% speed (2.5x slower) when Reduce Motion is enabled
    @ObservedObject private var currentTheme = CurrentTheme.shared

    let games: [MenuGame]
    let themes: [DeckTheme]
    /// Which carousel the hand is currently showing. Turning this over is the menu → themes flip.
    let showingThemes: Bool
    /// The equipped theme. The picker re-centres on it every time it opens.
    let selectedThemeIndex: Int
    /// The full deck dealt into the hand, or nil while the hand shows the themes. Setting it turns the
    /// hand over into the deck's cards, the middle one into its joker; clearing it turns them back.
    let preview: DeckPreview?
    let previewEnlarged: Bool
    /// How much of the hand's width is on screen, in the hand's own points: what a turn sweeps across.
    let visibleWidth: CGFloat

    var onActiveGameChange: (Int, Edge) -> Void // (gameIndex, direction the new title enters from)
    var onActiveThemeChange: (Int, Edge) -> Void // (themeIndex, direction the new title enters from)
    var userSelectedGame: (Int) -> Void
    var onThemeSelected: (Int) -> Void
    /// A tap on a full deck's card in the picker, which previews the deck. Any other theme's card only turns
    /// over to its joker and back (`peek`), so a tap on a card never selects or buys: that's Select's.
    var onDeckPreviewed: (Int) -> Void
    @Binding var hasSelectedGame: Bool //should get triggered at the same time userSelectedGame is called

    // MARK: - Geometry

    private let restingCardWidth: CGFloat = 140
    private let restingSpacing: CGFloat = -95
    private var cardWidth: CGFloat { hasSelectedGame ? 175 : restingCardWidth }
    private var cardHeight: CGFloat { hasSelectedGame ? 250 : 200 }
    private var spacing: CGFloat { hasSelectedGame ? -30 : restingSpacing }
    /// Pixels of scroll per slot, and the conversion between `position` and `.offset(x:)`.
    ///
    /// Pinned to the resting geometry rather than the live one. The wheel is only ever scrolled
    /// while it is at rest — `allowsHitTesting` goes off the moment a game is picked — so this is
    /// the number every scroll already ran at, but pinning it means the widening the selection
    /// brings (45pt per slot to 145) cannot rescale a position that is still in flight.
    private var stepWidth: CGFloat { restingCardWidth + restingSpacing }
    /// The fan the hand holds at rest. Selecting a game *adds* `selectionFanBoost` on a separate
    /// modifier rather than widening this one — see `selectionLift` for why that split matters.
    private let restingFanAngle: Double = 10
    /// Extra fan the cards take on as they rise into the submenu, on top of `restingFanAngle`.
    private let selectionFanBoost: Double = 6
    /// How far the hand travels up and off screen when a game is selected.
    ///
    /// This, `selectionFanBoost` and the card size/spacing changes are the *only* things the
    /// selection animates, and each of them lives on a modifier the settle spring never touches.
    /// That separation is deliberate: SwiftUI springs preserve velocity when they're retargeted
    /// mid-flight, so folding the lift into the same `.offset(y:)` the flick settle is already
    /// animating made a tap during the settle launch the hand with whatever speed the settle
    /// happened to be carrying — the "fans up MUCH faster than if I wait" case. On its own
    /// modifier the lift always starts from rest, so the fan-up runs at one speed every time.
    static let selectionLift: CGFloat = -500
    private let visibleCount = 21 // Number of card slots in the hand

    // MARK: - State

    @State private var currentCenterIndex: Int = 0 //which slot is centred; shared by both carousels
    @State private var previousVirtualIndex: Int = 0 // Tracks previous slot so we can determine swipe direction
    @State private var isDragging = false
    @GestureState private var dragTranslation: CGFloat = 0 //to track the drag amount while it's happening.
    @State private var animatedOffset: CGFloat = 0 // Animated offset for flick momentum — decays to 0 as the cards settle

    /// Slot → games index. Re-based when the picker closes so the game the player was on comes back
    /// under the centre slot without the hand having to travel back to where it started.
    @State private var gameOffset: Int = 0
    /// Slot → themes index. Re-based when the picker opens so the equipped theme lands under the
    /// centre slot. This is all "re-centre on the selected theme" costs now: one integer, changed
    /// while the hand is still square-on to the games side and no card is reading a theme index yet.
    @State private var themeOffset: Int = 0
    /// The game that was centred when the picker opened, so closing it can re-base back onto it.
    @State private var gameIndexBeforeThemes: Int = 0

    /// Whether the hand is turned over into `dealtPreview`, and the slot → card offset within it. These
    /// follow `preview` in one update of their own (see its `onChange`), so the turn never starts on
    /// cards that are still to be dealt.
    @State private var showingPreview = false
    @State private var previewOffset: Int = 0
    /// The last deck previewed, kept after `preview` is cleared: the cards still show it until they've
    /// turned past edge-on.
    @State private var dealtPreview: DeckPreview?
    /// How many times each slot's card has been turned over by a tap on it as the joker. Never reset: a slot
    /// deals another card after an odd number of turns just as well (`MenuFlipCard.jokerFlip`).
    @State private var jokerTurns: [Int: Int] = [:]

    /// The slot whose card is showing its joker, from the tap until it has turned back; whether it's to be
    /// turned over at the moment; and what's on its other side.
    @State private var peekedSlot: Int?
    @State private var isPeekTurned = false
    @State private var peekName = ""
    @State private var peekTask: Task<Void, Never>?

    /// Asks for 120Hz while the whole hand turns over (`handTurnDuration`).
    @State private var fullFrameRate = FullFrameRate()

    // MARK: - Carousel mapping

    /// Wraps any slot index — which runs off in both directions forever — into a real array index.
    private func wrap(_ index: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return ((index % count) + count) % count
    }

    private func gameIndex(for slot: Int) -> Int { wrap(slot + gameOffset, count: games.count) }
    private func themeIndex(for slot: Int) -> Int { wrap(slot + themeOffset, count: themes.count) }

    private func previewItem(for slot: Int) -> DeckPreview.Item? {
        guard let items = dealtPreview?.items else { return nil }
        return items[wrap(slot + previewOffset, count: items.count)]
    }

    private var activeGameIndex: Int { gameIndex(for: currentCenterIndex) }
    private var activeThemeIndex: Int { themeIndex(for: currentCenterIndex) }
    private var activeGameTitle: String { games[activeGameIndex].displayTitle }
    /// The theme's name in the player's language, as the title shows it (less its emoji): `title` is only
    /// the catalog key, which is the English name.
    private var activeThemeTitle: String { String(localized: String.LocalizationValue(themes[activeThemeIndex].title)) }

    /// What the centre card is, for VoiceOver.
    private var activeCardName: String {
        guard let preview else { return showingThemes ? activeThemeTitle : activeGameTitle }
        return previewItem(for: currentCenterIndex)?.spokenName ?? String(localized: String.LocalizationValue(preview.theme.title))
    }

    private var continuousIndex: Double { Double(currentCenterIndex) - (Double(dragTranslation) / stepWidth) - (Double(animatedOffset) / stepWidth) }
    private var activeIndex: Int { Int(round(continuousIndex)) }

    /// The slots the hand is made of.
    private var visibleVirtualIndices: [Int] {
        let half = visibleCount / 2
        return Array((currentCenterIndex - half)...(currentCenterIndex + half))
    }

    /// The card's height in the resting fan, and *only* that.
    ///
    /// Nothing about the selection may be folded in here — not the lift, and not the flattening of
    /// the arc either. This modifier is the settle spring's; a card off the centre is arcing under
    /// it whenever the hand is moving, so any selection value read from here is a target swapped on
    /// a spring that is already in flight, and SwiftUI hands the replacement the velocity it had.
    /// That is the same trap `selectionLift` describes, and it caught this offset for longer: the
    /// arc used to collapse to 0 here on selection, which meant the outer cards — the only ones with
    /// an arc to collapse — inherited the settle's velocity and rose faster after a flick than from
    /// rest, while the centre card, sitting at `distance ≈ 0` with no arc and so no spring in
    /// flight, rose at the same speed either way. The flattening now rides out with the lift.
    private func getCurrentYOffset(for distance: Double) -> CGFloat {
        return abs(distance * 20)
    }

    /// Notifies the parent with the real index in whichever carousel is showing, and the swipe
    /// direction based on slot movement.
    private func notifyActiveChange(for slot: Int) {
        let direction: Edge = slot > previousVirtualIndex ? .trailing : .leading
        previousVirtualIndex = slot
        if preview != nil {
            return //scrolling through a deck's cards: the theme on show is still that deck's
        } else if showingThemes {
            onActiveThemeChange(themeIndex(for: slot), direction)
        } else {
            onActiveGameChange(gameIndex(for: slot), direction)
        }
    }

    /// A drag's horizontal travel toward the trailing edge, which is the way the slots run and the way
    /// `.offset(x:)` counts. A drag is measured left to right in every language, so in a right-to-left one
    /// it's turned round here, or the hand runs away from the finger.
    private func trailingTravel(_ translation: CGSize) -> CGFloat {
        layoutDirection == .rightToLeft ? -translation.width : translation.width
    }

    // MARK: - Animation

    /// The one spring every wheel movement settles on, however it was started.
    ///
    /// It has to be the same spring the `.animation(_:value: dragTranslation)` modifier below uses.
    /// A flick changes `dragTranslation` (to zero) in the same update `moveWheel` runs in, so that
    /// modifier takes over the subtree and its spring is what the settle actually runs at — while a
    /// tap on an off-centre card, or a Voice Control scroll, changes no `dragTranslation` and runs
    /// at whatever `moveWheel` asked for. With two different springs the hand visibly settled at
    /// two different speeds depending on how it was nudged.
    private var settleAnimation: Animation {
        .interactiveSpring(response: 0.4, dampingFraction: 0.8).speed(motionSpeed)
    }

    /// How long the hand takes to rise into a submenu, as its spring's response: the number to turn for
    /// a slower or a quicker launch. The menu's own half of the rise (`MainMenuView`'s `userSelectedGame`)
    /// and the moment the hand is hidden once it's gone are both worked out from it.
    static let riseResponse: Double = 0.7
    /// The way back down is left quicker than the way up: it's only the menu coming back.
    private static let returnResponse: Double = 0.6

    /// The spring the hand rises into a submenu on (`rising`), or comes back down on.
    ///
    /// `startingFresh`, so the rise is the same rise whether the hand has been at rest or is a second
    /// into settling from its way back down. The spring from the way down is still running then, long
    /// after the hand has stopped to the eye, and a rise merged into it started some frames sooner than
    /// one from rest: ahead of everything else the tap set off. `HandWipe` takes this same animation to
    /// hide the title as the cards cross it.
    static func selectionAnimation(reduceMotion: Bool, rising: Bool) -> Animation {
        .spring(response: rising ? riseResponse : returnResponse, dampingFraction: 0.7)
            .speed(motionSpeed(reduceMotion: reduceMotion))
            .startingFresh
    }

    /// For the selection as it stands: read once it's changed, this is the spring for the way it's going.
    private var selectionAnimation: Animation {
        Self.selectionAnimation(reduceMotion: reduceMotion, rising: hasSelectedGame)
    }

    /// The spring each card turns over on when the whole hand does: onto the themes, on from them into a
    /// deck's cards, and back out of either. The title turns on it with the middle card (`turnsWithMiddleCard`).
    /// The buttons (`MainMenuView`) change on it as the picker opens and closes, but straight away, as they're
    /// what was tapped.
    static let handTurn: Animation = .spring(response: 0.8, dampingFraction: 0.7)

    /// How long after the first card on screen the last one starts, when the hand turns over from one side to
    /// the other. Turned over from the middle out it has half as far to go, at the same pace.
    private static let sweepDuration: Double = 0.4

    /// How long the whole hand takes to turn over, to the eye: the last card starts by the end of the sweep,
    /// and a second into `handTurn` it's within half a degree of where it's going.
    private var handTurnDuration: Double { (Self.sweepDuration + 1) / motionSpeed }

    /// How many cards either side of the middle one are on screen. The ones past that turn along with the
    /// last that is, so a sweep never starts (or is still going) out of sight.
    private var visibleReach: Int {
        (1...visibleCount / 2).last { place in
            // A card out here is under the one before it but for its outer edge and its top, so it's on
            // screen if the inner corner of its top is.
            let lean = Double(place) * restingFanAngle * .pi / 180
            let corner = Double(place) * stepWidth - restingCardWidth / 2 * cos(lean) + cardHeight / 2 * sin(lean)
            return corner < visibleWidth / 2
        } ?? 1
    }

    /// `handTurn` for one card of the hand as it all turns over between the games and the themes, card by card
    /// across the screen: from the trailing side on the way in (`forward`), which is the side the Themes
    /// button is on, and from the leading side on the way back. In a right-to-left language SwiftUI
    /// lays the hand out and turns its cards the other way round, so going by slot mirrors the sweep to match.
    ///
    /// `startingFresh`, or the sweep is only there the first time: turned over again within a couple of
    /// seconds of turning back, each card's turn was merged into its last one, whose clock was already
    /// past the delay, and the whole hand went over at once.
    private func handTurnAnimation(for slot: Int, forward: Bool) -> Animation {
        let placesAlong = slot - currentCenterIndex
        let placesIn = visibleReach + (forward ? -placesAlong : placesAlong)
        let progress = min(max(Double(placesIn) / Double(2 * visibleReach), 0), 1)
        return Self.turnAnimation(at: progress, reduceMotion: reduceMotion)
    }

    /// `handTurn` for one card of the hand as it turns over into a deck's cards, or back: from the middle out
    /// to both sides at once, since the middle card is the one that was tapped.
    private func previewTurnAnimation(for slot: Int) -> Animation {
        let placesOut = min(abs(slot - currentCenterIndex), visibleReach)
        return Self.turnAnimation(at: Double(placesOut) / Double(2 * visibleReach), reduceMotion: reduceMotion)
    }

    /// `handTurn` for the card that's this far along the sweep: 0 for the first, 1 for the last.
    private static func turnAnimation(at progress: Double, reduceMotion: Bool) -> Animation {
        handTurn
            .delay(progress * sweepDuration)
            .speed(motionSpeed(reduceMotion: reduceMotion))
            .startingFresh
    }

    /// The middle card's turn between the games and the themes. There are as many cards on screen on one side
    /// of it as on the other, so it's half way through the sweep however many that is, and whichever way the
    /// hand is turning.
    static func middleTurnAnimation(reduceMotion: Bool) -> Animation {
        turnAnimation(at: 0.5, reduceMotion: reduceMotion)
    }

    /// The middle card's turn into a deck's joker, or back: it goes first (`previewTurnAnimation`).
    static func middlePreviewTurnAnimation(reduceMotion: Bool) -> Animation {
        turnAnimation(at: 0, reduceMotion: reduceMotion)
    }

    /// How long after the tap the middle card starts to turn, between the games and the themes.
    static func middleTurnDelay(reduceMotion: Bool) -> Double {
        sweepDuration / 2 / motionSpeed(reduceMotion: reduceMotion)
    }

    // MARK: - Peek

    private var peekAnimation: Animation {
        .spring(response: 0.6, dampingFraction: 0.75).speed(motionSpeed)
    }

    /// Turns the centre card over to its theme's joker, and back a moment later. No other card moves.
    private func peek() {
        guard peekedSlot != currentCenterIndex else { return } //it's turned over already, or on its way back
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        isPeekTurned = false //for a card swiped away while it was turned over, which is face down by now
        peekedSlot = currentCenterIndex
        peekName = themes[activeThemeIndex].nextPeekFront()
        withAnimation(peekAnimation) {
            isPeekTurned = true
        }
        endPeek(after: 1.2)
    }

    private func endPeek(after seconds: Double) {
        peekTask?.cancel()
        peekTask = Task {
            try? await Task.sleep(for: .seconds(seconds / motionSpeed))
            guard !Task.isCancelled else { return }
            if activeIndex == peekedSlot {
                withAnimation(peekAnimation) {
                    isPeekTurned = false
                }
                try? await Task.sleep(for: .seconds(0.5 / motionSpeed))
                guard !Task.isCancelled else { return }
            }
            // A card no longer in the middle is face down, with its back on both sides once the joker is
            // off it: it's put straight without an animation, and nothing is seen to turn.
            isPeekTurned = false
            peekedSlot = nil
        }
    }

    /// Turns the joker in the middle of a deck's preview over to the deck's other one, black to red or back.
    /// The deck's other cards are only there to be looked at.
    private func turnJokerOver() {
        guard case .joker = previewItem(for: currentCenterIndex) else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        withAnimation(peekAnimation) {
            dealtPreview?.turnJokerOver()
            jokerTurns[currentCenterIndex, default: 0] += 1
        }
    }

    /// Helper function to programmatically move the wheel
    private func moveWheel(by shift: Int, dragOffset: CGFloat = 0) {
        let newIndex = currentCenterIndex + shift
        animatedOffset = dragOffset + (CGFloat(shift) * stepWidth)
        currentCenterIndex = newIndex

        withAnimation(settleAnimation) {
            animatedOffset = 0
        }
        notifyActiveChange(for: newIndex)
    }

    private func selectCentredGame() {
        withAnimation(Self.selectionAnimation(reduceMotion: reduceMotion, rising: true)) {
            hasSelectedGame = true
        }
        userSelectedGame(activeGameIndex) //parent view should handle exact parent view changes
    }

    // MARK: - Position

    /// Re-runs the hand on every frame of a scroll, with the in-between value of the wheel's
    /// position.
    ///
    /// This is `MenuFlipCard`'s trick one level up, and for the same reason. Without it, a scroll
    /// evaluates the hand exactly once — at the position the wheel is *going* to end at — and
    /// SwiftUI is left to spring each card from the arc height it was drawn at to the arc height it
    /// will have. That is 21 vertical springs, one per card, running alongside the horizontal one
    /// and answerable to nothing. Springs keep their velocity when they are retargeted, so swiping
    /// left and right quickly pumps every one of those springs: each flick retargets them mid-swing
    /// and hands them the speed they already had. Tap while that energy is still in the hand and it
    /// adds straight into the fan-up, because it is pointed the same way — up. The centre card sits
    /// where the arc is flat, has no vertical spring of its own to pump, and so was the one card
    /// that always rose at the right speed.
    ///
    /// With the arc read off `position` instead, there is one spring in the wheel and it is
    /// horizontal. The arc, the fan angle, which card is face up and the scroll offset are all
    /// derived from that single number in the same evaluation — nothing vertical is animating on
    /// its own, so there is no vertical velocity to bank and none to leak into the rise.
    private struct WheelPosition<Content: View>: View, Animatable {
        var position: Double
        @ViewBuilder var content: (Double) -> Content

        var animatableData: Double {
            get { position }
            set { position = newValue }
        }

        var body: some View { content(position) }
    }

    // MARK: - Body

    var body: some View {
        WheelPosition(position: continuousIndex) { position in
            HStack(spacing: spacing) {
                ForEach(visibleVirtualIndices, id: \.self) { slot in
                    let distance = Double(slot) - position
                    // Read off the settled position, not the live one, so a flick turns the card it
                    // is heading for face up as it comes in — rather than flipping every card it
                    // passes on the way. Dragging is unaffected either way: `continuousIndex` tracks
                    // the finger, so mid-drag these are the same number.
                    let isCenter = abs(Double(slot) - continuousIndex) < 0.5 // If distance is between -0.5 and 0.5, it's the primary card right now
                    let yOffset = getCurrentYOffset(for: distance)

                    MenuFlipCard(
                        // Only the centre card is turned face up; the rest of the hand is face down.
                        spin: isCenter ? 0 : 180,
                        // The same for every card, each getting there in its own time (`handTurnAnimation`) and
                        // swapping its artwork when it's edge-on itself. Negative so the hand turns the
                        // same way the header title does (`mainTitle` rotates to -180 on the way into the
                        // picker): right on the way in, back left on the way out.
                        menuFlip: showingThemes ? -180 : 0,
                        previewFlip: showingPreview ? -180 : 0,
                        // Lets go as the picker closes, on the same animation (`handTurnAnimation`), so the
                        // turn back to the joker's card back and the turn back to the game are one movement.
                        peekFlip: slot == peekedSlot && isPeekTurned && showingThemes ? -180 : 0,
                        jokerFlip: Double(jokerTurns[slot, default: 0]) * -180,
                        jokerTurns: jokerTurns[slot, default: 0],
                        game: games[gameIndex(for: slot)],
                        themeBackName: themes[themeIndex(for: slot)].logoCard,
                        equippedBackName: currentTheme.selectedName,
                        previewItem: previewItem(for: slot),
                        preview: dealtPreview,
                        previewEnlarged: previewEnlarged,
                        peekName: peekName,
                        cardHeight: cardHeight,
                        lean: distance * (restingFanAngle + (hasSelectedGame ? selectionFanBoost : 0))
                    )
                    .animation(handTurnAnimation(for: slot, forward: showingThemes), value: showingThemes)
                    .animation(previewTurnAnimation(for: slot), value: showingPreview)
                    .zIndex(Double(visibleCount) - abs(distance))
                    // Resting fan — owned by the drag/flick settle.
                    .rotationEffect(.degrees(distance * restingFanAngle))
                    .offset(y: yOffset)
                    // Selection — its own modifiers, so the fan-up never inherits the settle's velocity.
                    // Cancelling `yOffset` here rather than zeroing it above is what keeps that true:
                    // this offset is a flat 0 the whole time the hand is at rest, whatever the settle is
                    // doing to the arc, so the rise always starts from a standstill.
                    .rotationEffect(.degrees(hasSelectedGame ? distance * selectionFanBoost : 0))
                    .offset(y: hasSelectedGame ? Self.selectionLift - yOffset : 0)
                    .onTapGesture {
                        if slot == currentCenterIndex {
                            if preview != nil {
                                turnJokerOver()
                            } else if showingThemes && themes[activeThemeIndex].isFullDeck {
                                onDeckPreviewed(activeThemeIndex)
                            } else if showingThemes {
                                peek()
                            } else {
                                selectCentredGame()
                            }
                        } else {
                            moveWheel(by: slot - currentCenterIndex)
                        }
                    }
                }
                .frame(width: cardWidth, height: cardHeight)
            }
            // The same number the arc and the fan are read from, in pixels — not a second thing to
            // animate. Identical to the old `dragTranslation + animatedOffset`, by construction.
            .offset(x: (Double(currentCenterIndex) - position) * stepWidth)
        }
        // A card flip for each card that passes the middle, as it passes: inside the two animations
        // below, so it follows the hand along the same springs, settles and flicks included.
        .background {
            WheelTicker(position: continuousIndex) { SoundManager.instance.playWheelFlip() }
        }
        // Selection sits *inside* the drag animation on purpose. When a value changes,
        // `.animation(_:value:)` overrides the animation for everything below it, so of two nested
        // ones the inner wins — and a swipe *up* to pick a game changes both values in the same
        // update. With these the other way round the drag's settle spring drove the fan-up, so
        // selecting by swipe rose at a different speed than selecting by tap.
        .animation(selectionAnimation, value: hasSelectedGame)
        .animation(settleAnimation, value: dragTranslation)
        .allowsHitTesting(!hasSelectedGame) // Disable interaction while opening submenu
        .onChange(of: showingThemes) { _, nowShowingThemes in
            fullFrameRate.request(for: handTurnDuration)
            // Both of these re-base a carousel onto the slot the hand is *already* sitting on, so
            // nothing moves and no card changes which way it is facing. Each one is applied while
            // the hand is still square-on to the other carousel, so no card is reading the offset
            // being changed. Compare the old design, where the equivalent was a wheel movement made
            // in the same update as the flip: that changed which card was face up at the same
            // moment the flip changed how far every card had turned, and the two cards either side
            // of the swap came out with a 360° change and a 0° change instead of 180° each — the
            // "every card flips correctly except the one I swiped to and the one I swiped from" bug.
            if nowShowingThemes {
                gameIndexBeforeThemes = activeGameIndex
                themeOffset = wrap(selectedThemeIndex - currentCenterIndex, count: themes.count)
            } else {
                gameOffset = wrap(gameIndexBeforeThemes - currentCenterIndex, count: games.count)
                peekTask?.cancel()
                isPeekTurned = false
                peekedSlot = nil
            }
        }
        .onChange(of: preview?.id) {
            fullFrameRate.request(for: handTurnDuration)
            if let preview {
                dealtPreview = preview
                previewOffset = DeckPreview.openingIndex - currentCenterIndex //the back in the middle turns over into the joker
                showingPreview = true
            } else if let dealtPreview {
                // The deck's own card comes back under the centre slot, wherever its cards were scrolled to.
                let index = themes.firstIndex { $0.logoCard == dealtPreview.theme.logoCard } ?? activeThemeIndex
                themeOffset = wrap(index - currentCenterIndex, count: themes.count)
                showingPreview = false
            }
        }
        .onChange(of: activeIndex) { _, newValue in
            if isDragging {
                notifyActiveChange(for: newValue)
            }
            if isPeekTurned { //swiped away from (or back to) a card that's turned over: let the hand settle first
                endPeek(after: 0.7)
            }
        }
        .sensoryFeedback(.selection, trigger: activeIndex)
        .gesture(
            DragGesture()
                .updating($dragTranslation) { value, state, _ in // Update the translation while the drag is active
                    if !isDragging { isDragging = true }
                    state = trailingTravel(value.translation)
                }
                .onEnded { value in  // Predict where the scroll should land based on gesture speed and distance
                    isDragging = false

                    if !showingThemes { // Swiping a card up out of the hand picks that game
                        let verticalMove = value.translation.height
                        let horizontalMove = value.translation.width
                        let verticalVelocity = value.predictedEndTranslation.height

                        let isUpward = verticalMove < -50 || verticalVelocity < -150 // Check if the movement is strongly upward
                        let isPrimarilyVertical = abs(verticalMove) > abs(horizontalMove) * 1.5 //Check if the gesture is PRIMARILY vertical (avoids diagonals)
                        if isUpward && isPrimarilyVertical {
                            selectCentredGame()
                            return // Exit early if vertical selection swipe
                        }
                    }

                    let maxFlickCards = 5 // Cap how far a single flick can travel
                    let predictedDrag = trailingTravel(value.predictedEndTranslation)
                    let rawShift = Int(round(-predictedDrag / stepWidth))
                    let indexShift = max(-maxFlickCards, min(maxFlickCards, rawShift))

                    moveWheel(by: indexShift, dragOffset: trailingTravel(value.translation))
                }
        )
        // --- Accessibility Configuration ---
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(preview != nil
            ? Text("Preview deck", comment: "VoiceOver action on the theme-selection carousel that turns its cards over into the deck's own, and the carousel's label while they are")
            : showingThemes
            ? Text("Theme Selection Carousel", comment: "VoiceOver accessibility label for the theme-selection carousel")
            : Text("Game Selection Carousel", comment: "VoiceOver accessibility label for the main menu game-selection carousel"))
        .accessibilityInputLabels(preview != nil
            ? [Text("Preview deck", comment: "VoiceOver action on the theme-selection carousel that turns its cards over into the deck's own, and the carousel's label while they are")]
            : showingThemes
            ? [
                Text("Select Theme", comment: "Voice Control input label – select the current theme in the carousel"),
                Text("Select \(activeThemeTitle)", comment: "Voice Control input label – select the named theme, e.g. 'Select Sunset'"),
                Text("\(activeThemeTitle) Card", comment: "Voice Control input label – the active card in the theme carousel, e.g. 'Sunset Card'"),
                Text("Equip Theme", comment: "Voice Control input label – equip the current theme"),
                Text("Equip \(activeThemeTitle)", comment: "Voice Control input label – equip the named theme, e.g. 'Equip Sunset'"),
            ]
            : [
                Text("\(activeGameTitle) Card", comment: "Voice Control input label – the active card in the game carousel, e.g. 'Crazy 8s Card'"),
                Text("Select Game", comment: "Voice Control input label – select the current game in the carousel"),
                Text("Current Game", comment: "Voice Control input label – refers to the game currently centered in the carousel"),
                Text("Select \(activeGameTitle)", comment: "Voice Control input label – select the named game, e.g. 'Select Crazy 8s'"),
                Text("Open submenu", comment: "Voice Control input label – open the submenu for the selected game"),
                Text("Open Game", comment: "Voice Control input label – open the selected game"),
                Text("Open \(activeGameTitle)", comment: "Voice Control input label – open the named game, e.g. 'Open Crazy 8s'"),
                Text("Play Game", comment: "Voice Control input label – play the selected game"),
                Text("Play \(activeGameTitle)", comment: "Voice Control input label – play the named game, e.g. 'Play Crazy 8s'"),
            ])
        .accessibilityValue(Text(verbatim: activeCardName))
        .accessibilityAddTraits(showingThemes && preview == nil ? [.isButton] : [])
        // The picker deliberately has no hint — its label, value and button trait already say
        // everything, and the old theme wheel shipped without one. An empty hint reads as no hint.
        .accessibilityHint(showingThemes
            ? Text(verbatim: "")
            : Text("Swipe up or down to change game. Double tap to open the \(activeGameTitle) menu.", comment: "VoiceOver accessibility hint for the game-selection carousel, %@ is the selected game name"))
        .accessibilityAction { // Default VoiceOver Activation Action
            if preview != nil {
                return
            } else if showingThemes {
                onThemeSelected(activeThemeIndex)
            } else {
                selectCentredGame()
            }
        }
        // Activating the carousel still selects, as its Voice Control names say ("Select Sunset"), so the
        // preview a tap opens is an action of its own.
        .accessibilityActions {
            if showingThemes && preview == nil && themes[activeThemeIndex].isFullDeck {
                Button {
                    onDeckPreviewed(activeThemeIndex)
                } label: {
                    Text("Preview deck", comment: "VoiceOver action on the theme-selection carousel that turns its cards over into the deck's own, and the carousel's label while they are")
                }
            }
        }
        .accessibilityScrollAction { edge in // Voice Control: "Scroll Left / Scroll Right"
            if edge == .leading { moveWheel(by: -1) }
            else if edge == .trailing { moveWheel(by: 1) }
        }
        .accessibilityAdjustableAction { direction in  // VoiceOver: swipe up / swipe down on adjustable
            switch direction {
            case .increment: moveWheel(by: 1)
            case .decrement: moveWheel(by: -1)
            @unknown default: break
            }
        }
        .movesInOnePiece(fromBottomOf: cardHeight) //outside every animation of the hand's: the drawer isn't to move it on them
    }
}
