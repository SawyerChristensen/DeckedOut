//
//  YanivGameView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// Orchestrator: layout, frame registry, the step driver, and the flying-card animations (SPEC §5.3).
struct YanivGameView: View {
    @EnvironmentObject var game: YanivManager
    @Environment(\.accessibilityShowButtonShapes) private var showButtonShapes
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @ScaledMetric(relativeTo: .largeTitle) var buttonSize: CGFloat = 36
    private var iconSize: CGFloat { showButtonShapes ? buttonSize * 0.7 : buttonSize }

    @State private var viewSize: CGSize = .zero

    // The step driver (SPEC §5.3)
    @State private var stepTask: Task<Void, Never>? = nil
    @State private var driverToken: Int = 0

    // Card flights (SPEC §5.3): anchors are measured in `CribbageSpace`, the overlay layer draws in the same space
    @State private var anchors: [YanivFrameSlot: CribbageCardAnchor] = [:]
    @State private var flyingCards: [YanivFlyingCard] = []
    @State private var transientID: Int = 0
    @State private var stockEffect: YanivStockEffect = YanivStockEffect()
    @State private var hiddenPlayerCardIDs: Set<Int> = []
    @State private var hiddenDiscardCardIDs: Set<Int> = []
    @State private var hiddenSeatCards: [Int: Int] = [:]

    // The round-results panel (SPEC §5.4)
    @State private var shownResults: YanivResultsContent? = nil
    @State private var resultsAdvanceRequested: Bool = false
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled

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
                    YanivOpponentsView(width: width, scale: scale, hiddenFromEnd: hiddenSeatCards, onAnchor: recordAnchor)
                        .allowsHitTesting(false)
                        .padding(.top, 8)
                        .zIndex(2)
                    Spacer(minLength: 4)
                    roundInfo
                    Spacer(minLength: 4)
                    YanivDiscardView(maxCardHeight: 84 * scale, hiddenCardIDs: hiddenDiscardCardIDs, stockEffect: stockEffect, onAnchor: recordAnchor)
                        .frame(height: 120 * scale)
                        .padding(.horizontal, 16)
                        .zIndex(1)
                    Spacer(minLength: 4)
                    utilityButtonSection
                        .padding(.horizontal, showButtonShapes ? 8 : 24)
                    playersHand(scale: scale, width: width)
                        .padding(.bottom, 12)
                }
                .frame(width: width)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                resultsPanelLayer
                flyingCardLayer
            }
            .coordinateSpace(.named(CribbageSpace.name))
            .onAppear { viewSize = proxy.size }
            .onChange(of: proxy.size) { _, newSize in viewSize = newSize }
        }
        .background(FeltBackgroundView())
        .overlay { statusOverlay }
        .accessibilityHidden(showRules)
        .overlay {
            if showRules {
                RulesView(gameType: .yaniv, isExpanded: true, onDismiss: { showRules = false })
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
            if newPhase != .playPhase { game.cancelSelection(haptic: false) } //a stale pick must not linger past the viewer's turn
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

    /// Everything fits the expanded extension on the smallest phones: shrink the table below its design height, never grow it.
    /// A 5-seat game needs a second opponent row, so its design height is taller than 2-4 seats'.
    private func layoutScale(for height: CGFloat) -> CGFloat {
        let opponentRows = game.opponentSeats.count <= 3 ? 1 : 2
        let plateHeight: CGFloat = 130 // fan + name row + stats row, from YanivOpponentsView's own sizing
        let opponents = plateHeight * CGFloat(opponentRows) + (opponentRows > 1 ? 10 : 0)
        let roundInfoHeight: CGFloat = 30
        let table: CGFloat = 120
        let utilityRow: CGFloat = 48
        let hand: CGFloat = 130 + YanivPlayerHandView.lift + 24
        let designHeight = opponents + roundInfoHeight + table + utilityRow + hand + 30
        return min(1, max(0.7, height / designHeight))
    }

    // MARK: - View Sections
    private var roundInfo: some View {
        HStack(spacing: 10) {
            Text("Round \(game.displayTable.roundNumber + 1)", comment: "Yaniv caption showing the current round number, 1-based. %lld is the round")
            if game.mySeat != nil {
                Text("Score: \(game.displayTable.scores[game.viewerSeat])", comment: "Yaniv caption showing the viewer's own cumulative score. %lld is the score")
            }
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(.white.opacity(0.75))
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .background(Capsule().fill(Color.black.opacity(0.24)))
        .frame(maxWidth: .infinity)
    }

    private var utilityButtonSection: some View {
        HStack(spacing: showButtonShapes ? buttonSize / 3 : buttonSize / 2) {
            rulesButton
            YanivModeBarView()
                .frame(maxWidth: .infinity, alignment: .leading)
            if game.phase == .animationPhase {
                skipButton
                    .transition(.opacity)
            }
            CardSizeButton(iconSize: iconSize) //at the row's far end, away from the sort and rules buttons
        }
        .frame(height: max(44, iconSize + (showButtonShapes ? 20 : 4)))
        .animation(.spring(response: 0.5, dampingFraction: 0.7).speed(motionSpeed), value: game.phase)
    }

    @ViewBuilder
    private func playersHand(scale: CGFloat, width: CGFloat) -> some View {
        let cardHeight = 130 * scale
        Group {
            if game.mySeat != nil {
                YanivPlayerHandView(
                    cards: game.displayedHand,
                    cardHeight: cardHeight,
                    availableWidth: width - 32,
                    dimmedCardIDs: dimmedCardIDs,
                    hiddenCardIDs: hiddenPlayerCardIDs,
                    selectedCardIDs: Set(game.selectedCardIDs),
                    onAnchor: { cardID, anchor in anchors[.handCard(cardID)] = anchor },
                    onTap: game.toggleSelection
                )
            } else { //a watcher sits "in" seat 0, whose cards stay face down
                YanivFaceDownFan(
                    cards: game.displayTable.hands[game.viewerSeat],
                    backName: game.cardBack(forSeat: game.viewerSeat),
                    sizeScale: 0.6 * scale,
                    availableWidth: width - 32
                )
            }
        }
        .frame(height: cardHeight + YanivPlayerHandView.lift + 12)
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

    @ViewBuilder
    private var resultsPanelLayer: some View {
        if let content = shownResults {
            YanivResultsOverlay(content: content, waitsForNext: voiceOverEnabled, onAdvance: { resultsAdvanceRequested = true })
                .padding(.horizontal, 16)
                .id(content.id)
                .transition(.scale(scale: 0.9).combined(with: .opacity))
                .zIndex(3)
        }
    }

    private var flyingCardLayer: some View {
        ZStack(alignment: .topLeading) {
            ForEach(flyingCards) { flying in
                CardView(frontImage: flying.card.imageName, backImageName: flying.backName, cardHeight: flying.height, rotation: flying.flip)
                    .frame(width: flying.height * 0.7, height: flying.height)
                    .rotationEffect(flying.angle)
                    .shadow(color: .black.opacity(0.3), radius: 8)
                    .opacity(flying.opacity)
                    .position(flying.center)
                    .transition(.identity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .zIndex(4)
    }

    /// A card that, added to the current selection, would no longer form a valid combo (SPEC §5).
    private var dimmedCardIDs: Set<Int> {
        guard game.phase == .playPhase else { return [] }
        let selected = game.selectedCards
        return Set(game.displayedHand.compactMap { card -> Int? in
            guard !game.selectedCardIDs.contains(card.id) else { return nil }
            return YanivTable.isValidCombo(selected + [card]) ? nil : card.id
        })
    }

    // MARK: - Overlays
    @ViewBuilder
    private var statusOverlay: some View {
        if game.requiresUpdate {
            updateNotice
                .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
        } else if game.phase == .idlePhase && !isFinishedGameForWatcher {
            WaitingOverlayView(
                joinedCount: game.waitingForPlayers ? game.seats.filter { $0 != YanivManager.unclaimedSeat }.count : nil,
                totalCount: game.waitingForPlayers ? game.seats.count : nil,
                is1v1: false,
                verticalOffset: max(0, viewSize.height / 2 - 110) // over the hand, not the table and scores
            )
            .allowsHitTesting(false)
            .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
        } else if game.phase == .gameEndPhase {
            WinScreenView(playerHasWon: game.displayPlayerHasWon, winMessage: winMessage, showsResultLine: false)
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
            Text("Update the app to keep playing", comment: "Yaniv notice when a game message came from a newer version of the app")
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

    /// The plain form SPEC §5 calls for: no extra results beyond the last round's panel, which already showed the
    /// final scores — so `showsResultLine` is off and this headline carries the whole message, including the rare
    /// no-winner edge case where every remaining seat was eliminated in the same round.
    private var winMessage: String {
        guard game.displayTable.winningSeat != nil else {
            return String(localized: "The game has ended", comment: "Yaniv win screen headline for the rare case where every remaining seat is eliminated in the same round and nobody wins")
        }
        return game.displayPlayerHasWon
            ? String(localized: "You won!", comment: "Yaniv win screen headline when the local player is the last one standing")
            : String(localized: "Your opponent won!", comment: "Yaniv win screen headline when someone else is the last one standing")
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
        .accessibilityLabel(Text("Skip", comment: "Yaniv Voice Control label for skipping the animations"))
        .accessibilityHint(Text("Skips to the end of the animations.", comment: "Yaniv VoiceOver hint for the skip button"))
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
            stockEffect = YanivStockEffect()
            hiddenPlayerCardIDs = []
            hiddenDiscardCardIDs = []
            hiddenSeatCards = [:]
            shownResults = nil
            resultsAdvanceRequested = false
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

    /// Cards fly to where the step puts them, then the step is committed (SPEC §5's duration table).
    @MainActor
    private func animate(_ pending: YanivManager.PendingStep) async throws {
        switch pending.step.event {
        case .roundBegan:
            commit(pending) { shownResults = nil } //the hands and the starting discard card deal in via their own staggered entrances
            try await pause(0.9)
        case .discarded(let seat, let cards):
            try await flyDiscard(cards, from: seat, pending: pending)
        case .drew(let seat, let source, let card):
            try await flyDraw(seat: seat, source: source, card: card, pending: pending)
        case .stockReshuffled:
            try await reshuffleStock(pending)
        case .roundScored(let result):
            let content = game.roundResultsContent(id: pending.id, result: result)
            commit(pending) //the scoreboard ticks while the panel explains it
            try await presentResults(content)
        case .gameOver:
            commit(pending)
            try await pause(0.2)
        }
    }

    /// Shows the scored round until it's tapped or its dwell ends; under VoiceOver it waits for "Next". A new round
    /// takes the panel down itself (`.roundBegan`'s commit above); game over instead fades it here.
    private func presentResults(_ content: YanivResultsContent) async throws {
        resultsAdvanceRequested = false
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8).speed(motionSpeed)) {
            shownResults = content
        }
        let dwell = voiceOverEnabled ? Double.greatestFiniteMagnitude : 2.6 / motionSpeed
        var waited = 0.0
        while !resultsAdvanceRequested && waited < dwell {
            try await Task.sleep(nanoseconds: 50_000_000)
            waited += 0.05
        }
        resultsAdvanceRequested = false

        if case .roundBegan? = game.pendingSteps.first?.step.event { return }
        withAnimation(.easeInOut(duration: 0.25).speed(motionSpeed)) { shownResults = nil }
    }

    /// The combo leaves the hand (or an opponent's fan) for the discard fan, landing at the grid's freshly laid-out
    /// positions (SPEC §5: 0.4 + 0.1 per extra card). Those slots don't exist until the commit replaces the
    /// previous play with this one, so — like Scopa's `flyToTable` — this commits first, with the new slots
    /// hidden, then reads the anchor and flies there.
    private func flyDiscard(_ cards: [YanivCard], from seat: Int, pending: YanivManager.PendingStep) async throws {
        try await pause(0.016) //a frame, so anchors reflect the current layout
        let isMine = seat == game.mySeat
        let handCount = game.displayTable.hands.indices.contains(seat) ? game.displayTable.hands[seat].count : 0
        let flights = cards.enumerated().map { index, card -> YanivFlyingCard in
            let launch = isMine ? anchors[.handCard(card.id)] : fanSlot(seat: seat, handCount: handCount, fromEnd: cards.count - 1 - index)
            return newFlyingCard(card, backName: isMine ? nil : game.cardBack(forSeat: seat), from: launch ?? fallbackAnchor(), faceUp: true)
        }
        withAnimation(.spring(response: 0.45, dampingFraction: 0.82).speed(motionSpeed)) {
            flyingCards += flights //the cards leave their source in this commit, so the flights take over from the same spot
            hiddenDiscardCardIDs.formUnion(cards.map(\.id))
            game.commitStep(id: pending.id)
        }
        try await pause(0.05) //the discard fan lays out the new play
        for (index, flight) in flights.enumerated() {
            guard let target = anchors[.discardCard(cards[index].id)] else { continue }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.85).speed(motionSpeed)) {
                updateFlyingCard(flight.id) {
                    $0.center = target.center
                    $0.angle = target.angle
                    $0.height = target.height
                    $0.flip = 0
                }
            }
        }
        try await pause(0.35 + 0.1 * Double(max(0, cards.count - 1)))
        let flightIDs = Set(flights.map(\.id))
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            flyingCards.removeAll { flightIDs.contains($0.id) }
            hiddenDiscardCardIDs.subtract(cards.map(\.id))
        }
    }

    /// The drawn card flies to the acting seat's hand: from the stock, face down until it lands in the viewer's own
    /// hand (SPEC's `.drew` (stock)), or from the discard fan's picked end card, already face up (SPEC's `.drew`
    /// (pickup)) — by the time this runs, `.discarded` already buried the previous play, so a pickup's origin is
    /// the anchor last reported for that card while it was still on screen. Either way, 0.4.
    private func flyDraw(seat: Int, source: YanivDrawSource, card: YanivCard, pending: YanivManager.PendingStep) async throws {
        try await pause(0.016) //a frame, so anchors reflect the current layout
        let isMine = seat == game.mySeat
        let handCount = game.displayTable.hands.indices.contains(seat) ? game.displayTable.hands[seat].count : 0
        let origin: CribbageCardAnchor
        let originFaceUp: Bool
        switch source {
        case .stock:
            origin = anchors[.stock] ?? fallbackAnchor()
            originFaceUp = false
        case .pickupFirst, .pickupLast:
            origin = anchors[.discardCard(card.id)] ?? anchors[.stock] ?? fallbackAnchor()
            originFaceUp = true
        }
        let flight = newFlyingCard(card, backName: isMine ? nil : game.cardBack(forSeat: seat), from: origin, faceUp: originFaceUp)

        withAnimation(.spring(response: 0.45, dampingFraction: 0.82).speed(motionSpeed)) {
            flyingCards.append(flight) //the card lands in this commit, so the flight takes over from the same spot
            if isMine { hiddenPlayerCardIDs.insert(card.id) }
            else { hiddenSeatCards[seat] = min(handCount + 1, (hiddenSeatCards[seat] ?? 0) + 1) }
            game.commitStep(id: pending.id)
        }
        try await pause(0.05) //the hand has re-laid out around the new card
        let target = isMine ? anchors[.handCard(card.id)] : fanSlot(seat: seat, handCount: handCount + 1, fromEnd: 0)
        if let target {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.85).speed(motionSpeed)) {
                updateFlyingCard(flight.id) {
                    $0.center = target.center
                    $0.angle = target.angle
                    $0.height = target.height
                    $0.flip = isMine ? 0 : 180
                }
            }
        }
        try await pause(0.32)
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            flyingCards.removeAll { $0.id == flight.id }
            if isMine { hiddenPlayerCardIDs.remove(card.id) }
            else { hiddenSeatCards[seat] = max(0, (hiddenSeatCards[seat] ?? 0) - 1) }
        }
    }

    /// No cards to move (the fan only ever shows the current play, not the buried history) — just a shimmer on the
    /// stock badge while the history becomes the new stock (SPEC: 0.4).
    private func reshuffleStock(_ pending: YanivManager.PendingStep) async throws {
        withAnimation(.easeOut(duration: 0.18).speed(motionSpeed)) { stockEffect.glow = 1 }
        try await pause(0.2)
        commit(pending)
        withAnimation(.easeIn(duration: 0.2).speed(motionSpeed)) { stockEffect.glow = 0 }
        try await pause(0.2)
    }

    private func newFlyingCard(_ card: YanivCard, backName: String?, from anchor: CribbageCardAnchor, faceUp: Bool) -> YanivFlyingCard {
        transientID += 1
        return YanivFlyingCard(id: transientID, card: card, backName: backName, center: anchor.center, angle: anchor.angle, height: anchor.height, flip: faceUp ? 0 : 180)
    }

    private func updateFlyingCard(_ id: Int, _ change: (inout YanivFlyingCard) -> Void) {
        guard let index = flyingCards.firstIndex(where: { $0.id == id }) else { return }
        change(&flyingCards[index])
    }

    /// A face-down fan only draws its last `visualCap` cards, so slot indices count within those, from the fan's end.
    private func fanSlot(seat: Int, handCount: Int, fromEnd: Int) -> CribbageCardAnchor? {
        let visible = min(handCount, YanivFaceDownFan.visualCap)
        return anchors[.opponentSlot(seat: seat, index: max(visible - 1 - fromEnd, 0))]
    }

    /// Where a flight launches or lands when no real anchor is on screen for it.
    private func fallbackAnchor() -> CribbageCardAnchor {
        CribbageCardAnchor(center: CGPoint(x: viewSize.width / 2, y: viewSize.height - 60), height: 100)
    }

    private func commit(_ pending: YanivManager.PendingStep, alongside changes: () -> Void = {}) {
        withAnimation(.spring(response: 0.45, dampingFraction: 0.82).speed(motionSpeed)) {
            game.commitStep(id: pending.id)
            changes()
        }
    }

    private func recordAnchor(_ slot: YanivFrameSlot, _ anchor: CribbageCardAnchor) {
        anchors[slot] = anchor
    }

    /// Always `try await`: a cancelled driver must never fall through to a commit.
    @MainActor
    private func pause(_ seconds: Double) async throws {
        try await Task.sleep(nanoseconds: UInt64(seconds / motionSpeed * 1_000_000_000))
    }
}
