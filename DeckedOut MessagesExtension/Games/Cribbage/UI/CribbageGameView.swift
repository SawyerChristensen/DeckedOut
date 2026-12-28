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
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.tableShape) private var shape
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @ObservedObject private var cardBackSelection = CurrentTheme.shared
    @ScaledMetric(relativeTo: .largeTitle) private var scaledButtonSize: CGFloat = 36
    // The table is one fixed page with no scrolling, so its text stops growing at the first accessibility size
    // (the card size switch is what makes the cards themselves readable). These follow the text that far,
    // which keeps the layout's sums honest.
    private static let tableTextLimit = DynamicTypeSize.accessibility1
    private var buttonSize: CGFloat { min(scaledButtonSize, 46) }
    private var iconSize: CGFloat { showButtonShapes ? buttonSize * 0.7 : buttonSize }
    private var buttonRowHeight: CGFloat { shape.isDuo ? 0 : utilityRowHeight } //on an iPhone Duo they are at the side
    private var utilityRowHeight: CGFloat { max(44, iconSize + (showButtonShapes ? 20 : 4)) }
    /// What an icon alone falls short of a 44 pt target on each side: the button answers that far out, drawn as it was.
    private var tapMargin: CGFloat { showButtonShapes ? 0 : max(0, (44 - iconSize) / 2) }
    @ScaledMetric(relativeTo: .caption) private var scaledLaneHeight = CribbageScoreBoardView.laneHeight
    @ScaledMetric(relativeTo: .subheadline) private var scaledNameHeight: CGFloat = 20
    @ScaledMetric(relativeTo: .subheadline) private var scaledCaptionSize = CribbageTableCenterView.captionSize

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
    @State private var cardsComing = 0 //on their way to the pile, which makes room for them
    @State private var callouts: [CribbageCallout] = []
    @State private var shownScore: CribbageShowContent? = nil
    @State private var showAdvanceRequested: Bool = false

    // Interaction
    @State private var showRules: Bool = false
    @State private var winCardIsUp: Bool = false //the table steps back while it is
    @State private var handShadowRadius: CGFloat = 5

    // MARK: - Main Body
    var body: some View {
        GeometryReader { proxy in
            let sizes = cardSizes(for: proxy.size.height)
            let cardHeight = sizes.table
            let width = cardsWidth

            ZStack {
                // Three equal gaps, each measured from the edge of one thing the eye sees to the next (SPEC A15): the
                // other seats, the board, the cards on the table, and the viewer's own part, which is one block.
                TableStack(shape: shape) {
                    opponentsSection(scale: sizes.seats, width: width)
                        .padding(.top, topPadding)
                        .padding(.bottom, outerNamesDrop * sizes.seats)
                    Spacer(minLength: Self.leastGap)
                    scoreBoard
                        .padding(.horizontal, CribbageTableCenterView.edge) //in line with the deck and the crib
                        .tablePart(.panel)
                    Spacer(minLength: Self.leastGap)
                        .tablePart(.panel)
                    tableCenter(cardHeight: cardHeight)
                    Spacer(minLength: gapUnderCards)
                    Color.clear
                        .frame(width: shape.isSideways ? TableShape.panelWidth : actionWidth(cardHeight: cardHeight, width: width), height: Self.actionHeight)
                        .anchorPreference(key: CribbageActionSlotKey.self, value: .bounds) { $0 }
                        .reportsCribbageAnchor(height: Self.actionHeight) { recordAnchor(.actionRow, $0) }
                        .padding(.bottom, Self.actionGap)
                        .tablePart(.panel)
                    if !shape.isDuo { //there they are at the side
                        utilityButtonSection
                            .padding(.horizontal, showButtonShapes ? 8 : 24)
                            .tablePart(.panel)
                    }
                    playersHand(cardHeight: sizes.hand, width: width)
                        .padding(.bottom, handBottomPadding)
                        .tablePart(.hand)
                }
                .frame(width: shape.isSideways ? nil : width)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlayPreferenceValue(CribbageActionSlotKey.self) { slot in
                    GeometryReader { table in
                        if let slot { actionRow(in: table[slot]) }
                    }
                }

                SideButtons {
                    rulesButton
                    sortButton
                    CardSizeButton(iconSize: iconSize, showsLabel: false)
                } passing: {
                    if canSkip {
                        skipButton
                            .transition(.opacity)
                    }
                }
                .animation(.spring(response: 0.5, dampingFraction: 0.7).speed(motionSpeed), value: canSkip)

                showPanelLayer
                calloutLayer
                flyingCardLayer
            }
            .dynamicTypeSize(...Self.tableTextLimit)
            .coordinateSpace(.named(CribbageSpace.name))
            .onAppear { viewSize = proxy.size }
            .onChange(of: proxy.size) { _, newSize in viewSize = newSize }
        }
        .stepsBack(behindWinCard: winCardIsUp)
        .background(FeltBackgroundView())
        .overlay {
            winCard.dynamicTypeSize(...Self.tableTextLimit) //stops growing with the table under it
        }
        .tracksWinCard($winCardIsUp)
        .rulesSheet(isPresented: $showRules, for: .cribbage)
        .task { //triggers the first time the view is presented
            game.announceTurnOnOpening()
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

    // The sizes on a table drawn at its full size (SPEC A15).
    /// Every card has one size: the player's hand, the deck, the count, the crib, a hand being counted, and head to head
    /// the other player's hand. It is the largest at which the count fits between the deck and the crib, up to that of
    /// the cards in Gin and Crazy 8s. Only the fans of a group are smaller, to fit side by side.
    private var cardsWidth: CGFloat { min(shape.cardsWidth, 520) } // the starter and the crib stay close to the cards played between them
    private var cardHeight: CGFloat { CribbageTableCenterView.cardHeight(across: cardsWidth) }
    /// The one other player's, on a table in two parts: they are drawn as large as the rest leaves them room for.
    private var seatCardHeight: CGFloat { shape.splitsTable ? 84 : cardHeight }
    private var handBottomPadding: CGFloat { shape.hasNoMargins ? 36 : 18 } //the outer cards of the fan hang into it
    private var topPadding: CGFloat { shape.hasNoMargins ? 16 : 4 }
    private static let actionHeight: CGFloat = 44 //the Crib and Play buttons and the waiting pill; what is taller grows up into the gap
    private static let actionGap: CGFloat = 18    //between them and the icons under them: about half of the table's other gaps, so they belong to the icons and still stand apart
    private static let leastGap = CribbageTableCenterView.roomForCount

    /// The crib's caption has the gap under the cards to itself, for as long as it takes two lines. A third would reach
    /// what stands under it, which then keeps to the space between the deck and the crib (`actionWidth`). There is no
    /// caption before everyone has joined.
    private var captionIsTall: Bool { CribbageTableCenterView.captionLines(size: scaledCaptionSize) > 2 }
    private var gapUnderCards: CGFloat { captionIsTall ? Self.leastGap : CribbageTableCenterView.roomForCaption }
    private func actionWidth(cardHeight: CGFloat, width: CGFloat) -> CGFloat {
        width - 2 * (captionIsTall && !game.waitingForPlayers ? CribbageTableCenterView.sideWidth(cardHeight: cardHeight) : 12)
    }
    /// Someone watching sees three names, and the outer two hang lower than the middle one.
    private var outerNamesDrop: CGFloat { game.playerCount == 4 && game.mySeat == nil ? CribbageOpponentsView.Sizes.outerDrop : 0 }

    /// Everything fits the expanded extension on the smallest phones (SPEC A15): shrink the table below its design height, never grow it.
    /// The parts that carry text (seat labels, the board, the button row) are counted at the size the text has, up to the table's limit.
    private func cardSizes(for height: CGFloat) -> CardSizes {
        let seatName = game.opponentSeats.contains(where: game.isNamed) ? CribbageOpponentsView.Sizes.nameGap + min(scaledNameHeight, CribbageOpponentsView.Sizes.nameLineLimit) : 0
        let fans = CribbageOpponentsView.Sizes(seats: game.opponentSeats.count, isHeadToHead: game.facesOneOpponent, cardHeight: seatCardHeight, width: cardsWidth)
        let opponents = topPadding + fans.fanHeight + seatName + outerNamesDrop
        let scoreBoard = CribbageScoreBoardView.height(lanes: game.displayTable.teamCount, laneHeight: scaledLaneHeight)
        let tableCenter = CribbageTableCenterView.stackRise + cardHeight
        if var sizes = shape.cardSizes(
            seats: (topPadding + seatName + outerNamesDrop + Self.leastGap, opponents - topPadding - seatName - outerNamesDrop),
            table: (CribbageTableCenterView.stackRise + gapUnderCards, 1),
            panel: scoreBoard + Self.leastGap + Self.actionHeight + Self.actionGap + buttonRowHeight,
            hand: (CribbagePlayerHandView.raise + 12 + handBottomPadding, 1),
            full: cardHeight) {
            let fanCard = 150 * fans.fanScale
            if let crease = shape.crease { //the seats' cards are as large as those under them
                let room = crease.upperHeight - (opponents - fans.fanHeight) - Self.leastGap - CribbageTableCenterView.stackRise - gapUnderCards
                sizes.table = min(sizes.hand, room / (1 + fans.fanHeight / fanCard))
                sizes.seats = sizes.table / fanCard
            } else {
                sizes.seats = min(sizes.seats, game.facesOneOpponent ? sizes.table / seatCardHeight : 1.1)
            }
            return sizes
        }
        let viewersPart = Self.actionHeight + Self.actionGap + buttonRowHeight + cardHeight + CribbagePlayerHandView.raise + 12 + handBottomPadding
        let designHeight = opponents + Self.leastGap + scoreBoard + Self.leastGap + tableCenter + gapUnderCards + viewersPart
        // An iPhone Duo's sheet is so low for its width that the text and the gaps, which don't shrink, have to be allowed for.
        let scale = min(1, max(0.75, shape.isDuo ? 1 - (designHeight - height) / (fans.fanHeight + 2 * cardHeight) : height / designHeight))
        return CardSizes(seats: scale, table: cardHeight * scale, hand: cardHeight * scale)
    }

    // MARK: - View Sections
    private func opponentsSection(scale: CGFloat, width: CGFloat) -> some View {
        CribbageOpponentsView(seats: game.opponentSeats, width: width, cardHeight: seatCardHeight, scale: scale, hiddenFromEnd: hiddenSeatCards, speakingSeat: speakingSeat, onAnchor: recordAnchor)
            .allowsHitTesting(false)
            .zIndex(2)
    }

    private var scoreBoard: some View {
        let table = game.displayTable
        // As the table is laid out: the other sides on top, left to right, and the viewer's own at the bottom.
        return CribbageScoreBoardView(lanes: (Array(1..<table.teamCount) + [0]).map { relativeTeam in
            let team = (game.myTeam + relativeTeam) % table.teamCount
            return CribbageScoreBoardView.Lane(
                id: relativeTeam,
                label: game.laneLabel(forRelativeTeam: relativeTeam),
                score: table.scores[team],
                previousScore: table.previousScores[team],
                hasWon: game.displayIsGameOver && table.winningTeam == team)
        }, result: game.displayIsGameOver ? table.winningTeam.map(game.winnerText) : nil)
    }

    private func tableCenter(cardHeight: CGFloat) -> some View {
        CribbageTableCenterView(
            cardHeight: cardHeight,
            fadingPile: fadingPile,
            pileFadeOut: pileFadeOut,
            cardsComing: cardsComing,
            pileGlows: game.canPlayRaisedCard,
            cribGlows: game.canConfirmCribDiscard,
            onAnchor: recordAnchor,
            onPileTap: game.playRaisedCard,
            onCribTap: confirmCrib
        )
        .zIndex(1)
    }

    private var canSkip: Bool { game.phase == .animationPhase && shownScore == nil } //a show panel covers the buttons and carries its own Skip

    private var utilityButtonSection: some View {
        HStack(spacing: showButtonShapes ? buttonSize / 3 : buttonSize / 2) {
            rulesButton
            sortButton
            if canSkip {
                skipButton
                    .frame(maxWidth: .infinity, alignment: .trailing) //all the room the row has left, with no gap spent on a spacer: its word goes only when it truly doesn't fit
                    .layoutPriority(1)
                    .transition(.opacity)
            } else {
                Spacer(minLength: 0)
            }
            CardSizeButton(iconSize: iconSize, showsLabel: false) //at the row's far end, away from the sort and rules buttons
        }
        .frame(height: utilityRowHeight)
        .animation(.spring(response: 0.5, dampingFraction: 0.7).speed(motionSpeed), value: game.phase)
    }

    /// What the table wants next, in one place over the icons: the Crib button or the Play button on the viewer's own
    /// turn, else who everyone is waiting for, or at the end (for someone watching) who won. While the table waits for
    /// the one other player, or for people to join, all of it but this steps back, as in the other games. A group's
    /// doesn't: the seat it waits for is lit, and may be a partner.
    private func actionRow(in slot: CGRect) -> some View {
        let waitingNote = game.hasTableNotice ? nil : game.waitingNote
        return ZStack {
            if waitingNote != nil && (game.waitingForPlayers || game.facesOneOpponent) {
                Color.black.opacity(0.3)
                    .ignoresSafeArea()
                    .allowsHitTesting(false) //crib cards can be picked while waiting (SPEC A13); the manager guards every action
                    .transition(.opacity)
            }
            ZStack {
                if game.phase == .discardPhase {
                    cribButton
                        .transition(.scale.combined(with: .opacity))
                } else if game.phase == .playPhase {
                    playButton
                        .transition(.scale.combined(with: .opacity))
                } else if let waitingNote {
                    CribbageWaitingPill(words: waitingNote, joined: game.waitingForPlayers ? Text("Joined: \(game.joinedSeatCount) / \(game.seats.count)") : nil)
                        .allowsHitTesting(false)
                        .transition(.scale.combined(with: .opacity))
                } else {
                    watcherResult
                }
            }
            .frame(width: slot.width, height: slot.height, alignment: .bottom)
            .position(x: slot.midX, y: slot.midY)
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.7).speed(motionSpeed), value: game.phase)
    }

    @ViewBuilder
    private func playersHand(cardHeight: CGFloat, width: CGFloat) -> some View {
        let scale = cardHeight / self.cardHeight
        Group {
            if game.mySeat != nil {
                CribbagePlayerHandView(
                    cards: game.displayedPlayerHand,
                    spentCards: game.earlierPlayedCards(ofSeat: game.viewerSeat),
                    dealKey: game.dealKey,
                    cardHeight: cardHeight,
                    availableWidth: width - 16,
                    raisedCardIDs: raisedCardIDs,
                    dimmedCardIDs: dimmedCardIDs,
                    hiddenCardIDs: hiddenPlayerCardIDs,
                    onTap: handleCardTap,
                    onAccessibilityActivate: handleAccessibilityActivate,
                    onAnchor: { cardID, anchor in anchors[.playerCard(cardID)] = anchor }
                )
                .reportsCribbageAnchor(offset: CGSize(width: 0, height: CribbagePlayerHandView.raise / 2), height: cardHeight) { recordAnchor(.seatHand(game.viewerSeat), $0) } //the cards lie at the bottom of their frame, under the room to be raised
            } else { //a watcher sits "in" seat 0, whose cards stay face down
                VStack(spacing: 10) {
                    if game.isWatching {
                        // In the chat but not at the table. The badge sits in the room this smaller fan leaves, where it
                        // covers nobody's cards.
                        WatchingBadge()
                            .opacity(speakingSeat == game.viewerSeat ? 0 : 1)
                            .transition(.opacity)
                    }
                    CribbageFaceDownFan(
                        seat: game.viewerSeat,
                        cards: game.displayTable.hands[game.viewerSeat],
                        played: game.earlierPlayedCards(ofSeat: game.viewerSeat),
                        dealKey: game.dealKey,
                        backName: game.cardBack(forSeat: game.viewerSeat),
                        sizeScale: 0.6 * scale,
                        hiddenFromEnd: hiddenSeatCards[game.viewerSeat] ?? 0,
                        revealed: game.displayIsGameOver,
                        onAnchor: recordAnchor
                    )
                    .reportsCribbageAnchor(height: 150 * 0.6 * scale) { recordAnchor(.seatHand(game.viewerSeat), $0) }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: game.seatLabel(game.viewerSeat)))
                    .accessibilityValue(Text(verbatim: game.playedValue(game.viewerSeat)))
                }
            }
        }
        .frame(height: cardHeight + CribbagePlayerHandView.raise + 12)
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

    private var raisedCardIDs: Set<Int> {
        if game.displayTable.phase == .discarding { return Set(game.selectedForCrib.map(\.id)) }
        return game.raisedCardID.map { [$0] } ?? []
    }

    private var dimmedCardIDs: Set<Int> {
        guard game.phase == .playPhase else { return [] }
        return Set(game.displayedPlayerHand.map(\.id)).subtracting(game.playableCardIDs)
    }

    // MARK: - Overlays
    /// Not for someone watching, who has no win or loss: who won is said on the felt (`watcherResult`). Nor over a notice
    /// that an update is needed, the message can't be read, or a move wasn't sent.
    @ViewBuilder
    private var winCard: some View {
        if game.phase == .gameEndPhase && !game.hasTableNotice && !game.isWatching {
            WinScreenView(playerHasWon: game.displayPlayerHasWon, winMessage: winMessage, detail: skunkText, lines: winLines,
                          showsResultLine: game.playerCount == 2) //with more seats the rows end with who won: it isn't "your opponent"
                .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
        }
    }

    /// Someone watching has no win or loss of their own, but should not have to work the winner out from the crown on
    /// the board. The scores are there, under their names.
    @ViewBuilder
    private var watcherResult: some View {
        if game.isWatching, game.displayIsGameOver, !game.hasTableNotice, let winner = game.displayTable.winningTeam {
            Text(verbatim: game.winnerText(forTeam: winner))
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(minHeight: Self.actionHeight)
                .fixedSize(horizontal: false, vertical: true)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(white: 0.15).opacity(0.85)))
                .allowsHitTesting(false)
                .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
        }
    }

    /// The viewer's side first, then the best of the others; the rows under it say whose score is whose.
    private var winMessage: String {
        let scores = game.displayTable.scores
        let bestOther = scores.enumerated().filter { $0.offset != game.myTeam }.map(\.element).max() ?? 0
        // The mark keeps the viewer's score on the left in Arabic and Hebrew too, where a line of numbers alone would be laid out right to left.
        return "\u{200E}\(scores[game.myTeam].formatted()) – \(bestOther.formatted())"
    }

    /// Every lane of the board with its name, as the board words it. With more than two seats, then who won, in the
    /// words VoiceOver was told: a partnership or one of two opponents, not the screen's own "your opponent".
    private var winLines: [String] {
        let table = game.displayTable
        let lanes = (0..<table.teamCount).map { relativeTeam in
            CribbageManager.labeled(game.laneLabel(forRelativeTeam: relativeTeam), table.scores[(game.myTeam + relativeTeam) % table.teamCount].formatted())
        }
        guard table.playerCount > 2, let winner = table.winningTeam else { return lanes }
        return lanes + [game.winnerText(forTeam: winner)]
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
    private var showPanelLayer: some View {
        if let content = shownScore {
            VStack {
                Spacer()
                CribbageShowOverlay(content: content, cardHeight: cardSizes(for: viewSize.height).table, waitsForNext: voiceOverEnabled, onAdvance: { showAdvanceRequested = true }, onSkip: skipAnimations)
                    .padding(.horizontal, 8)
                    .padding(.bottom, 8) //over the whole of the player's own hand: a strip of it under the panel looks like something to tap
            }
            .clearOfCrease(in: .bottom, besidePanel: true)
            .id(content.id)
            .accessibilityHidden(while: game.hasTableNotice) //the notice over it is the one to answer
            .transition(.scale(scale: 0.9).combined(with: .opacity))
            .zIndex(3)
        }
    }

    /// The seat whose words are on screen: they hang where its label is, which makes way for them.
    private var speakingSeat: Int? {
        for case .speech(let seat) in callouts.map(\.kind) { return seat }
        return nil
    }

    private var calloutLayer: some View {
        ZStack(alignment: .topLeading) {
            ForEach(callouts) { callout in
                let edge: UnitPoint = callout.kind == .score ? .center : (callout.pointsUp ? .top : .bottom)
                CribbageCalloutPlacement(anchor: callout.anchor, edge: edge) {
                    VStack(spacing: 4) {
                        ForEach(Array(callout.lines.enumerated()), id: \.offset) { _, line in
                            CribbageCalloutLine(text: line, callout: callout)
                        }
                    }
                }
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .offset(y: callout.hasRisen ? (callout.lines.count > 1 ? -8 : -20) : 0) //two lines are tall enough to reach the ranks they explain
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
                    .shadow(color: .black.opacity(0.3), radius: flying.shadow)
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
            showRules = true
        }) {
            // With button shapes on, the shape is what marks this as a button. Its word is left out (as Golf's is) so
            // the row has room for Skip in every language.
            Image(systemName: "text.book.closed")
                .font(.system(size: iconSize))
                .frame(width: iconSize, height: iconSize, alignment: .center)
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
            .sideButtonLabel()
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

    private var sortButton: some View {
        Button(action: {
            let impact = UIImpactFeedbackGenerator(style: .light)
            impact.impactOccurred()
            withAnimation(.spring(response: 0.5, dampingFraction: 1).speed(motionSpeed)) {
                game.cycleSortMode()
            }
        }) {
            Image(systemName: game.sortMode == 0 ? "arrow.left.arrow.right" : (game.sortMode == 1 ? "arrow.up.right" : "arrow.right"))
                .font(.system(size: iconSize))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: iconSize, height: iconSize, alignment: .center)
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
            .sideButtonLabel()
            .padding(tapMargin)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(-tapMargin)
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
            actionLabel(Text("Crib", comment: "Cribbage button that puts the selected cards into the crib (the dealer's bonus hand)"),
                        symbol: "tray.and.arrow.down.fill", isLit: game.canConfirmCribDiscard)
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

    /// Says how a card is played to someone who hasn't found the second tap: raise one, then press Play.
    private var playButton: some View {
        let canPlay = game.canPlayRaisedCard
        return Button(action: game.playRaisedCard) {
            actionLabel(Text(CribbageManager.playLabel), symbol: "checkmark", isLit: canPlay)
        }
        .buttonStyle(.plain)
        .disabled(!canPlay)
        .animation(.easeInOut(duration: 0.2).speed(motionSpeed), value: canPlay)
        .accessibilityHidden(!canPlay) //assistive tech plays a card in one step from the card itself, and never raises one
        .accessibilityLabel(Text(CribbageManager.playLabel))
        .accessibilityHint(Text("Plays the raised card.", comment: "VoiceOver hint for the Cribbage Play button"))
    }

    /// The face of the Crib and Play buttons: the word, and its symbol where the row has room for both at full size.
    /// The symbol is what goes first (always, at the largest text sizes); only then does the word shrink, so a long
    /// word in a narrow row is still readable.
    private func actionLabel(_ word: Text, symbol: String, isLit: Bool) -> some View {
        ViewThatFits(in: .horizontal) {
            if !dynamicTypeSize.isAccessibilitySize {
                actionLabelContent(word, symbol: symbol)
            }
            actionLabelContent(word, symbol: nil)
        }
        .foregroundStyle(.white.opacity(isLit ? 1.0 : 0.5))
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(.ultraThinMaterial)
                .opacity(isLit ? 1 : 0.6)
                .overlay {
                    if isLit {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.green.opacity(0.35))
                    }
                }
        )
        .frame(minHeight: 44) //the target takes the row's height, whatever the word's
        .contentShape(Rectangle())
    }

    private func actionLabelContent(_ word: Text, symbol: String?) -> some View {
        HStack(spacing: 6) {
            if let symbol {
                Image(systemName: symbol)
            }
            word
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .font(.system(.title2, design: .rounded, weight: .semibold)) //one font for both: the word has the symbol's size, stroke and round corners
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private var skipButton: some View {
        Button(action: skipAnimations) {
            // The word where the row has room for it (it runs long in some languages, and larger text leaves the row
            // less room), else the symbol alone, as the show panel's own Skip does.
            Group {
                if shape.isDuo { //one of the icons at the side
                    Image(systemName: "forward.end.fill")
                        .font(.system(size: iconSize * 0.75))
                        .foregroundStyle(.white.opacity(0.9))
                } else {
                    ViewThatFits(in: .horizontal) {
                        skipLabel(showsWord: true)
                        skipLabel(showsWord: false)
                    }
                }
            }
            .frame(minWidth: 44, minHeight: 44)
            .sideButtonLabel()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Skip", comment: "Cribbage button that skips the rest of the animations"))
        .accessibilityHint(Text("Skips to the end of the animations.", comment: "VoiceOver hint for the Cribbage Skip button"))
    }

    private func skipLabel(showsWord: Bool) -> some View {
        HStack(spacing: 4) {
            if showsWord {
                Text("Skip", comment: "Cribbage button that skips the rest of the animations")
                    .lineLimit(1)
            }
            Image(systemName: "forward.end.fill")
        }
        .font(.headline)
        .foregroundStyle(.white.opacity(0.9))
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Capsule().fill(Color.black.opacity(0.35)))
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
        if game.raisedCardID == card.id { //second tap on the raised card plays it
            game.play(card)
        } else {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7).speed(motionSpeed)) {
                game.raise(card)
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

    private func confirmCrib() {
        guard game.phase == .discardPhase else { return }
        game.confirmCribDiscard()
    }

    private func skipAnimations() {
        guard !game.pendingSteps.isEmpty else {
            showAdvanceRequested = true //a panel with nothing left behind it: skipping is moving on
            return
        }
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
            cardsComing = 0
            callouts = []
            shownScore = nil
            showAdvanceRequested = false
        }
    }

    @MainActor
    private func runSteps() async {
        while true {
            // A counted hand's panel goes up as soon as its points have landed, and before anything newer. The manager
            // says which one is owed, whether its step has just landed or it did before the extension was closed.
            if let counted = game.owedCount {
                do {
                    try await presentShow(counted)
                } catch {
                    return //cancelled: it is still owed, and the next run puts it up
                }
                continue
            }
            guard let pending = game.pendingSteps.first else { break }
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
    private func animate(_ pending: CribbageManager.PendingStep) async throws {
        switch pending.step.event {
        case .discarded(let seat, let cards):
            try await flyToCrib(cards, from: seat, pending: pending)
            try await pause(0.1)

        case .starterCut(let card):
            try await flyStarter(card, pending: pending)
            try await pause(0.2)

        case .heels:
            commit(pending)
            try await callout([CribbageManager.heelsText], at: anchors[.starter]?.center ?? pileCalloutPoint, for: 1.0)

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
            try await say(CribbageManager.goText, from: seat, scores: false, for: 0.9)

        case .goPoint(let seat, let isLastCard):
            commit(pending)
            try await say(isLastCard ? CribbageManager.lastCardText : CribbageManager.goPointText, from: seat, scores: true, for: 1.1)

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

        case .showHand, .showCrib:
            commit(pending) //the pegs move; the panel is owed from here on, and `runSteps` puts it up in the same breath

        case .newDeal:
            commit(pending) { shownScore = nil }
            try await pause(0.7)

        case .gameWon:
            commit(pending) { shownScore = nil }
            try await pause(0.2)
        }
    }

    private func commit(_ pending: CribbageManager.PendingStep, alongside changes: () -> Void = {}) {
        withAnimation(.spring(response: 0.45, dampingFraction: 0.82).speed(motionSpeed)) {
            game.commitStep(id: pending.id)
            changes()
        }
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

    private func flyToCrib(_ cards: [Card], from seat: Int, pending: CribbageManager.PendingStep) async throws {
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

        let cardsThere = game.displayTable.crib.count
        var landings: [AsyncStream<Void>] = []
        for (offset, flight) in flights.enumerated() {
            let place = CribbageTableCenterView.cribLayer(cardsThere + offset) //on top of the crib's other cards, not at its foot
            try await pause(offset == 0 ? 0.02 : 0.08)
            landings.append(fly {
                updateFlyingCard(flight.id) {
                    $0.center = CGPoint(x: target.center.x + place.offset.width, y: target.center.y + place.offset.height)
                    $0.angle = .zero
                    $0.height = target.height
                    $0.flip = 180
                    $0.shadow = place.shadow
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

    private func flyStarter(_ card: Card, pending: CribbageManager.PendingStep) async throws {
        try await pause(0.016)
        guard let from = anchors[.deck], let to = anchors[.starter] else { commit(pending); return }
        let dealer = game.displayTable.dealer
        let flight = newFlyingCard(card, backName: dealer == game.mySeat ? nil : game.cardBack(forSeat: dealer), from: from, faceUp: false)

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { flyingCards.append(flight) }
        try await pause(0.02)
        // It turns over where it lies, so there is nothing to go past. It starts a frame or three late, and has a little
        // less time than its step waits, to be still when that takes it over.
        withAnimation(.timingCurve(0.35, 0.15, 0.55, 0.95, duration: 0.55).speed(motionSpeed)) {
            updateFlyingCard(flight.id) {
                $0.center = to.center
                $0.height = to.height
                $0.flip = 0
                $0.shadow = 2
            }
        }
        try await pause(0.6)
        commit(pending) { flyingCards.removeAll { $0.id == flight.id } }
    }

    private func flyToPile(_ card: Card, from seat: Int, pending: CribbageManager.PendingStep) async throws {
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
                $0.shadow = 3
            }
            cardsComing = 1 //the pile opens up in the same motion, so the card lands beside the last one and not on it
        }
        try await untilOver(landing)
        commit(pending) {
            flyingCards.removeAll { $0.id == flight.id }
            cardsComing = 0 //it is one of the pile's now: nothing moves
            if isMine {
                hiddenPlayerCardIDs.remove(card.id) //the manager lowers it as the step lands
            } else {
                hiddenSeatCards[seat] = max(0, (hiddenSeatCards[seat] ?? 0) - 1)
            }
        }
    }

    /// The lower half of the count's cards, where a callout for one of them lies: under their ranks and the new count,
    /// which explain it. Over the count it would cover the score board, a few points above.
    private var pileCalloutPoint: CGPoint {
        guard let pile = anchors[.pileCenter] else { return CGPoint(x: viewSize.width / 2, y: viewSize.height / 2) }
        return CGPoint(x: pile.center.x, y: pile.center.y + pile.height * 0.28)
    }

    /// What a seat says, in a bubble under its hand. The viewer's own words stand where Crib and Play are, which is empty
    /// while the table moves: right over the hand they would cover Skip. Never on the cards.
    private func say(_ words: String, from seat: Int, scores: Bool, for seconds: Double) async throws {
        guard let hand = anchors[.seatHand(seat)] else { return try await callout([words], at: pileCalloutPoint, for: seconds) }
        let isAcross = seat != game.viewerSeat
        var tip = CGPoint(x: hand.center.x, y: hand.center.y + (hand.height / 2 + 1) * (isAcross ? 1 : -1))
        if !isAcross, game.mySeat != nil, let row = anchors[.actionRow] { //a watcher's own-side hand is smaller, with room over it
            tip.y = row.center.y + row.height / 2 + 6
        }
        try await show(CribbageCallout(id: nextTransientID(), lines: [words], anchor: tip, kind: .speech(seat: seat), pointsUp: isAcross, scores: scores), for: seconds)
    }

    private func callout(_ lines: [String], at point: CGPoint, for seconds: Double) async throws {
        try await show(CribbageCallout(id: nextTransientID(), lines: lines, anchor: point), for: seconds)
    }

    private func nextTransientID() -> Int {
        transientID += 1
        return transientID
    }

    private func show(_ callout: CribbageCallout, for seconds: Double) async throws {
        let id = callout.id
        withAnimation(.spring(response: 0.3, dampingFraction: 0.7).speed(motionSpeed)) {
            callouts.append(callout)
        }
        try await pause(0.02)
        withAnimation(.easeOut(duration: seconds).speed(motionSpeed)) {
            if callout.kind == .score, let index = callouts.firstIndex(where: { $0.id == id }) { callouts[index].hasRisen = true }
        }
        try await pause(seconds)
        withAnimation(.easeIn(duration: 0.2).speed(motionSpeed)) {
            callouts.removeAll { $0.id == id }
        }
    }

    private func showContent(for counted: CribbageManager.CountedHand) -> CribbageShowContent {
        let score = counted.score
        return CribbageShowContent(
            id: counted.handNumber * 10 + (counted.isCrib ? 9 : counted.seat),
            title: counted.isCrib ? game.cribTitle(counted.seat) : game.handTitle(counted.seat),
            relativeTeam: game.relativeTeam(ofSeat: counted.seat),
            cards: counted.cards.sorted { ($0.rank.rawValue, $0.suit.rawValue) < ($1.rank.rawValue, $1.suit.rawValue) },
            starter: counted.starter,
            lines: CribbageManager.showLines(for: score),
            total: score.total)
    }

    /// Something is over the table that a show panel can't be read or tapped under.
    private var tableIsCovered: Bool { game.hasTableNotice || showRules }

    /// Shows a hand's breakdown until it's tapped or its dwell ends; under VoiceOver it waits for "Next". Under a notice
    /// (the hand's last card wasn't sent) or the rules it waits its turn, and one that is covered while it is up has
    /// its whole dwell again afterwards. Only then does the manager hear that it was shown.
    private func presentShow(_ counted: CribbageManager.CountedHand) async throws {
        while tableIsCovered { try await Task.sleep(nanoseconds: 50_000_000) }
        showAdvanceRequested = false
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8).speed(motionSpeed)) {
            shownScore = showContent(for: counted)
        }
        let dwell = voiceOverEnabled ? Double.greatestFiniteMagnitude : 2.6 //a still panel isn't motion: Reduce Motion doesn't lengthen it
        var waited = 0.0
        while !showAdvanceRequested && waited < dwell {
            try await Task.sleep(nanoseconds: 50_000_000)
            waited = tableIsCovered ? 0 : waited + 0.05
        }
        showAdvanceRequested = false
        game.countWasShown()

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
