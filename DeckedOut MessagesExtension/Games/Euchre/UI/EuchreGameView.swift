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
    @ScaledMetric(relativeTo: .caption) private var scaledLaneHeight: CGFloat = 20
    @ScaledMetric(relativeTo: .caption2) private var scaledSeatLineHeight: CGFloat = 13
    @ScaledMetric(relativeTo: .headline) private var scaledPillLineHeight: CGFloat = 21
    @ScaledMetric(relativeTo: .subheadline) private var scaledBadgeLineHeight: CGFloat = 18
    @ScaledMetric(relativeTo: .subheadline) private var scaledToggleHeight = EuchreBidPromptView.toggleHeight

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
    @State private var resultsWaitForNext: Bool = false //the panel stays up until dismissed (VoiceOver, or the viewer bids next)
    @State private var resultsTime: Double = 0 //how long it has been up with nothing over it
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
                    EuchreOpponentsView(width: width, scale: cards.seats, hiddenFromEnd: hiddenSeatCards, passingSeat: passingSeat, wrapsNames: wrapsSeatNames, onAnchor: recordAnchor)
                        .allowsHitTesting(false)
                        .padding(.top, 8)
                        .zIndex(2)
                    Spacer(minLength: 4)
                    scoreBoard
                        .padding(.horizontal, 12)
                        .tablePart(.panel)
                    Spacer(minLength: 6)
                        .isOpenFelt()
                    trickArea(cardHeight: cards.table, width: width)
                        .zIndex(1)
                    Spacer(minLength: 4)
                    if shape.isSideways { //the panel is too narrow for it between the buttons
                        momentsBar
                            .frame(height: utilityRowHeight)
                            .padding(.horizontal, 12)
                            .padding(.bottom, 14)
                            .tablePart(.panel)
                    }
                    utilityButtonSection
                        .padding(.horizontal, showButtonShapes ? 8 : 24)
                        .tablePart(.panel)
                    playersHand(scale: cards.hand / 130, width: width)
                        .padding(.bottom, Self.handBottomPadding)
                        .tablePart(.hand)
                }
                .frame(width: shape.isSideways ? nil : width)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                flyingCardLayer
                resultsPanelLayer(scale: cards.seats)
            }
            .dynamicTypeSize(...Self.tableTextLimit)
            .coordinateSpace(.named(CribbageSpace.name))
            .onAppear { viewSize = proxy.size }
            .onChange(of: proxy.size) { _, newSize in viewSize = newSize }
        }
        .stepsBack(behindWinCard: winCardIsUp)
        .background(FeltBackgroundView())
        .overlay { statusOverlay }
        .tracksWinCard($winCardIsUp)
        .rulesSheet(isPresented: $showRules, for: .euchre)
        .task { //triggers the first time the view is presented
            if !game.hasPerformedInitialLoad && !game.pendingSteps.isEmpty {
                do { try await Task.sleep(nanoseconds: 500_000_000) } catch { return } // 0.5s
            }
            if stepTask == nil { launchStepDriver() }
        }
        .task(id: game.refusedPlayCount) { //the hint for a refused card stays up for a moment; another refusal starts the wait over
            guard game.showsFollowSuitHint else { return }
            do { try await Task.sleep(nanoseconds: 2_500_000_000) } catch { return }
            game.clearFollowSuitHint()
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
            resultsTime = 0 //a panel closed on has its whole time again on the next open
        }
    }

    /// Everything fits the expanded extension on the smallest phones: the cards (the three fans, the trick, the hand)
    /// shrink below their design size, never grow, by whatever the parts that don't scale leave them. Those parts
    /// (the score board, the seat captions, the button row) grow with the text size, each up to its own limit.
    private func cardSizes(for height: CGFloat) -> CardSizes {
        let lane = min(scaledLaneHeight, EuchreScoreBoardView.laneHeightLimit)
        let scoreBoard = 2 * lane + 5 + 14
        let seatCaptions = (wrapsSeatNames ? 3 : 2) * seatLineHeight + 38 // the name and the badge slot under each fan, with their spacing and padding
        let fixed = seatCaptions + scoreBoard + utilityRowHeight + handRoom.fixed + Self.handBottomPadding + 14 + 12 // the spacers' minimums, and a little air
        if let sizes = shape.cardSizes(seats: (seatCaptions + 8, 150 * 0.34 + 10), table: (20, 1.7), panel: scoreBoard + utilityRowHeight + 12, hand: (handRoom.fixed + Self.handBottomPadding, handRoom.cards / 130)) { return sizes }
        let cards: CGFloat = 150 * 0.34 + 10 + 84 * 1.7 + handRoom.cards // the fans and the side seats' drop, the trick, the hand
        let scale = min(1, max(0.6, (height - fixed) / cards))
        return CardSizes(seats: scale, table: 84 * scale, hand: 130 * scale)
    }

    /// Only the opponents' names run to several words, and only to a player: a watcher reads "Player 2".
    private var wrapsSeatNames: Bool {
        let plate = shape.cardsWidth / 3 - 2 * EuchreOpponentsView.plateMargin
        return EuchreSeatCaption.wraps([game.leftOpponentSeat, game.rightOpponentSeat].map(game.seatName), width: plate, lineHeight: seatLineHeight)
    }

    private static let handBottomPadding: CGFloat = 12
    private var seatLineHeight: CGFloat { min(scaledSeatLineHeight, EuchreSeatCaption.lineHeightLimit) }
    private var watchingBadgeHeight: CGFloat { min(scaledBadgeLineHeight, 30) + 14 }

    /// How tall the hand's place at the bottom is: what stays, and what goes with the scale of the cards. Someone
    /// watching has the "Watching" badge there and seat 0's small fan under it (`watchedSeat`).
    private var handRoom: (fixed: CGFloat, cards: CGFloat) {
        guard game.isWatching else { return (EuchrePlayerHandView.lift + EuchrePlayerHandView.selectionRise + 12, 130) }
        return (watchingBadgeHeight + 6 + 2 * seatLineHeight + 26, 150 * Self.watchedFanScale)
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
        }, target: table.targetScore, onAnchor: recordAnchor)
    }

    /// The trick with the kitty and up-card over its centre. What stays true for the hand sits beside it in the
    /// corners its cards never reach (left of the partner's card and above the side cards): trump and who named it
    /// on the left, the card the dealer took on the right. A bid's prompt, and then the dealer's prompt to discard,
    /// lie along the near edge, where the viewer's own card will go once the play starts.
    private func trickArea(cardHeight: CGFloat, width: CGFloat) -> some View {
        let cardWidth = cardHeight * 0.7
        let trickWidth = cardWidth * 3 + 16
        let corner = (width - trickWidth) / 2 + cardWidth + 4 - 10 //from the 10-point margin to just short of the partner's card
        // Large text on a small phone: the "Go alone" toggle is taller than the felt under the kitty, which moves up
        // out of its way, into the partner's empty place. (The kitty is 0.9 of a card tall, the trick 1.7.)
        let feltByKitty = cardHeight * 0.4
        let kittyRise = min(feltByKitty, max(0, min(scaledToggleHeight, EuchreBidPromptView.toggleHeightLimit) + 2 - feltByKitty))
        return EuchreTrickView(cardHeight: cardHeight, hiddenSeats: hiddenTrickSeats, winningSeat: winningSeat, onAnchor: recordAnchor)
            .overlay { EuchreUpCardView(cardHeight: cardHeight, hidesUpCard: hidesUpCard, onAnchor: recordAnchor).offset(y: -kittyRise) }
            .overlay { thrownInBanner }
            .frame(maxWidth: .infinity)
            .overlay(alignment: .topLeading) {
                EuchreTrumpBadge()
                    .dynamicTypeSize(...EuchreSeatCaption.textLimit) //the same facts in the same type as on the maker's plate
                    .frame(maxWidth: max(corner, 44), alignment: .leading)
                    .padding(.leading, 10)
                    .allowsHitTesting(false)
            }
            .overlay(alignment: .topTrailing) {
                EuchrePickedUpChip()
                    .dynamicTypeSize(...EuchreSeatCaption.textLimit)
                    .padding(.trailing, 10)
                    .allowsHitTesting(false)
            }
            .overlay(alignment: .bottom) {
                if game.phase == .biddingPhase {
                    EuchreBidPromptView(promptWidth: max(width / 2 - 24 - cardWidth / 2, 80))
                        .dynamicTypeSize(...DynamicTypeSize.xxLarge) //it shares the table with the kitty: past this size the large content viewer takes over
                        .padding(.horizontal, showButtonShapes ? 8 : 24)
                        .transition(.opacity)
                } else if game.phase == .discardPhase {
                    EuchreDiscardPromptView()
                        .dynamicTypeSize(...DynamicTypeSize.xxLarge) //one line under the kitty, as the bid's prompt is capped
                        .padding(.horizontal, showButtonShapes ? 8 : 24)
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.25).speed(motionSpeed), value: game.phase)
    }

    /// The rules button, the card size button, and between them whatever the moment calls for: the bid bar, the
    /// discard button, or a line saying who the table is waiting for. With Button Shapes on, the two buttons stay
    /// icons in their shapes (as Golf's do): with "Rules" and the card size written out, that line had half the
    /// room and was cut off in most languages.
    private var utilityButtonSection: some View {
        HStack(spacing: showButtonShapes ? buttonSize / 3 : buttonSize / 2) {
            rulesButton
            if shape.isSideways {
                Spacer(minLength: 0)
            } else {
                momentsBar
            }
            if game.phase == .animationPhase {
                skipButton
                    .layoutPriority(1) //offered all the room the row has left: its word is never what is cut
                    .transition(.opacity)
            }
            if game.phase != .biddingPhase || shape.isSideways { //round 2's four buttons need its place, and nobody resizes cards mid-bid
                CardSizeButton(iconSize: iconSize, showsLabel: false) //at the row's far end, away from the sort and rules buttons
            }
        }
        .frame(height: utilityRowHeight)
        .animation(.spring(response: 0.5, dampingFraction: 0.7).speed(motionSpeed), value: game.phase)
    }

    /// What the moment calls for: the bid bar, the discard button, or whom the table is waiting for.
    @ViewBuilder
    private var momentsBar: some View {
        switch game.phase {
        case .biddingPhase:
            EuchreBidBarView()
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge) //a bar of fixed height: its labels stop growing here, and the large content viewer shows them at any size
                .transition(.scale.combined(with: .opacity))
        case .discardPhase:
            EuchreDiscardBarView()
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge) //the same bar, the same limit
                .transition(.scale.combined(with: .opacity))
        default:
            if let note = game.statusNote {
                statusNote(note)
            } else {
                Spacer(minLength: 0)
            }
        }
    }

    /// Whose move the table is waiting on (or that it is the viewer's), where the bid and discard bars go on the
    /// viewer's own turns. It says by name what the waiting pill over the hand could only say in general.
    private func statusNote(_ note: String) -> some View {
        Text(verbatim: note)
            .font(.subheadline)
            .fontWeight(.semibold)
            .foregroundStyle(.white.opacity(game.phase == .playPhase ? 0.9 : 0.7))
            .lineLimit(3) //a long note shrinks less in three lines than in two: how small it gets is up to the row's height
            .minimumScaleFactor(0.6)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge) //two lines of this size are all the row holds; the large content viewer shows the line at any size
            .accessibilityShowsLargeContentViewer()
            .transition(.opacity)
            .animation(.easeInOut(duration: 0.2).speed(motionSpeed), value: note)
    }

    @ViewBuilder
    private func playersHand(scale: CGFloat, width: CGFloat) -> some View {
        let cardHeight = 130 * scale
        Group {
            if game.mySeat != nil {
                EuchrePlayerHandView(
                    cards: game.displayedPlayerHand,
                    dealKey: game.dealKey,
                    cardHeight: cardHeight,
                    availableWidth: width - 32,
                    dimmedCardIDs: dimmedCardIDs,
                    selectedCardIDs: game.pendingDiscard.map { [$0.id] } ?? [],
                    hiddenCardIDs: hiddenPlayerCardIDs,
                    trumpCardIDs: trumpCardIDs,
                    isSittingOut: game.viewerIsSittingOut,
                    onAnchor: { cardID, anchor in anchors[.playerCard(cardID)] = anchor },
                    onTap: { game.phase == .discardPhase ? game.selectDiscard($0) : game.play($0) }
                )
            } else { //a watcher sits "in" seat 0, whose cards stay face down
                VStack(spacing: 6) {
                    if game.isWatching {
                        WatchingBadge() //in the room a watcher leaves: they have no hand, and it covers nobody's cards here
                            .opacity(game.hasTableNotice ? 0 : 1)
                            .accessibilityHidden(game.hasTableNotice)
                    }
                    watchedSeat(scale: scale, width: width)
                }
            }
        }
        .frame(height: handRoom.fixed + handRoom.cards * scale)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .topLeading) { dealerChip }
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

    private static let watchedFanScale: CGFloat = 0.6

    /// Seat 0 as someone with no seat sees it, in the place a player's own hand has: a face-down fan under the same
    /// caption the three plates across the top carry (its name, its dealer mark, its "Pass" and its trump), ringed
    /// when the table is waiting on it. Its cards fly from here like any other seat's.
    private func watchedSeat(scale: CGFloat, width: CGFloat) -> some View {
        let seat = game.viewerSeat
        let cards = game.displayTable.hands.indices.contains(seat) ? game.displayTable.hands[seat] : []
        let fanScale = Self.watchedFanScale * scale
        let isToAct = game.isToAct(seat)
        return VStack(spacing: 4) {
            EuchreSeatCaption(seat: seat, passingSeat: passingSeat)
            EuchreFaceDownFan(
                cards: cards,
                dealKey: game.dealKey,
                backName: game.cardBack(forSeat: seat),
                sizeScale: fanScale,
                availableWidth: width - 32,
                revealed: game.displayIsGameOver,
                seat: seat,
                hiddenFromEnd: hiddenSeatCards[seat] ?? 0,
                onAnchor: recordAnchor
            )
            .frame(height: 150 * fanScale + 10)
            .opacity(game.displayTable.sitOut == seat ? 0.3 : 1) //sits this hand out, as on the plates
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.white.opacity(isToAct ? 0.85 : 0), lineWidth: 2) //whose turn it is
        )
        .animation(.easeInOut(duration: 0.25).speed(motionSpeed), value: isToAct)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: EuchreManager.cardsLabel(game.seatName(seat), cards.count)))
        .accessibilityValue(Text(verbatim: game.plateValue(forSeat: seat)))
    }

    private var dimmedCardIDs: Set<Int> {
        guard game.phase == .playPhase else { return [] }
        return Set(game.displayedPlayerHand.map(\.id)).subtracting(game.playableCardIDs)
    }

    private var trumpCardIDs: Set<Int> {
        let table = game.displayTable
        guard let trump = table.trump else { return [] }
        return Set(game.displayedPlayerHand.filter { table.effectiveSuit(of: $0) == trump }.map(\.id))
    }

    /// The other seats' plates carry a dealer mark; the viewer has no plate, so theirs sits over the corner of their hand.
    /// Who dealt decides whose hand an ordered-up card goes to. Once the hand is scored it no longer matters, and the
    /// results panel would cover all of it but an edge.
    @ViewBuilder
    private var dealerChip: some View {
        if game.isDealer, game.lobbyIsFull, !game.displayIsGameOver, shownResults == nil {
            HStack(spacing: 3) {
                Image(systemName: "d.circle.fill")
                Text(verbatim: EuchreManager.dealerText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.white.opacity(0.85))
            .padding(.leading, 12)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: EuchreManager.labeled(EuchreManager.dealerText, game.seatName(game.viewerSeat))))
            .allowsHitTesting(false)
            .transition(.opacity)
        }
    }

    /// "Everyone passed", over the middle of the table while a thrown-in hand is redealt.
    @ViewBuilder
    private var thrownInBanner: some View {
        if showsThrownInBanner {
            Text(verbatim: game.thrownInText)
                .font(.headline)
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Capsule().fill(Color(white: 0.15).opacity(0.85)))
                .transition(.scale(scale: 0.8).combined(with: .opacity))
                .accessibilityAddTraits(.isStaticText)
                .allowsHitTesting(false)
        }
    }

    /// Not under a notice ("Your move wasn't sent."): nobody could read it or put it away there, and it comes back,
    /// with its whole time to run, when the notice goes (`presentResults`).
    private func resultsPanelLayer(scale: CGFloat) -> some View {
        ZStack {
            if let content = shownResults, !game.hasTableNotice {
                VStack {
                    Spacer()
                    EuchreHandResultsOverlay(content: content, waitsForNext: resultsWaitForNext, onAdvance: { resultsAdvanceRequested = true })
                        .padding(.horizontal, 16)
                        .padding(.bottom, 30 * scale)
                }
                .clearOfCrease(in: .bottom, besidePanel: true)
                .id(content.id)
                .transition(.scale(scale: 0.9).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.25).speed(motionSpeed), value: game.hasTableNotice)
        .zIndex(3)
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

    // MARK: - Overlays
    private var statusOverlay: some View {
        Group {
            if game.hasTableNotice {
                EmptyView() // the shared notice is up instead: an update is needed, the message can't be read, or a move wasn't sent
            } else if game.isWatching {
                // In the chat but not at the table: nobody is waiting on a watcher, so no waiting pill and no win or loss.
                if game.displayIsGameOver { watcherResult }
            } else if game.waitingForPlayers {
                // Only the lobby keeps the pill. Once the game is on, the utility row names who the table is waiting for,
                // and the player's own cards stay undimmed so the wait can go on reading them.
                WaitingOverlayView(
                    joinedCount: game.joinedSeatCount,
                    totalCount: game.seats.count,
                    is1v1: game.is1v1,
                    verticalOffset: waitingPillOffset
                )
                .dynamicTypeSize(...DynamicTypeSize.xxLarge) //the gap it stands in is no taller than this on a small phone, as for the bid's prompt
                .allowsHitTesting(false)
                .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
            } else if game.phase == .gameEndPhase {
                // Two partnerships: the result is a team's, and the loss is to two opponents.
                WinScreenView(playerHasWon: game.displayPlayerHasWon, winMessage: game.winnerText(forTeam: game.displayTable.winningTeam ?? game.myTeam), detail: finalScore, showsResultLine: false)
                    .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
            }
        }
        .dynamicTypeSize(...Self.tableTextLimit) //drawn over the table, outside the stack that caps the rest of its text
    }

    /// Where the lobby's pill goes, from the middle of the table: on the bare felt between the kitty and the button
    /// row. On a phone too short for that it moves down over the row, which has nothing to say yet, and stays clear
    /// of the player's cards: they are what there is to look at while the seats fill.
    private var waitingPillOffset: CGFloat {
        let scale = cardSizes(for: viewSize.height).hand / 130
        let row = viewSize.height - Self.handBottomPadding - handRoom.fixed - handRoom.cards * scale - utilityRowHeight
        let kitty = anchors[.kittySlot].map { $0.center.y + $0.height / 2 } ?? viewSize.height / 2
        let halfPill = min(scaledPillLineHeight, 26) + 23 //two lines of its headline, the gap between them and the padding round them
        return max((kitty + row) / 2, kitty + 4 + halfPill) - viewSize.height / 2
    }

    /// The final score line, winner first.
    private var finalScore: String {
        let scores = game.displayTable.scores
        let winner = game.displayTable.winningTeam ?? game.myTeam
        return String(localized: "\(scores[winner]) to \(scores[1 - winner])", comment: "Euchre win screen score line: the winning team's score, then the losing team's")
    }

    /// Someone watching has no win or loss of their own, but should not have to work the winner out from the score board.
    private var watcherResult: some View {
        let winner = game.displayTable.winningTeam ?? 0
        return VStack(spacing: 4) {
            Text(verbatim: game.winnerText(forTeam: winner))
                .font(.headline)
            Text(verbatim: finalScore)
                .font(.subheadline.weight(.semibold))
                .opacity(0.85)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(Capsule().fill(Color(white: 0.15).opacity(0.85)))
        .clearOfCrease(in: .top, besidePanel: true)
        .accessibilityElement(children: .combine)
        .allowsHitTesting(false)
        .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
    }

    // MARK: - Utility Buttons
    /// The room around an icon of the utility row that answers its tap: the icon is drawn smaller than a 44-point target.
    private var iconTapRoom: EdgeInsets {
        let room = EuchreTapRoom.beside(iconSize + (showButtonShapes ? 20 : 0))
        return EdgeInsets(top: room, leading: room, bottom: room, trailing: room)
    }

    private var rulesButton: some View {
        EuchreButton(room: iconTapRoom, action: {
            let impact = UIImpactFeedbackGenerator(style: .light)
            impact.impactOccurred()
            showRules = true
        }) {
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
        }
        .accessibilityLabel(Text("Rules", comment: "Voice Control label for opening the rules"))
        .accessibilityInputLabels([
            Text("Rules", comment: "Voice Control input label"),
            Text("the rules", comment: "Voice Control input label"),
            Text("Game rules", comment: "Voice Control input label"),
            Text("Show rules", comment: "Voice Control input label"),
            Text("Show game rules", comment: "Voice Control input label")
        ])
        .accessibilityShowsLargeContentViewer {
            Label {
                Text("Rules")
            } icon: {
                Image(systemName: "text.book.closed")
            }
        }
    }

    private var skipButton: some View {
        EuchreButton(room: iconTapRoom, action: {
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
        .accessibilityLabel(Text("Skip", comment: "Euchre Voice Control label for skipping the animations"))
        .accessibilityHint(Text("Skips to the end of the animations.", comment: "Euchre VoiceOver hint for the skip button"))
    }

    private func skipAnimations() {
        guard !game.pendingSteps.isEmpty else { return } //nothing left to skip: the button is on its way out
        stepTask?.cancel()
        stepTask = nil
        if let shownResults { game.handResultWasShown(shownResults.result) } //skipped on with its panel up: it has been seen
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
            // A results panel whose time isn't up stays where it is and the new driver goes on with it: what replaced
            // the queue was a message, not the player.
            if shownResults?.result != game.owedHandResult { shownResults = nil }
        }
    }

    @MainActor
    private func runSteps() async {
        // Skip bumps both generations at once, and the driver started for the one is cancelled for the other before
        // it has run a line: it must not say whose turn it is ahead of the driver that replaced it.
        guard !Task.isCancelled else { return }
        var showedSomething = false
        while true {
            // A scored hand's panel comes before anything newer. Its step has just landed, or it did so before the
            // player closed on the panel, or Skip jumped past it: only `owedHandResult` knows, and only it is asked.
            if let owed = game.owedHandResult {
                do { try await presentResults(of: owed) } catch { return } //cancelled: it is still owed, and the next driver shows it
                continue
            }
            guard let pending = game.pendingSteps.first else { break }
            do {
                try await animate(pending)
            } catch {
                return //cancelled mid-step: exit without committing
            }
            if game.pendingSteps.first?.id == pending.id { return } //the step was never committed (its queue was replaced); a restart takes over
            showedSomething = true
        }
        guard !Task.isCancelled else { return } //a restart is taking over: the end of the queue is its to announce
        game.hasPerformedInitialLoad = true
        game.revealGameEndIfNeeded()
        // A step that lands on the player's turn, or ends the game, says so to VoiceOver as it lands. Nothing landed
        // here: the table opened with nothing left to show, or Skip jumped past it all. It still has to be said.
        if !showedSomething { game.announceStanding() }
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
            // The banner is all there is to see of this step, so it lands once the banner has been up: a player who
            // closes on it is told again.
            withAnimation(.spring(response: 0.45, dampingFraction: 0.82).speed(motionSpeed)) { showsThrownInBanner = true }
            try await pause(0.8)
            commit(pending) { showsThrownInBanner = false }
        case .played(let seat, let card):
            try await flyToTrick(card, from: seat, pending: pending)
        case .trickWon(let seat, let cards):
            try await sweepTrick(cards, wonBy: seat, pending: pending)
        case .handScored:
            commit(pending) //the scoreboard tallies the points while the panel, owed from here on, explains them (`runSteps`)
        case .newDeal:
            commit(pending) { shownResults = nil } //the fresh hands deal in through each card's staggered entrance
            try await pause(0.7)
        case .gameWon:
            game.commitStep(id: pending.id)
            try await pause(0.2)
        }
    }

    /// Shows a scored hand until it's tapped or its dwell ends. It waits for "Next" under VoiceOver, and when the
    /// only thing left is the deal the viewer bids first on: nothing else is coming, so the panel is theirs to put away.
    /// A new deal takes the panel down itself.
    ///
    /// Its time runs only while it can be read, not under a notice and not behind the rules, and starts over when it
    /// is uncovered. Only a panel that had its time is reported as shown: one this is cancelled under (the extension
    /// closed) stays owed, and goes up again the next time the game is opened.
    private func presentResults(of result: EuchreHandResult) async throws {
        let content = game.handResultsContent(for: result)
        resultsAdvanceRequested = false
        if shownResults != content { resultsTime = 0 } //otherwise it is up already, and a newer message only replaced the queue behind it
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8).speed(motionSpeed)) {
            resultsWaitForNext = voiceOverEnabled || viewerBidsNext
            shownResults = content
        }
        while game.owedHandResult == result { //a card played or a bid made has moved on from it
            if game.hasTableNotice || showRules {
                resultsTime = 0
                resultsAdvanceRequested = false
            } else if resultsAdvanceRequested || (!resultsWaitForNext && resultsTime >= 4.0 / motionSpeed) {
                break
            }
            try await Task.sleep(nanoseconds: 50_000_000)
            resultsTime += 0.05
        }
        resultsAdvanceRequested = false
        game.handResultWasShown(result)

        if case .newDeal? = game.pendingSteps.first?.step.event { return }
        withAnimation(.easeInOut(duration: 0.25).speed(motionSpeed)) { shownResults = nil }
    }

    /// The scored hand's new deal is all that is still queued, and it leaves the first bid with the viewer.
    private var viewerBidsNext: Bool {
        guard let seat = game.mySeat, game.pendingSteps.count == 1, let next = game.pendingSteps.first?.step,
              case .newDeal = next.event else { return false }
        return next.after.actor == seat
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

    /// Where the picked-up card lands: the place the fan is about to open for it. In the viewer's hand that is
    /// where it sorts, between the cards that will be its neighbours; in another seat's fan, the new slot past the
    /// end. The card is in the hand from the moment its flight is gone, so the flight has to end where it will be.
    private func pickupTarget(for card: Card, seat: Int) -> CribbageCardAnchor? {
        if seat == game.mySeat {
            let hand = game.displayedPlayerHand
            return fanSlot(at: Double(game.placeInDisplayedHand(of: card)) - 0.5, count: hand.count) { anchors[.playerCard(hand[$0].id)] }
        }
        let count = game.displayTable.hands.indices.contains(seat) ? game.displayTable.hands[seat].count : 0
        return fanSlot(at: Double(count) - 0.5, count: count) { anchors[.opponentSlot(seat: seat, index: $0)] }
    }

    /// A place along a fan that no card holds yet. `position` counts in the fan's slots as they lie now: 2.5 is
    /// midway between the third and fourth card, -0.5 half a step before the first. A fan with one card more keeps
    /// its centre and its step, so that is where the newcomer's slot will be; it follows from two neighbours.
    /// (A fan squeezed to its width closes up instead and the place is a part of a step out; none is at SPEC §5's widths.)
    private func fanSlot(at position: Double, count: Int, anchor: (Int) -> CribbageCardAnchor?) -> CribbageCardAnchor? {
        guard count >= 2 else { return count == 1 ? anchor(0) : nil }
        let lower = min(max(Int(position.rounded(.down)), 0), count - 2)
        guard let a = anchor(lower), let b = anchor(lower + 1) else { return anchor(min(max(Int(position.rounded()), 0), count - 1)) }
        let t = position - Double(lower)
        return CribbageCardAnchor(
            center: CGPoint(x: a.center.x + (b.center.x - a.center.x) * t, y: a.center.y + (b.center.y - a.center.y) * t),
            angle: .degrees(a.angle.degrees + (b.angle.degrees - a.angle.degrees) * t),
            height: a.height)
    }

    /// The up-card leaves the middle for the dealer's fan (turning face down on its way to an opponent), then the sixth card lands as the committed step.
    /// It is not dealt in a second time there: the fans know a card that joins a deal already made (`dealKey`).
    private func flyPickup(_ card: Card, to seat: Int, pending: EuchreManager.PendingStep) async throws {
        try await pause(0.016) //a frame, so anchors reflect the current layout
        guard let from = anchors[.upCard], let target = pickupTarget(for: card, seat: seat) else {
            commit(pending)
            try await pause(0.6)
            return
        }
        let isMine = seat == game.mySeat
        var flight = newFlyingCard(card, backName: isMine ? nil : game.cardBack(forSeat: seat), from: from, faceUp: true)
        flight.isDown = true //it lay face up in the viewer's deck, and keeps that face until it turns over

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
        try await pause(0.8) //long enough to read the last card played, which nobody has seen before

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
