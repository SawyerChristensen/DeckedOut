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
    @Environment(\.tableShape) private var shape
    @Environment(\.accessibilityShowButtonShapes) private var showButtonShapes
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @ScaledMetric(relativeTo: .largeTitle) private var scaledButtonSize: CGFloat = 36
    // The table is one fixed page with no scrolling, so its text stops growing at the first accessibility size
    // (the card size switch is what makes the cards themselves readable). These follow the text that far,
    // which keeps the layout's sums honest.
    private static let tableTextLimit = DynamicTypeSize.accessibility1
    private var buttonSize: CGFloat { min(scaledButtonSize, 46) }
    private var iconSize: CGFloat { showButtonShapes ? buttonSize * 0.7 : buttonSize }
    private var utilityRowHeight: CGFloat { max(44, iconSize + (showButtonShapes ? 20 : 4)) }
    private var tapMargin: CGFloat { showButtonShapes ? 0 : max(0, (44 - iconSize) / 2) } // brings a bare icon to 44 pt for a finger; the buttons take it back outside, so nothing moves
    @ScaledMetric(relativeTo: .caption2) private var scaledSeatLabelHeight: CGFloat = 14
    @ScaledMetric(relativeTo: .caption) private var scaledInfoHeight: CGFloat = 16
    @ScaledMetric(relativeTo: .footnote) private var scaledBannerLineHeight: CGFloat = 18

    @State private var viewSize: CGSize = .zero
    @State private var longestPromptHeight: CGFloat = 20 // measured at this width, text size and language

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
    @State private var coveredAPlay = false // a discard shown in this run has covered the play a pickup is taken from, so where its cards lay is known

    // The round-results panel (SPEC §5.4)
    @State private var shownResults: YanivResultsContent? = nil
    @State private var resultsAdvanceRequested: Bool = false
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled

    // Interaction
    @State private var showRules: Bool = false
    @State private var winCardIsUp: Bool = false //the table steps back while it is
    @State private var handShadowRadius: CGFloat = 5

    // MARK: - Main Body
    var body: some View {
        GeometryReader { proxy in
            let (cards, noteHeight, promptHeight) = layout(for: proxy.size.height)
            let width = shape.cardsWidth

            ZStack {
                TableStack(shape: shape) {
                    YanivOpponentsView(width: shape.seatsWidth, scale: cards.seats, hiddenFromEnd: hiddenSeatCards, onAnchor: recordAnchor)
                        .allowsHitTesting(false)
                        .padding(.top, 8)
                        .anchorPreference(key: YanivOpenFeltKey.self, value: .bounds) { YanivOpenFeltKey.Edges(seats: $0) }
                        .zIndex(2)
                        .tablePart(.seats)
                    Spacer(minLength: 4)
                    tableNote(height: noteHeight)
                        .opacity(shownResults == nil && !(game.phase == .gameEndPhase && game.mySeat == nil) ? 1 : 0) //a panel of results says the same, and would lie half over it. A player's own total is nowhere else once the win card is closed
                        .tablePart(.panel)
                    Spacer(minLength: 4)
                        .isOpenFelt()
                    YanivDiscardView(maxCardHeight: cards.table, hiddenCardIDs: hiddenDiscardCardIDs, stockEffect: stockEffect, onAnchor: recordAnchor)
                        .frame(height: cards.table + Self.stockCountHeight)
                        .frame(maxWidth: shape.splitsTable ? cards.table * 0.7 * 3.5 : .infinity) //the deck beside the pile, in the middle, with room for a play of five
                        .padding(.horizontal, 16)
                        .opacity(game.phase == .gameEndPhase ? 0 : 1) //nobody draws any more, and the deck would look out from behind the win card
                        .anchorPreference(key: YanivOpenFeltKey.self, value: .bounds) { YanivOpenFeltKey.Edges(pile: $0) }
                        .zIndex(1)
                    Spacer(minLength: 4)
                    YanivPromptLine(height: promptHeight, onMeasure: { longestPromptHeight = $0 })
                        .padding(.horizontal, 20)
                        .padding(.bottom, Self.promptGap)
                        .tablePart(.panel)
                    if shape.isSideways { //the panel is too narrow for it between the icons
                        YanivModeBarView(rowHeight: utilityRowHeight)
                            .frame(maxWidth: .infinity)
                            .frame(height: utilityRowHeight)
                            .tablePart(.panel)
                    }
                    utilityButtonSection
                        .padding(.horizontal, showButtonShapes ? 8 : 24)
                        .anchorPreference(key: YanivOpenFeltKey.self, value: .bounds) { YanivOpenFeltKey.Edges(row: $0) }
                        .frame(maxWidth: width)
                        .tablePart(.panel)
                    playersHand(scale: cards.hand / 130, width: width)
                        .padding(.bottom, 12)
                        .tablePart(.hand)
                }
                .frame(width: shape.splitsTable ? nil : width)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlayPreferenceValue(YanivOpenFeltKey.self) { resultsPanelLayer(openFelt: $0) }

                flyingCardLayer
            }
            .dynamicTypeSize(...Self.tableTextLimit)
            .coordinateSpace(.named(CribbageSpace.name))
            .onAppear { viewSize = proxy.size }
            .onChange(of: proxy.size) { _, newSize in viewSize = newSize }
        }
        .stepsBack(behindWinCard: winCardIsUp)
        .background(FeltBackgroundView())
        .overlayPreferenceValue(YanivOpenFeltKey.self) { openFelt in
            statusOverlay(openFelt: openFelt)
                .dynamicTypeSize(...Self.tableTextLimit)
        }
        .tracksWinCard($winCardIsUp)
        .rulesSheet(isPresented: $showRules, for: .yaniv)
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
        .onChange(of: game.hasTableNotice) { _, isUp in
            if !isUp, stepTask == nil { launchStepDriver() } //a round's results that waited under the notice can go up now
        }
        .onDisappear {
            stepTask?.cancel()
            stepTask = nil
        }
    }

    private static let stockCountHeight: CGFloat = 36 // the count under the deck, with the pile's headroom
    private static let promptGap: CGFloat = 4 // between the prompt and the button it is about

    /// Everything fits the expanded extension on the smallest phones: the cards (the opponents' fans, the pile, the
    /// hand) shrink below their design size, never grow, by whatever the parts that don't scale leave them. Those
    /// parts (the seat labels, the round's line, the prompt, the button row) grow with the text size, up to the
    /// table's limit. Once the cards are down to 0.7 of their size, the prompt and the notice of an unsent call give
    /// way as well: their text gets smaller, and stays whole.
    /// A 5-seat game needs a second row of opponents.
    private func layout(for height: CGFloat) -> (cards: CardSizes, noteHeight: CGFloat, promptHeight: CGFloat) {
        let opponentRows: CGFloat = game.opponentSeats.count <= 3 || shape.splitsTable ? 1 : 2
        let seatLabel = min(scaledSeatLabelHeight, 27)
        let opponents = opponentRows * (2 * seatLabel + 30) + (opponentRows - 1) * YanivOpponentsView.rowSpacing // the name and the score under each fan, with their spacing and padding
        let hand = YanivPlayerHandView.lift + 24
        let fixed = opponents + Self.stockCountHeight + Self.promptGap + utilityRowHeight + hand + 8 + 12 + 10 // the spacers' minimums, and a little air
        let cards: CGFloat = opponentRows * 150 * 0.32 + 84 + 130 // the fans, the pile, the hand
        let room = height - fixed

        let roundLine = showsUnsentCallBanner ? 0 : min(scaledInfoHeight, 24) + 8
        let banner = showsUnsentCallBanner ? (typeSize.isAccessibilitySize ? 3 : 2) * min(scaledBannerLineHeight, 26) + 12 : 0
        let give = min(1, max(0.45, (room - roundLine - 0.7 * cards) / (banner + longestPromptHeight)))
        let note = roundLine + banner * give
        let prompt = longestPromptHeight * give
        if let sizes = shape.cardSizes(seats: (opponents + 8, 150 * 0.32), table: (Self.stockCountHeight + 8, 1),
                                       panel: note + prompt + Self.promptGap + utilityRowHeight + 8, hand: (hand + 12, 1)) { return (sizes, note, prompt) }
        let scale = min(1, max(0.5, (room - note - prompt) / cards))
        return (CardSizes(seats: scale, table: 84 * scale, hand: 130 * scale), note, prompt)
    }

    // MARK: - View Sections

    /// The player called Yaniv, won the round and has the next one's first discard still to make: the notice stays
    /// on the table until that discard sends both.
    private var showsUnsentCallBanner: Bool { game.phase == .playPhase && game.callAwaitingDiscard }

    /// One line between the opponents and the pile: the round and the player's own numbers, or, while it applies,
    /// that their Yaniv hasn't gone out yet.
    private func tableNote(height: CGFloat) -> some View {
        Group {
            if showsUnsentCallBanner {
                YanivUnsentCallBanner()
                    .padding(.horizontal, 16)
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
            } else {
                roundInfo
                    .transition(.opacity)
            }
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .animation(.spring(response: 0.4, dampingFraction: 0.8).speed(motionSpeed), value: showsUnsentCallBanner)
    }

    /// The round, and for a seated player their running score and what their hand is worth right now, lit once
    /// it is low enough to call.
    private var roundInfo: some View {
        let table = game.displayTable
        let canCall = game.handAllowsCall
        return HStack(spacing: 10) {
            Text(verbatim: YanivManager.roundText(table.roundNumber))
            if let seat = game.mySeat, table.scores.indices.contains(seat) {
                Text(verbatim: YanivManager.scoreText(table.scores[seat]))
                if game.isEliminated {
                    Text(verbatim: YanivManager.eliminatedText)
                        .foregroundStyle(Color.winYellow)
                } else if game.lobbyIsFull, !table.isOver {
                    Text(verbatim: YanivManager.handText(game.myHandValue))
                        .fontWeight(canCall ? .heavy : .semibold)
                        .foregroundStyle(canCall ? Color.winYellow : Color.white.opacity(0.9))
                }
            }
        }
        .font(.caption.weight(.semibold))
        .monospacedDigit()
        .foregroundStyle(.white.opacity(0.75))
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .background(Capsule().fill(Color.black.opacity(0.24)))
        .environment(\.layoutDirection, .ofAppLanguage) // a line to read
        .animation(.easeInOut(duration: 0.2).speed(motionSpeed), value: canCall)
        .accessibilityElement(children: .combine)
    }

    private var utilityButtonSection: some View {
        HStack(spacing: showButtonShapes ? buttonSize / 3 : buttonSize / 2) {
            rulesButton
            Group {
                if shape.isSideways { Color.clear } else { YanivModeBarView(rowHeight: utilityRowHeight) }
            }
            .frame(maxWidth: .infinity)
            if game.phase == .animationPhase && shownResults == nil { //a results panel takes its own tap, and may lie over the row: nothing to skip until it is put away
                skipButton
                    .layoutPriority(1)
                    .transition(.opacity)
            }
            CardSizeButton(iconSize: iconSize, showsLabel: false) //at the row's far end, away from the rules button
        }
        .frame(height: utilityRowHeight)
        .animation(.spring(response: 0.5, dampingFraction: 0.7).speed(motionSpeed), value: game.phase)
    }

    @ViewBuilder
    private func playersHand(scale: CGFloat, width: CGFloat) -> some View {
        let cardHeight = 130 * scale
        Group {
            if game.isEliminated {
                Text("You're out of the game. You can keep watching.", comment: "Yaniv note shown where the player's cards were once their score has gone over the limit: they are eliminated and follow the rest of the game without playing")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            } else if game.mySeat != nil {
                YanivPlayerHandView(
                    cards: game.displayedHand,
                    deal: game.displayTable.roundNumber,
                    cardHeight: cardHeight,
                    availableWidth: width - 32,
                    dimmedCardIDs: game.dimmedCardIDs,
                    hiddenCardIDs: hiddenPlayerCardIDs,
                    selectedCardIDs: Set(game.selectedCardIDs),
                    layOrder: game.layOrder,
                    onAnchor: { cardID, anchor in anchors[.handCard(cardID)] = anchor },
                    onTap: game.toggleSelection
                )
            } else { //a watcher sits "in" seat 0, whose cards stay face down
                let table = game.displayTable
                YanivFaceDownFan(
                    cards: table.hands.indices.contains(game.viewerSeat) ? table.hands[game.viewerSeat] : [],
                    deal: table.roundNumber,
                    backName: game.cardBack(forSeat: game.viewerSeat),
                    sizeScale: 0.6 * scale,
                    availableWidth: width - 32,
                    seat: game.viewerSeat,
                    hiddenFromEnd: hiddenSeatCards[game.viewerSeat] ?? 0,
                    onAnchor: recordAnchor
                )
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: YanivManager.cardsLabel(game.seatName(game.viewerSeat), table.hands.indices.contains(game.viewerSeat) ? table.hands[game.viewerSeat].count : 0)))
                .accessibilityValue(Text(verbatim: game.seatAccessibilityValue(game.viewerSeat)))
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

    private func resultsPanelLayer(openFelt: YanivOpenFeltKey.Edges) -> some View {
        GeometryReader { proxy in
            if let content = shownResults, let felt = openFelt.underSeats(in: proxy) {
                Color.clear //a tap anywhere else on the table moves on, too
                    .contentShape(Rectangle())
                    .onTapGesture { resultsAdvanceRequested = true }
                    .accessibilityHidden(true)
                YanivPanelPlacement(felt: shape.crease.map { 0...$0.lowerHeight } ?? (shape.isSideways ? felt.lowerBound...proxy.size.height : felt)) {
                    YanivResultsOverlay(content: content, waitsForNext: voiceOverEnabled, isModal: !game.hasTableNotice, onAdvance: { resultsAdvanceRequested = true })
                        .padding(.horizontal, 16)
                        .id(content.id)
                }
                .clearOfCrease(in: .bottom, besidePanel: true)
                .transition(.scale(scale: 0.9).combined(with: .opacity))
            }
        }
    }

    private var flyingCardLayer: some View {
        ZStack(alignment: .topLeading) {
            ForEach(flyingCards) { flying in
                CardView(frontImage: flying.card.imageName, backImageName: flying.backName, cardHeight: flying.height, rotation: flying.flip)
                    .overlay {
                        if let departure = flying.departure {
                            CardView(frontImage: flying.card.imageName, backImageName: departure.backName, cardHeight: flying.height, rotation: flying.flip)
                                .modifier(FlipOpacity(rotation: flying.flip)) //its face only: once it turns over, the back is the taker's
                                .opacity(departure.opacity)
                        }
                    }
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
    private var waitingPill: some View {
        WaitingOverlayView(
            joinedCount: game.waitingForPlayers ? game.joinedSeatCount : nil,
            totalCount: game.waitingForPlayers ? game.seats.count : nil,
            is1v1: game.is1v1,
            verticalOffset: 0
        )
    }

    /// `openFelt` is where the table has room for them (`YanivOpenFeltKey`): between the pile and the button row for the
    /// waiting pill, under the seats for a watcher's result.
    /// Someone watching has no pill: nobody is waiting on them, and the button row says that they are watching.
    @ViewBuilder
    private func statusOverlay(openFelt: YanivOpenFeltKey.Edges) -> some View {
        if game.hasTableNotice {
            EmptyView() // the shared notice is up instead: an update is needed, the message can't be read, or a move wasn't sent
        } else if game.phase == .gameEndPhase {
            if game.mySeat != nil {
                // Who won, by seat, over every seat's total: one of several opponents winning isn't "your opponent won".
                WinScreenView(playerHasWon: game.displayPlayerHasWon, winMessage: game.winnerHeadline, lines: game.standingsLines, showsResultLine: false)
                    .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
            } else {
                GeometryReader { proxy in
                    let standings = YanivFinalStandingsView(headline: game.winnerHeadline, lines: game.standingsLines) // a watcher neither won nor lost: the result, plainly
                    if shape.splitsTable {
                        standings
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .clearOfCrease(in: .bottom, besidePanel: true)
                    } else if let felt = openFelt.underSeats(in: proxy) {
                        YanivPanelPlacement(felt: felt) { standings }
                    }
                }
                .allowsHitTesting(false)
                .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
            }
        } else if game.phase == .idlePhase, !game.isEliminated, game.waitingForPlayers || game.is1v1,
                  shownResults == nil, game.roundResultToShow == nil {
            // The lobby's count, and head to head the one opponent being waited on; it makes way for a round's results.
            // In a group that is under way the prompt line names the seat and its plate is lit, and nobody is waiting
            // on a player who is out.
            GeometryReader { proxy in
                if shape.splitsTable {
                    waitingPill
                } else if let felt = openFelt.felt(in: proxy) {
                    YanivWaitingPlacement(felt: felt) { waitingPill }
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxLarge) // it stands in a gap between the table's own things
            .allowsHitTesting(false)
            .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
        }
    }

    // MARK: - Utility Buttons
    /// An icon alone even with button shapes on: the row's middle belongs to the turn's button.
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
        .padding(-tapMargin)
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
                        .minimumScaleFactor(0.7) //the longest, at the largest text sizes, is wider than the icons leave it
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
        .padding(-tapMargin)
        .accessibilityLabel(Text("Skip", comment: "Yaniv Voice Control label for skipping the animations"))
        .accessibilityHint(Text("Skips to the end of the animations.", comment: "Yaniv VoiceOver hint for the skip button"))
    }

    private func skipAnimations() {
        guard !game.pendingSteps.isEmpty else { return } //nothing left to skip (the button is on its way out)
        stepTask?.cancel()
        stepTask = nil
        // Skipped on with a round's results on screen: they have been seen, and don't come back once the table settles.
        if let results = shownResults, !game.hasTableNotice { game.roundResultWasShown(results.result) }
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
            coveredAPlay = false
            if shownResults?.result != game.roundResultToShow { shownResults = nil } //a round still being read stays up: the driver takes its panel over
            resultsAdvanceRequested = false
        }
    }

    @MainActor
    private func runSteps() async {
        while true {
            // A scored round's results come before anything newer, the end of the game included: their step has just
            // landed, or it landed before the extension closed on the panel, or they were skipped past. Under a
            // notice they wait, and everything after them does: it would cover the panel and take its taps. The
            // driver starts again when it goes (`hasTableNotice` above).
            if let result = game.roundResultToShow {
                guard !game.hasTableNotice else { return }
                do {
                    try await presentResults(game.roundResultsContent(id: game.displayTable.roundNumber, result: result))
                } catch {
                    return //cancelled: they are still owed, and the next run shows them
                }
                continue
            }
            guard let pending = game.pendingSteps.first else { break }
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
        try Task.checkCancellation() //a driver cancelled before it began must not commit the steps that commit first
        switch pending.step.event {
        case .roundBegan:
            commit(pending) { shownResults = nil } //a new deal: the hands and the starting discard card grow in card by card (`YanivDealt`)
            try await pause(0.9)
        case .discarded(let seat, let cards):
            try await flyDiscard(cards, from: seat, pending: pending)
        case .drew(let seat, let source, let card):
            try await flyDraw(seat: seat, source: source, card: card, pending: pending)
        case .stockReshuffled:
            try await reshuffleStock(pending)
        case .roundScored:
            commit(pending) //the scores change, and the manager now owes the player the panel that explains them (`runSteps`)
        case .gameOver:
            commit(pending)
            try await pause(0.2)
        }
    }

    /// Shows the scored round until it's tapped or its dwell ends, which is longer the more seats there are to read;
    /// under VoiceOver it waits for "Next". A new deal waiting behind it takes the panel down itself (`.roundBegan`'s
    /// commit above); otherwise it fades here.
    /// Anything over the panel stops its clock (a notice that the call wasn't sent, the rules): it is still there when
    /// that goes, and has its whole dwell from then. Only then does the manager hear it was shown.
    private func presentResults(_ content: YanivResultsContent) async throws {
        try Task.checkCancellation()
        resultsAdvanceRequested = false
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8).speed(motionSpeed)) {
            shownResults = content
        }
        let dwell = voiceOverEnabled ? Double.greatestFiniteMagnitude : content.dwell / motionSpeed
        var waited = 0.0
        while waited < dwell {
            try await Task.sleep(nanoseconds: 50_000_000)
            if game.hasTableNotice || showRules {
                waited = 0
                resultsAdvanceRequested = false
            } else if resultsAdvanceRequested, waited >= 0.4 {
                break
            } else {
                resultsAdvanceRequested = false //a tap this early was the second half of a double tap on "Yaniv!"
                waited += 0.05
            }
        }
        resultsAdvanceRequested = false
        game.roundResultWasShown(content.result)

        if case .roundBegan? = game.pendingSteps.first?.step.event { return }
        withAnimation(.easeInOut(duration: 0.25).speed(motionSpeed)) { shownResults = nil }
    }

    /// The combo leaves the hand (or an opponent's fan) for the discard fan, landing at the grid's freshly laid-out
    /// positions (SPEC §5: 0.4 + 0.1 per extra card). Those slots don't exist until the commit replaces the
    /// previous play with this one, so, like Scopa's `flyToTable`, this commits first, with the new slots
    /// hidden, then reads the anchor and flies there.
    private func flyDiscard(_ cards: [YanivCard], from seat: Int, pending: YanivManager.PendingStep) async throws {
        try await pause(0.016) //a frame, so anchors reflect the current layout
        let isMine = seat == game.mySeat
        let handCount = game.displayTable.hands.indices.contains(seat) ? game.displayTable.hands[seat].count : 0
        let flights = cards.enumerated().map { index, card -> YanivFlyingCard in
            let launch = isMine ? anchors[.handCard(card.id)] : fanSlot(seat: seat, handCount: handCount, fromEnd: cards.count - 1 - index)
            return newFlyingCard(card, backName: isMine ? nil : game.cardBack(forSeat: seat), from: launch ?? fallbackAnchor(), faceUp: true)
        }
        coveredAPlay = true //the play this one covers is what the draw may take from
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
    ///
    /// A turn can be picked up at this step, its discard shown before the extension closed (the player's own turn,
    /// played back from the first step they hadn't seen, or one they were watching when they left). The table then
    /// never showed the card where it lay, so it leaves from that end of the pile as the pile lies now.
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
            let play = game.displayTable.lastPlay
            let pileEnd = (source == .pickupFirst ? play.first : play.last).flatMap { anchors[.discardCard($0.id)] }
            let whereItLay = coveredAPlay ? anchors[.discardCard(card.id)] : nil //only this run's discard left it there
            origin = whereItLay ?? pileEnd ?? anchors[.stock] ?? fallbackAnchor()
            originFaceUp = true
        }
        let backName = isMine ? nil : game.cardBack(forSeat: seat)
        var flight = newFlyingCard(card, backName: backName, from: origin, faceUp: originFaceUp)
        if originFaceUp, backName != nil {
            flight.departure = YanivFlyingCard.Departure(backName: nil) //it lay in the viewer's deck
        }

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
                    $0.departure?.opacity = 0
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

    /// No cards to move (the fan only ever shows the current play, not the buried history): just a shimmer on the
    /// deck while the history becomes the new deck (SPEC: 0.4).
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

    /// A slot of a seat's face-down fan, counted from the fan's end.
    private func fanSlot(seat: Int, handCount: Int, fromEnd: Int) -> CribbageCardAnchor? {
        anchors[.opponentSlot(seat: seat, index: max(handCount - 1 - fromEnd, 0))]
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
