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
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.tableShape) private var shape
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @ScaledMetric(relativeTo: .largeTitle) private var scaledButtonSize: CGFloat = 36
    // The table is one fixed page with no scrolling, so its text stops growing at the first accessibility size
    // (the card size switch is what makes the cards themselves readable). These follow the text that far,
    // which keeps the layout's sums honest.
    private static let tableTextLimit = DynamicTypeSize.accessibility1
    private var buttonSize: CGFloat { min(scaledButtonSize, 46) }
    private var iconSize: CGFloat { showButtonShapes ? buttonSize * 0.7 : buttonSize }
    private var utilityRowHeight: CGFloat { max(44, iconSize + (showButtonShapes ? 20 : 4)) }
    private var tapReach: CGFloat { showButtonShapes ? 0 : max(0, (44 - iconSize) / 2) } //how far past its edges a bare icon answers a tap
    /// Larger text, or buttons with words on them, leave the row between the buttons too narrow for what the table has
    /// to say (which way the cards go, whose turn it is): it gets a line of its own above them, always kept free.
    private var statusHasOwnLine: Bool { showButtonShapes || dynamicTypeSize >= .xxLarge || shape.isSideways }
    @ScaledMetric(relativeTo: .subheadline) private var scaledStatusHeight: CGFloat = 34
    private var statusLineHeight: CGFloat { min(scaledStatusHeight, 46) }
    @ScaledMetric(relativeTo: .caption) private var scaledLaneHeight: CGFloat = 20
    @ScaledMetric(relativeTo: .caption2) private var scaledSeatLabelHeight: CGFloat = 13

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
    @State private var winCardIsUp: Bool = false //the table steps back while it is
    @State private var handShadowRadius: CGFloat = 5

    // MARK: - Main Body
    var body: some View {
        GeometryReader { proxy in
            let cards = cardSizes(for: proxy.size.height)
            let width = shape.cardsWidth

            ZStack {
                TableStack(shape: shape) {
                    HeartsOpponentsView(width: width, scale: cards.seats, hiddenFromEnd: hiddenSeatCards, onAnchor: recordAnchor)
                        .allowsHitTesting(false)
                        .padding(.top, 3)
                        .zIndex(2)
                    Spacer(minLength: 4)
                    scoreBoard
                        .padding(.horizontal, 12)
                        .tablePart(.panel)
                    Spacer(minLength: 6)
                        .isOpenFelt()
                    HeartsTrickView(cardHeight: cards.table, hiddenSeats: hiddenTrickSeats, winningSeat: winningSeat, onAnchor: recordAnchor)
                        .frame(maxWidth: .infinity)
                        .overlay(alignment: .top) { finalStandings.padding(.top, -16) } //clear of the score board: larger text makes it longer downward, over the bare felt
                        .zIndex(1)
                    Spacer(minLength: 4)
                    if statusHasOwnLine {
                        statusLine
                            .padding(.horizontal, 12)
                            .tablePart(.panel)
                    }
                    utilityButtonSection
                        .padding(.horizontal, showButtonShapes ? 8 : 24)
                        .tablePart(.panel)
                    playersHand(scale: cards.hand / 130, width: width)
                        .padding(.bottom, 12)
                        .tablePart(.hand)
                }
                .frame(width: shape.isSideways ? nil : width)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                resultsPanelLayer(scale: cards.seats)
                flyingCardLayer
            }
            .dynamicTypeSize(...Self.tableTextLimit)
            .coordinateSpace(.named(CribbageSpace.name))
        }
        .stepsBack(behindWinCard: winCardIsUp)
        .background(FeltBackgroundView())
        .overlay { statusOverlay.dynamicTypeSize(...Self.tableTextLimit) } //the pill and the result stop growing where the table does
        .tracksWinCard($winCardIsUp)
        .rulesSheet(isPresented: $showRules, for: .hearts)
        .task(id: game.refusedPlayCount) { //the hint for a refused card stays up for a moment; another refusal starts the wait over
            guard game.refusedPlay != nil else { return }
            do { try await Task.sleep(nanoseconds: 2_500_000_000) } catch { return }
            game.clearRefusedPlay()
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
        .onChange(of: game.hasTableNotice) { _, isUp in
            if !isUp, stepTask == nil { launchStepDriver() } //a hand's results that waited under the notice can go up now
        }
        .onDisappear {
            stepTask?.cancel()
            stepTask = nil
        }
    }

    /// Everything fits the expanded extension on the smallest phones: the cards (the three fans, the trick, the hand)
    /// shrink below their design size, never grow, by whatever the parts that don't scale leave them. Those parts
    /// (the scoreboard, the seat labels, the button row) grow with the text size, up to the table's limit.
    private func cardSizes(for height: CGFloat) -> CardSizes {
        let lane = min(scaledLaneHeight, HeartsScoreBoardView.laneHeightLimit)
        let seatLabel = min(scaledSeatLabelHeight, 21)
        let scoreBoard = 4 * lane + 3 * 4 + 14
        let seatLabels = (statusHasOwnLine ? 3 : 2) * seatLabel + 43 // the name (a second line at larger text; at the default size that comes out of the air below) and the points badge under each fan, with their spacing, the ring's padding and the part of a turned fan's reach that doesn't scale
        let status = statusHasOwnLine ? statusLineHeight : 0
        let hand = HeartsPlayerHandView.lift + 24
        let fixed = seatLabels + scoreBoard + status + utilityRowHeight + hand + 14 + 12 // the spacers' minimums, and a little air
        if let sizes = shape.cardSizes(seats: (seatLabels + 8, 150 * 0.34 + 10), table: (20, 1.7), panel: scoreBoard + status + utilityRowHeight + 12, hand: (hand, 1)) { return sizes }
        let cards: CGFloat = 150 * 0.34 + 10 + 84 * 1.7 + 130 // the fans with what their turn adds, the trick, the hand
        let scale = min(1, max(0.55, (height - fixed) / cards))
        return CardSizes(seats: scale, table: 84 * scale, hand: 130 * scale)
    }

    // MARK: - View Sections
    private var scoreBoard: some View {
        let table = game.displayTable
        let lowest = table.scores.min() ?? 0
        let isLevel = table.scores.allSatisfy { $0 == lowest }
        return HeartsScoreBoardView(lanes: (0..<4).map { relative in
            let seat = (game.viewerSeat + relative) % 4
            return HeartsScoreBoardView.Lane(
                id: relative,
                seat: seat,
                label: game.seatName(seat),
                score: table.scores[seat],
                handPoints: table.handPoints[seat],
                isLeading: !isLevel && table.scores[seat] == lowest,
                showsDealerMark: relative == 0 && seat == table.dealer) //the bottom seat has no label of its own to wear it
        }, targetScore: table.targetScore, onAnchor: recordAnchor)
    }

    private var utilityButtonSection: some View {
        ZStack {
            if showButtonShapes {
                ViewThatFits(in: .horizontal) { //where the buttons' words don't all fit, Skip keeps its own and the other two give theirs up
                    utilityRow(showsWords: true)
                    utilityRow(showsWords: false)
                }
            } else {
                utilityRow(showsWords: false)
            }
        }
        .frame(height: utilityRowHeight)
        .animation(.spring(response: 0.5, dampingFraction: 0.7).speed(motionSpeed), value: game.phase)
        .animation(.easeInOut(duration: 0.2).speed(motionSpeed), value: statusLines)
    }

    /// The buttons go before what is between them (`layoutPriority`): on equal terms a third of the row each would cut a long word with room to spare beside it.
    private func utilityRow(showsWords: Bool) -> some View {
        let isPassing = game.phase == .passingPhase
        let status = statusLines
        return HStack(spacing: showButtonShapes ? buttonSize / 3 : buttonSize / 2) {
            rulesButton(showsLabel: showsWords && !isPassing) //with button shapes on, the pass prompt needs the room more than the buttons' words do
                .fixedSize(horizontal: showsWords, vertical: false) //a row with words is only used where they fit
                .layoutPriority(1)
            if isPassing {
                HeartsPassBarView(showsPrompt: !statusHasOwnLine)
                    .transition(.scale.combined(with: .opacity))
            } else if status.isEmpty || statusHasOwnLine {
                Spacer(minLength: 0)
            } else {
                statusText(status)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity)
            }
            if game.phase == .animationPhase {
                skipButton
                    .layoutPriority(1)
                    .transition(.opacity)
            }
            CardSizeButton(iconSize: iconSize, showsLabel: showsWords && !isPassing) //at the row's far end, away from the rules button
                .fixedSize(horizontal: showsWords, vertical: false)
                .layoutPriority(1)
        }
    }

    /// What the button row would say, on a line of its own above it (`statusHasOwnLine`), the pass prompt included.
    private var statusLine: some View {
        let lines = game.phase == .passingPhase ? [game.passPrompt].compactMap { $0 } : statusLines
        return ZStack {
            if !lines.isEmpty {
                statusText(lines)
                    .multilineTextAlignment(.center)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: statusLineHeight)
        .animation(.easeInOut(duration: 0.2).speed(motionSpeed), value: lines)
    }

    private func statusText(_ lines: [String]) -> some View {
        let isPrompt = game.refusedPlay != nil || game.phase == .passingPhase || game.phase == .playPhase //what the player has to know to go on, over what is only going on
        return Text(verbatim: lines.joined(separator: "\n"))
            .font(.subheadline.weight(isPrompt ? .semibold : .regular))
            .foregroundStyle(.white.opacity(isPrompt ? 1 : 0.75))
            .lineLimit(2)
            .minimumScaleFactor(0.6)
    }

    /// What the table is doing, said in the button row's free space where it covers nothing: why the card just
    /// tapped wasn't played (for a moment), that this hand has no pass, and whose turn it is. Nothing in the lobby
    /// (its count has the pill), nor once the game is over.
    private var statusLines: [String] {
        guard game.sessionID != nil else { return [] } //no game is loaded (the message couldn't be read): the table under the notice waits on nobody
        if let refusal = game.refusedPlay { return [HeartsManager.hint(for: refusal)] }
        var lines: [String] = []
        if let holdNote = game.holdNote { lines.append(holdNote) }
        if game.phase == .playPhase {
            lines.append(HeartsManager.yourTurnText)
        } else if game.phase == .idlePhase, let waiting = game.waitingStatus {
            lines.append(waiting)
        }
        return lines
    }

    @ViewBuilder
    private func playersHand(scale: CGFloat, width: CGFloat) -> some View {
        let cardHeight = 130 * scale
        Group {
            if game.mySeat != nil {
                HeartsPlayerHandView(
                    cards: game.displayedPlayerHand,
                    dealKey: game.displayTable.handNumber,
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
                let seat = game.viewerSeat
                let cards = game.displayTable.hands.indices.contains(seat) ? game.displayTable.hands[seat] : []
                VStack(spacing: 10) { //the fan's outer cards rise above its frame: this keeps the badge clear of the nearest of them
                    if game.isWatching {
                        // In the chat but not at the table: nobody is waiting on a watcher, so no waiting pill. The badge
                        // sits in the room this smaller fan leaves, the one place it covers nobody's cards (along the
                        // top edge it would lie across the far seat's fan), and goes once the game is over or a notice is up.
                        let isHidden = game.displayIsGameOver || game.hasTableNotice
                        WatchingBadge()
                            .opacity(isHidden ? 0 : 1)
                            .accessibilityHidden(isHidden)
                            .animation(.easeInOut(duration: 0.5).speed(motionSpeed), value: isHidden)
                    }
                    HeartsFaceDownFan(
                        cards: cards,
                        dealKey: game.displayTable.handNumber,
                        backName: game.cardBack(forSeat: seat),
                        sizeScale: 0.6 * scale,
                        availableWidth: width - 32,
                        seat: seat,
                        hiddenFromEnd: max(game.passedCardCount(forSeat: seat), hiddenSeatCards[seat] ?? 0),
                        onAnchor: recordAnchor
                    )
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: HeartsManager.cardsLabel(game.seatName(seat), max(0, cards.count - game.passedCardCount(forSeat: seat)))))
                    .accessibilityValue(Text(verbatim: game.seatAccessibilityValue(seat)))
                }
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

    private var dimmedCardIDs: Set<Int> {
        guard game.phase == .playPhase else { return [] }
        return Set(game.displayedPlayerHand.map(\.id)).subtracting(game.playableCardIDs)
    }

    @ViewBuilder
    private func resultsPanelLayer(scale: CGFloat) -> some View {
        if let content = shownResults {
            VStack {
                Spacer()
                HeartsHandResultsOverlay(content: content, waitsForNext: voiceOverEnabled, isModal: !game.hasTableNotice, onAdvance: { resultsAdvanceRequested = true })
                    .padding(.horizontal, 16)
                    .padding(.bottom, 30 * scale)
            }
            .clearOfCrease(in: .bottom, besidePanel: true)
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
    /// The finished game for someone watching, who neither won nor lost: the result, plainly, in the empty trick's place.
    @ViewBuilder
    private var finalStandings: some View {
        if game.phase == .gameEndPhase, game.mySeat == nil, game.owedHandResult == nil, !game.hasTableNotice {
            HeartsFinalStandingsView(headline: game.winnerHeadline, lines: game.standingsLines)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge) //six lines have to end above the button row
                .fixedSize(horizontal: false, vertical: true)
                .allowsHitTesting(false)
                .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
        }
    }

    @ViewBuilder
    private var statusOverlay: some View {
        if game.hasTableNotice {
            EmptyView() // the shared notice is up instead: an update is needed, the message can't be read, or a move wasn't sent
        } else if game.phase == .gameEndPhase {
            if game.owedHandResult != nil {
                EmptyView() // the last hand's results are still to be read: the end screen comes after their panel
            } else if game.mySeat != nil { // a watcher has the result on the table: `finalStandings`
                // Who won, by seat, over all four totals: one of three opponents winning isn't "your opponent won".
                WinScreenView(playerHasWon: game.displayPlayerHasWon, winMessage: game.winnerHeadline ?? "", lines: game.standingsLines, showsResultLine: false)
                    .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
            }
        } else if game.waitingForPlayers {
            // Only the lobby gets the pill, over the empty trick area. Once everyone is in, whose turn it is is said in
            // the button row and by the lit seat, and nothing covers the hand the player is planning with. (A watcher's
            // "Watching" badge is part of the table, above the fan at the bottom: `playersHand`.)
            WaitingOverlayView(joinedCount: game.joinedSeatCount, totalCount: game.seats.count, is1v1: game.is1v1, verticalOffset: 20)
                .allowsHitTesting(false)
                .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
        }
    }

    // MARK: - Utility Buttons
    private func rulesButton(showsLabel: Bool) -> some View {
        Button(action: {
            let impact = UIImpactFeedbackGenerator(style: .light)
            impact.impactOccurred()
            showRules = true
        }) {
            HStack {
                Image(systemName: "text.book.closed")
                    .font(.system(size: iconSize))
                    .frame(width: iconSize, height: iconSize, alignment: .center)

                if showButtonShapes && showsLabel {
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
            .padding(tapReach)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(-tapReach)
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
            .padding(tapReach)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(-tapReach)
        .accessibilityLabel(Text("Skip", comment: "Hearts Voice Control label for skipping the animations"))
        .accessibilityHint(Text("Skips to the end of the animations.", comment: "Hearts VoiceOver hint for the skip button"))
    }

    private func skipAnimations() {
        guard !game.pendingSteps.isEmpty else { return } //nothing left to skip (the button is on its way out)
        stepTask?.cancel()
        stepTask = nil
        // Skipped on with a hand's results on screen: they have been seen, and don't come back once the table settles.
        if let results = shownResults, !game.hasTableNotice { game.handResultWasShown(results.result) }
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
        while true {
            // A scored hand this device still owes its player comes before anything newer: its step went by under a
            // notice, they skipped past the panel, or they closed the extension with the panel up, which leaves its
            // step behind them (a turn is played back from the first step they had not seen). It waits for a notice
            // over the table to go first: that would cover the panel and take its taps.
            if !game.hasTableNotice, let result = game.owedHandResult {
                do {
                    try await presentResults(game.handResultsContent(id: -1 - game.displayTable.handNumber, result: result), staysForDeal: false)
                } catch {
                    return //cancelled: it is still owed, and the next run shows it
                }
                continue
            }
            guard let pending = game.pendingSteps.first else { break }
            if case .gameWon = pending.step.event, game.owedHandResult != nil { return } //the last hand's results wait under a notice, and the end of the game waits for them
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
            commit(pending) { hiddenSeatCards = [:] } //the passed cards leave the fans for good, and the received ones are there in their place
            try await pause(0.7)
        case .played(let seat, let card):
            try await flyToTrick(card, from: seat, pending: pending)
        case .trickWon(let seat, let cards, _):
            try await sweepTrick(cards, wonBy: seat, pending: pending) //the winner's points badge bumps as the commit lands
        case .handScored(let result):
            let content = game.handResultsContent(id: pending.id, result: result)
            commit(pending) //the scoreboard tallies the points while the panel explains them
            // The results are owed now, and don't go up under a notice: `runSteps` puts their panel up once the
            // notice is gone, where it can be read (and where VoiceOver can reach its "Next").
            if !game.hasTableNotice { try await presentResults(content) }
        case .newDeal:
            commit(pending) { shownResults = nil } //the fresh hands deal in through each card's staggered entrance
            try await pause(0.7)
        case .gameWon:
            game.commitStep(id: pending.id)
            try await pause(0.2)
        }
    }

    /// Shows the scored hand until it's tapped or its dwell ends; under VoiceOver it waits for "Next". A new deal takes the panel down itself.
    /// A notice that comes up over the panel (the hand's last card wasn't sent) stops its clock: the panel is still
    /// there when the notice goes, and has its whole dwell from then. Only then does the manager hear it was shown.
    private func presentResults(_ content: HeartsHandResultsContent, staysForDeal: Bool = true) async throws {
        resultsAdvanceRequested = false
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8).speed(motionSpeed)) {
            shownResults = content
        }
        let dwell = voiceOverEnabled ? Double.greatestFiniteMagnitude : 2.6 / motionSpeed
        var waited = 0.0
        while waited < dwell {
            try await Task.sleep(nanoseconds: 50_000_000)
            if game.hasTableNotice {
                waited = 0
                resultsAdvanceRequested = false
            } else if resultsAdvanceRequested {
                break
            } else {
                waited += 0.05
            }
        }
        resultsAdvanceRequested = false
        game.handResultWasShown(content.result)

        if staysForDeal, case .newDeal? = game.pendingSteps.first?.step.event { return }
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
    /// The viewer's own pass needs no flight: those cards stay raised in the hand until the exchange. Once passed, the
    /// cards are out of the fan by the table's own account (`passedCardCount`), on this open and any later one.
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
        commit(pending) {
            flyingCards.removeAll { flightIDs.contains($0.id) }
            hiddenSeatCards[seat] = 0
        }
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
