//
//  HeartsGameView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

struct HeartsGameView: View {
    @EnvironmentObject var game: HeartsManager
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
    @State private var anchors: [HeartsFrameSlot: CribbageCardAnchor] = [:]
    @State private var flyingCards: [HeartsFlyingCard] = []
    @State private var transientID: Int = 0
    @State private var hiddenPlayerCardIDs: Set<Int> = []
    @State private var hiddenSeatCards: [Int: Int] = [:]
    @State private var hiddenTrickSeats: Set<Int> = []
    @State private var winningSeat: Int? = nil

    // The hand-results panel (SPEC §5.4)
    @State private var shownResults: HeartsHandResultsContent? = nil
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
                    HeartsOpponentsView(width: width, scale: scale, hiddenFromEnd: hiddenSeatCards, onAnchor: recordAnchor)
                        .allowsHitTesting(false)
                        .padding(.top, 8)
                        .zIndex(2)
                    Spacer(minLength: 4)
                    scoreBoard
                        .padding(.horizontal, 12)
                    Spacer(minLength: 6)
                    HeartsTrickView(cardHeight: 84 * scale, hiddenSeats: hiddenTrickSeats, winningSeat: winningSeat, onAnchor: recordAnchor)
                        .zIndex(1)
                    Spacer(minLength: 4)
                    utilityButtonSection
                        .padding(.horizontal, showButtonShapes ? 8 : 24)
                    playersHand(scale: scale, width: width)
                        .padding(.bottom, 12)
                }
                .frame(width: width)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                resultsPanelLayer(scale: scale)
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
                RulesView(gameType: .hearts, isExpanded: true, onDismiss: { showRules = false })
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
    private func layoutScale(for height: CGFloat) -> CGFloat {
        let opponents: CGFloat = 128
        let scoreBoard: CGFloat = 4 * 25 + 14
        let trick: CGFloat = 84 * 1.7
        let utilityRow: CGFloat = 48
        let hand: CGFloat = 130 + HeartsPlayerHandView.lift + 24
        let designHeight = opponents + scoreBoard + trick + utilityRow + hand + 30
        return min(1, max(0.75, height / designHeight))
    }

    // MARK: - View Sections
    private var scoreBoard: some View {
        let table = game.displayTable
        let lowest = table.scores.min() ?? 0
        return HeartsScoreBoardView(lanes: (0..<4).map { relative in
            let seat = (game.viewerSeat + relative) % 4
            return HeartsScoreBoardView.Lane(
                id: relative,
                seat: seat,
                label: game.seatName(seat),
                score: table.scores[seat],
                handPoints: table.handPoints[seat],
                isLowest: table.scores[seat] == lowest)
        }, onAnchor: recordAnchor)
    }

    private var utilityButtonSection: some View {
        HStack(spacing: showButtonShapes ? buttonSize / 3 : buttonSize / 2) {
            rulesButton
            if game.phase == .passingPhase {
                HeartsPassBarView()
                    .transition(.scale.combined(with: .opacity))
            } else if isWaitingToPass {
                Text("Waiting to pass…", comment: "Hearts status shown while the other players choose their 3 cards to pass")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity)
            } else {
                Spacer(minLength: 0)
            }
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
                HeartsPlayerHandView(
                    cards: game.displayedPlayerHand,
                    cardHeight: cardHeight,
                    availableWidth: width - 32,
                    dimmedCardIDs: dimmedCardIDs,
                    hiddenCardIDs: hiddenPlayerCardIDs,
                    newCardIDs: game.receivedCardIDs,
                    selectedCardIDs: selectedCardIDs,
                    onAnchor: { cardID, anchor in anchors[.playerCard(cardID)] = anchor },
                    onTap: { game.phase == .passingPhase ? game.togglePassCard($0) : game.play($0) }
                )
            } else { //a watcher sits "in" seat 0, whose cards stay face down
                HeartsFaceDownFan(
                    cards: game.displayTable.hands[game.viewerSeat],
                    backName: game.cardBack(forSeat: game.viewerSeat),
                    sizeScale: 0.6 * scale,
                    availableWidth: width - 32
                )
            }
        }
        .frame(height: cardHeight + HeartsPlayerHandView.lift + 12)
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

    /// The cards raised for the pass: the ones being picked, and the locked-in ones while the others still choose.
    private var selectedCardIDs: Set<Int> {
        guard game.displayTable.phase == .passing, game.pendingSteps.isEmpty else { return [] }
        let locked = game.mySeat.flatMap { game.displayTable.passes[$0] } ?? []
        return Set((game.pendingPass + locked).map(\.id))
    }

    /// Passing is open but it isn't the viewer's turn to choose (or the viewer already has).
    private var isWaitingToPass: Bool {
        game.phase == .idlePhase && game.mySeat != nil && game.lobbyIsFull && game.displayTable.phase == .passing
    }

    private var dimmedCardIDs: Set<Int> {
        guard game.phase == .playPhase else { return [] }
        return Set(game.displayedPlayerHand.map(\.id)).subtracting(game.playableCardIDs)
    }

    @ViewBuilder
    private func resultsPanelLayer(scale: CGFloat) -> some View {
        if let content = shownResults {
            VStack {
                Spacer()
                HeartsHandResultsOverlay(content: content, waitsForNext: voiceOverEnabled, onAdvance: { resultsAdvanceRequested = true })
                    .padding(.horizontal, 16)
                    .padding(.bottom, 30 * scale)
            }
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

    // MARK: - Overlays
    @ViewBuilder
    private var statusOverlay: some View {
        if game.requiresUpdate {
            updateNotice
                .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
        } else if game.phase == .idlePhase && !isFinishedGameForWatcher {
            WaitingOverlayView(
                joinedCount: game.waitingForPlayers ? game.seats.filter { $0 != HeartsManager.unclaimedSeat }.count : nil,
                totalCount: game.waitingForPlayers ? game.seats.count : nil,
                is1v1: false,
                verticalOffset: max(0, viewSize.height / 2 - 110) // over the hand, not the trick and scores
            )
            .allowsHitTesting(false)
            .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
        } else if game.phase == .gameEndPhase {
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
            Text("Update the app to keep playing", comment: "Hearts notice when a game message came from a newer version of the app")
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

    /// The winner's total alone when the viewer won, otherwise the winner's total against the viewer's.
    private var winMessage: String {
        let scores = game.displayTable.scores
        let winner = game.displayTable.winningSeat ?? game.viewerSeat
        if winner == game.mySeat {
            return String(localized: "\(scores[winner]) points", comment: "Hearts win screen score line when the player won: their final total")
        }
        return String(localized: "\(scores[winner]) to \(scores[game.viewerSeat])", comment: "Hearts win screen score line when the player lost: the winner's final total, then the player's")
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
        .accessibilityLabel(Text("Skip", comment: "Hearts Voice Control label for skipping the animations"))
        .accessibilityHint(Text("Skips to the end of the animations.", comment: "Hearts VoiceOver hint for the skip button"))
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
            hiddenTrickSeats = []
            winningSeat = nil
            shownResults = nil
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

    /// Commit the moment the change becomes visible, then dwell. Every wait is scaled by motionSpeed.
    @MainActor
    private func animate(_ pending: HeartsManager.PendingStep) async throws {
        switch pending.step.event {
        case .passed(let seat):
            try await flyPass(from: seat, pending: pending)
        case .exchanged:
            commit(pending) { hiddenSeatCards = [:] } //the passed cards leave the fans for good; the received ones deal in
            try await pause(0.7)
        case .played(let seat, let card):
            try await flyToTrick(card, from: seat, pending: pending)
        case .trickWon(let seat, let cards, _):
            try await sweepTrick(cards, wonBy: seat, pending: pending) //the winner's points badge bumps as the commit lands
        case .handScored(let result):
            let content = game.handResultsContent(id: pending.id, result: result)
            commit(pending) //the scoreboard tallies the points while the panel explains them
            try await presentResults(content)
        case .newDeal:
            commit(pending) { shownResults = nil } //the fresh hands deal in through each card's staggered entrance
            try await pause(0.7)
        case .gameWon:
            game.commitStep(id: pending.id)
            try await pause(0.2)
        }
    }

    /// Shows the scored hand until it's tapped or its dwell ends; under VoiceOver it waits for "Next". A new deal takes the panel down itself.
    private func presentResults(_ content: HeartsHandResultsContent) async throws {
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

        if case .newDeal? = game.pendingSteps.first?.step.event { return }
        withAnimation(.easeInOut(duration: 0.25).speed(motionSpeed)) { shownResults = nil }
    }

    private func commit(_ pending: HeartsManager.PendingStep, alongside changes: () -> Void = {}) {
        withAnimation(.spring(response: 0.45, dampingFraction: 0.82).speed(motionSpeed)) {
            game.commitStep(id: pending.id)
            changes()
        }
    }

    private func newFlyingCard(_ card: Card, backName: String?, from anchor: CribbageCardAnchor, faceUp: Bool) -> HeartsFlyingCard {
        transientID += 1
        return HeartsFlyingCard(id: transientID, card: card, backName: backName, center: anchor.center, angle: anchor.angle, height: anchor.height, flip: faceUp ? 0 : 180)
    }

    private func updateFlyingCard(_ id: Int, _ change: (inout HeartsFlyingCard) -> Void) {
        guard let index = flyingCards.firstIndex(where: { $0.id == id }) else { return }
        change(&flyingCards[index])
    }

    /// Where a seat's card takes off: the player's own card, or the slot at the end of a face-down fan.
    private func launchAnchor(for card: Card, seat: Int) -> CribbageCardAnchor? {
        if seat == game.mySeat { return anchors[.playerCard(card.id)] }
        let count = game.displayTable.hands.indices.contains(seat) ? game.displayTable.hands[seat].count : 0
        return anchors[.opponentSlot(seat: seat, index: max(count - 1, 0))]
    }

    /// The card leaves its hand for the trick's slot for that seat (an opponent's turns face up on the way), then lands as the committed step.
    private func flyToTrick(_ card: Card, from seat: Int, pending: HeartsManager.PendingStep) async throws {
        try await pause(0.016) //a frame, so anchors reflect the current layout
        guard let target = anchors[.trickSlot(seat: seat)] else {
            commit(pending)
            try await pause(0.5)
            return
        }
        let isMine = seat == game.mySeat
        let flight = newFlyingCard(card, backName: isMine ? nil : game.cardBack(forSeat: seat), from: launchAnchor(for: card, seat: seat) ?? target, faceUp: isMine)

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { //hide the source in the same update that shows the flight
            flyingCards.append(flight)
            if isMine {
                hiddenPlayerCardIDs.insert(card.id)
            } else {
                hiddenSeatCards[seat, default: 0] += 1
            }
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
        try await pause(0.48)
        commit(pending) {
            flyingCards.removeAll { $0.id == flight.id }
            if isMine {
                hiddenPlayerCardIDs.remove(card.id)
            } else {
                hiddenSeatCards[seat] = max(0, (hiddenSeatCards[seat] ?? 0) - 1)
            }
        }
    }

    /// Where a pass is headed: the middle of the target's fan (the viewer's own hand, or an opponent's).
    private func passDestination(to target: Int) -> CribbageCardAnchor? {
        if target == game.mySeat {
            let hand = game.displayedPlayerHand
            return hand.isEmpty ? nil : anchors[.playerCard(hand[hand.count / 2].id)]
        }
        let count = game.displayTable.hands.indices.contains(target) ? game.displayTable.hands[target].count : 0
        return anchors[.opponentSlot(seat: target, index: count / 2)]
    }

    /// Three face-down cards slide off the end of the passing opponent's fan toward the seat they're for and fade out.
    /// The viewer's own pass needs no flight: those cards stay raised in the hand until the exchange. The passed cards stay hidden in the fan until then too.
    private func flyPass(from seat: Int, pending: HeartsManager.PendingStep) async throws {
        try await pause(0.016) //a frame, so anchors reflect the current layout
        let after = pending.step.after
        let cards = after.passes.indices.contains(seat) ? (after.passes[seat] ?? []) : []
        let count = game.displayTable.hands.indices.contains(seat) ? game.displayTable.hands[seat].count : 0
        guard seat != game.mySeat, let target = after.passTarget(fromSeat: seat), let destination = passDestination(to: target) else {
            commit(pending)
            try await pause(0.5)
            return
        }
        let flights = cards.enumerated().compactMap { offset, card -> HeartsFlyingCard? in
            guard let from = anchors[.opponentSlot(seat: seat, index: count - 1 - offset)] else { return nil }
            return newFlyingCard(card, backName: game.cardBack(forSeat: seat), from: from, faceUp: false)
        }

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { //hide the fan's cards in the same update that shows the flights
            flyingCards += flights
            hiddenSeatCards[seat, default: 0] += flights.count
        }
        try await pause(0.02)
        for (index, flight) in flights.enumerated() {
            withAnimation(.easeIn(duration: 0.35).delay(Double(index) * 0.06).speed(motionSpeed)) {
                updateFlyingCard(flight.id) {
                    $0.center = destination.center
                    $0.angle = destination.angle
                    $0.height = destination.height * 0.8
                    $0.opacity = 0
                }
            }
        }
        try await pause(0.55)

        let flightIDs = Set(flights.map(\.id))
        commit(pending) { flyingCards.removeAll { flightIDs.contains($0.id) } }
    }

    /// The winning card glows, then all four cards shrink into the winner's scoreboard lane and the trick clears.
    private func sweepTrick(_ cards: [Card?], wonBy seat: Int, pending: HeartsManager.PendingStep) async throws {
        withAnimation(.easeInOut(duration: 0.2).speed(motionSpeed)) { winningSeat = seat }
        try await pause(0.3)

        guard let pile = anchors[.scoreLane(seat: seat)] else {
            commit(pending) { winningSeat = nil }
            try await pause(0.2)
            return
        }
        let flights = cards.enumerated().compactMap { cardSeat, card -> HeartsFlyingCard? in
            guard let card, let from = anchors[.trickSlot(seat: cardSeat)] else { return nil }
            return newFlyingCard(card, backName: nil, from: from, faceUp: true)
        }

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            flyingCards += flights
            hiddenTrickSeats = Set(0..<4)
            winningSeat = nil
        }
        try await pause(0.02)
        withAnimation(.easeIn(duration: 0.3).speed(motionSpeed)) {
            for flight in flights {
                updateFlyingCard(flight.id) {
                    $0.center = pile.center
                    $0.angle = .zero
                    $0.height = pile.height
                    $0.opacity = 0.2
                }
            }
        }
        try await pause(0.3)

        let flightIDs = Set(flights.map(\.id))
        commit(pending) {
            flyingCards.removeAll { flightIDs.contains($0.id) }
            hiddenTrickSeats = []
        }
        try await pause(0.2)
    }

    private func recordAnchor(_ slot: HeartsFrameSlot, _ anchor: CribbageCardAnchor) {
        anchors[slot] = anchor
    }

    /// Always `try await`: a cancelled driver must never fall through to a commit.
    @MainActor
    private func pause(_ seconds: Double) async throws {
        try await Task.sleep(nanoseconds: UInt64(seconds / motionSpeed * 1_000_000_000))
    }
}
