//
//  ScopaGameView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/28/26.
//

import SwiftUI

struct ScopaGameView: View {
    @EnvironmentObject var game: ScopaManager
    @Environment(\.tableShape) private var shape
    @Environment(\.accessibilityShowButtonShapes) private var showButtonShapes
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @ScaledMetric(relativeTo: .largeTitle) private var scaledButtonSize: CGFloat = 36
    private var buttonSize: CGFloat { min(scaledButtonSize, 46) } //they stop growing where the table's text does
    private var iconSize: CGFloat { showButtonShapes ? buttonSize * 0.7 : buttonSize }
    private var utilityRowHeight: CGFloat { max(44, iconSize + (showButtonShapes ? 20 : 4)) }

    /// The table's own text (plates, score board, hint line) stops growing here: it is a diagram of fixed
    /// height, and VoiceOver reads all of it at any size.
    private static let tableTextLimit = DynamicTypeSize.accessibility1
    @ScaledMetric(relativeTo: .caption2) private var scaledTextUnit: CGFloat = 13
    /// How far that text has grown with the text size setting, for the heights that follow it.
    private var textScale: CGFloat { min(scaledTextUnit / 13, 1.65) }

    @State private var viewSize: CGSize = .zero

    // The step driver (SPEC §5.3)
    @State private var stepTask: Task<Void, Never>? = nil
    @State private var driverToken: Int = 0

    // Card flights (SPEC §5.3): anchors are measured in `CribbageSpace`, the overlay layer draws in the same space
    @State private var anchors: [ScopaFrameSlot: CribbageCardAnchor] = [:]
    @State private var flyingCards: [ScopaFlyingCard] = []
    @State private var transientID: Int = 0
    @State private var isDealingTable: Bool = true //the cards on the table when the view first appears grow in, like the hands
    @State private var showScopaBanner: Bool = false
    @State private var hiddenPlayerCardIDs: Set<Int> = []
    @State private var hiddenTableCardIDs: Set<Int> = []
    @State private var arrivingBacks: [Int: String] = [:] // the deck each trailed card came from, for the table to turn it into the viewer's
    @State private var hiddenSeatCards: [Int: Int] = [:]

    // The round-results panel (SPEC §5.4)
    @State private var shownResults: ScopaResultsContent? = nil
    @State private var resultsAdvanceRequested: Bool = false

    // Interaction
    @State private var showRules: Bool = false
    @State private var winCardIsUp: Bool = false //the table steps back while it is
    @State private var handShadowRadius: CGFloat = 5

    // MARK: - Main Body
    var body: some View {
        GeometryReader { proxy in
            let metrics = metrics(for: proxy.size.height)
            let width = shape.cardsWidth

            ZStack {
                TableStack(shape: shape) {
                    ScopaOpponentsView(width: width, scale: metrics.cards.seats, hiddenFromEnd: hiddenSeatCards, onAnchor: recordAnchor)
                        .allowsHitTesting(false)
                        .padding(.top, 8)
                        .zIndex(2)
                    Spacer(minLength: 4)
                    scoreBoard
                        .padding(.horizontal, 12)
                        .opacity(isLargeText && shownResults != nil && !shape.isSideways ? 0 : 1) //the panel covers all but the top of it then
                        .tablePart(.panel)
                    Spacer(minLength: 6)
                        .isOpenFelt()
                    ScopaTableView(maxCardHeight: metrics.cards.table, hiddenCardIDs: hiddenTableCardIDs, arrivingBacks: arrivingBacks, isDealing: isDealingTable, onAnchor: recordAnchor)
                        .frame(height: metrics.tableHeight)
                        .padding(.horizontal, 16)
                        .anchorPreference(key: YanivOpenFeltKey.self, value: .bounds) { YanivOpenFeltKey.Edges(pile: $0) }
                        .zIndex(1)
                    Spacer(minLength: 4)
                    ScopaModeBarView(showsWaiting: !showsWaitingPill)
                        .frame(minHeight: metrics.hintHeight)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 1)
                        .tablePart(.panel)
                    if shape.isSideways { //the panel is too narrow for it between the icons
                        turnBar
                            .frame(height: utilityRowHeight)
                            .tablePart(.panel)
                    }
                    utilityButtonSection
                        .padding(.horizontal, showButtonShapes ? 8 : 24)
                        .anchorPreference(key: YanivOpenFeltKey.self, value: .bounds) { YanivOpenFeltKey.Edges(row: $0) }
                        .tablePart(.panel)
                    ownPlate
                        .tablePart(.hand)
                    playersHand(scale: metrics.cards.hand / 110, width: width)
                        .padding(.bottom, 12)
                        .tablePart(.hand)
                }
                .frame(width: shape.isSideways ? nil : width)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .animation(.easeInOut(duration: 0.4).speed(motionSpeed), value: game.waitingForPlayers) //the pill's room under the table goes when the last seat fills
                .dynamicTypeSize(...Self.tableTextLimit)
                .accessibilityHidden(while: shownResults != nil) //the panel is the only thing to read while it is up

                resultsPanelLayer
                flyingCardLayer
                if showScopaBanner { scopaBanner }
            }
            .coordinateSpace(.named(CribbageSpace.name))
            .onAppear { viewSize = proxy.size }
            .onChange(of: proxy.size) { _, newSize in viewSize = newSize }
        }
        .stepsBack(behindWinCard: winCardIsUp)
        .background(FeltBackgroundView())
        .overlayPreferenceValue(YanivOpenFeltKey.self) { openFelt in
            statusOverlay(openFelt: openFelt)
                .dynamicTypeSize(...Self.tableTextLimit) //what is laid over the table stops growing where the table does
        }
        .tracksWinCard($winCardIsUp)
        .rulesSheet(isPresented: $showRules, for: .scopa)
        .task { //triggers the first time the view is presented
            isDealingTable = false //what was on the table has started growing in; a card that arrives later lands where its flight puts it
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

    /// The heights the table is laid out with.
    private struct Metrics {
        let cards: CardSizes         // on the table, the most one stands: the more there are, the smaller
        let tableHeight: CGFloat
        let hintHeight: CGFloat      // the least the line under the table takes
    }

    /// Everything fits the expanded extension on the smallest phones: the cards (the fans, the table, the hand)
    /// shrink below their design size, never grow, by whatever the parts that don't scale leave them. On a tall
    /// phone the height left over goes to the table, whose cards grow with it, instead of lying empty around it.
    private func metrics(for height: CGFloat) -> Metrics {
        let text = (95 + 13 * wrappedLines) * textScale // the plates' two lines, the score board, the viewer's own plate
        let hint = 20 * textScale // the hint line, and room for a second one once the text is large: its letters are larger than the names'
        let hintRoom = max(isLargeText ? hint + 18 * textScale : hint, waitingPillHeight)
        // On a split table the plates' two lines are in one group, and the score board and the viewer's own plate in the other.
        let seats: TableShape.Height = (18 + (30 + 13 * wrappedLines) * textScale, 61), hand: TableShape.Height = (44 + 18 * textScale, 1)
        let panel = 20 + (50 + 13 * wrappedLines) * textScale + hintRoom + utilityRowHeight
        let rows: CGFloat = shape.crease == nil ? 1.6 : 1.2 // of cards on the table: a second row makes them smaller
        if let sizes = shape.cardSizes(seats: seats, table: (20, rows), panel: panel, hand: hand, full: shape.crease == nil ? 110 : 150) {
            return Metrics(cards: sizes, tableHeight: shape.crease.map { $0.upperHeight - seats.fixed - seats.cards * sizes.seats - 10 } ?? rows * sizes.table + 10, hintHeight: hint)
        }
        let fixed = 113 + text + hintRoom + utilityRowHeight // the paddings and the spacers' minimums, and the hand's headroom
        let cards: CGFloat = 61 + 176 + 110 // the fans with the outer seats' drop, the table, the hand
        let scale = min(1, max(0.6, (height - fixed) / cards))
        let growth = min(max(0, height - fixed - cards) * 0.6, 44)
        return Metrics(cards: CardSizes(seats: scale, table: 84 * scale + growth / 2, hand: 110 * scale), tableHeight: 176 * scale + growth, hintHeight: max(hint, waitingPillHeight))
    }

    private var isLargeText: Bool { textScale > 1.2 }

    /// The second lines the table's text may need: a long seat name's (`ScopaFittedName`) where three share a row,
    /// the plates' of a four-seat game or the score board's of a three-seat one, and once the text is large, the
    /// plates' of two opponents.
    private var wrappedLines: CGFloat {
        switch game.playerCount {
        case 4: return 1
        case 3: return isLargeText ? 2 : 1
        default: return 0
        }
    }

    /// The line under the table keeps the room for the waiting pill that takes its place, in the lobby and all through
    /// a two-person game (or the table would move at every turn): in most languages the pill is too wide to stand
    /// between the icons of the button row. At the usual text sizes the air round the line is part of that room.
    private var waitingPillHeight: CGFloat {
        if game.waitingForPlayers { return isLargeText ? 96 : 66 }
        return game.is1v1 && isLargeText ? 56 : 0
    }

    // MARK: - View Sections
    private var scoreBoard: some View {
        let table = game.displayTable
        let winner = game.displayIsGameOver ? table.winningTeam : nil
        return ScopaScoreBoardView(
            chips: game.teamsFromViewer.map { team in
                ScopaScoreBoardView.Chip(id: game.relativeTeam(ofTeam: team), label: game.teamLabel(team), score: table.scores[team], isWinner: team == winner)
            },
            roundNumber: table.roundNumber + 1,
            target: table.targetScore,
            onShowLastRound: canShowLastRound ? showLastRound : nil)
    }

    private var utilityButtonSection: some View {
        ZStack {
            if showButtonShapes {
                ViewThatFits(in: .horizontal) { //where the row is tight, the words beside the rules and card size icons are the first to go
                    utilityRow(showsWords: true)
                    utilityRow(showsWords: false)
                }
            } else {
                utilityRow(showsWords: false)
            }
        }
        .frame(height: utilityRowHeight)
        .animation(.spring(response: 0.5, dampingFraction: 0.7).speed(motionSpeed), value: game.phase)
        .animation(.spring(response: 0.35, dampingFraction: 0.8).speed(motionSpeed), value: game.selectedHandCard)
    }

    private func utilityRow(showsWords: Bool) -> some View {
        HStack(spacing: showButtonShapes ? buttonSize / 3 : buttonSize / 2) {
            rulesButton(showsLabel: showsWords)
            if shape.isSideways {
                Spacer(minLength: 0)
            } else {
                turnBar
            }
            if game.phase == .animationPhase && shownResults == nil { //a results panel takes every tap for itself: nothing to skip until it is put away
                skipButton
                    .layoutPriority(1)
                    .transition(.opacity)
            }
            CardSizeButton(iconSize: iconSize, showsLabel: showsWords) //at the row's far end, away from the rules button
        }
    }

    /// The middle of the button row: Play once a card is raised, and for someone watching that they are.
    private var turnBar: some View {
        HStack(spacing: showButtonShapes ? buttonSize / 3 : buttonSize / 2) {
            if showsWatchingBadge {
                watchingBadge
            } else {
                Spacer(minLength: 0)
            }
            if game.phase == .playPhase && game.selectedHandCard != nil {
                ScopaPlayButton(rowHeight: utilityRowHeight)
                    .transition(.scale(scale: 0.8).combined(with: .opacity))
                Spacer(minLength: 0)
            }
        }
    }

    /// In the chat but not at the table. Nobody is waiting on a watcher, who has no card to play either: the middle
    /// of the button row, where Play and the waiting pill go for a player, is free to say so.
    private var showsWatchingBadge: Bool {
        game.isWatching && game.phase != .gameEndPhase && !game.hasTableNotice
    }

    /// Smaller before it is left out, where Skip and the icons leave it too little room at the largest text sizes.
    private var watchingBadge: some View {
        ViewThatFits(in: .horizontal) {
            WatchingBadge()
            WatchingBadge()
                .dynamicTypeSize(.large)
            Color.clear
                .frame(width: 0, height: 0)
        }
        .frame(maxWidth: .infinity)
        .transition(.opacity)
    }

    /// The viewer's own seat on one line above the hand: whether it deals, and what the viewer's side has taken
    /// this round, which is also where its captures fly to. A watcher sits "in" the first seat, whose plate this is.
    private var ownPlate: some View {
        let seat = game.viewerSeat
        let table = game.displayTable
        let isToAct = table.actor == seat && game.lobbyIsFull
        let name = game.seatName(seat)
        let held = table.hands.indices.contains(seat) ? table.hands[seat].count : 0
        return HStack(spacing: 10) {
            ScopaSeatNameRow(seat: seat)
            ScopaSeatTally(seat: seat, onAnchor: recordAnchor)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 2)
        .overlay(Capsule().stroke(Color.white.opacity(isToAct ? 0.55 : 0), lineWidth: 1.5)) //whose turn it is
        .animation(.easeInOut(duration: 0.25).speed(motionSpeed), value: isToAct)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: game.mySeat == nil ? ScopaManager.cardsLabel(name, held) : name))
        .accessibilityValue(Text(verbatim: game.tallyDescription(forSeat: seat)))
    }

    @ViewBuilder
    private func playersHand(scale: CGFloat, width: CGFloat) -> some View {
        let cardHeight = 110 * scale
        Group {
            if game.mySeat != nil {
                ScopaPlayerHandView(
                    cards: game.displayedHand,
                    dealKey: game.dealKey,
                    cardHeight: cardHeight,
                    selectedCardID: game.selectedHandCard?.id,
                    hiddenCardIDs: hiddenPlayerCardIDs,
                    onAnchor: { cardID, anchor in anchors[.handCard(cardID)] = anchor },
                    onTap: { game.tapHand($0) }
                )
            } else { //a watcher sits "in" the first seat, whose cards stay face down until the game is over
                let seat = game.viewerSeat
                ScopaFaceDownFan(
                    cards: game.displayTable.hands.indices.contains(seat) ? game.displayTable.hands[seat] : [],
                    dealKey: game.dealKey,
                    backName: game.cardBack(forSeat: seat),
                    sizeScale: 0.6 * scale,
                    availableWidth: width - 32,
                    revealed: game.displayIsGameOver,
                    seat: seat,
                    hiddenFromEnd: hiddenSeatCards[seat] ?? 0,
                    onAnchor: recordAnchor
                )
                .accessibilityHidden(true) //the plate above it says whose cards these are and how many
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

    /// The panel with a round's points, over a layer that takes a tap anywhere else on the table for the same thing.
    @ViewBuilder
    private var resultsPanelLayer: some View {
        if let content = shownResults {
            ZStack {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { advanceResults() }
                    .accessibilityHidden(true) //VoiceOver has the panel's own button, and the escape scrub
                ScopaResultsOverlay(content: content, onAdvance: advanceResults)
                    .dynamicTypeSize(...Self.tableTextLimit) //seven rows and a button in the height of the table. Set out here, so the rows' scaled height stops where their text does
                    .padding(.horizontal, 16)
                    .padding(.top, shape.splitsTable ? 0 : 48) //a little under the middle: at the usual text sizes that leaves the scores the points have just been added to in sight
                    .clearOfCrease(in: .bottom, besidePanel: true)
                    .id(content.id)
            }
            .transition(.scale(scale: 0.9).combined(with: .opacity))
            .zIndex(3)
        }
    }

    private var flyingCardLayer: some View {
        ZStack(alignment: .topLeading) {
            ForEach(flyingCards) { flying in
                ArrivingCardView(frontImage: flying.card.imageName, ownerBack: flying.backName, isDown: flying.isDown, cardHeight: flying.height, rotation: flying.flip)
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
            .clearOfCrease(in: .top, besidePanel: true)
            .allowsHitTesting(false)
            .accessibilityHidden(true) //the step's VoiceOver announcement names the scopa
            .transition(.scale(scale: 0.5).combined(with: .opacity))
            .zIndex(5)
    }

    // MARK: - Overlays
    /// `openFelt` is the felt between the table's cards and the button row (`YanivOpenFeltKey`), where the waiting pill goes.
    @ViewBuilder
    private func statusOverlay(openFelt: YanivOpenFeltKey.Edges) -> some View {
        if game.hasTableNotice {
            EmptyView() // the shared notice is up instead: an update is needed, the message can't be read, or a move wasn't sent
        } else if game.phase == .gameEndPhase {
            if game.mySeat != nil {
                // Who won, in words, over every side's total: one of two opponents or the other partnership winning isn't "your opponent won".
                WinScreenView(playerHasWon: game.displayPlayerHasWon, winMessage: game.winnerText ?? "", lines: game.finalScoreLines, showsResultLine: false)
                    .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
            } else if shownResults == nil { // it lets taps through to the score board, so it makes way for the round brought back up from there, as the waiting pill does
                ScopaFinalScoresView(headline: game.winnerText, lines: game.finalScoreLines) // a watcher neither won nor lost: the result, plainly
                    .clearOfCrease(in: .top, besidePanel: true)
                    .allowsHitTesting(false)
                    .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
            }
        } else if showsWaitingPill {
            GeometryReader { proxy in
                if shape.splitsTable {
                    waitingPill
                } else if let felt = openFelt.felt(in: proxy) {
                    YanivWaitingPlacement(felt: felt) { waitingPill }
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxLarge) // it stands in a gap between the table's own things (`waitingPillHeight`)
            .allowsHitTesting(false)
            .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
        }
    }

    private var waitingPill: some View {
        WaitingOverlayView(
            joinedCount: game.waitingForPlayers ? game.joinedSeatCount : nil,
            totalCount: game.waitingForPlayers ? game.seats.count : nil,
            is1v1: game.is1v1,
            verticalOffset: 0
        )
    }

    /// The pill is for the lobby, and for a two-person game while the opponent plays, as in the app's other games.
    /// At a full table of three or four the line under the table names the seat everyone is waiting on instead,
    /// and nothing dims the cards the player is planning with. Nor does it dim a round's results brought back
    /// up to read while waiting: the pill makes way for the panel.
    private var showsWaitingPill: Bool {
        game.phase == .idlePhase && !game.isWatching && (game.waitingForPlayers || game.is1v1) && shownResults == nil
    }

    // MARK: - Round Results
    /// The last scored round can be brought back whenever nothing is animating and no panel is up.
    private var canShowLastRound: Bool {
        game.displayTable.lastRound != nil && game.lobbyIsFull && game.phase != .animationPhase && shownResults == nil && !game.hasTableNotice
    }

    /// The round before the one on the table (the last one, once the game is over), as its panel shows it.
    private var lastRoundContent: ScopaResultsContent? {
        let table = game.displayTable
        guard let result = table.lastRound else { return nil }
        let number = table.isOver ? table.roundNumber + 1 : table.roundNumber
        return game.roundResultsContent(roundNumber: number, result: result, isReview: true)
    }

    private func showLastRound() {
        guard canShowLastRound, let content = lastRoundContent else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8).speed(motionSpeed)) { shownResults = content }
    }

    /// A round the player has yet to read goes up once the table is at rest: Skip jumps past the panel.
    private func presentOwedResults() {
        guard shownResults == nil, game.owedRoundResult != nil, let content = lastRoundContent else { return }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8).speed(motionSpeed)) { shownResults = content }
    }

    /// The same when newer plays are waiting to be shown: the panel goes up first (or stays up, if they arrived
    /// under it) and waits for its tap like the one that follows a round as it is scored, so the round is read
    /// before the plays made since, in the order they happened. This is what brings a panel back that was up when
    /// Messages was closed: its step has landed, and the queue goes on from the one after.
    private func presentOwedResultsBeforeSteps() async throws {
        guard let owed = game.owedRoundResult else { return }
        try await presentResults(game.roundResultsContent(roundNumber: owed.round, result: owed.result, isReview: false))
    }

    /// A tap on the panel, its button, or anywhere else while it is up: the round has been read. The panel that
    /// follows a round as it is scored hands on to the step driver, which is waiting for exactly this; one
    /// brought back up just closes.
    private func advanceResults() {
        guard let content = shownResults else { return }
        game.roundResultsWereRead(round: content.roundNumber)
        if content.isReview || stepTask == nil {
            withAnimation(.easeInOut(duration: 0.25).speed(motionSpeed)) { shownResults = nil }
        } else {
            resultsAdvanceRequested = true
        }
    }

    // MARK: - Utility Buttons
    /// What the icons take a tap for beyond what is drawn, on every side, to make 44 pt. Taken back outside the
    /// button, so nothing in the row moves. (With button shapes on they are drawn that large.)
    private var tapMargin: CGFloat { showButtonShapes ? 0 : max(0, (44 - iconSize) / 2) }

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
            if shownResults?.id != game.owedRoundResult?.round { shownResults = nil } //a round still being read stays up: whatever comes next waits for it
            resultsAdvanceRequested = false
            hiddenPlayerCardIDs = []
            hiddenTableCardIDs = []
            hiddenSeatCards = [:]
            arrivingBacks = [:]
        }
    }

    @MainActor
    private func runSteps() async {
        if !game.pendingSteps.isEmpty {
            if game.owedRoundResult == nil {
                shownResults = nil //a round the player brought back up makes way for what happens next
            }
            do {
                try await presentOwedResultsBeforeSteps()
            } catch {
                return //cancelled under the panel: a restart takes over
            }
        }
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
        presentOwedResults()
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
            let content = game.roundResultsContent(roundNumber: pending.step.after.roundNumber + 1, result: result, isReview: false)
            commit(pending) //the scoreboard tallies the points while the panel explains them
            try await presentResults(content)
        case .gameOver:
            game.commitStep(id: pending.id)
            try await pause(0.2)
        }
    }

    /// Shows the scored round until it is tapped: nothing moves on under a panel of numbers someone is still
    /// reading, and Skip is put away with it (a tap anywhere is the panel's). A new round takes the panel down itself.
    private func presentResults(_ content: ScopaResultsContent) async throws {
        resultsAdvanceRequested = false
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8).speed(motionSpeed)) {
            shownResults = content
        }
        while !resultsAdvanceRequested {
            try await Task.sleep(nanoseconds: 50_000_000)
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
            arrivingBacks[card.id] = flight.backName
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
        // Another seat's card turns into the viewer's deck where it lies, to be read before it goes off with what it took.
        if ArrivingCardView.turns(from: played.backName) {
            withAnimation(ArrivingCardView.dissolve.speed(motionSpeed)) { updateFlyingCard(played.id) { $0.isDown = true } }
            try await pause(0.4)
        }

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

    /// Where a seat's card takes off: the player's own card, or the slot at the end of a face-down fan (a watcher's
    /// first seat is one too). With no anchor measured yet, it rises from the bottom edge.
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

    /// The pile marker on the capturing seat's plate (the viewer's own is the line above the hand).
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
