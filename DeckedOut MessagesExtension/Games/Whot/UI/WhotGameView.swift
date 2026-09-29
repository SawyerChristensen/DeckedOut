//
//  WhotGameView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// The static table (SPEC §5, W5a-b): opponents row, stock/discard, utility row (`WhotModeBarView`, plus
/// `WhotSuitPickerView` above the hand while a raised Whot waits for its called suit), the viewer's hand. The step
/// driver only dwells per event — flying cards are W5c.
struct WhotGameView: View {
    @EnvironmentObject var game: WhotManager
    @Environment(\.accessibilityShowButtonShapes) private var showButtonShapes
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @ScaledMetric(relativeTo: .largeTitle) var buttonSize: CGFloat = 36
    private var iconSize: CGFloat { showButtonShapes ? buttonSize * 0.7 : buttonSize }

    @State private var viewSize: CGSize = .zero

    // The step driver (SPEC §5.3). No flying-card state yet: nothing hides or flies until W5c.
    @State private var stepTask: Task<Void, Never>? = nil
    @State private var driverToken: Int = 0

    // Anchors are measured in `CribbageSpace` for W5c's future flights; recorded but unread until then.
    @State private var anchors: [WhotFrameSlot: CribbageCardAnchor] = [:]

    // Interaction
    @State private var showRules: Bool = false
    @State private var handShadowRadius: CGFloat = 5

    // MARK: - Main Body
    var body: some View {
        GeometryReader { proxy in
            let scale = layoutScale(for: proxy.size.height)
            let width = min(proxy.size.width, 520)

            VStack(spacing: 0) {
                WhotOpponentsView(width: width, scale: scale, onAnchor: recordAnchor)
                    .allowsHitTesting(false)
                    .padding(.top, 8)
                    .zIndex(2)
                Spacer(minLength: 4)
                WhotTableView(cardHeight: 84 * scale, onAnchor: recordAnchor)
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
        launchStepDriver()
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

    /// No flights yet (W5c): every event just commits, then dwells per SPEC §5's duration table. Every wait is
    /// scaled by motionSpeed. `.dealt` never actually fires today (the initial deal isn't an animated step, same
    /// as Scopa's `.roundBegan`-less first deal) but the switch must stay exhaustive.
    @MainActor
    private func animate(_ pending: WhotManager.PendingStep) async throws {
        switch pending.step.event {
        case .dealt:
            commit(pending)
            try await pause(0.9)
        case .played:
            commit(pending)
            try await pause(0.5)
        case .skipped(let seats):
            commit(pending)
            try await pause(0.4 * Double(max(seats.count, 1)))
        case .generalMarketDrawn(let seats):
            commit(pending)
            try await pause(0.5 * Double(max(seats.count, 1)))
        case .drew(_, let count):
            commit(pending)
            try await pause(0.5 + 0.1 * Double(max(count - 1, 0)))
        case .marketReshuffled:
            commit(pending)
            try await pause(0.4)
        case .gameOver:
            game.commitStep(id: pending.id)
            try await pause(0.2)
        }
    }

    private func commit(_ pending: WhotManager.PendingStep) {
        withAnimation(.spring(response: 0.45, dampingFraction: 0.82).speed(motionSpeed)) {
            game.commitStep(id: pending.id)
        }
    }

    private func recordAnchor(_ slot: WhotFrameSlot, _ anchor: CribbageCardAnchor) {
        anchors[slot] = anchor
    }

    /// Always `try await`: a cancelled driver must never fall through to a commit.
    @MainActor
    private func pause(_ seconds: Double) async throws {
        try await Task.sleep(nanoseconds: UInt64(seconds / motionSpeed * 1_000_000_000))
    }
}
