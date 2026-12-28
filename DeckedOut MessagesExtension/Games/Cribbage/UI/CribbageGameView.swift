//
//  CribbageGameView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/11/26.
//

import SwiftUI

struct CribbageGameView: View {
    @EnvironmentObject var game: CribbageManager
    @Environment(\.accessibilityShowButtonShapes) private var showButtonShapes
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @ObservedObject private var cardBackSelection = CurrentTheme.shared
    @ScaledMetric(relativeTo: .largeTitle) var buttonSize: CGFloat = 36
    private var iconSize: CGFloat { showButtonShapes ? buttonSize * 0.7 : buttonSize }

    // Layout, measured in the "cribTable" coordinate space (SPEC A16)
    @State private var anchors: [CribbageAnchorSlot: CribbageCardAnchor] = [:]
    @State private var viewSize: CGSize = .zero

    // The step driver and what it draws while a step plays (SPEC A6, A7)
    @State private var stepTask: Task<Void, Never>? = nil
    @State private var driverToken: Int = 0
    @State private var transientID: Int = 0
    @State private var flyingCards: [CribbageFlyingCard] = []
    @State private var hiddenPlayerCardIDs: Set<Int> = []
    @State private var hiddenSeatCards: [Int: Int] = [:]
    @State private var fadingPile: [Card] = []
    @State private var pileFadeOut: Bool = false
    @State private var callouts: [CribbageCallout] = []
    @State private var shownScore: CribbageShowContent? = nil
    @State private var showAdvanceRequested: Bool = false

    // Interaction
    @State private var raisedCardID: Int? = nil //the card lifted by a first tap during the play (SPEC A17)
    @State private var showRules: Bool = false
    @State private var handShadowRadius: CGFloat = 5

    // MARK: - Main Body
    var body: some View {
        GeometryReader { proxy in
            let scale = layoutScale(for: proxy.size.height)
            let width = min(proxy.size.width, 520)

            ZStack {
                VStack(spacing: 0) {
                    opponentsSection(scale: scale, width: width)
                        .padding(.top, 8)
                    Spacer(minLength: 4)
                    scoreBoard
                        .padding(.horizontal, 12)
                    Spacer(minLength: 6)
                    tableCenter(scale: scale)
                    Spacer(minLength: 4)
                    utilityButtonSection
                        .padding(.horizontal, showButtonShapes ? 8 : 24)
                    playersHand(scale: scale, width: width)
                        .padding(.bottom, 12)
                }
                .frame(width: width)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                showPanelLayer(scale: scale)
                calloutLayer
                flyingCardLayer
            }
            .coordinateSpace(.named(CribbageSpace.name))
            .onAppear { viewSize = proxy.size }
            .onChange(of: proxy.size) { _, newSize in viewSize = newSize }
        }
        .background(FeltBackgroundView())
        .overlay { statusOverlay }
        .accessibilityHidden(while: showRules)
        .overlay {
            if showRules {
                RulesView(gameType: .cribbage, isExpanded: true, onDismiss: { showRules = false })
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
        .onChange(of: game.phase) { _, newPhase in
            if newPhase != .playPhase && newPhase != .animationPhase { raisedCardID = nil }
        }
        .onDisappear {
            stepTask?.cancel()
            stepTask = nil
        }
    }

    /// Everything fits the expanded extension on the smallest phones (SPEC A15): shrink the table below its design height, never grow it.
    private func layoutScale(for height: CGFloat) -> CGFloat {
        let opponents: CGFloat = game.playerCount == 2 ? 104 : 128
        let scoreBoard = CGFloat(game.displayTable.teamCount) * 23 + 14
        let tableCenter: CGFloat = 26 + 84 + 20
        let utilityRow: CGFloat = 48
        let hand: CGFloat = 130 + CribbagePlayerHandView.raise + 24
        let designHeight = opponents + scoreBoard + tableCenter + utilityRow + hand + 30
        return min(1, max(0.75, height / designHeight))
    }

    // MARK: - View Sections
    private func opponentsSection(scale: CGFloat, width: CGFloat) -> some View {
        CribbageOpponentsView(seats: game.opponentSeats, width: width, scale: scale, hiddenFromEnd: hiddenSeatCards, onAnchor: recordAnchor)
            .allowsHitTesting(false)
            .zIndex(2)
    }

    private var scoreBoard: some View {
        let table = game.displayTable
        return CribbageScoreBoardView(lanes: (0..<table.teamCount).map { relativeTeam in
            let team = (game.myTeam + relativeTeam) % table.teamCount
            return CribbageScoreBoardView.Lane(
                id: relativeTeam,
                label: game.laneLabel(forRelativeTeam: relativeTeam),
                score: table.scores[team],
                previousScore: table.previousScores[team])
        })
    }

    private func tableCenter(scale: CGFloat) -> some View {
        CribbageTableCenterView(
            cardHeight: 84 * scale,
            fadingPile: fadingPile,
            pileFadeOut: pileFadeOut,
            pileGlows: raisedCardID != nil && game.phase == .playPhase,
            cribGlows: game.canConfirmCribDiscard,
            onAnchor: recordAnchor,
            onPileTap: playRaisedCard,
            onCribTap: confirmCrib
        )
        .zIndex(1)
    }

    private var utilityButtonSection: some View {
        HStack(spacing: showButtonShapes ? buttonSize / 3 : buttonSize / 2) {
            rulesButton
            sortButton
            if game.phase == .discardPhase {
                cribButton
                    .transition(.scale.combined(with: .opacity))
            }
            if game.canSelectCribCards {
                Text(verbatim: game.discardHint)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: .leading)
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
                CribbagePlayerHandView(
                    cards: game.displayedPlayerHand,
                    cardHeight: cardHeight,
                    availableWidth: width - 32,
                    raisedCardIDs: raisedCardIDs,
                    dimmedCardIDs: dimmedCardIDs,
                    hiddenCardIDs: hiddenPlayerCardIDs,
                    onTap: handleCardTap,
                    onAccessibilityActivate: handleAccessibilityActivate,
                    onAnchor: { cardID, anchor in anchors[.playerCard(cardID)] = anchor }
                )
            } else { //a watcher sits "in" seat 0, whose cards stay face down
                CribbageFaceDownFan(
                    seat: game.viewerSeat,
                    cards: game.displayTable.hands[game.viewerSeat],
                    backName: game.cardBack(forSeat: game.viewerSeat),
                    sizeScale: 0.6 * scale,
                    hiddenFromEnd: hiddenSeatCards[game.viewerSeat] ?? 0,
                    onAnchor: recordAnchor
                )
            }
        }
        .frame(height: cardHeight + CribbagePlayerHandView.raise + 12)
        .frame(maxWidth: .infinity)
        .reportsCribbageAnchor(height: cardHeight) { anchors[.seatHand(game.viewerSeat)] = $0 }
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

    private var raisedCardIDs: Set<Int> {
        if game.displayTable.phase == .discarding { return Set(game.selectedForCrib.map(\.id)) }
        guard let raisedCardID else { return [] }
        return [raisedCardID]
    }

    private var dimmedCardIDs: Set<Int> {
        guard game.phase == .playPhase else { return [] }
        return Set(game.displayedPlayerHand.map(\.id)).subtracting(game.playableCardIDs)
    }

    // MARK: - Overlays
    @ViewBuilder
    private var statusOverlay: some View {
        if game.requiresUpdate {
            updateNotice
                .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
        } else if game.phase == .idlePhase && !isFinishedGameForWatcher {
            WaitingOverlayView(
                joinedCount: game.isJoiningPhase ? game.seats.filter { $0 != CribbageManager.unclaimedSeat }.count : nil,
                totalCount: game.isJoiningPhase ? game.seats.count : nil,
                is1v1: game.is1v1,
                verticalOffset: max(0, viewSize.height / 2 - 110) // over the hand, not the pile and count (SPEC A22)
            )
            .allowsHitTesting(false) //crib cards can be picked while waiting (SPEC A13); the manager guards every action
            .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
        } else if game.phase == .gameEndPhase {
            WinScreenView(playerHasWon: game.displayPlayerHasWon, winMessage: winMessage, detail: skunkText)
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
            Text("Update the app to keep playing", comment: "Cribbage notice when a game message came from a newer version of the app")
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
        let scores = game.displayTable.scores
        let myScore = scores[game.myTeam]
        let bestOther = scores.enumerated().filter { $0.offset != game.myTeam }.map(\.element).max() ?? 0
        return String(localized: "You: \(myScore)\nBest: \(bestOther)", comment: "Win screen message for Golf")
    }

    /// Cosmetic only, never stored: the loser finished at 90 or below (60 or below for a double).
    private var skunkText: String? {
        let table = game.displayTable
        guard let winner = table.winningTeam else { return nil }
        let loserScore = game.displayPlayerHasWon
            ? (table.scores.enumerated().filter { $0.offset != winner }.map(\.element).max() ?? CribbageTable.winningScore)
            : table.scores[game.myTeam]
        if loserScore <= 60 {
            return String(localized: "Double skunk!", comment: "Cribbage win screen: the loser finished with 60 points or fewer (a 'double skunk', a crushing win)")
        }
        if loserScore <= 90 {
            return String(localized: "Skunk!", comment: "Cribbage win screen: the loser finished with 90 points or fewer (a 'skunk', a lopsided win)")
        }
        return nil
    }

    @ViewBuilder
    private func showPanelLayer(scale: CGFloat) -> some View {
        if let content = shownScore {
            VStack {
                Spacer()
                CribbageShowOverlay(content: content, waitsForNext: voiceOverEnabled, onAdvance: { showAdvanceRequested = true })
                    .padding(.horizontal, 16)
                    .padding(.bottom, 30 * scale)
            }
            .id(content.id)
            .transition(.scale(scale: 0.9).combined(with: .opacity))
            .zIndex(3)
        }
    }

    private var calloutLayer: some View {
        ZStack(alignment: .topLeading) {
            ForEach(callouts) { callout in
                VStack(spacing: 4) {
                    ForEach(Array(callout.lines.enumerated()), id: \.offset) { _, line in
                        Text(verbatim: line)
                            .font(.subheadline.weight(.heavy))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(Color.black.opacity(0.72)))
                            .overlay(Capsule().stroke(Color.winYellow.opacity(0.6), lineWidth: 1))
                    }
                }
                .position(callout.anchor)
                .offset(y: callout.hasRisen ? -20 : 0)
                .transition(.scale(scale: 0.7).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
        .accessibilityHidden(true) //the same text is announced (SPEC A18)
        .zIndex(4)
    }

    private var flyingCardLayer: some View {
        ZStack(alignment: .topLeading) {
            ForEach(flyingCards) { flying in
                CardView(frontImage: flying.card.imageName, backImageName: flying.backName, cardHeight: flying.height, rotation: flying.flip)
                    .frame(width: flying.height * 0.7, height: flying.height)
                    .rotationEffect(flying.angle)
                    .shadow(color: .black.opacity(0.3), radius: 8)
                    .position(flying.center)
                    .transition(.identity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .zIndex(5)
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

    private var sortButton: some View {
        Button(action: {
            let impact = UIImpactFeedbackGenerator(style: .light)
            impact.impactOccurred()
            withAnimation(.spring(response: 0.5, dampingFraction: 1).speed(motionSpeed)) {
                game.cycleSortMode()
            }
        }) {
            HStack {
                Image(systemName: game.sortMode == 0 ? "arrow.left.arrow.right" : (game.sortMode == 1 ? "arrow.up.right" : "arrow.right"))
                    .font(.system(size: iconSize))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: iconSize, height: iconSize, alignment: .center)

                if showButtonShapes {
                    Text(game.sortMode == 0 ? "Sort" : (game.sortMode == 1 ? "Suit/Rank" : "Rank"))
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
        .accessibilityLabel(Text("Sort hand", comment: "Voice Control label for sorting the player's hand"))
        .accessibilityValue(sortModeValue)
        .accessibilityHint(Text("Cycles between the original order, sorted by suit and rank, and sorted by rank.", comment: "VoiceOver hint for the sort button"))
        .accessibilityInputLabels([
            Text("Sort", comment: "Voice Control input label"),
            Text("Sort hand", comment: "Voice Control input label"),
            Text("Sort cards", comment: "Voice Control input label")
        ])
    }

    private var sortModeValue: Text {
        switch game.sortMode {
        case 1:  return Text("Sorted by suit and rank", comment: "Cribbage VoiceOver value for the sort button: the hand is sorted by suit, then rank")
        case 2:  return Text("Sorted by rank", comment: "Cribbage VoiceOver value for the sort button: the hand is sorted by rank")
        default: return Text("Dealt order", comment: "Cribbage VoiceOver value for the sort button: the hand is in the order it was dealt")
        }
    }

    private var cribButton: some View {
        Button(action: confirmCrib) {
            HStack(spacing: 6) {
                Image(systemName: "tray.and.arrow.down.fill")
                    .font(.system(size: iconSize * 0.7))
                Text("Crib", comment: "Cribbage button that puts the selected cards into the crib (the dealer's bonus hand)")
                    .font(.headline)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(.white.opacity(game.canConfirmCribDiscard ? 1.0 : 0.5))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .opacity(game.canConfirmCribDiscard ? 1 : 0.6)
                    .overlay {
                        if game.canConfirmCribDiscard {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.green.opacity(0.35))
                        }
                    }
            )
        }
        .buttonStyle(.plain)
        .animation(.easeInOut(duration: 0.2).speed(motionSpeed), value: game.canConfirmCribDiscard)
        .accessibilityLabel(Text("Crib", comment: "Cribbage button that puts the selected cards into the crib (the dealer's bonus hand)"))
        .accessibilityHint(Text("Puts the selected cards in the crib.", comment: "VoiceOver hint for the Cribbage Crib button"))
        .accessibilityInputLabels([
            Text("Crib", comment: "Cribbage button that puts the selected cards into the crib (the dealer's bonus hand)"),
            Text("Send to crib", comment: "Voice Control input label – Cribbage Crib button"),
            Text("Discard to crib", comment: "Voice Control input label – Cribbage Crib button")
        ])
    }

    private var skipButton: some View {
        Button(action: skipAnimations) {
            HStack(spacing: 4) {
                Text("Skip", comment: "Cribbage button that skips the rest of the animations")
                Image(systemName: "forward.end.fill")
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white.opacity(0.9))
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Capsule().fill(Color.black.opacity(0.35)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Skip", comment: "Cribbage button that skips the rest of the animations"))
        .accessibilityHint(Text("Skips to the end of the animations.", comment: "VoiceOver hint for the Cribbage Skip button"))
    }

    // MARK: - Helper Functions
    private func recordAnchor(_ slot: CribbageAnchorSlot, _ anchor: CribbageCardAnchor) {
        anchors[slot] = anchor
    }

    private func handleCardTap(_ card: Card) {
        if game.displayTable.phase == .discarding {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7).speed(motionSpeed)) {
                game.toggleCribSelection(card) //guards (and gives error feedback) itself
            }
            return
        }
        guard game.phase == .playPhase, game.playableCardIDs.contains(card.id) else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        if raisedCardID == card.id { //second tap on the raised card plays it
            game.play(card)
        } else {
            HapticManager.instance.playCardReorder()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7).speed(motionSpeed)) {
                raisedCardID = card.id
            }
        }
    }

    private func handleAccessibilityActivate(_ card: Card) {
        if game.displayTable.phase == .discarding {
            game.toggleCribSelection(card)
        } else {
            game.play(card)
        }
    }

    private func playRaisedCard() {
        guard game.phase == .playPhase,
              let raisedCardID,
              let card = game.displayedPlayerHand.first(where: { $0.id == raisedCardID }) else { return }
        game.play(card)
    }

    private func confirmCrib() {
        guard game.phase == .discardPhase else { return }
        game.confirmCribDiscard()
    }

    private func skipAnimations() {
        stepTask?.cancel()
        stepTask = nil
        game.skipPendingSteps() //bumps the reset generation, which clears the table's in-flight state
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
            fadingPile = []
            pileFadeOut = false
            callouts = []
            shownScore = nil
            showAdvanceRequested = false
        }
    }

    @MainActor
    private func runSteps() async {
        while let pending = game.pendingSteps.first {
            do {
                try await animate(pending)
            } catch {
                return //cancelled mid-step: exit without committing (SPEC A6)
            }
            if game.pendingSteps.first?.id == pending.id { return } //the step was never committed (its queue was replaced); a restart takes over
        }
        game.hasPerformedInitialLoad = true
        game.revealGameEndIfNeeded()
    }

    /// Animate, then commit the moment the change becomes visible, then dwell (SPEC A7). Every wait is scaled by motionSpeed.
    @MainActor
    private func animate(_ pending: PendingStep) async throws {
        switch pending.step.event {
        case .discarded(let seat, let cards):
            try await flyToCrib(cards, from: seat, pending: pending)
            try await pause(0.1)

        case .starterCut(let card):
            try await flyStarter(card, pending: pending)
            try await pause(0.2)

        case .heels(let dealer):
            commit(pending)
            try await callout([CribbageManager.heelsText], at: anchors[.starter]?.center ?? seatCalloutPoint(dealer), for: 1.0)

        case .played(let seat, let card, _, let score):
            try await flyToPile(card, from: seat, pending: pending)
            let lines = CribbageManager.calloutLines(for: score)
            if lines.isEmpty {
                try await pause(0.15)
            } else {
                try await callout(lines, at: pileCalloutPoint, for: 1.0)
            }

        case .go(let seat):
            commit(pending)
            try await callout([CribbageManager.goText], at: seatCalloutPoint(seat), for: 0.8)

        case .goPoint(let seat, let isLastCard):
            commit(pending)
            try await callout([isLastCard ? CribbageManager.lastCardText : CribbageManager.goPointText], at: seatCalloutPoint(seat), for: 1.0)

        case .countReset:
            fadingPile = game.displayTable.countCards
            commit(pending)
            withAnimation(.easeIn(duration: 0.45).speed(motionSpeed)) { pileFadeOut = true }
            try await pause(0.45)
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                fadingPile = []
                pileFadeOut = false
            }

        case .showHand(let seat, let cards, let score):
            commit(pending)
            try await presentShow(showContent(for: pending, title: game.handTitle(seat), seat: seat, cards: cards, score: score))

        case .showCrib(let dealer, let cards, let score):
            commit(pending)
            try await presentShow(showContent(for: pending, title: game.cribTitle(dealer), seat: dealer, cards: cards, score: score))

        case .newDeal:
            commit(pending) { shownScore = nil }
            try await pause(0.7)

        case .gameWon:
            commit(pending) { shownScore = nil }
            try await pause(0.2)
        }
    }

    private func commit(_ pending: PendingStep, alongside changes: () -> Void = {}) {
        withAnimation(.spring(response: 0.45, dampingFraction: 0.82).speed(motionSpeed)) {
            game.commitStep(id: pending.id)
            changes()
        }
        CribbageManager.postAnnouncement(game.announcement(for: pending.step.event))
    }

    private func pause(_ seconds: Double) async throws {
        try await Task.sleep(nanoseconds: UInt64(seconds / motionSpeed * 1_000_000_000))
    }

    private func newFlyingCard(_ card: Card, backName: String?, from anchor: CribbageCardAnchor, faceUp: Bool) -> CribbageFlyingCard {
        transientID += 1
        return CribbageFlyingCard(id: transientID, card: card, backName: backName, center: anchor.center, angle: anchor.angle, height: anchor.height, flip: faceUp ? 0 : 180)
    }

    /// Sends a card from a hand to the middle of the table, as the other games' go to the discard pile: a little past its
    /// place, and back. What it returns ends when the card is there and still.
    private func fly(_ changes: () -> Void) -> AsyncStream<Void> {
        let (landing, landed) = AsyncStream.makeStream(of: Void.self)
        CardFlight.toDiscard(speed: motionSpeed, changes) { landed.finish() }
        return landing
    }

    /// Holds a step up until its card is still: only then is it taken over by the real one, and only then does it slap.
    private func untilOver(_ landing: AsyncStream<Void>) async throws {
        for await _ in landing {}
        try Task.checkCancellation() //the wait ends early when the table is skipped, and nothing may be committed then
    }

    private func updateFlyingCard(_ id: Int, _ change: (inout CribbageFlyingCard) -> Void) {
        guard let index = flyingCards.firstIndex(where: { $0.id == id }) else { return }
        change(&flyingCards[index])
    }

    /// Where a seat's card takes off: the player's own card, or the slot at the end of a face-down fan.
    private func launchAnchor(for card: Card, seat: Int, fromEnd offset: Int) -> CribbageCardAnchor? {
        if seat == game.mySeat { return anchors[.playerCard(card.id)] }
        let count = game.displayTable.hands.indices.contains(seat) ? game.displayTable.hands[seat].count : 0
        return anchors[.seatSlot(seat: seat, index: max(count - 1 - offset, 0))]
    }

    private func flyToCrib(_ cards: [Card], from seat: Int, pending: PendingStep) async throws {
        try await pause(0.016) //a frame, so anchors reflect the current layout
        guard let target = anchors[.crib] else { commit(pending); return }
        let isMine = seat == game.mySeat
        let backName = isMine ? nil : game.cardBack(forSeat: seat)
        let flights = cards.enumerated().map { offset, card in
            newFlyingCard(card, backName: backName, from: launchAnchor(for: card, seat: seat, fromEnd: offset) ?? target, faceUp: isMine)
        }

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { //hide the sources in the same update that shows the flights (SPEC A16)
            flyingCards += flights
            if isMine {
                hiddenPlayerCardIDs.formUnion(cards.map(\.id))
            } else {
                hiddenSeatCards[seat, default: 0] += cards.count
            }
        }

        var landings: [AsyncStream<Void>] = []
        for (offset, flight) in flights.enumerated() {
            try await pause(offset == 0 ? 0.02 : 0.08)
            landings.append(fly {
                updateFlyingCard(flight.id) {
                    $0.center = CGPoint(x: target.center.x - CGFloat(offset) * 2, y: target.center.y - CGFloat(offset) * 2)
                    $0.angle = .zero
                    $0.height = target.height
                    $0.flip = 180
                }
            })
        }
        for landing in landings { try await untilOver(landing) }

        let flightIDs = Set(flights.map(\.id))
        commit(pending) {
            flyingCards.removeAll { flightIDs.contains($0.id) }
            if isMine {
                hiddenPlayerCardIDs.subtract(cards.map(\.id))
            } else {
                hiddenSeatCards[seat] = max(0, (hiddenSeatCards[seat] ?? 0) - cards.count)
            }
        }
    }

    private func flyStarter(_ card: Card, pending: PendingStep) async throws {
        try await pause(0.016)
        guard let from = anchors[.deck], let to = anchors[.starter] else { commit(pending); return }
        let dealer = game.displayTable.dealer
        let flight = newFlyingCard(card, backName: dealer == game.mySeat ? nil : game.cardBack(forSeat: dealer), from: from, faceUp: false)

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { flyingCards.append(flight) }
        try await pause(0.02)
        withAnimation(.spring(response: 0.6, dampingFraction: 0.85).speed(motionSpeed)) {
            updateFlyingCard(flight.id) {
                $0.center = to.center
                $0.height = to.height
                $0.flip = 0
            }
        }
        try await pause(0.6)
        commit(pending) { flyingCards.removeAll { $0.id == flight.id } }
    }

    private func flyToPile(_ card: Card, from seat: Int, pending: PendingStep) async throws {
        try await pause(0.016)
        guard let target = anchors[.pileNext] else { commit(pending); return }
        let isMine = seat == game.mySeat
        let flight = newFlyingCard(card, backName: isMine ? nil : game.cardBack(forSeat: seat),
                                   from: launchAnchor(for: card, seat: seat, fromEnd: 0) ?? target, faceUp: isMine)

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            flyingCards.append(flight)
            if isMine {
                hiddenPlayerCardIDs.insert(card.id)
            } else {
                hiddenSeatCards[seat, default: 0] += 1
            }
        }
        try await pause(0.02)
        let landing = fly {
            updateFlyingCard(flight.id) {
                $0.center = target.center
                $0.angle = .zero
                $0.height = target.height
                $0.flip = 0 //an opponent's card turns face up on the way
            }
        }
        try await untilOver(landing)
        commit(pending) {
            flyingCards.removeAll { $0.id == flight.id }
            if isMine {
                hiddenPlayerCardIDs.remove(card.id)
                raisedCardID = nil
            } else {
                hiddenSeatCards[seat] = max(0, (hiddenSeatCards[seat] ?? 0) - 1)
            }
        }
    }

    private var pileCalloutPoint: CGPoint {
        guard let pile = anchors[.pileCenter] else { return CGPoint(x: viewSize.width / 2, y: viewSize.height / 2) }
        return CGPoint(x: pile.center.x, y: pile.center.y - pile.height * 0.55)
    }

    private func seatCalloutPoint(_ seat: Int) -> CGPoint {
        guard let hand = anchors[.seatHand(seat)] else { return pileCalloutPoint }
        return CGPoint(x: hand.center.x, y: hand.center.y - (seat == game.viewerSeat ? hand.height * 0.45 : 0))
    }

    private func callout(_ lines: [String], at point: CGPoint, for seconds: Double) async throws {
        transientID += 1
        let id = transientID
        withAnimation(.spring(response: 0.3, dampingFraction: 0.7).speed(motionSpeed)) {
            callouts.append(CribbageCallout(id: id, lines: lines, anchor: point))
        }
        try await pause(0.02)
        withAnimation(.easeOut(duration: seconds).speed(motionSpeed)) {
            if let index = callouts.firstIndex(where: { $0.id == id }) { callouts[index].hasRisen = true }
        }
        try await pause(seconds)
        withAnimation(.easeIn(duration: 0.2).speed(motionSpeed)) {
            callouts.removeAll { $0.id == id }
        }
    }

    private func showContent(for pending: PendingStep, title: String, seat: Int, cards: [Card], score: CribbageScore) -> CribbageShowContent {
        let after = pending.step.after
        let dealer = after.dealer
        return CribbageShowContent(
            id: pending.id,
            title: title,
            relativeTeam: game.relativeTeam(ofSeat: seat),
            cards: cards.sorted { ($0.rank.rawValue, $0.suit.rawValue) < ($1.rank.rawValue, $1.suit.rawValue) },
            backName: seat == game.mySeat ? nil : game.cardBack(forSeat: seat),
            starter: after.starter ?? after.cutCard,
            starterBackName: dealer == game.mySeat ? nil : game.cardBack(forSeat: dealer),
            lines: CribbageManager.showLines(for: score),
            total: score.total)
    }

    /// Shows a hand's breakdown until it's tapped or its dwell ends; under VoiceOver it waits for "Next".
    private func presentShow(_ content: CribbageShowContent) async throws {
        showAdvanceRequested = false
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8).speed(motionSpeed)) {
            shownScore = content
        }
        let dwell = voiceOverEnabled ? Double.greatestFiniteMagnitude : 2.6 / motionSpeed
        var waited = 0.0
        while !showAdvanceRequested && waited < dwell {
            try await Task.sleep(nanoseconds: 50_000_000)
            waited += 0.05
        }
        showAdvanceRequested = false

        var nextIsShow = false
        switch game.pendingSteps.first?.step.event {
        case .showHand, .showCrib: nextIsShow = true
        default: break
        }
        if !nextIsShow {
            withAnimation(.easeInOut(duration: 0.25).speed(motionSpeed)) { shownScore = nil }
        }
    }
}
