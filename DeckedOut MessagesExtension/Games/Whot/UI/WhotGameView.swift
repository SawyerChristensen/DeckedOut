//
//  WhotGameView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// The table, top to bottom: the other seats, the market and the pile, a line for what just happened or is about to
/// (`WhotNoticeLineView`), the utility row (`WhotModeBarView` between the rules and skip buttons),
/// `WhotSuitPickerView` while a raised Whot waits for the shape it calls, and the viewer's hand (for someone
/// watching, the first seat's plate). The step driver flies each event's cards, then commits it.
struct WhotGameView: View {
    @EnvironmentObject var game: WhotManager
    @Environment(\.tableShape) private var shape
    @Environment(\.accessibilityShowButtonShapes) private var showButtonShapes
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @ScaledMetric(relativeTo: .largeTitle) private var scaledButtonSize: CGFloat = 36
    // The table is one fixed page with no scrolling, so its text stops growing at the first accessibility size;
    // the buttons follow the text that far, which keeps the layout's sums honest.
    private static let tableTextLimit = DynamicTypeSize.accessibility1
    private var buttonSize: CGFloat { min(scaledButtonSize, 46) }
    private var iconSize: CGFloat { showButtonShapes ? buttonSize * 0.7 : buttonSize }
    private var tapMargin: CGFloat { showButtonShapes ? 0 : max(0, (44 - iconSize) / 2) } // what a bare icon is short of a 44 point tap target, on each side
    private var utilityRowHeight: CGFloat { max(44, iconSize + (showButtonShapes ? 20 : 4)) }
    @ScaledMetric(relativeTo: .subheadline) private var scaledNoticeHeight: CGFloat = 40
    private var noticeHeight: CGFloat { min(scaledNoticeHeight, 56) } // two lines of the notice's text, which stops growing at xxxLarge
    @ScaledMetric(relativeTo: .caption2) private var scaledSeatNameHeight: CGFloat = 14
    private var seatNameHeight: CGFloat { min(scaledSeatNameHeight, 26) }

    // The step driver
    @State private var stepTask: Task<Void, Never>? = nil
    @State private var driverToken: Int = 0

    // Anchors are measured in `CribbageSpace`; the flying-card layer draws in the same space.
    @State private var anchors: [WhotFrameSlot: CribbageCardAnchor] = [:]
    @State private var flyingCards: [WhotFlyingCard] = []
    @State private var transientID: Int = 0
    @State private var hiddenPlayerCardIDs: Set<Int> = []   // viewer's hand cards in flight
    @State private var hiddenSeatCards: [Int: Int] = [:]    // opponent seat → hand-fan cards in flight, from the end
    @State private var flashingSeats: Set<Int> = []         // the seats an 8 is passing over, flashed briefly
    @State private var stockEffect = WhotStockEffect()      // the market brightening as the played cards are turned over into it

    // Interaction
    @State private var showRules: Bool = false
    @State private var winCardIsUp: Bool = false //the table steps back while it is
    @State private var shownResultGeneration: Int? = nil // the load whose result has come up, whether or not it was closed since
    @State private var handShadowRadius: CGFloat = 5

    // MARK: - Main Body
    var body: some View {
        GeometryReader { proxy in
            let cards = cardSizes(for: proxy.size.height)
            let width = shape.cardsWidth

            ZStack {
                TableStack(shape: shape) {
                    WhotOpponentsView(width: shape.seatsWidth, scale: cards.seats, hiddenFromEnd: hiddenSeatCards, flashingSeats: flashingSeats, onAnchor: recordAnchor)
                        .allowsHitTesting(false)
                        .padding(.top, 4)
                        .zIndex(2)
                        .tablePart(.seats)
                    emptyFelt(atLeast: 4)
                    WhotTableView(cardHeight: cards.table, stockEffect: stockEffect, onAnchor: recordAnchor)
                        .zIndex(1)
                    emptyFelt(atLeast: feltUnderPile)
                        .overlay { watchingBadge }
                        .anchorPreference(key: WhotOpenFeltKey.self, value: .bounds) { [$0] }
                    if shape.splitsTable { emptyFelt(atLeast: 4).isOpenFelt() }
                    WhotNoticeLineView(height: noticeHeight)
                        .padding(.horizontal, shape.isSideways ? 8 : 24)
                        .frame(maxWidth: width)
                        .tablePart(.panel)
                    if shape.isSideways { //the panel is too narrow for it between the icons
                        WhotModeBarView()
                            .padding(.horizontal, 8)
                            .frame(height: utilityRowHeight)
                            .tablePart(.panel)
                    }
                    utilityButtonSection
                        .padding(.horizontal, showButtonShapes ? 8 : 24)
                        // Nothing is said in these two rows while the lobby fills: its taller pill can have their felt too.
                        .anchorPreference(key: WhotOpenFeltKey.self, value: .bounds) { game.waitingForPlayers ? [$0] : [] }
                        .frame(maxWidth: width)
                        .tablePart(.panel)
                    if game.raisedCardNeedsShape {
                        WhotSuitPickerView()
                            .padding(.horizontal, shape.isSideways ? 8 : 24)
                            .padding(.vertical, 4)
                            .frame(maxWidth: width)
                            .layoutPriority(1) //the discs shrink to what they are given, so they take theirs before the felt does
                            .transition(.opacity.combined(with: .scale(scale: 0.9)))
                            .tablePart(.panel)
                    }
                    playerZone(scale: cards.hand / 130, width: width)
                        .padding(.bottom, 12)
                        .tablePart(.hand)
                }
                .frame(width: shape.splitsTable ? nil : width)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                flyingCardLayer
            }
            .animation(.easeInOut(duration: 0.2).speed(motionSpeed), value: game.selectedCard)
            .frame(width: shape.splitsTable ? nil : width)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .dynamicTypeSize(...Self.tableTextLimit)
            .coordinateSpace(.named(CribbageSpace.name))
        }
        .stepsBack(behindWinCard: winCardIsUp && !game.hasTableNotice)
        .background(
            FeltBackgroundView()
                .onTapGesture { game.cancelSelection() } //a tap on bare felt lowers the raised card
        )
        .overlayPreferenceValue(WhotOpenFeltKey.self) { felt in
            statusOverlay(openFelt: felt)
                .dynamicTypeSize(...Self.tableTextLimit) // what lies over the table stops growing where the table's own text does
        }
        .tracksWinCard($winCardIsUp)
        .rulesSheet(isPresented: $showRules, for: .whot)
        .task(id: game.noticeCount) { //a notice stays up for a moment; another one starts the wait over
            guard game.notice != nil else { return }
            do { try await Task.sleep(nanoseconds: 3_000_000_000) } catch { return }
            game.clearNotice()
        }
        .task { //triggers the first time the view is presented
            if !game.hasPerformedInitialLoad && !game.pendingSteps.isEmpty {
                do { try await Task.sleep(nanoseconds: 500_000_000) } catch { return } // 0.5s
            }
            if stepTask == nil { launchStepDriver() }
        }
        .onChange(of: game.phase) { _, newPhase in
            if newPhase != .playPhase { game.cancelSelection() } //a stale pick must not linger past the viewer's turn
        }
        .onChange(of: game.stepsResetGeneration) { _, _ in
            restartStepDriver() //the queue was replaced, skipped or reset: whatever is on screen is stale
        }
        .onChange(of: game.stepsGeneration) { _, _ in
            if stepTask == nil { launchStepDriver() } //steps were appended: a running driver simply keeps going
        }
        .onDisappear {
            stepTask?.cancel()
            stepTask = nil
            clearTransientState() //a card caught mid-flight must not still be drawn when the view comes back
        }
    }

    /// Everything fits the expanded extension on the smallest phones: the cards shrink to what the rows of text and
    /// buttons leave them, never the other way round, and are never drawn larger than designed.
    private func cardSizes(for height: CGFloat) -> CardSizes {
        let isOneRow = game.opponentSeats.count <= 3 || shape.splitsTable
        let plateRows: CGFloat = isOneRow ? 1 : 2 // a 5-seat game needs a second one
        let nameLines: CGFloat = isOneRow && game.opponentSeats.count >= 3 ? 2 : 1 // three across, a name can take a second line
        let plates = 4 + plateRows * (WhotSeatPlate.fixedHeight + nameLines * seatNameHeight)
        let shapePicker: CGFloat = 52 + 8 // the row a raised Whot opens, at its largest: counted all the time, so that it never squeezes the rest
        let felt = 4 + max(4 + shapePicker, feltUnderPile)
        let handMargins = WhotPlayerHandView.lift + 12 + 12 // round the cards and under them
        let fixed = plates + felt + noticeHeight + utilityRowHeight + handMargins

        let fan = WhotSeatPlate.fanScale * 150 + 16 // its cards and the room over them
        if let sizes = shape.cardSizes(seats: (plates, fan), table: (4 + feltUnderPile, 1), panel: shapePicker + noticeHeight + utilityRowHeight + 4, hand: (handMargins, 1)) { return sizes }
        let cards = plateRows * fan + (plateRows - 1) * 4 + 84 + 130 // the plates and the gap between their rows, the pile, the hand
        let scale = min(1, max(0.6, (height - fixed) / cards))
        return CardSizes(seats: scale, table: 84 * scale, hand: 130 * scale)
    }

    /// The least felt under the pile. It is held open while nothing needs it, so that the pile doesn't move as a turn
    /// passes, and given up to the shape picker, which is only there when neither badge nor pill is.
    private var feltUnderPile: CGFloat {
        if shape.splitsTable && !game.isWatching { return 4 } // the pill has its own there
        if game.isWatching { return 52 } // the Watching badge at the largest table text, with a little felt round it
        return (game.is1v1 || game.waitingForPlayers) && !game.raisedCardNeedsShape ? 72 : 4 // the waiting pill, likewise
    }

    // MARK: - View Sections

    /// The felt over the pile and the felt under it: they share what the rest leaves, so the pile lies in the middle.
    private func emptyFelt(atLeast height: CGFloat) -> some View {
        Color.clear
            .frame(minHeight: height)
            .allowsHitTesting(false) //a tap here is one on bare felt
    }

    private var utilityButtonSection: some View {
        HStack(spacing: showButtonShapes ? buttonSize / 3 : buttonSize / 2) {
            rulesButton
                .layoutPriority(game.phase == .animationPhase ? 1 : 0) //there is nothing between it and Skip then
            if shape.isSideways {
                Spacer(minLength: 0)
            } else {
                WhotModeBarView()
            }
            if game.phase == .animationPhase {
                skipButton
                    .layoutPriority(2) //its word is never cut
                    .transition(.opacity)
            }
        }
        .frame(height: utilityRowHeight)
        .animation(.spring(response: 0.5, dampingFraction: 0.7).speed(motionSpeed), value: game.phase)
    }

    @ViewBuilder
    private func playerZone(scale: CGFloat, width: CGFloat) -> some View {
        let handCardHeight = 130 * scale
        VStack(spacing: 6) {
            if game.mySeat != nil {
                WhotPlayerHandView(
                    cards: game.displayedHand,
                    cardHeight: handCardHeight,
                    availableWidth: width - 32,
                    dimmedCardIDs: dimmedCardIDs,
                    selectedCardIDs: raisedCardIDs,
                    hiddenCardIDs: hiddenPlayerCardIDs,
                    onAnchor: { cardID, anchor in anchors[.handCard(cardID)] = anchor },
                    onTap: { game.selectCard($0) }
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.lossRed.opacity(flashingSeats.contains(game.viewerSeat) ? 0.35 : 0)) //passed over by an 8, as an opponent's plate shows it
                        .padding(.horizontal, -12) //the fan's outer cards lean past its frame, at the sides and below
                        .padding(.bottom, -12)
                        .allowsHitTesting(false)
                )
            } else { //someone watching has no hand: the first seat's plate goes where it would be, with its name
                WhotSeatPlate(
                    seat: game.viewerSeat,
                    fanScale: 0.6 * scale,
                    availableWidth: width - 32,
                    hiddenFromEnd: hiddenSeatCards[game.viewerSeat] ?? 0,
                    isFlashing: flashingSeats.contains(game.viewerSeat),
                    onAnchor: recordAnchor
                )
            }
        }
        .frame(maxWidth: .infinity)
        .shadow(color: game.displayPlayerHasWon ? Color.winYellow : .clear, radius: handShadowRadius)
        .onAppear {
            if game.displayPlayerHasWon {
                withAnimation(.linear(duration: 1).speed(motionSpeed)) { handShadowRadius = 15 }
            }
        }
        .onChange(of: game.displayPlayerHasWon) { _, hasWon in
            withAnimation(.linear(duration: 0.33).speed(motionSpeed)) { handShadowRadius = hasWon ? 15 : 5 }
        }
        .zIndex(1)
    }

    /// One card mid-flight: flips between a themed back and `WhotCardFaceView`'s drawn front the same way
    /// `CardView`'s `rotation` does, since there's no shared `CardView` for a `WhotCard`.
    private func flyingCardView(_ flying: WhotFlyingCard) -> some View {
        ZStack {
            CrossfadingBackImage(name: flying.backName ?? CurrentTheme.shared.selectedName)
                .aspectRatio(0.7, contentMode: .fit)
                .frame(height: flying.height)
                .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                .modifier(FlipOpacity(rotation: flying.flip + 180))

            WhotCardFaceView(card: flying.card, cardHeight: flying.height)
                .modifier(FlipOpacity(rotation: flying.flip))
        }
        .frame(width: flying.height * 0.7, height: flying.height)
        .rotation3DEffect(.degrees(flying.flip), axis: (x: 0, y: 1, z: 0))
        .shadow(color: .black.opacity(0.3), radius: 8)
        .rotationEffect(flying.angle)
        .opacity(flying.opacity)
        .position(flying.center)
        .transition(.identity)
    }

    private var flyingCardLayer: some View {
        ZStack(alignment: .topLeading) {
            ForEach(flyingCards) { flyingCardView($0) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .zIndex(4)
    }

    private var dimmedCardIDs: Set<Int> {
        guard game.phase == .playPhase else { return [] }
        return Set(game.displayedHand.map(\.id)).subtracting(game.legalCardIDs)
    }

    /// The raised card, and one that has just been played from there: it stays up until its flight takes it.
    private var raisedCardIDs: Set<Int> {
        Set([game.selectedCard, game.cardLeavingHand].compactMap { $0?.id })
    }

    // MARK: - Watching

    /// Someone in the chat but not at the table: nobody is waiting on them, so they get the badge and no waiting
    /// pill. It lies on the felt under the pile, where it covers nobody's cards, and goes when the result or a
    /// notice comes up.
    @ViewBuilder
    private var watchingBadge: some View {
        if game.isWatching, game.phase != .gameEndPhase, !game.hasTableNotice {
            WatchingBadge()
                .allowsHitTesting(false)
                .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
        }
    }

    // MARK: - Overlays

    /// `openFelt` is the empty felt under the pile (`WhotOpenFeltKey`), where the waiting pill goes.
    private func statusOverlay(openFelt: [Anchor<CGRect>]) -> some View {
        ZStack {
            // A notice that comes up over the result ("Your move wasn't sent") hides it and leaves it in place: taken
            // away and put back, a result the player had closed would open again.
            if isResultDue || shownResultGeneration == game.stepsResetGeneration {
                result
                    .id(game.stepsResetGeneration) // the same game opened again shows its result again, also one that was closed before
                    .opacity(game.hasTableNotice ? 0 : 1)
                    .allowsHitTesting(!game.hasTableNotice)
                    .accessibilityHidden(game.hasTableNotice)
                    .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
            }
            if game.phase == .idlePhase, !game.hasTableNotice, game.waitingForPlayers || game.is1v1 {
                // The lobby's count, and head to head the one opponent being waited on. In a group that is under way the
                // utility row says whose turn it is and the ring shows where, so nothing dims the table.
                GeometryReader { proxy in
                    let room = openFelt.map { proxy[$0] }.reduce(CGRect.null) { $0.union($1) }
                    WaitingOverlayView(
                        joinedCount: game.waitingForPlayers ? game.joinedSeatCount : nil,
                        totalCount: game.waitingForPlayers ? game.seats.count : nil,
                        is1v1: game.is1v1,
                        verticalOffset: room.isNull ? 0 : room.midY - proxy.size.height / 2 // on the felt under the pile, clear of it and of the hand
                    )
                    .dynamicTypeSize(...(game.waitingForPlayers ? Self.tableTextLimit : .xxLarge)) // once cards are played the pill is one line in every language, which is what that felt has room for
                }
                .allowsHitTesting(false)
                .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
            }
        }
        .onChange(of: isResultDue, initial: true) { _, isDue in
            if isDue { shownResultGeneration = game.stepsResetGeneration }
        }
    }

    private var isResultDue: Bool { game.phase == .gameEndPhase && !game.hasTableNotice }

    @ViewBuilder
    private var result: some View {
        if game.mySeat == nil {
            WhotResultView(headline: game.winnerHeadline, lines: game.countLines) // someone watching neither won nor lost: the result, plainly
        } else {
            // Who won, by seat, in a group: one of several opponents winning isn't "your opponent won".
            WinScreenView(playerHasWon: game.displayPlayerHasWon,
                          winMessage: game.is1v1 ? winMessage : game.winnerHeadline ?? winMessage,
                          lines: game.countLines, showsResultLine: game.is1v1)
        }
    }

    private var winMessage: String {
        String(localized: "Whot!", comment: "Win screen headline for Whot; the 'You won!'/'Your opponent won!' line follows underneath")
    }

    // MARK: - Utility Buttons
    private var rulesButton: some View {
        Button(action: {
            let impact = UIImpactFeedbackGenerator(style: .light)
            impact.impactOccurred()
            showRules = true
        }) {
            HStack {
                Image(systemName: "text.book.closed")
                    .font(.system(size: iconSize))
                    .frame(width: iconSize, height: iconSize, alignment: .center)

                if showButtonShapes, dynamicTypeSize <= .large { //larger, the row's width belongs to the turn's button and to Skip
                    Text("Rules")
                        .font(.headline)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .foregroundStyle(.white.opacity(showButtonShapes ? 1.0 : 0.5))
            .padding(showButtonShapes ? EdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10) : EdgeInsets())
            .background(
                Group {
                    if showButtonShapes {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(.ultraThinMaterial)
                    }
                }
            )
            .padding(tapMargin)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(-tapMargin) //the tap target is larger than the icon; the row is laid out for the icon
        .accessibilityLabel(Text("Rules", comment: "Voice Control label for opening the rules"))
        .accessibilityInputLabels([
            Text("Rules", comment: "Voice Control input label"),
            Text("the rules", comment: "Voice Control input label"),
            Text("Game rules", comment: "Voice Control input label"),
            Text("Show rules", comment: "Voice Control input label"),
            Text("Show game rules", comment: "Voice Control input label")
        ])
    }

    private var skipButton: some View {
        Button(action: {
            let impact = UIImpactFeedbackGenerator(style: .light)
            impact.impactOccurred()
            skipAnimations()
        }) {
            HStack {
                Image(systemName: "forward.fill")
                    .font(.system(size: iconSize * 0.7))
                    .frame(width: iconSize, height: iconSize, alignment: .center)

                if showButtonShapes {
                    Text("Skip")
                        .font(.headline)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .foregroundStyle(.white.opacity(showButtonShapes ? 1.0 : 0.5))
            .padding(showButtonShapes ? EdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10) : EdgeInsets())
            .background(
                Group {
                    if showButtonShapes {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(.ultraThinMaterial)
                    }
                }
            )
            .padding(tapMargin)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(-tapMargin) //the tap target is larger than the icon; the row is laid out for the icon
        .accessibilityLabel(Text("Skip", comment: "Whot Voice Control label for skipping the animations"))
        .accessibilityHint(Text("Skips to the end of the animations.", comment: "Whot VoiceOver hint for the skip button"))
    }

    private func skipAnimations() {
        stepTask?.cancel()
        stepTask = nil
        game.skipPendingSteps() //bumps the reset generation, which restarts the driver
    }

    // MARK: - Step Driver
    private func launchStepDriver() {
        driverToken += 1
        let token = driverToken
        stepTask = Task { @MainActor in
            await runSteps()
            if token == driverToken { stepTask = nil }
        }
    }

    private func restartStepDriver() {
        stepTask?.cancel()
        stepTask = nil
        clearTransientState()
        launchStepDriver()
    }

    private func clearTransientState() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            flyingCards = []
            hiddenPlayerCardIDs = []
            hiddenSeatCards = [:]
            flashingSeats = []
            stockEffect = WhotStockEffect()
        }
    }

    @MainActor
    private func runSteps() async {
        while let pending = game.pendingSteps.first {
            do {
                try await animate(pending)
            } catch {
                return //cancelled mid-step: exit without committing
            }
            if game.pendingSteps.first?.id == pending.id { return } //the step was never committed (its queue was replaced); a restart takes over
        }
        game.hasPerformedInitialLoad = true
        game.revealGameEndIfNeeded()
    }

    /// Every event flies its cards, then dwells. Every wait is scaled by motionSpeed. `.dealt` is never queued (the
    /// first deal isn't an animated step) but the switch stays exhaustive.
    @MainActor
    private func animate(_ pending: WhotManager.PendingStep) async throws {
        switch pending.step.event {
        case .dealt:
            commit(pending)
            try await pause(0.9)
        case .played(let seat, let card, _):
            try await flyToPile(seat: seat, card: card, pending: pending)
        case .skipped(let seats):
            try await flashSkip(seats, pending: pending)
        case .generalMarketDrawn(let seats):
            try await flyGeneralMarket(seats, pending: pending)
        case .drew(let seat, let count):
            try await flyDraw(seat: seat, count: count, pending: pending)
        case .marketReshuffled:
            try await reshuffleMarket(pending)
        case .marketRanOut:
            game.commitStep(id: pending.id) //its notice says why the game is about to end
            try await pause(1.4)
        case .gameOver:
            game.commitStep(id: pending.id)
            try await pause(0.2)
        }
    }

    private func commit(_ pending: WhotManager.PendingStep, alongside changes: () -> Void = {}) {
        withAnimation(.spring(response: 0.45, dampingFraction: 0.82).speed(motionSpeed)) {
            game.commitStep(id: pending.id)
            changes()
        }
    }

    private func recordAnchor(_ slot: WhotFrameSlot, _ anchor: CribbageCardAnchor) {
        anchors[slot] = anchor
    }

    private func newFlyingCard(_ card: WhotCard, backName: String?, from anchor: CribbageCardAnchor, faceUp: Bool) -> WhotFlyingCard {
        transientID += 1
        return WhotFlyingCard(id: transientID, card: card, backName: backName, center: anchor.center, angle: anchor.angle, height: anchor.height, flip: faceUp ? 0 : 180)
    }

    private func updateFlyingCard(_ id: Int, _ change: (inout WhotFlyingCard) -> Void) {
        guard let index = flyingCards.firstIndex(where: { $0.id == id }) else { return }
        change(&flyingCards[index])
    }

    /// A face-down fan only draws its last `visualCap` cards, so slot indices count within those, from the fan's end.
    private func fanSlot(seat: Int, handCount: Int, fromEnd: Int) -> CribbageCardAnchor? {
        let visible = min(handCount, WhotFaceDownFan.visualCap)
        return anchors[.opponentSlot(seat: seat, index: max(visible - 1 - fromEnd, 0))]
    }

    /// How many backs a face-down fan draws for a hand of `after` cards that it didn't for `before` (or the other
    /// way round). Those are the only ones a flight hides: the slot a card is about to land in, or has just left.
    /// A fan already drawn at its cap looks the same before and after, so nothing in it is hidden: a back that was
    /// there all along would go out and come back.
    private func fanSlotsChanged(from before: Int, to after: Int) -> Int {
        abs(min(after, WhotFaceDownFan.visualCap) - min(before, WhotFaceDownFan.visualCap))
    }

    /// The played card leaves the acting seat's hand for the pile. The viewer's own card is already visible in the
    /// fan and flies face up; an opponent's flies face down and turns over mid-flight, revealing it as it lands.
    /// A card played from its raised place takes off from there (`game.cardLeavingHand`). A Whot's shape picker has
    /// closed by the time this starts: `confirmPlay()` clears `selectedCard` before the step is queued.
    private func flyToPile(seat: Int, card: WhotCard, pending: WhotManager.PendingStep) async throws {
        try await pause(0.016) //a frame, so anchors reflect the current layout
        guard let target = anchors[.discardTop] else {
            commit(pending)
            try await pause(0.5)
            return
        }
        let isMine = seat == game.mySeat
        let handCount = game.displayTable.hands.indices.contains(seat) ? game.displayTable.hands[seat].count : 0
        let launch = isMine ? anchors[.handCard(card.id)] : fanSlot(seat: seat, handCount: handCount, fromEnd: 0)
        let flight = newFlyingCard(card, backName: isMine ? nil : game.backName(forSeat: seat), from: launch ?? target, faceUp: isMine)
        let leaving = isMine ? 0 : fanSlotsChanged(from: handCount, to: handCount - 1)

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { //hide the source in the same update that shows the flight
            flyingCards.append(flight)
            if isMine { hiddenPlayerCardIDs.insert(card.id) }
            else { hiddenSeatCards[seat] = min(handCount, (hiddenSeatCards[seat] ?? 0) + leaving) }
        }
        try await pause(0.02)
        withAnimation(.spring(response: 0.45, dampingFraction: 0.85).speed(motionSpeed)) {
            updateFlyingCard(flight.id) {
                $0.center = target.center
                $0.angle = .zero
                $0.height = target.height
                $0.flip = 0
            }
        }
        try await pause(0.43)
        commit(pending) {
            flyingCards.removeAll { $0.id == flight.id }
            if isMine { hiddenPlayerCardIDs.remove(card.id) }
            else { hiddenSeatCards[seat] = max(0, (hiddenSeatCards[seat] ?? 0) - leaving) }
        }
    }

    /// The seats an 8 passes over flash red briefly, all together: an opponent's plate, or the viewer's own hand.
    /// The step's notice says who in words.
    private func flashSkip(_ seats: [Int], pending: WhotManager.PendingStep) async throws {
        let total = 0.6 + 0.2 * Double(max(seats.count, 1)) //long enough to be noticed before the next card lands
        withAnimation(.easeInOut(duration: 0.15).speed(motionSpeed)) { flashingSeats = Set(seats) }
        commit(pending)
        try await pause(max(0.01, total - 0.15))
        withAnimation(.easeInOut(duration: 0.15).speed(motionSpeed)) { flashingSeats = [] }
        try await pause(0.15)
    }

    /// A 14 makes every other seat draw one card from the market, one after another. The step commits once (its
    /// `after` table already has every seat's new card), with each arriving card hidden at its landing slot until
    /// its own flight reaches it.
    private func flyGeneralMarket(_ seats: [Int], pending: WhotManager.PendingStep) async throws {
        try await pause(0.016) //a frame, so anchors reflect the current layout
        let total = 0.5 * Double(max(seats.count, 1))
        guard let origin = anchors[.stock] else {
            commit(pending)
            try await pause(total)
            return
        }
        let beforeHands = game.displayTable.hands
        let afterHands = pending.step.after.hands
        // `landing` is whether the card gets a slot of its own in a face-down fan (not in one already drawn at its cap).
        let arrivals: [(seat: Int, card: WhotCard, isMine: Bool, landing: Int)] = seats.compactMap { seat in
            let before = beforeHands.indices.contains(seat) ? beforeHands[seat] : []
            let after = afterHands.indices.contains(seat) ? afterHands[seat] : []
            let beforeIDs = Set(before.map(\.id))
            guard let card = after.first(where: { !beforeIDs.contains($0.id) }) else { return nil }
            return (seat, card, seat == game.mySeat, fanSlotsChanged(from: before.count, to: after.count))
        }
        guard !arrivals.isEmpty else {
            commit(pending)
            try await pause(total)
            return
        }
        let flights = arrivals.map { newFlyingCard($0.card, backName: $0.isMine ? nil : game.backName(forSeat: $0.seat), from: origin, faceUp: false) }

        commit(pending) {
            flyingCards += flights
            for arrival in arrivals {
                if arrival.isMine { hiddenPlayerCardIDs.insert(arrival.card.id) }
                else {
                    let count = afterHands.indices.contains(arrival.seat) ? afterHands[arrival.seat].count : 0
                    hiddenSeatCards[arrival.seat] = min(count, (hiddenSeatCards[arrival.seat] ?? 0) + arrival.landing)
                }
            }
        }
        try await pause(0.05) //the hand(s) have re-laid out around the hidden slots
        for (arrival, flight) in zip(arrivals, flights) {
            let afterCount = afterHands.indices.contains(arrival.seat) ? afterHands[arrival.seat].count : 0
            let target = arrival.isMine ? anchors[.handCard(arrival.card.id)] : fanSlot(seat: arrival.seat, handCount: afterCount, fromEnd: 0)
            withAnimation(.spring(response: 0.4, dampingFraction: 0.85).speed(motionSpeed)) {
                updateFlyingCard(flight.id) {
                    if let target {
                        $0.center = target.center
                        $0.angle = target.angle
                        $0.height = target.height
                    }
                    $0.flip = arrival.isMine ? 0 : 180
                }
            }
            try await pause(0.4)
            try await settle([flight]) {
                if arrival.isMine { hiddenPlayerCardIDs.remove(arrival.card.id) }
                else { hiddenSeatCards[arrival.seat] = max(0, (hiddenSeatCards[arrival.seat] ?? 0) - arrival.landing) }
            }
        }
    }

    /// Cards that have flown to a hand become part of it: `reveal` shows the hand's own cards under the flights, and
    /// the flights fade. In the hand they lie under their neighbours, so taken away at once they would seem to drop
    /// between them.
    private func settle(_ flights: [WhotFlyingCard], reveal: () -> Void) async throws {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { reveal() }
        withAnimation(.easeOut(duration: Self.settleTime).speed(motionSpeed)) {
            for flight in flights { updateFlyingCard(flight.id) { $0.opacity = 0 } }
        }
        try await pause(Self.settleTime)
        let flightIDs = Set(flights.map(\.id))
        withTransaction(transaction) { flyingCards.removeAll { flightIDs.contains($0.id) } }
    }

    private static let settleTime = 0.12

    /// A draw with nothing to play, or the cards owed for a Pick Two or Pick Three: one or more cards fly from the
    /// market to the drawing seat's hand, a moment apart.
    private func flyDraw(seat: Int, count: Int, pending: WhotManager.PendingStep) async throws {
        try await pause(0.016) //a frame, so anchors reflect the current layout
        let dwell = 0.5 + 0.1 * Double(max(count - 1, 0))
        let isMine = seat == game.mySeat
        let before = game.displayTable.hands.indices.contains(seat) ? game.displayTable.hands[seat] : []
        let afterHand = pending.step.after.hands.indices.contains(seat) ? pending.step.after.hands[seat] : []
        let beforeIDs = Set(before.map(\.id))
        let arriving = afterHand.filter { !beforeIDs.contains($0.id) }
        let last = Array(arriving.suffix(6)) // cap the flight count for an unusually large stacked penalty
        let flown = isMine ? WhotManager.sorted(last) : last // the viewer's fly in the order their hand overlaps, so each comes down on the card it lands beside
        guard let origin = anchors[.stock], !flown.isEmpty else {
            commit(pending)
            try await pause(dwell)
            return
        }
        let flights = flown.map { newFlyingCard($0, backName: isMine ? nil : game.backName(forSeat: seat), from: origin, faceUp: false) }
        // The backs a face-down fan gains are hidden until their flights land. The flights beyond those (a fan at
        // its cap gains none) land on backs that were there already.
        let landing = isMine ? 0 : min(flown.count, fanSlotsChanged(from: before.count, to: afterHand.count))

        commit(pending) {
            flyingCards += flights
            if isMine { hiddenPlayerCardIDs.formUnion(flown.map(\.id)) }
            else { hiddenSeatCards[seat] = min(afterHand.count, (hiddenSeatCards[seat] ?? 0) + landing) }
        }
        try await pause(0.05) //the hand has re-laid out around the hidden slots
        for (index, flight) in flights.enumerated() {
            let target = isMine ? anchors[.handCard(flight.card.id)] : fanSlot(seat: seat, handCount: afterHand.count, fromEnd: flights.count - 1 - index)
            withAnimation(.spring(response: 0.4, dampingFraction: 0.85).delay(Double(index) * 0.08).speed(motionSpeed)) {
                updateFlyingCard(flight.id) {
                    if let target {
                        $0.center = target.center
                        $0.angle = target.angle
                        $0.height = target.height
                    }
                    $0.flip = isMine ? 0 : 180
                }
            }
        }
        let flightDuration = 0.4 + 0.08 * Double(flights.count - 1)
        try await pause(flightDuration)
        try await settle(flights) {
            if isMine { hiddenPlayerCardIDs.subtract(flown.map(\.id)) }
            else { hiddenSeatCards[seat] = max(0, (hiddenSeatCards[seat] ?? 0) - landing) }
        }
        try await pause(max(0.02, dwell - flightDuration - Self.settleTime))
    }

    /// The market ran out and the played cards under the top one became a new market: the market brightens for a
    /// moment as its count jumps, and the step's notice says what happened. The pile only ever draws its top card,
    /// so there are no cards to fly back.
    private func reshuffleMarket(_ pending: WhotManager.PendingStep) async throws {
        withAnimation(.easeOut(duration: 0.18).speed(motionSpeed)) { stockEffect.glow = 1 }
        try await pause(0.2)
        commit(pending)
        withAnimation(.easeIn(duration: 0.2).speed(motionSpeed)) { stockEffect.glow = 0 }
        try await pause(0.7)
    }

    /// Always `try await`: a cancelled driver must never fall through to a commit.
    @MainActor
    private func pause(_ seconds: Double) async throws {
        try await Task.sleep(nanoseconds: UInt64(seconds / motionSpeed * 1_000_000_000))
    }
}
