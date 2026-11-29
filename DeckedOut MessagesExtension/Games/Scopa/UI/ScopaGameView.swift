//
//  ScopaGameView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/28/26.
//

import SwiftUI

struct ScopaGameView: View {
    @EnvironmentObject var game: ScopaManager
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
    @State private var anchors: [ScopaFrameSlot: CribbageCardAnchor] = [:]
    @State private var flyingCards: [ScopaFlyingCard] = []
    @State private var transientID: Int = 0
    @State private var isDealingTable: Bool = false
    @State private var showScopaBanner: Bool = false
    @State private var hiddenPlayerCardIDs: Set<Int> = []
    @State private var hiddenTableCardIDs: Set<Int> = []
    @State private var hiddenSeatCards: [Int: Int] = [:]

    // The round-results panel (SPEC §5.4)
    @State private var shownResults: ScopaResultsContent? = nil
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
                    ScopaOpponentsView(width: width, scale: scale, hiddenFromEnd: hiddenSeatCards, onAnchor: recordAnchor)
                        .allowsHitTesting(false)
                        .padding(.top, 8)
                        .zIndex(2)
                    Spacer(minLength: 4)
                    scoreBoard
                        .padding(.horizontal, 12)
                    Spacer(minLength: 6)
                    ScopaTableView(maxCardHeight: 84 * scale, hiddenCardIDs: hiddenTableCardIDs, isDealing: isDealingTable, onAnchor: recordAnchor)
                        .frame(height: 176 * scale)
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
                if showScopaBanner { scopaBanner }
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
                RulesView(gameType: .scopa, isExpanded: true, onDismiss: { showRules = false })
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
    private func layoutScale(for height: CGFloat) -> CGFloat {
        let opponents: CGFloat = 128
        let scoreBoard: CGFloat = 80
        let table: CGFloat = 176
        let utilityRow: CGFloat = 48
        let hand: CGFloat = 110 + ScopaPlayerHandView.lift + 24
        let designHeight = opponents + scoreBoard + table + utilityRow + hand + 30
        return min(1, max(0.75, height / designHeight))
    }

    // MARK: - View Sections
    private var scoreBoard: some View {
        let table = game.displayTable
        return ScopaScoreBoardView(
            chips: game.teamsFromViewer.map { team in
                ScopaScoreBoardView.Chip(id: game.relativeTeam(ofTeam: team), label: game.teamLabel(team), score: table.scores[team])
            },
            roundNumber: table.roundNumber + 1,
            target: scopaTargetScore)
    }

    private var utilityButtonSection: some View {
        HStack(spacing: showButtonShapes ? buttonSize / 3 : buttonSize / 2) {
            rulesButton
            ScopaModeBarView()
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
        let cardHeight = 110 * scale
        Group {
            if game.mySeat != nil {
                ScopaPlayerHandView(
                    cards: game.displayedHand,
                    cardHeight: cardHeight,
                    selectedCardID: game.selectedHandCard?.id,
                    hiddenCardIDs: hiddenPlayerCardIDs,
                    onAnchor: { cardID, anchor in anchors[.handCard(cardID)] = anchor },
                    onTap: { game.tapHand($0) }
                )
            } else { //a watcher sits "in" seat 0, whose cards stay face down
                ScopaFaceDownFan(
                    cards: game.displayTable.hands[game.viewerSeat],
                    backName: game.cardBack(forSeat: game.viewerSeat),
                    sizeScale: 0.6 * scale,
                    availableWidth: width - 32
                )
            }
        }
        .frame(height: cardHeight + ScopaPlayerHandView.lift + 12)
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
            ScopaResultsOverlay(content: content, waitsForNext: voiceOverEnabled, onAdvance: { resultsAdvanceRequested = true })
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

    /// The flourish over the table when a capture clears it.
    private var scopaBanner: some View {
        Text("Scopa!", comment: "Scopa banner shown when a capture sweeps every card off the table")
            .font(.system(size: 44, weight: .heavy, design: .serif))
            .foregroundStyle(Color.winYellow)
            .shadow(color: .black.opacity(0.6), radius: 6, y: 2)
            .allowsHitTesting(false)
            .accessibilityHidden(true) //the step's VoiceOver announcement names the scopa
            .transition(.scale(scale: 0.5).combined(with: .opacity))
            .zIndex(5)
    }

    // MARK: - Overlays
    @ViewBuilder
    private var statusOverlay: some View {
        if game.requiresUpdate {
            updateNotice
                .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
        } else if game.phase == .idlePhase && !isFinishedGameForWatcher {
            WaitingOverlayView(
                joinedCount: game.waitingForPlayers ? game.seats.filter { $0 != ScopaManager.unclaimedSeat }.count : nil,
                totalCount: game.waitingForPlayers ? game.seats.count : nil,
                is1v1: false,
                verticalOffset: max(0, viewSize.height / 2 - 110) // over the hand, not the table and scores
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
            Text("Update the app to keep playing", comment: "Scopa notice when a game message came from a newer version of the app")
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

    /// The final totals, winner first, then the rest from highest down.
    private var winMessage: String {
        let scores = game.displayTable.scores
        let winner = game.displayTable.winningTeam ?? game.viewerTeam
        let others = scores.indices.filter { $0 != winner }.map { scores[$0] }.sorted(by: >)
        return ([scores[winner]] + others).map(String.init).joined(separator: " – ")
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
        .accessibilityLabel(Text("Skip", comment: "Scopa Voice Control label for skipping the animations"))
        .accessibilityHint(Text("Skips to the end of the animations.", comment: "Scopa VoiceOver hint for the skip button"))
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
            isDealingTable = false
            showScopaBanner = false
            shownResults = nil
            resultsAdvanceRequested = false
            hiddenPlayerCardIDs = []
            hiddenTableCardIDs = []
            hiddenSeatCards = [:]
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

    /// Cards fly to where the step puts them, then the step is committed (SPEC §5 durations). A flight with no anchor to
    /// aim at falls back to committing and dwelling.
    @MainActor
    private func animate(_ pending: ScopaManager.PendingStep) async throws {
        switch pending.step.event {
        case .roundBegan:
            isDealingTable = true //the table cards grow in one by one; the hands' own entrances stagger alongside
            commit(pending) { shownResults = nil }
            try await pause(0.9)
            isDealingTable = false
        case .trailed(let seat, let card):
            try await flyToTable(card, from: seat, pending: pending)
        case .captured(let seat, let card, let taken, let scopa):
            try await flyCapture(card, taken: taken, scopa: scopa, by: seat, pending: pending)
        case .dealt:
            commit(pending) //the new cards grow into each hand and the stock count ticks down
            try await pause(0.6)
        case .sweptRemaining(let seat, let cards):
            try await sweepRemaining(cards, to: seat, pending: pending)
        case .roundScored(let result):
            let content = game.roundResultsContent(id: pending.id, result: result)
            commit(pending) //the scoreboard tallies the points while the panel explains them
            try await presentResults(content)
        case .gameOver:
            game.commitStep(id: pending.id)
            try await pause(0.2)
        }
    }

    /// Shows the scored round until it's tapped or its dwell ends; under VoiceOver it waits for "Next". A new round takes the panel down itself.
    private func presentResults(_ content: ScopaResultsContent) async throws {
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

    /// The trailed card leaves its hand for the table the moment the step commits, and lands in the slot the grid gave it.
    private func flyToTable(_ card: Card, from seat: Int, pending: ScopaManager.PendingStep) async throws {
        try await pause(0.016) //a frame, so anchors reflect the current layout
        let isMine = seat == game.mySeat
        let flight = newFlyingCard(card, backName: isMine ? nil : game.cardBack(forSeat: seat), from: launchAnchor(for: card, seat: seat), faceUp: isMine)
        anchors[.tableCard(card.id)] = nil //a stale slot from an earlier round must not be a target
        withAnimation(.spring(response: 0.45, dampingFraction: 0.82).speed(motionSpeed)) {
            flyingCards.append(flight) //the card leaves the hand in this commit, so the flight takes over from the same spot
            hiddenTableCardIDs.insert(card.id)
            game.commitStep(id: pending.id)
        }
        try await pause(0.05) //the grid lays the new card out
        if let target = anchors[.tableCard(card.id)] {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.85).speed(motionSpeed)) {
                updateFlyingCard(flight.id) {
                    $0.center = target.center
                    $0.angle = .zero
                    $0.height = target.height
                    $0.flip = 0
                }
            }
            try await pause(0.42)
        }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            flyingCards.removeAll { $0.id == flight.id }
            hiddenTableCardIDs.remove(card.id)
        }
    }

    /// The played card lands on the first card it takes, the whole group pulses, then it all shrinks into the capturer's pile.
    private func flyCapture(_ card: Card, taken: [Card], scopa: Bool, by seat: Int, pending: ScopaManager.PendingStep) async throws {
        try await pause(0.016)
        let takenAnchors = taken.compactMap { anchors[.tableCard($0.id)] }
        guard let landing = takenAnchors.first else {
            commit(pending)
            try await pause(scopa ? 1.1 : 0.8)
            return
        }
        let isMine = seat == game.mySeat
        let pile = pileAnchor(seat: seat)
        let played = newFlyingCard(card, backName: isMine ? nil : game.cardBack(forSeat: seat), from: launchAnchor(for: card, seat: seat), faceUp: isMine)

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { //hide the source in the same update that shows the flight
            flyingCards.append(played)
            setSourceHidden(true, card: card, seat: seat)
        }
        try await pause(0.02)
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85).speed(motionSpeed)) {
            updateFlyingCard(played.id) {
                $0.center = CGPoint(x: landing.center.x + 8, y: landing.center.y + 8) //on top, offset a little so both read
                $0.angle = .zero
                $0.height = landing.height
                $0.flip = 0
            }
        }
        try await pause(0.36)

        let takenFlights = taken.compactMap { takenCard -> ScopaFlyingCard? in
            guard let anchor = anchors[.tableCard(takenCard.id)] else { return nil }
            return newFlyingCard(takenCard, backName: nil, from: anchor, faceUp: true)
        }
        var flightIDs = Set(takenFlights.map(\.id))
        flightIDs.insert(played.id)
        withTransaction(transaction) { //the table copies vanish under their look-alikes
            flyingCards += takenFlights
            hiddenTableCardIDs.formUnion(taken.map(\.id))
        }
        withAnimation(.easeOut(duration: 0.12).speed(motionSpeed)) {
            for id in flightIDs { updateFlyingCard(id) { $0.height *= 1.1 } }
        }
        if scopa {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            withAnimation(.spring(response: 0.4, dampingFraction: 0.6).speed(motionSpeed)) { showScopaBanner = true }
        }
        try await pause(0.12)
        withAnimation(.easeIn(duration: 0.3).speed(motionSpeed)) {
            for id in flightIDs {
                updateFlyingCard(id) {
                    $0.center = pile.center
                    $0.angle = .zero
                    $0.height = pile.height
                    $0.opacity = 0.2
                }
            }
        }
        try await pause(0.3)

        commit(pending) {
            flyingCards.removeAll { flightIDs.contains($0.id) }
            hiddenTableCardIDs.subtract(taken.map(\.id))
            setSourceHidden(false, card: card, seat: seat)
        }
        if scopa {
            try await pause(0.3) //let the banner be read
            withAnimation(.easeOut(duration: 0.2).speed(motionSpeed)) { showScopaBanner = false }
        }
    }

    /// The last capturer takes whatever is left on the table: every card shrinks into that seat's pile.
    private func sweepRemaining(_ cards: [Card], to seat: Int, pending: ScopaManager.PendingStep) async throws {
        try await pause(0.2) //a beat to see what is left
        let flights = cards.compactMap { card -> ScopaFlyingCard? in
            guard let anchor = anchors[.tableCard(card.id)] else { return nil }
            return newFlyingCard(card, backName: nil, from: anchor, faceUp: true)
        }
        guard !flights.isEmpty else {
            commit(pending)
            try await pause(0.4)
            return
        }
        let pile = pileAnchor(seat: seat)
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            flyingCards += flights
            hiddenTableCardIDs.formUnion(cards.map(\.id))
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
            hiddenTableCardIDs.subtract(cards.map(\.id))
        }
        try await pause(0.05)
    }

    private func newFlyingCard(_ card: Card, backName: String?, from anchor: CribbageCardAnchor, faceUp: Bool) -> ScopaFlyingCard {
        transientID += 1
        return ScopaFlyingCard(id: transientID, card: card, backName: backName, center: anchor.center, angle: anchor.angle, height: anchor.height, flip: faceUp ? 0 : 180)
    }

    private func updateFlyingCard(_ id: Int, _ change: (inout ScopaFlyingCard) -> Void) {
        guard let index = flyingCards.firstIndex(where: { $0.id == id }) else { return }
        change(&flyingCards[index])
    }

    /// Where a seat's card takes off: the player's own card, or the slot at the end of a face-down fan. A watcher's own
    /// seat has no anchors, so its plays rise from the bottom edge.
    private func launchAnchor(for card: Card, seat: Int) -> CribbageCardAnchor {
        let found: CribbageCardAnchor?
        if seat == game.mySeat {
            found = anchors[.handCard(card.id)]
        } else {
            let count = game.displayTable.hands.indices.contains(seat) ? game.displayTable.hands[seat].count : 0
            found = anchors[.opponentSlot(seat: seat, index: max(count - 1, 0))]
        }
        return found ?? CribbageCardAnchor(center: CGPoint(x: viewSize.width / 2, y: viewSize.height - 60), height: 100)
    }

    /// The marker beside an opponent's plate; the viewer's own captures (and a watcher's seat) slide off the bottom edge.
    private func pileAnchor(seat: Int) -> CribbageCardAnchor {
        anchors[.capturePile(seat: seat)] ?? CribbageCardAnchor(center: CGPoint(x: viewSize.width / 2, y: viewSize.height + 60), height: 40)
    }

    /// Keeps a card that is mid-flight out of its hand until the step commits and the hand loses it for real.
    private func setSourceHidden(_ hidden: Bool, card: Card, seat: Int) {
        if seat == game.mySeat {
            if hidden { hiddenPlayerCardIDs.insert(card.id) } else { hiddenPlayerCardIDs.remove(card.id) }
        } else {
            hiddenSeatCards[seat] = max(0, (hiddenSeatCards[seat] ?? 0) + (hidden ? 1 : -1))
        }
    }

    private func commit(_ pending: ScopaManager.PendingStep, alongside changes: () -> Void = {}) {
        withAnimation(.spring(response: 0.45, dampingFraction: 0.82).speed(motionSpeed)) {
            game.commitStep(id: pending.id)
            changes()
        }
    }

    private func recordAnchor(_ slot: ScopaFrameSlot, _ anchor: CribbageCardAnchor) {
        anchors[slot] = anchor
    }

    /// Always `try await`: a cancelled driver must never fall through to a commit.
    @MainActor
    private func pause(_ seconds: Double) async throws {
        try await Task.sleep(nanoseconds: UInt64(seconds / motionSpeed * 1_000_000_000))
    }
}
