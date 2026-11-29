//
//  EuchreGameView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

struct EuchreGameView: View {
    @EnvironmentObject var game: EuchreManager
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
    @State private var anchors: [EuchreFrameSlot: CribbageCardAnchor] = [:]
    @State private var flyingCards: [EuchreFlyingCard] = []
    @State private var transientID: Int = 0
    @State private var hiddenPlayerCardIDs: Set<Int> = []
    @State private var hiddenSeatCards: [Int: Int] = [:]
    @State private var hiddenTrickSeats: Set<Int> = []
    @State private var hidesUpCard: Bool = false
    @State private var winningSeat: Int? = nil
    @State private var passingSeat: Int? = nil
    @State private var showsThrownInBanner: Bool = false

    // The hand-results panel (SPEC §5.4)
    @State private var shownResults: EuchreHandResultsContent? = nil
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
                    EuchreOpponentsView(width: width, scale: scale, hiddenFromEnd: hiddenSeatCards, passingSeat: passingSeat, onAnchor: recordAnchor)
                        .allowsHitTesting(false)
                        .padding(.top, 8)
                        .zIndex(2)
                    Spacer(minLength: 4)
                    scoreBoard
                        .padding(.horizontal, 12)
                    Spacer(minLength: 6)
                    EuchreTrickView(cardHeight: 84 * scale, hiddenSeats: hiddenTrickSeats, winningSeat: winningSeat, onAnchor: recordAnchor)
                        .overlay { EuchreUpCardView(cardHeight: 84 * scale, hidesUpCard: hidesUpCard, onAnchor: recordAnchor) }
                        .overlay(alignment: .topLeading) { EuchreTrumpBadge().allowsHitTesting(false) }
                        .overlay { thrownInBanner }
                        .zIndex(1)
                    Spacer(minLength: 4)
                    utilityButtonSection
                        .padding(.horizontal, showButtonShapes ? 8 : 24)
                    playersHand(scale: scale, width: width)
                        .padding(.bottom, 12)
                }
                .frame(width: width)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                flyingCardLayer
                resultsPanelLayer(scale: scale)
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
                RulesView(gameType: .euchre, isExpanded: true, onDismiss: { showRules = false })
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
        let scoreBoard: CGFloat = 2 * 25 + 14
        let trick: CGFloat = 84 * 1.7
        let utilityRow: CGFloat = 48
        let hand: CGFloat = 130 + EuchrePlayerHandView.lift + EuchrePlayerHandView.selectionRise + 24
        let designHeight = opponents + scoreBoard + trick + utilityRow + hand + 30
        return min(1, max(0.75, height / designHeight))
    }

    // MARK: - View Sections
    private var scoreBoard: some View {
        let table = game.displayTable
        return EuchreScoreBoardView(lanes: (0..<2).map { relativeTeam in
            let team = (game.myTeam + relativeTeam) % 2
            return EuchreScoreBoardView.Lane(
                id: relativeTeam,
                label: game.laneLabel(forRelativeTeam: relativeTeam),
                score: table.scores[team],
                tricks: game.tricksTaken(forTeam: team))
        }, onAnchor: recordAnchor)
    }

    private var utilityButtonSection: some View {
        HStack(spacing: showButtonShapes ? buttonSize / 3 : buttonSize / 2) {
            rulesButton
            switch game.phase {
            case .biddingPhase:
                EuchreBidBarView()
                    .transition(.scale.combined(with: .opacity))
            case .discardPhase:
                EuchreDiscardBarView()
                    .transition(.scale.combined(with: .opacity))
            case .idlePhase where game.mySeat != nil && game.lobbyIsFull && game.displayTable.phase == .dealerDiscard:
                Text("Dealer is discarding…", comment: "Euchre note shown to everyone but the dealer while the dealer picks a card to discard")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity)
            default:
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
                EuchrePlayerHandView(
                    cards: game.displayedPlayerHand,
                    cardHeight: cardHeight,
                    availableWidth: width - 32,
                    dimmedCardIDs: dimmedCardIDs,
                    selectedCardIDs: game.pendingDiscard.map { [$0.id] } ?? [],
                    hiddenCardIDs: hiddenPlayerCardIDs,
                    isSittingOut: game.viewerIsSittingOut,
                    onAnchor: { cardID, anchor in anchors[.playerCard(cardID)] = anchor },
                    onTap: { game.phase == .discardPhase ? game.selectDiscard($0) : game.play($0) }
                )
            } else { //a watcher sits "in" seat 0, whose cards stay face down
                EuchreFaceDownFan(
                    cards: game.displayTable.hands[game.viewerSeat],
                    backName: game.cardBack(forSeat: game.viewerSeat),
                    sizeScale: 0.6 * scale,
                    availableWidth: width - 32
                )
            }
        }
        .frame(height: cardHeight + EuchrePlayerHandView.lift + EuchrePlayerHandView.selectionRise + 12)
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

    private var dimmedCardIDs: Set<Int> {
        guard game.phase == .playPhase else { return [] }
        return Set(game.displayedPlayerHand.map(\.id)).subtracting(game.playableCardIDs)
    }

    /// "Everyone passed", over the middle of the table while a thrown-in hand is redealt.
    @ViewBuilder
    private var thrownInBanner: some View {
        if showsThrownInBanner {
            Text(verbatim: game.thrownInText)
                .font(.headline)
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Capsule().fill(Color(white: 0.15).opacity(0.85)))
                .transition(.scale(scale: 0.8).combined(with: .opacity))
                .accessibilityAddTraits(.isStaticText)
                .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private func resultsPanelLayer(scale: CGFloat) -> some View {
        if let content = shownResults {
            VStack {
                Spacer()
                EuchreHandResultsOverlay(content: content, waitsForNext: voiceOverEnabled, onAdvance: { resultsAdvanceRequested = true })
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
                joinedCount: game.waitingForPlayers ? game.seats.filter { $0 != EuchreManager.unclaimedSeat }.count : nil,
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
            Text("Update the app to keep playing", comment: "Euchre notice when a game message came from a newer version of the app")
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

    /// The final score line, winner first.
    private var winMessage: String {
        let scores = game.displayTable.scores
        let winner = game.displayTable.winningTeam ?? game.myTeam
        return String(localized: "\(scores[winner]) to \(scores[1 - winner])", comment: "Euchre win screen score line: the winning team's score, then the losing team's")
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
        .accessibilityLabel(Text("Skip", comment: "Euchre Voice Control label for skipping the animations"))
        .accessibilityHint(Text("Skips to the end of the animations.", comment: "Euchre VoiceOver hint for the skip button"))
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
            hidesUpCard = false
            winningSeat = nil
            passingSeat = nil
            showsThrownInBanner = false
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

    /// Commit the moment the change becomes visible, then dwell (SPEC §5 durations). A finished trick dwells first, so all four cards are seen.
    /// Card flights for plays, trick sweeps, the pickup and the discard, and the hand-results panel. Every wait is scaled by motionSpeed.
    /// The turn-down needs no flight: `EuchreUpCardView` flips the up-card itself when the committed phase becomes round 2.
    @MainActor
    private func animate(_ pending: EuchreManager.PendingStep) async throws {
        switch pending.step.event {
        case .passed(let seat):
            commit(pending) { passingSeat = seat } //the seat's "Pass" pill pops in
            try await pause(0.4)
            withAnimation(.easeOut(duration: 0.2).speed(motionSpeed)) { passingSeat = nil }
        case .called:
            commit(pending) //the maker's trump badge pops in, and a sitting-out partner's fan slides back
            try await pause(0.7)
        case .upCardTurnedDown:
            commit(pending)
            try await pause(0.5)
        case .pickedUp(let seat, let card):
            try await flyPickup(card, to: seat, pending: pending)
        case .discarded(let seat):
            try await flyDiscard(from: seat, pending: pending)
        case .thrownIn:
            commit(pending) { showsThrownInBanner = true }
            try await pause(0.8)
            withAnimation(.easeOut(duration: 0.2).speed(motionSpeed)) { showsThrownInBanner = false }
        case .played(let seat, let card):
            try await flyToTrick(card, from: seat, pending: pending)
        case .trickWon(let seat, let cards):
            try await sweepTrick(cards, wonBy: seat, pending: pending)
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
    private func presentResults(_ content: EuchreHandResultsContent) async throws {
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

    private func commit(_ pending: EuchreManager.PendingStep, alongside changes: () -> Void = {}) {
        withAnimation(.spring(response: 0.45, dampingFraction: 0.82).speed(motionSpeed)) {
            game.commitStep(id: pending.id)
            changes()
        }
    }

    private func recordAnchor(_ slot: EuchreFrameSlot, _ anchor: CribbageCardAnchor) {
        anchors[slot] = anchor
    }

    private func newFlyingCard(_ card: Card, backName: String?, from anchor: CribbageCardAnchor, faceUp: Bool) -> EuchreFlyingCard {
        transientID += 1
        return EuchreFlyingCard(id: transientID, card: card, backName: backName, center: anchor.center, angle: anchor.angle, height: anchor.height, flip: faceUp ? 0 : 180)
    }

    private func updateFlyingCard(_ id: Int, _ change: (inout EuchreFlyingCard) -> Void) {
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
    private func flyToTrick(_ card: Card, from seat: Int, pending: EuchreManager.PendingStep) async throws {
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

    /// Where the picked-up card lands: the slot at the end of the dealer's fan, or the viewer's last card.
    private func pickupTarget(seat: Int) -> CribbageCardAnchor? {
        if seat == game.mySeat {
            guard let last = game.displayedPlayerHand.last else { return nil }
            return anchors[.playerCard(last.id)]
        }
        let count = game.displayTable.hands.indices.contains(seat) ? game.displayTable.hands[seat].count : 0
        return anchors[.opponentSlot(seat: seat, index: max(count - 1, 0))]
    }

    /// The up-card leaves the middle for the dealer's fan (turning face down on its way to an opponent), then the sixth card lands as the committed step.
    private func flyPickup(_ card: Card, to seat: Int, pending: EuchreManager.PendingStep) async throws {
        try await pause(0.016) //a frame, so anchors reflect the current layout
        guard let from = anchors[.upCard], let target = pickupTarget(seat: seat) else {
            commit(pending)
            try await pause(0.6)
            return
        }
        let isMine = seat == game.mySeat
        let flight = newFlyingCard(card, backName: isMine ? nil : game.cardBack(forSeat: seat), from: from, faceUp: true)

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { //hide the up-card in the same update that shows the flight
            flyingCards.append(flight)
            hidesUpCard = true
        }
        try await pause(0.02)
        withAnimation(.spring(response: 0.5, dampingFraction: 0.85).speed(motionSpeed)) {
            updateFlyingCard(flight.id) {
                $0.center = target.center
                $0.angle = target.angle
                $0.height = target.height
                $0.flip = isMine ? 0 : 180
            }
        }
        try await pause(0.55)
        commit(pending) {
            flyingCards.removeAll { $0.id == flight.id }
            hidesUpCard = false
        }
    }

    /// One face-down card leaves the dealer's fan (the viewer's own card turns over on the way) for the kitty, then the step commits.
    private func flyDiscard(from seat: Int, pending: EuchreManager.PendingStep) async throws {
        try await pause(0.016) //a frame, so anchors reflect the current layout
        guard let card = pending.step.after.kitty.last, let target = anchors[.kittySlot], let from = launchAnchor(for: card, seat: seat) else {
            commit(pending)
            try await pause(0.4)
            return
        }
        let isMine = seat == game.mySeat
        let flight = newFlyingCard(card, backName: isMine ? nil : game.cardBack(forSeat: seat), from: from, faceUp: isMine)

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
        withAnimation(.spring(response: 0.4, dampingFraction: 0.85).speed(motionSpeed)) {
            updateFlyingCard(flight.id) {
                $0.center = target.center
                $0.angle = .zero
                $0.height = target.height
                $0.flip = 180
            }
        }
        try await pause(0.4)
        commit(pending) {
            flyingCards.removeAll { $0.id == flight.id }
            if isMine {
                hiddenPlayerCardIDs.remove(card.id)
            } else {
                hiddenSeatCards[seat] = max(0, (hiddenSeatCards[seat] ?? 0) - 1)
            }
        }
    }

    /// The winning card glows, then the cards (three when a seat sits out) shrink into the winning team's scoreboard marker and the trick clears.
    private func sweepTrick(_ cards: [Card?], wonBy seat: Int, pending: EuchreManager.PendingStep) async throws {
        withAnimation(.easeInOut(duration: 0.2).speed(motionSpeed)) { winningSeat = seat }
        try await pause(0.3)

        guard let pile = anchors[.teamLane(relativeTeam: game.relativeTeam(ofSeat: seat))] else {
            commit(pending) { winningSeat = nil }
            return
        }
        let flights = cards.enumerated().compactMap { cardSeat, card -> EuchreFlyingCard? in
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
    }

    /// Always `try await`: a cancelled driver must never fall through to a commit.
    @MainActor
    private func pause(_ seconds: Double) async throws {
        try await Task.sleep(nanoseconds: UInt64(seconds / motionSpeed * 1_000_000_000))
    }
}
