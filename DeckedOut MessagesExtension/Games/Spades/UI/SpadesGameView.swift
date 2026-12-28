//
//  SpadesGameView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

struct SpadesGameView: View {
    @EnvironmentObject var game: SpadesManager
    @Environment(\.accessibilityShowButtonShapes) private var showButtonShapes
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @ScaledMetric(relativeTo: .largeTitle) private var scaledButtonSize: CGFloat = 36
    // The table is one fixed page with no scrolling, so its text stops growing at the first accessibility size
    // (the card size switch is what makes the cards themselves readable). These follow the text that far, which keeps
    // the layout's sums honest.
    private static let tableTextLimit = DynamicTypeSize.accessibility1
    private var buttonSize: CGFloat { min(scaledButtonSize, 46) }
    private var iconSize: CGFloat { showButtonShapes ? buttonSize * 0.7 : buttonSize }
    /// Tall enough for the row's prompt on two lines, whether or not it needs them: the row must not jump between turns.
    private var utilityRowHeight: CGFloat { max(44, iconSize + (showButtonShapes ? 20 : 4), 2 * min(scaledPromptLine, 30) + 8) }
    /// What an icon alone falls short of a 44 pt target on each side: the button answers that far out, drawn as it was.
    private var tapMargin: CGFloat { showButtonShapes ? 0 : max(0, (44 - iconSize) / 2) }
    @ScaledMetric(relativeTo: .subheadline) private var scaledPromptLine: CGFloat = 18
    @ScaledMetric(relativeTo: .caption) private var scaledLaneHeight: CGFloat = 20
    @ScaledMetric(relativeTo: .caption2) private var scaledSeatLabelHeight: CGFloat = 13

    @State private var viewSize: CGSize = .zero

    // The step driver (SPEC §5.3)
    @State private var stepTask: Task<Void, Never>? = nil
    @State private var driverToken: Int = 0

    // Card flights (SPEC §5.3): anchors are measured in `CribbageSpace`, the overlay layer draws in the same space
    @State private var anchors: [SpadesFrameSlot: CribbageCardAnchor] = [:]
    @State private var flyingCards: [SpadesFlyingCard] = []
    @State private var transientID: Int = 0
    @State private var hiddenPlayerCardIDs: Set<Int> = []
    @State private var hiddenSeatCards: [Int: Int] = [:]
    @State private var hiddenTrickSeats: Set<Int> = []
    @State private var winningSeat: Int? = nil

    // The hand-results panel (SPEC §5.4)
    @State private var shownResults: SpadesHandResultsContent? = nil
    @State private var resultsAdvanceRequested: Bool = false
    @State private var resultsTime: Double = 0 //how long it has been up with nothing over it
    @State private var resultsGeneration: Int = 0 //the queue's generation when it went up
    @State private var resultsNeedScrolling: Bool = false //then its time is the reader's own: it waits for a tap
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.tableShape) private var shape

    // Interaction
    @State private var showRules: Bool = false
    @State private var winCardIsUp: Bool = false //the table steps back while it is
    @State private var handShadowRadius: CGFloat = 5
    @State private var showsRejection: Bool = false //a card that can't be played was tapped
    @State private var rejectionToken: Int = 0
    @State private var trickMidY: CGFloat = 0 //where the waiting pill sits

    // MARK: - Main Body
    var body: some View {
        GeometryReader { proxy in
            let cards = cardSizes(for: proxy.size.height)
            let width = shape.cardsWidth

            ZStack {
                TableStack(shape: shape) {
                    SpadesOpponentsView(width: width, scale: cards.seats, hiddenFromEnd: hiddenSeatCards, onAnchor: recordAnchor)
                        .allowsHitTesting(false)
                        .padding(.top, 8)
                        .zIndex(2)
                    Spacer(minLength: 4)
                    scoreBoard
                        .padding(.horizontal, 12)
                        .tablePart(.panel)
                    Spacer(minLength: 6)
                        .isOpenFelt()
                    SpadesTrickView(cardHeight: cards.table, hiddenSeats: hiddenTrickSeats, winningSeat: winningSeat, onAnchor: recordAnchor)
                        .frame(maxWidth: .infinity)
                        .reportsCribbageAnchor(height: 0) { trickMidY = $0.center.y }
                        .overlay(alignment: .bottomLeading) { //beside the bottom card's place, clear of the cards at the sides
                            bottomSeatTag
                                .frame(maxWidth: max(60, width / 2 - cards.table * 0.35 - 20), alignment: .leading)
                                .alignmentGuide(.bottom) { min($0.height, 30) } //on two lines it grows down into the free felt, not up under the card at the side
                                .padding(.leading, 16)
                        }
                        .overlay { bidPanel(scale: cards.table / 84, width: width) }
                        .overlay(alignment: .top) { finalScores.padding(.top, -8) } //clear of the score board: larger text makes it longer downward, over the bare felt
                        .animation(.spring(response: 0.45, dampingFraction: 0.8).speed(motionSpeed), value: game.phase)
                        .animation(.spring(response: 0.45, dampingFraction: 0.8).speed(motionSpeed), value: showsBidPanel)
                        .zIndex(1)
                    Spacer(minLength: 4)
                    if shape.isSideways { //the panel is too narrow for the prompt between the buttons
                        turnPrompt
                            .padding(.bottom, 14)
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
            .onAppear { viewSize = proxy.size }
            .onChange(of: proxy.size) { _, newSize in viewSize = newSize }
        }
        .stepsBack(behindWinCard: winCardIsUp)
        .background(FeltBackgroundView())
        .overlay { statusOverlay.dynamicTypeSize(...Self.tableTextLimit) }
        .tracksWinCard($winCardIsUp)
        .rulesSheet(isPresented: $showRules, for: .spades)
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

    /// Everything fits the expanded extension on the smallest phones: the cards (the three fans, the trick, the hand)
    /// shrink below their design size, never grow, by whatever the parts that don't scale leave them. Those parts
    /// (the score board, the seat labels, the button row) grow with the text size, up to the table's limit.
    private func cardSizes(for height: CGFloat) -> CardSizes {
        let lane = min(scaledLaneHeight, SpadesScoreBoardView.laneHeightLimit)
        let seatLabel = min(scaledSeatLabelHeight, 24)
        let scoreBoard = 2 * lane + 5 + 14
        let seatLabels = (dynamicTypeSize >= .xxLarge ? 3 : 2) * seatLabel + 37 // the name (a second line at larger text; at the default size that comes out of the air below) and the bid badge under each fan, with their spacing and padding
        let hand = SpadesPlayerHandView.lift + 24
        let fixed = seatLabels + scoreBoard + utilityRowHeight + hand + 14 + 12 // the spacers' minimums, and a little air
        if let sizes = shape.cardSizes(seats: (seatLabels + 8, 150 * 0.34 + 10), table: (20, 1.7), panel: scoreBoard + utilityRowHeight + 12, hand: (hand, 1)) { return sizes }
        let cards: CGFloat = 150 * 0.34 + 10 + 84 * 1.7 + 130 // the fans and the side seats' drop, the trick, the hand
        let scale = min(1, max(0.75, (height - fixed) / cards))
        return CardSizes(seats: scale, table: 84 * scale, hand: 130 * scale)
    }

    // MARK: - View Sections
    private var scoreBoard: some View {
        let table = game.displayTable
        return SpadesScoreBoardView(lanes: (0..<2).map { relativeTeam in
            let team = (game.myTeam + relativeTeam) % 2
            let tricks = game.tricksLine(forTeam: team)
            return SpadesScoreBoardView.Lane(
                id: relativeTeam,
                label: game.laneLabel(forRelativeTeam: relativeTeam),
                score: table.scores[team],
                bags: table.bags[team],
                tricksLine: tricks?.shown,
                tricksSpoken: tricks?.spoken,
                hasWon: game.displayIsGameOver && table.winningTeam == team)
        }, result: game.resultText, onAnchor: recordAnchor)
    }

    /// The bottom seat's own line, as the other three have under their fans: who sits there, whether it dealt,
    /// and its bid and tricks. It is the player's own seat, or seat 0 for someone watching (the third to join,
    /// "Player 3": a watcher's seats are numbered in the order they were taken).
    private var bottomSeatTag: some View {
        let seat = game.viewerSeat
        let relativeTeam = game.relativeTeam(ofSeat: seat)
        let name = HStack(spacing: 4) {
            Image(systemName: CribbageSeatStyle.glyph(forRelativeTeam: relativeTeam))
                .foregroundStyle(CribbageSeatStyle.color(forRelativeTeam: relativeTeam))
            Text(verbatim: game.seatName(seat))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if seat == game.displayTable.dealer {
                Image(systemName: "d.circle.fill") //this seat dealt the hand
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        let badge = game.seatBadge(forSeat: seat).map {
            SpadesSeatBadgeView(badge: $0)
                .transition(.scale(scale: 0.4).combined(with: .opacity))
        }
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous) //a capsule on one line

        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 4) { name; badge }.fixedSize() //taken only where all of it fits
            VStack(alignment: .leading, spacing: 2) { name; badge } //larger text or a longer name: the bid and tricks get a line of their own before anything is cut
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.white.opacity(0.9))
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(shape.fill(Color.black.opacity(0.22)))
        .overlay(
            shape.stroke(Color.white.opacity(game.isAwaited(seat) ? 0.55 : 0), lineWidth: 1.5) //whose turn it is
        )
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge) //it has the corner beside the trick and no more
        .opacity(showsBidPanel || shownResults != nil || game.displayIsGameOver ? 0 : 1) //a panel over it doesn't always hide all of it; VoiceOver still finds it there
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: game.seatName(seat)))
        .accessibilityValue(Text(verbatim: game.seatSpokenState(seat)))
    }

    /// Bidding gets the empty trick's space, where all fourteen bids fit at once and the hand stays in view.
    @ViewBuilder
    private func bidPanel(scale: CGFloat, width: CGFloat) -> some View {
        if showsBidPanel {
            SpadesBidSheetView(chipHeight: 44 * scale)
                .frame(width: min(width - 32, 380))
                .transition(.scale(scale: 0.9).combined(with: .opacity))
        }
    }

    /// The last hand's results go first when they are still owed: their panel lies over the same place, and at larger
    /// text sizes over the confirm button.
    private var showsBidPanel: Bool {
        game.phase == .biddingPhase && !game.hasTableNotice && shownResults == nil && game.owedHandResult == nil
    }

    private var showsSkip: Bool {
        game.phase == .animationPhase && game.pendingSteps.count > 2 //a card or two is quicker watched than skipped
    }

    /// With button shapes on, the words beside the rules and card size icons are the first to go where the row is tight.
    private var showsButtonWords: Bool { !showsSkip && dynamicTypeSize <= .large }

    private var utilityButtonSection: some View {
        ZStack {
            if showButtonShapes {
                ViewThatFits(in: .horizontal) {
                    if showsButtonWords { utilityRow(showsWords: true) }
                    utilityRow(showsWords: false)
                    if showsSkip { utilityRow(showsWords: false, showsPrompt: false) } //a long word on Skip leaves no room for a sentence: that is back as soon as the moves have been shown
                }
            } else {
                utilityRow(showsWords: false)
            }
        }
        .frame(height: utilityRowHeight)
        .animation(.spring(response: 0.5, dampingFraction: 0.7).speed(motionSpeed), value: game.phase)
        .animation(.easeInOut(duration: 0.2).speed(motionSpeed), value: showsRejection)
    }

    /// The buttons go before the prompt (`layoutPriority`): on equal terms a third of the row each would cut a long word
    /// with room to spare beside it. What the prompt can do with is a line of it wrapped in two.
    private func utilityRow(showsWords: Bool, showsPrompt: Bool = true) -> some View {
        HStack(spacing: showButtonShapes ? buttonSize / 3 : buttonSize / 2) {
            rulesButton(showsLabel: showsWords)
                .fixedSize(horizontal: showsWords, vertical: false) //a row with words is only used where they fit
                .layoutPriority(1)
            ZStack { if showsPrompt && !shape.isSideways { turnPrompt } }
                .frame(idealWidth: showsPrompt ? 116 : 0, maxWidth: .infinity)
            if showsSkip {
                skipButton
                    .layoutPriority(1)
                    .transition(.opacity)
            }
            CardSizeButton(iconSize: iconSize, showsLabel: showsWords) //at the row's far end, away from the rules button
                .fixedSize(horizontal: showsWords, vertical: false)
                .layoutPriority(1)
        }
    }

    /// The row's middle says whose turn it is (the player's own stands out), and why a tapped card stayed in the hand.
    /// Someone in the chat without a seat is asked for nothing here, which leaves the room for their badge.
    @ViewBuilder
    private var turnPrompt: some View {
        if game.isWatching {
            if !game.hasTableNotice, !game.displayIsGameOver {
                ViewThatFits(in: .horizontal) {
                    WatchingBadge()
                    WatchingBadge().dynamicTypeSize(...DynamicTypeSize.large) //beside Skip at the largest sizes
                }
                .transition(.opacity)
            }
        } else if let text = promptText {
            SpadesWholeLine(text: text, style: .subheadline, smallerStyle: .footnote) //which opponent it is comes last in most languages
                .foregroundStyle(isOwnTurnPrompt ? Color.winYellow : Color.white.opacity(0.9))
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.black.opacity(0.28)))
                .transition(.opacity)
                .id(text)
        }
    }

    private var promptText: String? {
        guard !game.hasTableNotice else { return nil }
        if showsRejection {
            return String(localized: "Can't play this card", comment: "Spades VoiceOver value for a card in hand that isn't allowed on the current trick")
        }
        switch game.phase {
        case .biddingPhase, .playPhase:
            return SpadesManager.yourTurnText
        case .idlePhase, .animationPhase:
            // Read from the table on screen, so it stays up while that seat's card is in flight rather than blinking with every card.
            return game.waitingStatus
        case .gameEndPhase:
            return nil
        }
    }

    private var isOwnTurnPrompt: Bool {
        !showsRejection && (game.phase == .biddingPhase || game.phase == .playPhase)
    }

    /// A card the rules don't allow on this trick was tapped: say so for a moment, on top of the error haptic.
    private func cardTapped(_ card: Card) {
        if game.phase == .playPhase && !game.playableCardIDs.contains(card.id) {
            rejectionToken += 1
            let token = rejectionToken
            showsRejection = true
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: UInt64(1_800_000_000.0 / motionSpeed))
                if token == rejectionToken { showsRejection = false }
            }
        } else {
            showsRejection = false
        }
        game.play(card)
    }

    @ViewBuilder
    private func playersHand(scale: CGFloat, width: CGFloat) -> some View {
        let cardHeight = 130 * scale
        Group {
            if game.mySeat != nil {
                SpadesPlayerHandView(
                    cards: game.displayedPlayerHand,
                    cardHeight: cardHeight,
                    availableWidth: width - 32,
                    dimmedCardIDs: dimmedCardIDs,
                    hiddenCardIDs: hiddenPlayerCardIDs,
                    onAnchor: { cardID, anchor in anchors[.playerCard(cardID)] = anchor },
                    onTap: cardTapped
                )
            } else { //a watcher sits "in" seat 0, whose cards stay face down
                let seat = game.viewerSeat
                let cards = game.displayTable.hands.indices.contains(seat) ? game.displayTable.hands[seat] : []
                SpadesFaceDownFan(
                    cards: cards,
                    backName: game.cardBack(forSeat: seat),
                    sizeScale: 0.6 * scale,
                    availableWidth: width - 32,
                    seat: seat, //its cards leave for the trick from here, as the other three seats' do
                    hiddenFromEnd: hiddenSeatCards[seat] ?? 0,
                    onAnchor: recordAnchor
                )
                // One element, like the other three fans: left alone, each card back is read out by its image's name.
                // The seat's tag beside the trick says what it bid and took.
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: SpadesManager.cardsLabel(game.seatName(seat), cards.count)))
            }
        }
        .frame(height: cardHeight + SpadesPlayerHandView.lift + 12)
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

    @ViewBuilder
    private func resultsPanelLayer(scale: CGFloat) -> some View {
        if let content = shownResults {
            VStack {
                Spacer()
                SpadesHandResultsOverlay(content: content, waitsForNext: voiceOverEnabled || resultsNeedScrolling, onNeedsScrolling: { resultsNeedScrolling = true }, isModal: !game.hasTableNotice, onAdvance: { resultsAdvanceRequested = true })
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
    private var finalScores: some View {
        if game.phase == .gameEndPhase, game.isWatching, !game.hasTableNotice {
            SpadesFinalScoresView(headline: game.resultText, lines: game.finalScoreLines)
                .fixedSize(horizontal: false, vertical: true)
                .allowsHitTesting(false)
                .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
        }
    }

    @ViewBuilder
    private var statusOverlay: some View {
        if game.hasTableNotice {
            EmptyView() // the shared notice is up instead: an update is needed, the message can't be read, or a move wasn't sent
        } else if game.isWatching {
            // In the chat but not at the table: nobody is waiting on a watcher, so no waiting pill and no win or loss
            // (their badge is in the button row, and the finished game's result on the table: `finalScores`).
            EmptyView()
        } else if game.waitingForPlayers {
            // Only the lobby gets the pill. Once everyone is in, whose turn it is is said in the button row and by
            // the lit seat (three other seats, one of them a partner, are not "opponents" to wait for), and nothing
            // dims or covers the hand the player is planning with.
            WaitingOverlayView(
                joinedCount: game.joinedSeatCount,
                totalCount: game.seats.count,
                is1v1: game.is1v1,
                verticalOffset: waitingPillOffset
            )
            .allowsHitTesting(false)
            .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
        } else if game.phase == .gameEndPhase {
            WinScreenView(playerHasWon: game.displayPlayerHasWon, winMessage: game.resultText ?? "", detail: finalScore, showsResultLine: false) //a partnership won, not "your opponent"
                .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
        }
    }

    /// The lobby's pill sits over the trick, which is empty until the game starts. Over the hand it hid the corner of
    /// nearly every one of thirteen overlapped cards, and on the button row its longer translations covered the buttons.
    private var waitingPillOffset: CGFloat {
        guard viewSize.height > 0, trickMidY > 0 else { return 20 }
        return trickMidY - viewSize.height / 2 - 18 //and clear of the seat's tag below
    }

    /// The final score line, winner first.
    private var finalScore: String {
        let scores = game.displayTable.scores
        let winner = game.displayTable.winningTeam ?? game.myTeam
        return String(localized: "\(scores[winner]) to \(scores[1 - winner])", comment: "Spades win screen score line: the winning team's score, then the losing team's")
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

                if showButtonShapes && dynamicTypeSize <= .large {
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
            .padding(tapMargin)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(-tapMargin)
        .accessibilityLabel(Text("Skip", comment: "Spades Voice Control label for skipping the animations"))
        .accessibilityHint(Text("Skips to the end of the animations.", comment: "Spades VoiceOver hint for the skip button"))
    }

    private func skipAnimations() {
        stepTask?.cancel()
        stepTask = nil
        if let content = shownResults { game.handResultWasShown(content.hand) } //skipped with its panel up: that was its time
        game.skipPendingSteps() //bumps the reset generation, which restarts the driver; a hand scored among the skipped steps is owed its panel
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
            // A results panel whose time isn't up stays where it is, and the new driver goes on with it: the queue was
            // replaced by a newer message, not by the player.
            if shownResults?.hand != game.owedHandResult { shownResults = nil }
        }
    }

    @MainActor
    private func runSteps() async {
        // A driver that was replaced before it ever ran must leave everything to its replacement: a step commits
        // before its first wait.
        guard !Task.isCancelled else { return }
        // A scored hand whose panel never had its time (the extension closed on it, it sat under "Your move wasn't
        // sent.", or Skip jumped over it), and whose step is not coming by again: its panel first.
        if let owed = game.owedHandResult {
            do { try await presentResults(game.handResultsContent(for: owed), afterTheFact: true) } catch { return }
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
    }

    /// Commit the moment the change becomes visible, then dwell. A finished trick dwells first, so all four cards are seen. Every wait is scaled by motionSpeed.
    @MainActor
    private func animate(_ pending: SpadesManager.PendingStep) async throws {
        switch pending.step.event {
        case .bid:
            commit(pending) //the seat's bid badge pops in
            try await pause(0.5)
        case .played(let seat, let card):
            try await flyToTrick(card, from: seat, pending: pending)
        case .trickWon(let seat, let cards):
            try await sweepTrick(cards, wonBy: seat, pending: pending)
        case .handScored(let results):
            let content = game.handResultsContent(for: SpadesScoredHand(results: results, after: pending.step.after))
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

    /// Shows the scored hand until it's tapped or its dwell ends; under VoiceOver, or where it has to be scrolled, it waits for "Next". A new deal takes the panel down itself.
    /// While a notice ("Your move wasn't sent.") is over the table nobody is reading the panel under it, so its time doesn't run.
    /// A panel put up after the fact (`owedHandResult`) gets a longer dwell, and gives way after the usual one once something new has happened at the table.
    /// Only a panel that had its time is reported as shown: one this is cancelled under (the extension closed) stays owed.
    private func presentResults(_ content: SpadesHandResultsContent, afterTheFact: Bool = false) async throws {
        resultsAdvanceRequested = false
        if shownResults != content { //otherwise it is up already, and a newer message only replaced the queue behind it
            resultsTime = 0
            resultsNeedScrolling = false
            resultsGeneration = game.stepsGeneration
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8).speed(motionSpeed)) {
                shownResults = content
            }
        }
        func hasHadItsTime() -> Bool {
            if resultsAdvanceRequested { return true }
            if voiceOverEnabled || resultsNeedScrolling { return false }
            let isLatecomer = afterTheFact && game.stepsGeneration == resultsGeneration //steps can be waiting behind it: only new ones hurry it
            return resultsTime >= (isLatecomer ? 4.0 : 2.6) / motionSpeed
        }
        while game.hasTableNotice || !hasHadItsTime() {
            try await Task.sleep(nanoseconds: 50_000_000)
            if !game.hasTableNotice { resultsTime += 0.05 }
        }
        resultsAdvanceRequested = false
        game.handResultWasShown(content.hand)

        if case .newDeal? = game.pendingSteps.first?.step.event { return }
        withAnimation(.easeInOut(duration: 0.25).speed(motionSpeed)) { shownResults = nil }
    }

    private func commit(_ pending: SpadesManager.PendingStep, alongside changes: () -> Void = {}) {
        withAnimation(.spring(response: 0.45, dampingFraction: 0.82).speed(motionSpeed)) {
            game.commitStep(id: pending.id)
            changes()
        }
    }

    private func recordAnchor(_ slot: SpadesFrameSlot, _ anchor: CribbageCardAnchor) {
        anchors[slot] = anchor
    }

    private func newFlyingCard(_ card: Card, backName: String?, from anchor: CribbageCardAnchor, faceUp: Bool) -> SpadesFlyingCard {
        transientID += 1
        return SpadesFlyingCard(id: transientID, card: card, backName: backName, center: anchor.center, angle: anchor.angle, height: anchor.height, flip: faceUp ? 0 : 180)
    }

    private func updateFlyingCard(_ id: Int, _ change: (inout SpadesFlyingCard) -> Void) {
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
    private func flyToTrick(_ card: Card, from seat: Int, pending: SpadesManager.PendingStep) async throws {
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

    /// The winning card glows, then all four cards shrink into the winning team's scoreboard marker and the trick clears.
    private func sweepTrick(_ cards: [Card?], wonBy seat: Int, pending: SpadesManager.PendingStep) async throws {
        withAnimation(.easeInOut(duration: 0.2).speed(motionSpeed)) { winningSeat = seat }
        try await pause(0.3)

        guard let pile = anchors[.teamLane(relativeTeam: game.relativeTeam(ofSeat: seat))] else {
            commit(pending) { winningSeat = nil }
            return
        }
        let flights = cards.enumerated().compactMap { cardSeat, card -> SpadesFlyingCard? in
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
