//
//  YanivGameView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// Orchestrator: layout, frame registry, the step driver. Y5a's driver only commits each step after its SPEC §5.3
/// dwell (no flying cards yet — Y5c adds those); the utility row's mode bar and hand/discard tap wiring are Y5b.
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

    // Card anchors and in-flight hiding: measured/plumbed now, used once Y5c adds flights.
    @State private var anchors: [YanivFrameSlot: CribbageCardAnchor] = [:]
    @State private var hiddenPlayerCardIDs: Set<Int> = []
    @State private var hiddenDiscardCardIDs: Set<Int> = []
    @State private var hiddenSeatCards: [Int: Int] = [:]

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
                    YanivDiscardView(maxCardHeight: 84 * scale, hiddenCardIDs: hiddenDiscardCardIDs, onAnchor: recordAnchor)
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
            }
            .coordinateSpace(.named(CribbageSpace.name))
            .onAppear { viewSize = proxy.size }
            .onChange(of: proxy.size) { _, newSize in viewSize = newSize }
        }
        .background(FeltBackgroundView(inGame: true))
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
            Spacer(minLength: 0) //YanivModeBarView goes here (Y5b)
            if game.phase == .animationPhase {
                skipButton
                    .transition(.opacity)
            }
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
                    onTap: { _ in } //wired to game.toggleSelection in Y5b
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
            hiddenPlayerCardIDs = []
            hiddenDiscardCardIDs = []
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

    /// No flights yet (Y5c adds them): every step commits the moment it happens, then dwells per SPEC §5's table.
    @MainActor
    private func animate(_ pending: YanivManager.PendingStep) async throws {
        switch pending.step.event {
        case .roundBegan:
            commit(pending)
            try await pause(0.9)
        case .discarded(_, let cards):
            commit(pending)
            try await pause(0.4 + 0.1 * Double(max(0, cards.count - 1)))
        case .drew:
            commit(pending)
            try await pause(0.4)
        case .stockReshuffled:
            commit(pending)
            try await pause(0.4)
        case .roundScored:
            commit(pending) //the scoreboard ticks; Y5d adds the results panel
            try await pause(1.2)
        case .gameOver:
            commit(pending)
            try await pause(0.2)
        }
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
