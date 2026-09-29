//
//  WhotGameView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// The table (SPEC §5): opponents row, stock/discard, utility row (`WhotModeBarView`, plus `WhotSuitPickerView`
/// above the hand while a raised Whot waits for its called suit), the viewer's hand. The step driver commits each
/// event then flies its cards per SPEC §5.3's duration table (W5c).
struct WhotGameView: View {
    @EnvironmentObject var game: WhotManager
    @Environment(\.accessibilityShowButtonShapes) private var showButtonShapes
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @ScaledMetric(relativeTo: .largeTitle) var buttonSize: CGFloat = 36
    private var iconSize: CGFloat { showButtonShapes ? buttonSize * 0.7 : buttonSize }

    @State private var viewSize: CGSize = .zero

    // The step driver (SPEC §5.3).
    @State private var stepTask: Task<Void, Never>? = nil
    @State private var driverToken: Int = 0

    // Anchors are measured in `CribbageSpace`; the flying-card layer draws in the same space.
    @State private var anchors: [WhotFrameSlot: CribbageCardAnchor] = [:]
    @State private var flyingCards: [WhotFlyingCard] = []
    @State private var transientID: Int = 0
    @State private var hiddenPlayerCardIDs: Set<Int> = []   // viewer's hand cards in flight
    @State private var hiddenSeatCards: [Int: Int] = [:]    // opponent seat → hand-fan cards in flight, from the end
    @State private var flashingSeats: Set<Int> = []         // `.skipped` victims, flashed briefly
    @State private var stockEffect = WhotStockEffect()      // `.marketReshuffled`'s shimmer

    // Interaction
    @State private var showRules: Bool = false
    @State private var handShadowRadius: CGFloat = 5

    // MARK: - Main Body
    var body: some View {
        GeometryReader { proxy in
            let scale = layoutScale(for: proxy.size.height)
            let width = min(proxy.size.width, 520)

            ZStack {
                VStack(spacing: 0) {
                    WhotOpponentsView(width: width, scale: scale, hiddenFromEnd: hiddenSeatCards, flashingSeats: flashingSeats, onAnchor: recordAnchor)
                        .allowsHitTesting(false)
                        .padding(.top, 8)
                        .zIndex(2)
                    Spacer(minLength: 4)
                    WhotTableView(cardHeight: 84 * scale, stockEffect: stockEffect, onAnchor: recordAnchor)
                        .zIndex(1)
                    Spacer(minLength: 4)
                    utilityButtonSection
                        .padding(.horizontal, showButtonShapes ? 8 : 24)
                    if game.selectedCard?.isWhot == true {
                        WhotSuitPickerView()
                            .padding(.horizontal, 24)
                            .padding(.vertical, 4)
                            .transition(.opacity.combined(with: .scale(scale: 0.9)))
                    }
                    playerZone(scale: scale, width: width)
                        .padding(.bottom, 12)
                }
                .frame(width: width)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                flyingCardLayer
            }
            .animation(.easeInOut(duration: 0.2).speed(motionSpeed), value: game.selectedCard)
            .frame(width: width)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .coordinateSpace(.named(CribbageSpace.name))
            .onAppear { viewSize = proxy.size }
            .onChange(of: proxy.size) { _, newSize in viewSize = newSize }
        }
        .background(FeltBackgroundView(inGame: true))
        .overlay { statusOverlay }
        .accessibilityHidden(showRules)
        .overlay {
            if showRules {
                RulesView(gameType: .whot, isExpanded: true, onDismiss: { showRules = false })
                    .frame(maxWidth: UIScreen.main.bounds.width)
                    .transition(.opacity.animation(.easeInOut(duration: 0.2).speed(motionSpeed)))
            }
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
        }
    }

    /// Everything fits the expanded extension on the smallest phones: shrink the table below its design height,
    /// never grow it. A 5-seat game needs a second opponent row, so its design height is taller than 2-4 seats'.
    private func layoutScale(for height: CGFloat) -> CGFloat {
        let opponentRows = game.opponentSeats.count <= 3 ? 1 : 2
        let plateHeight: CGFloat = 150 // fan + name row; Whot has no stacks, unlike Idiot
        let opponents = plateHeight * CGFloat(opponentRows) + (opponentRows > 1 ? 10 : 0)
        let table: CGFloat = 84 + 4 // stock/pile card height
        let utilityRow: CGFloat = 48
        let hand: CGFloat = 130 + WhotPlayerHandView.lift + 24
        let designHeight = opponents + table + utilityRow + hand + 40
        return min(1, max(0.7, height / designHeight))
    }

    // MARK: - View Sections
    private var utilityButtonSection: some View {
        HStack(spacing: showButtonShapes ? buttonSize / 3 : buttonSize / 2) {
            rulesButton
            WhotModeBarView()
            if game.phase == .animationPhase {
                skipButton
                    .transition(.opacity)
            }
        }
        .frame(height: max(44, iconSize + (showButtonShapes ? 20 : 4)))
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
                    selectedCardIDs: selectedCardIDs,
                    hiddenCardIDs: hiddenPlayerCardIDs,
                    onAnchor: { cardID, anchor in anchors[.handCard(cardID)] = anchor },
                    onTap: { game.selectCard($0) }
                )
            } else { //a watcher sits "in" the viewer seat, whose hand stays face down
                WhotFaceDownFan(
                    cardCount: game.displayTable.hands.indices.contains(game.viewerSeat) ? game.displayTable.hands[game.viewerSeat].count : 0,
                    backName: game.cardBack(forSeat: game.viewerSeat),
                    sizeScale: 0.6 * scale,
                    availableWidth: width - 32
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

    /// One card mid-flight: flips between a themed back and `WhotCardFaceView`'s programmatic front the same way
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

    private var selectedCardIDs: Set<Int> {
        game.selectedCard.map { Set([$0.id]) } ?? []
    }

    // MARK: - Overlays
    @ViewBuilder
    private var statusOverlay: some View {
        if game.requiresUpdate {
            updateNotice
                .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
        } else if game.phase == .idlePhase && !isFinishedGameForWatcher {
            WaitingOverlayView(
                joinedCount: game.waitingForPlayers ? game.seats.filter { $0 != WhotManager.unclaimedSeat }.count : nil,
                totalCount: game.waitingForPlayers ? game.seats.count : nil,
                is1v1: false,
                verticalOffset: max(0, viewSize.height / 2 - 110) // over the hand, not the table
            )
            .allowsHitTesting(false)
            .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
        } else if game.phase == .gameEndPhase {
            // Plain win screen (SPEC §5): no results panel, no placing lines — v1 has nothing else to score.
            WinScreenView(playerHasWon: game.displayPlayerHasWon, winMessage: winMessage)
                .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
        }
    }

    private var isFinishedGameForWatcher: Bool {
        game.mySeat == nil && game.pendingSteps.isEmpty && game.displayTable.phase == .gameOver
    }

    private var updateNotice: some View {
        ZStack {
            Color.black
                .opacity(0.3)
                .ignoresSafeArea()
            Text("Update the app to keep playing", comment: "Whot notice when a game message came from a newer version of the app")
                .font(.headline)
                .foregroundColor(.white)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 25)
                .padding(.vertical, 15)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color(white: 0.15))
                        .opacity(0.8)
                )
        }
        .allowsHitTesting(false)
    }

    private var winMessage: String {
        String(localized: "Whot!", comment: "Win screen headline for Whot; the 'You won!'/'Your opponent won!' line follows underneath")
    }

    // MARK: - Utility Buttons
    private var rulesButton: some View {
        Button(action: {
            let impact = UIImpactFeedbackGenerator(style: .light)
            impact.impactOccurred()
            withAnimation(.easeInOut(duration: 0.2).speed(motionSpeed)) {
                showRules = true
            }
        }) {
            HStack {
                Image(systemName: "text.book.closed")
                    .font(.system(size: iconSize))
                    .frame(width: iconSize, height: iconSize, alignment: .center)

                if showButtonShapes {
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
        }
        .buttonStyle(.plain)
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
        }
        .buttonStyle(.plain)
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

    /// Every event flies its cards (SPEC §5.3's duration table), then dwells. Every wait is scaled by motionSpeed.
    /// `.dealt` never actually fires today (the initial deal isn't an animated step, same as Scopa's
    /// `.roundBegan`-less first deal) but the switch must stay exhaustive.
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

    /// The played card leaves the acting seat's hand for the pile. The viewer's own card is already visible in the
    /// fan and flies face up; an opponent's flies face down and turns over mid-flight, revealing it as it lands
    /// (SPEC §5.3's note that a Whot's suit picker has already closed by the time this starts — `confirmPlay()`
    /// clears `selectedCard` before queuing the step).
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
        let flight = newFlyingCard(card, backName: isMine ? nil : game.cardBack(forSeat: seat), from: launch ?? target, faceUp: isMine)

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { //hide the source in the same update that shows the flight
            flyingCards.append(flight)
            if isMine { hiddenPlayerCardIDs.insert(card.id) }
            else { hiddenSeatCards[seat] = min(handCount, (hiddenSeatCards[seat] ?? 0) + 1) }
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
            else { hiddenSeatCards[seat] = max(0, (hiddenSeatCards[seat] ?? 0) - 1) }
        }
    }

    /// A Suspension(8)/Star-8 victim's plate flashes red briefly; all victims flash together ("can overlap", SPEC §5.3).
    private func flashSkip(_ seats: [Int], pending: WhotManager.PendingStep) async throws {
        let total = 0.4 * Double(max(seats.count, 1))
        withAnimation(.easeInOut(duration: 0.15).speed(motionSpeed)) { flashingSeats = Set(seats) }
        commit(pending)
        try await pause(max(0.01, total - 0.15))
        withAnimation(.easeInOut(duration: 0.15).speed(motionSpeed)) { flashingSeats = [] }
        try await pause(0.15)
    }

    /// A 14 makes every other seat draw one card from the stock, staggered (SPEC §5.3). The step commits once (its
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
        let arrivals: [(seat: Int, card: WhotCard, isMine: Bool)] = seats.compactMap { seat in
            let before = beforeHands.indices.contains(seat) ? beforeHands[seat] : []
            let after = afterHands.indices.contains(seat) ? afterHands[seat] : []
            let beforeIDs = Set(before.map(\.id))
            guard let card = after.first(where: { !beforeIDs.contains($0.id) }) else { return nil }
            return (seat, card, seat == game.mySeat)
        }
        guard !arrivals.isEmpty else {
            commit(pending)
            try await pause(total)
            return
        }
        let flights = arrivals.map { newFlyingCard($0.card, backName: $0.isMine ? nil : game.cardBack(forSeat: $0.seat), from: origin, faceUp: false) }

        commit(pending) {
            flyingCards += flights
            for arrival in arrivals {
                if arrival.isMine { hiddenPlayerCardIDs.insert(arrival.card.id) }
                else {
                    let count = afterHands.indices.contains(arrival.seat) ? afterHands[arrival.seat].count : 0
                    hiddenSeatCards[arrival.seat] = min(count, (hiddenSeatCards[arrival.seat] ?? 0) + 1)
                }
            }
        }
        try await pause(0.05) //the hand(s) have re-laid out around the hidden slots
        for (index, item) in zip(arrivals, flights).enumerated() {
            let (arrival, flight) = item
            let afterCount = afterHands.indices.contains(arrival.seat) ? afterHands[arrival.seat].count : 0
            let target = arrival.isMine ? anchors[.handCard(arrival.card.id)] : fanSlot(seat: arrival.seat, handCount: afterCount, fromEnd: 0)
            withAnimation(.spring(response: 0.4, dampingFraction: 0.85).delay(Double(index) * 0.5).speed(motionSpeed)) {
                updateFlyingCard(flight.id) {
                    if let target {
                        $0.center = target.center
                        $0.angle = target.angle
                        $0.height = target.height
                    }
                    $0.flip = arrival.isMine ? 0 : 180
                }
            }
        }
        try await pause(max(0.05, total - 0.05))
        let flightIDs = Set(flights.map(\.id))
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            flyingCards.removeAll { flightIDs.contains($0.id) }
            for arrival in arrivals {
                if arrival.isMine { hiddenPlayerCardIDs.remove(arrival.card.id) }
                else { hiddenSeatCards[arrival.seat] = max(0, (hiddenSeatCards[arrival.seat] ?? 0) - 1) }
            }
        }
    }

    /// A no-legal-play draw or a Pick Two/Three payoff: one or more cards fly stock → the drawing seat's hand,
    /// fanned slightly for a multi-card payoff (SPEC §5.3), same shape as Idiot's `.drew`/`.pickedUp`.
    private func flyDraw(seat: Int, count: Int, pending: WhotManager.PendingStep) async throws {
        try await pause(0.016) //a frame, so anchors reflect the current layout
        let dwell = 0.5 + 0.1 * Double(max(count - 1, 0))
        let isMine = seat == game.mySeat
        let before = game.displayTable.hands.indices.contains(seat) ? game.displayTable.hands[seat] : []
        let afterHand = pending.step.after.hands.indices.contains(seat) ? pending.step.after.hands[seat] : []
        let beforeIDs = Set(before.map(\.id))
        let arriving = afterHand.filter { !beforeIDs.contains($0.id) }
        let flown = Array(arriving.suffix(6)) // cap the flight count for an unusually large stacked penalty
        guard let origin = anchors[.stock], !flown.isEmpty, isMine || game.opponentSeats.contains(seat) else {
            commit(pending)
            try await pause(dwell)
            return
        }
        let flights = flown.map { newFlyingCard($0, backName: isMine ? nil : game.cardBack(forSeat: seat), from: origin, faceUp: false) }

        commit(pending) {
            flyingCards += flights
            if isMine { hiddenPlayerCardIDs.formUnion(flown.map(\.id)) }
            else { hiddenSeatCards[seat] = min(afterHand.count, (hiddenSeatCards[seat] ?? 0) + flown.count) }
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
        let flightIDs = Set(flights.map(\.id))
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            flyingCards.removeAll { flightIDs.contains($0.id) }
            if isMine { hiddenPlayerCardIDs.subtract(flown.map(\.id)) }
            else { hiddenSeatCards[seat] = max(0, (hiddenSeatCards[seat] ?? 0) - flown.count) }
        }
        try await pause(max(0.05, dwell - flightDuration))
    }

    /// The stock ran out: the discard (minus its top card) shuffles back into it, shown as a quick shimmer on the
    /// stock badge (SPEC §5.3) — the discard pile only ever renders its single top card, so there's no per-card
    /// flight to show for the cards moving back into the stock.
    private func reshuffleMarket(_ pending: WhotManager.PendingStep) async throws {
        withAnimation(.easeOut(duration: 0.18).speed(motionSpeed)) { stockEffect.glow = 1 }
        try await pause(0.2)
        commit(pending)
        withAnimation(.easeIn(duration: 0.2).speed(motionSpeed)) { stockEffect.glow = 0 }
        try await pause(0.2)
    }

    /// Always `try await`: a cancelled driver must never fall through to a commit.
    @MainActor
    private func pause(_ seconds: Double) async throws {
        try await Task.sleep(nanoseconds: UInt64(seconds / motionSpeed * 1_000_000_000))
    }
}
