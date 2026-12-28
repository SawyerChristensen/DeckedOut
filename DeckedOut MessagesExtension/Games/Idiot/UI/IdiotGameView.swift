//
//  IdiotGameView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

struct IdiotGameView: View {
    @EnvironmentObject var game: IdiotManager
    @Environment(\.tableShape) private var shape
    @Environment(\.accessibilityShowButtonShapes) private var showButtonShapes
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
    /// What an icon alone falls short of a 44 pt target on each side: the button answers that far out, drawn as it was.
    private var tapMargin: CGFloat { showButtonShapes ? 0 : max(0, (44 - iconSize) / 2) }
    @ScaledMetric(relativeTo: .caption2) private var scaledSeatLabelHeight: CGFloat = 13
    private var seatLabelHeight: CGFloat { min(scaledSeatLabelHeight, 24) }

    // The step driver (SPEC §5.3)
    @State private var stepTask: Task<Void, Never>? = nil
    @State private var driverToken: Int = 0

    // Card flights (SPEC §5.3): anchors are measured in `IdiotSpace`, the overlay layer draws in the same space.
    @State private var anchors: [IdiotFrameSlot: IdiotCardAnchor] = [:]
    @State private var flyingCards: [IdiotFlyingCard] = []
    @State private var transientID: Int = 0
    @State private var hiddenPlayerCardIDs: Set<Int> = []       // viewer's hand cards in flight
    @State private var hiddenPlayerFaceUpIDs: Set<Int> = []     // viewer's face-up cards in flight
    @State private var hiddenSeatCards: [Int: Int] = [:]        // opponent seat → hand-fan cards in flight, from the end
    @State private var hiddenSeatFaceUpIDs: [Int: Set<Int>] = [:] // opponent seat → face-up card ids in flight
    @State private var hiddenPlayerBlindIndices: Set<Int> = []  // viewer's face-down slots whose card is in flight
    @State private var hiddenSeatBlindIndices: [Int: Set<Int>] = [:] // opponent seat → face-down slots whose card is in flight
    @State private var pileEffect = IdiotPileEffect()             // `.reset` pulse, `.burned` glow and poof
    @State private var arrivingBacks: [Int: String] = [:]         // the deck each card on the pile flew in from, to turn into the viewer's

    // Interaction
    @State private var showRules: Bool = false
    @State private var winCardIsUp: Bool = false //the table steps back while it is
    @State private var shownResultGeneration: Int? = nil // the load whose result has come up, whether or not it was closed since
    @State private var handShadowRadius: CGFloat = 5

    // MARK: - Main Body
    var body: some View {
        GeometryReader { proxy in
            let width = shape.cardsWidth
            let sizes = sizes(height: proxy.size.height, width: width)

            ZStack {
                TableStack(shape: shape, seatsAround: sizes.seatColumn != nil) {
                    IdiotOpponentsView(width: shape.seatsWidth, scale: sizes.cards.seats, columnWidth: sizes.seatColumn, hiddenFromEnd: hiddenSeatCards, hiddenFaceUpIDs: hiddenSeatFaceUpIDs, hiddenFaceDownIndices: hiddenSeatBlindIndices, onAnchor: recordAnchor)
                        .allowsHitTesting(false)
                        .padding(.top, 8)
                        .zIndex(2)
                        .tablePart(.seats)
                    if shape.isSideways { //the felt under the pile is the waiting pill's
                        Color.clear.frame(height: 12)
                            .tablePart(pilePart)
                    } else {
                        Spacer(minLength: 4)
                            .tablePart(pilePart)
                    }
                    IdiotTableView(cardHeight: sizes.cards.table, pageWidth: shape.isSideways ? TableShape.panelWidth : width - 2 * (sizes.seatColumn ?? 0), pileEffect: pileEffect, arrivingBacks: arrivingBacks, onAnchor: recordAnchor)
                        .reportsIdiotAnchor(height: 0) { recordAnchor(.centre, $0) }
                        .zIndex(1)
                        .tablePart(pilePart)
                    Spacer(minLength: 4)
                        .reportsIdiotAnchor(height: 0) { recordAnchor(.openFelt, $0) }
                    if shape.splitsTable {
                        Spacer(minLength: 0)
                            .tablePart(.panel)
                    }
                    if shape.isSideways { //the panel is too narrow for it between the icons
                        IdiotModeBarView(rowHeight: utilityRowHeight)
                            .padding(.horizontal, 8)
                            .frame(height: utilityRowHeight)
                            .padding(.bottom, 8)
                            .isOpenFelt() //it says nothing while the waiting pill is up
                    }
                    utilityButtonSection
                        .padding(.horizontal, showButtonShapes ? 8 : 24)
                        .frame(maxWidth: width)
                        .isOpenFelt()
                    playerZone(stackCardHeight: sizes.stack, scale: sizes.cards.hand / IdiotTableLayout.handCard, width: width)
                        .padding(.bottom, 12)
                        .tablePart(.hand)
                }
                .frame(width: shape.splitsTable ? nil : width)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                flyingCardLayer
            }
            .dynamicTypeSize(...Self.tableTextLimit)
            .coordinateSpace(.named(IdiotSpace.name))
        }
        .stepsBack(behindWinCard: winCardIsUp && !game.hasTableNotice)
        .background(FeltBackgroundView())
        .overlay { statusOverlay }
        .tracksWinCard($winCardIsUp)
        .rulesSheet(isPresented: $showRules, for: .idiot, idiotVariant: game.variant)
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

    /// Everything fits the expanded extension on the smallest phones: the cards shrink below their design size,
    /// never grow, by whatever the parts that don't scale leave them (`IdiotTableLayout` adds the page up). Those
    /// parts (the seat names, the pile's label, the button row) grow with the text size, up to the table's limit.
    /// A 5-seat game needs a second row of opponents, so its cards are the smallest.
    private func sizes(height: CGFloat, width: CGFloat) -> Sizes {
        let opponents = game.opponentSeats.count
        func seats(_ scale: CGFloat, width: CGFloat = shape.seatsWidth, rows: CGFloat = 1) -> CGFloat {
            IdiotTableLayout.seatsHeight(scale: scale, width: width, opponents: opponents, rows: rows, labelHeight: seatLabelHeight)
        }
        let pileLabel = 12 + seatLabelHeight

        if let crease = shape.crease {
            let own = IdiotTableLayout.largestOwnCard(fitting: crease.lowerHeight - utilityRowHeight, isSeated: game.mySeat != nil, labelHeight: seatLabelHeight)
            func sizes(seats: CGFloat, table: CGFloat, seatColumn: CGFloat? = nil) -> Sizes {
                let hand = min(own, max(IdiotTableLayout.handCard, table))
                return Sizes(cards: CardSizes(seats: seats, table: table, hand: hand), stack: hand, seatColumn: seatColumn)
            }
            if opponents == 4 { // two on each side of the pile, where their cards can be larger than in one row
                let column = (width - IdiotTableView.width(cardHeight: own) - 24) / 2
                return sizes(seats: IdiotTableLayout.scale(fitting: crease.upperHeight) { seats($0, width: 2 * column, rows: 2) }, table: own, seatColumn: column)
            }
            let scale = IdiotTableLayout.scale(fitting: crease.upperHeight) { seats($0) + pileLabel + 140 * $0 }
            return sizes(seats: scale, table: min(own, 140 * scale))
        }
        if shape.isSideways {
            let scale = IdiotTableLayout.scale(fitting: height) { seats($0) + IdiotTableLayout.ownHeight(scale: $0, isSeated: game.mySeat != nil, labelHeight: seatLabelHeight) }
            let panel = height - seats(scale) - 12 - pileLabel - 2 * utilityRowHeight - 8
            return Sizes(scale: scale, table: min(IdiotTableLayout.handCard * scale, max(IdiotTableLayout.tableCard * scale, panel)))
        }
        return Sizes(scale: IdiotTableLayout.scale(fitting: height, width: width, opponents: opponents, isSeated: game.mySeat != nil,
                                                   labelHeight: seatLabelHeight, utilityRowHeight: utilityRowHeight))
    }

    private struct Sizes {
        var cards: CardSizes
        var stack: CGFloat           // the viewer's own 3+3
        var seatColumn: CGFloat? = nil // how wide the columns of seats beside the pile are, where they stand in two

        init(cards: CardSizes, stack: CGFloat, seatColumn: CGFloat?) {
            (self.cards, self.stack, self.seatColumn) = (cards, stack, seatColumn)
        }

        init(scale: CGFloat, table: CGFloat? = nil) {
            cards = CardSizes(seats: scale, table: table ?? IdiotTableLayout.tableCard * scale, hand: IdiotTableLayout.handCard * scale)
            stack = IdiotTableLayout.viewerStackCard * scale
        }
    }

    /// On its side, a table has the viewer's cards under the other seats, and no room between them: the pile goes beside them.
    private var pilePart: TablePart { shape.isSideways ? .panel : .table }

    // MARK: - View Sections
    private var utilityButtonSection: some View {
        HStack(spacing: showButtonShapes ? buttonSize / 3 : buttonSize / 2) {
            rulesButton
            Group {
                if shape.isSideways { Color.clear } else { IdiotModeBarView(rowHeight: utilityRowHeight) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .transition(.opacity)
            if game.phase == .animationPhase {
                skipButton
                    .transition(.opacity)
            }
            CardSizeButton(iconSize: iconSize, showsLabel: false) //at the row's far end, away from the rules button; an icon alone, as that is
        }
        .frame(height: utilityRowHeight)
        .animation(.spring(response: 0.5, dampingFraction: 0.7).speed(motionSpeed), value: game.phase)
    }

    @ViewBuilder
    private func playerZone(stackCardHeight: CGFloat, scale: CGFloat, width: CGFloat) -> some View {
        let handCardHeight = IdiotTableLayout.handCard * scale
        VStack(spacing: 6) {
            if let seat = game.mySeat {
                IdiotStacksView(
                    isViewer: true,
                    seat: seat,
                    faceDown: game.displayTable.faceDown[seat],
                    faceUp: game.displayedPlayerFaceUp, //as rearranged so far, during the viewer's swap turn
                    faceUpSlots: game.displayTable.faceUpSlots?[seat],
                    backName: game.cardBack(forSeat: seat),
                    cardHeight: stackCardHeight,
                    activeZone: game.phase == .swapPhase ? .faceUp : game.viewerZone, //swapping takes a tap on a face-up card while the hand is still the zone in play
                    revealFaceDown: game.displayIsGameOver,
                    selectedFaceUpIDs: selectedFaceUpCardIDs,
                    dimmedFaceUpIDs: dimmedFaceUpCardIDs,
                    hiddenFaceUpIDs: hiddenPlayerFaceUpIDs,
                    hiddenFaceDownIndices: hiddenPlayerBlindIndices,
                    onAnchor: recordAnchor,
                    onTapFaceUp: { game.tap($0, zone: .faceUp) },
                    onTapFaceDown: { game.playBlind(index: $0) }
                )
                IdiotPlayerHandView(
                    cards: game.displayedPlayerHand,
                    cardHeight: handCardHeight,
                    availableWidth: width - 32,
                    dimmedCardIDs: dimmedCardIDs,
                    hiddenCardIDs: hiddenPlayerCardIDs,
                    selectedCardIDs: selectedHandCardIDs,
                    onAnchor: { cardID, anchor in anchors[.playerCard(cardID)] = anchor },
                    onTap: { game.tap($0, zone: .hand) }
                )
                .overlay(alignment: game.displayIsGameOver && game.displayedPlayerHand.isEmpty ? .bottom : .center) {
                    // The viewer has no plate, so their place goes where their hand was, or on the hand the Idiot still
                    // holds. Once the game is over it stands as low as it can: a long list of placings makes the win card
                    // tall enough to cover half of it otherwise.
                    if let place = game.placeLabel(forSeat: seat) {
                        IdiotPlaceBadge(place: place, size: game.displayedPlayerHand.isEmpty ? .headline : .caption2)
                            .accessibilityLabel(Text(verbatim: place))
                    }
                }
            } else {
                watchedSeatZone(stackCardHeight: stackCardHeight, scale: scale, width: width)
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

    /// Someone watching without a seat looks on from behind seat 0, which is a seat like the others to them: named,
    /// marked when the table waits on it, placed when it goes out, and with its hand and blind cards face down.
    private func watchedSeatZone(stackCardHeight: CGFloat, scale: CGFloat, width: CGFloat) -> some View {
        let seat = game.viewerSeat
        let table = game.displayTable
        let isToAct = table.actor == seat && game.lobbyIsFull && game.sessionID != nil //no session: a message that couldn't be read, with the placeholder deal behind it
        return VStack(spacing: 6) {
            IdiotStacksView(
                isViewer: false,
                seat: seat,
                faceDown: table.faceDown[seat],
                faceUp: table.faceUp[seat],
                faceUpSlots: table.faceUpSlots?[seat],
                backName: game.cardBack(forSeat: seat),
                cardHeight: stackCardHeight,
                activeZone: table.zoneInPlay(forSeat: seat),
                revealFaceDown: game.displayIsGameOver,
                hiddenFaceUpIDs: hiddenSeatFaceUpIDs[seat] ?? [],
                hiddenFaceDownIndices: hiddenSeatBlindIndices[seat] ?? [],
                onAnchor: recordAnchor
            )
            IdiotSeatNameRow(name: game.seatName(seat), relativeSeat: 0, isToAct: isToAct)
            IdiotFaceDownFan(
                cardCount: table.hands[seat].count,
                backName: game.cardBack(forSeat: seat),
                sizeScale: IdiotTableLayout.watchedFanCard / 150 * scale,
                availableWidth: width - 32,
                seat: seat,
                hiddenFromEnd: hiddenSeatCards[seat] ?? 0,
                showsCount: game.placeLabel(forSeat: seat) == nil,
                onAnchor: recordAnchor
            )
            .frame(height: IdiotTableLayout.watchedFanCard * scale + IdiotTableLayout.fanHeadroom)
            .overlay {
                if let place = game.placeLabel(forSeat: seat) {
                    IdiotPlaceBadge(place: place)
                        .frame(width: width - 32) //an empty fan is one card wide
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .idiotTurnRing(isOn: isToAct)
        .animation(.easeInOut(duration: 0.25), value: isToAct)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: IdiotManager.cardsLabel(game.seatName(seat), table.hands[seat].count)))
        .accessibilityValue(Text(verbatim: game.tableCardsDescription(forSeat: seat)))
    }

    private var flyingCardLayer: some View {
        ZStack(alignment: .topLeading) {
            ForEach(flyingCards) { flying in
                flyingCardFace(flying)
                    .frame(width: flying.height * 0.7, height: flying.height)
                    .shadow(color: .black.opacity(0.3), radius: 8)
                    .overlay {
                        CardOutline()
                            .fill(Color.lossRed.opacity(0.55 * flying.redFlash))
                            .frame(width: flying.height * 0.7, height: flying.height)
                    }
                    .rotationEffect(flying.angle)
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

    /// A card in the air shows the back of the deck it belongs to, and the face this device draws every card on the
    /// table with. One on its way to the pile from another seat keeps that seat's face until it's there.
    private func flyingCardFace(_ flying: IdiotFlyingCard) -> some View {
        ArrivingCardView(frontImage: flying.card.imageName, ownerBack: flying.backName, isDown: flying.isDown, cardHeight: flying.height, rotation: flying.flip)
    }

    private var dimmedCardIDs: Set<Int> {
        guard game.phase == .playPhase, game.viewerZone == .hand else { return [] }
        return Set(game.displayedPlayerHand.map(\.id)).subtracting(game.legalCardIDs)
    }

    /// The cards standing out of the hand. A play that was just made still counts until its cards take off, so they
    /// leave from where they were raised to instead of dropping back first; the face-up row does the same.
    private var selectedHandCardIDs: Set<Int> {
        if game.phase == .animationPhase { return Set(game.cardsTakingOff.map(\.id)) }
        if game.phase == .swapPhase, let pick = game.swapPick, pick.zone == .hand { return [pick.card.id] }
        if game.phase == .playPhase, game.viewerZone == .hand { return Set(game.selectedCards.map(\.id)) }
        return []
    }

    private var dimmedFaceUpCardIDs: Set<Int> {
        guard game.phase == .playPhase, game.viewerZone == .faceUp else { return [] }
        return Set(game.displayedPlayerFaceUp.map(\.id)).subtracting(game.legalCardIDs)
    }

    private var selectedFaceUpCardIDs: Set<Int> {
        if game.phase == .animationPhase { return Set(game.cardsTakingOff.map(\.id)) }
        if game.phase == .swapPhase, let pick = game.swapPick, pick.zone == .faceUp { return [pick.card.id] }
        guard game.phase == .playPhase, game.viewerZone == .faceUp else { return [] }
        return Set(game.selectedCards.map(\.id))
    }

    // MARK: - Overlays
    /// Over the table and inside its text limit: what stands here is placed between the table's own things. Someone
    /// watching gets neither: nobody waits on them and they win and lose nothing, so their badge is in the button row.
    private var statusOverlay: some View {
        ZStack {
            if showsWaitingPill {
                // On the stock and the empty pile while seats are open; on the felt under the pile once cards are played.
                GeometryReader { proxy in
                    let spot = anchors[game.waitingForPlayers ? .centre : .openFelt]
                    WaitingOverlayView(
                        joinedCount: game.waitingForPlayers ? game.joinedSeatCount : nil,
                        totalCount: game.waitingForPlayers ? game.seats.count : nil,
                        is1v1: game.is1v1,
                        verticalOffset: spot.map { $0.center.y - proxy.size.height / 2 } ?? 0
                    )
                    .dynamicTypeSize(...(game.waitingForPlayers ? Self.tableTextLimit : .xxLarge)) // once cards are played the pill is one line in every language, or it would cover what the pile asks for
                }
                .allowsHitTesting(false)
                .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
            }
            // A notice that comes up over the result ("Your move wasn't sent") hides it and leaves it in place: taken
            // away and put back, a result the player had closed would open again.
            if isResultDue || shownResultGeneration == game.stepsResetGeneration {
                WinScreenView(playerHasWon: game.displayPlayerHasWon, winMessage: winMessage, detail: winDetail,
                              lines: game.placingLines, showsResultLine: game.displayPlayerHasWon)
                    .id(game.stepsResetGeneration) // the same game opened again shows its result again
                    .opacity(game.hasTableNotice ? 0 : 1)
                    .allowsHitTesting(!game.hasTableNotice)
                    .accessibilityHidden(game.hasTableNotice)
                    .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
            }
        }
        .dynamicTypeSize(...Self.tableTextLimit)
        .onChange(of: isResultDue, initial: true) { _, isDue in
            if isDue { shownResultGeneration = game.stepsResetGeneration }
        }
    }

    private var isResultDue: Bool { game.phase == .gameEndPhase && !game.isWatching && !game.hasTableNotice }

    /// The lobby's count, and head to head the one opponent being waited on, as in the app's other games. Once a group
    /// has sat down the button row names the seat it waits for and its plate is ringed, so nothing dims the hand the
    /// player is planning with.
    private var showsWaitingPill: Bool {
        game.phase == .idlePhase && !game.hasTableNotice && !game.isWatching && (game.waitingForPlayers || game.is1v1)
    }

    /// The Idiot's own device gets the loss framing (SPEC §5.5); everyone else is told they made it out.
    private var winMessage: String {
        if game.displayOpponentHasWon { // the viewer is the Idiot
            return game.variant.lastPlaceMessage
        }
        return IdiotManager.madeItOutText
    }

    /// The viewer's finishing place, under the message; the Idiot's own place is always last, so the message says enough.
    private var winDetail: String? {
        game.displayOpponentHasWon ? nil : game.placeLabel(forSeat: game.viewerSeat)
    }

    // MARK: - Utility Buttons
    // Icons alone even with button shapes on: the row's width belongs to the turn's prompt and its button.
    private var rulesButton: some View {
        Button(action: {
            let impact = UIImpactFeedbackGenerator(style: .light)
            impact.impactOccurred()
            showRules = true
        }) {
            Image(systemName: "text.book.closed")
                .font(.system(size: iconSize))
                .frame(width: iconSize, height: iconSize, alignment: .center)
                .foregroundStyle(.white.opacity(showButtonShapes ? 1.0 : 0.5))
                .padding(showButtonShapes ? 10 : tapMargin)
                .background {
                    if showButtonShapes {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(.ultraThinMaterial)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(-tapMargin) //the tap target is larger than the icon; the row is laid out for the icon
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
            Image(systemName: "forward.fill")
                .font(.system(size: iconSize * 0.7))
                .frame(width: iconSize, height: iconSize, alignment: .center)
                .foregroundStyle(.white.opacity(showButtonShapes ? 1.0 : 0.5))
                .padding(showButtonShapes ? 10 : tapMargin)
                .background {
                    if showButtonShapes {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(.ultraThinMaterial)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(-tapMargin) //the tap target is larger than the icon; the row is laid out for the icon
        .accessibilityLabel(Text("Skip", comment: "Idiot Voice Control label for skipping the animations"))
        .accessibilityHint(Text("Skips to the end of the animations.", comment: "Idiot VoiceOver hint for the skip button"))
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
            hiddenPlayerFaceUpIDs = []
            hiddenSeatCards = [:]
            hiddenSeatFaceUpIDs = [:]
            hiddenPlayerBlindIndices = []
            hiddenSeatBlindIndices = [:]
            pileEffect = IdiotPileEffect()
            arrivingBacks = [:]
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

    /// Steps without a flight (`.finished`'s place badge pops in with the commit's spring) commit the moment the
    /// change becomes visible, then dwell per SPEC §5's table. Every wait is scaled by motionSpeed.
    @MainActor
    private func animate(_ pending: IdiotManager.PendingStep) async throws {
        switch pending.step.event {
        case .swapped:
            commit(pending)
            try await pause(0.4)
        case .ready:
            commit(pending)
            try await pause(0.2)
        case .playBegan:
            commit(pending)
            try await pause(0.3)
        case .played(let seat, let cards, let zone):
            try await flyToPile(cards, from: seat, zone: zone, pending: pending)
        case .blindFlipped(let seat, let index, let card, let legal):
            try await flipBlind(seat: seat, index: index, card: card, legal: legal, pending: pending)
        case .turnedUp(let seat, let index, let card):
            try await turnUp(seat: seat, index: index, card: card, pending: pending)
        case .drew(let seat, _):
            try await flyIntoHand(seat: seat, from: .stock, pending: pending, dwell: 0.4)
        case .reset:
            try await pulsePile(pending)
        case .burned:
            try await burnPile(pending)
        case .pickedUp(let seat, _):
            try await flyIntoHand(seat: seat, from: .pile, pending: pending, dwell: 0.7)
        case .finished:
            commit(pending)
            try await pause(0.6)
        case .gameOver:
            game.commitStep(id: pending.id)
            try await pause(0.2)
        }
    }

    private func commit(_ pending: IdiotManager.PendingStep, alongside changes: () -> Void = {}) {
        withAnimation(.spring(response: 0.45, dampingFraction: 0.82).speed(motionSpeed)) {
            game.commitStep(id: pending.id)
            changes()
        }
    }

    private func recordAnchor(_ slot: IdiotFrameSlot, _ anchor: IdiotCardAnchor) {
        anchors[slot] = anchor
    }

    private func newFlyingCard(_ card: Card, backName: String?, from anchor: IdiotCardAnchor, faceUp: Bool) -> IdiotFlyingCard {
        transientID += 1
        return IdiotFlyingCard(id: transientID, card: card, backName: backName, center: anchor.center, angle: anchor.angle, height: anchor.height, flip: faceUp ? 0 : 180)
    }

    private func updateFlyingCard(_ id: Int, _ change: (inout IdiotFlyingCard) -> Void) {
        guard let index = flyingCards.firstIndex(where: { $0.id == id }) else { return }
        change(&flyingCards[index])
    }

    /// Where a seat's card takes off: the viewer's own card, or a slot near the end of a face-down fan / among the
    /// face-up row (both zones stay in table order, so a slot found now is still valid a frame later).
    private func launchAnchor(for card: Card, seat: Int, zone: IdiotZone) -> IdiotCardAnchor? {
        if zone == .faceUp {
            guard game.displayTable.faceUp.indices.contains(seat) else { return nil }
            let index = game.displayTable.faceUp[seat].firstIndex(of: card) ?? 0
            return seat == game.mySeat ? anchors[.playerUp(card.id)] : anchors[.opponentUp(seat: seat, index: index)]
        }
        if seat == game.mySeat { return anchors[.playerCard(card.id)] }
        let count = game.displayTable.hands.indices.contains(seat) ? game.displayTable.hands[seat].count : 0
        return fanSlot(seat: seat, handCount: count, fromEnd: 0)
    }

    /// A face-down fan only draws its last `visualCap` cards, so slot indices count within those, from the fan's end.
    private func fanSlot(seat: Int, handCount: Int, fromEnd: Int) -> IdiotCardAnchor? {
        let visible = min(handCount, IdiotFaceDownFan.visualCap)
        return anchors[.opponentSlot(seat: seat, index: max(visible - 1 - fromEnd, 0))]
    }

    /// One or more same-rank cards leave the acting seat's hand or face-up row for the pile, fanned slightly, then land as the committed step.
    private func flyToPile(_ cards: [Card], from seat: Int, zone: IdiotZone, pending: IdiotManager.PendingStep) async throws {
        try await pause(0.016) //a frame, so anchors reflect the current layout
        guard let target = anchors[.pile] else {
            commit(pending)
            try await pause(0.5)
            return
        }
        let isMine = seat == game.mySeat
        let handCount = game.displayTable.hands.indices.contains(seat) ? game.displayTable.hands[seat].count : 0
        let flights = cards.enumerated().map { index, card -> IdiotFlyingCard in
            let launch: IdiotCardAnchor?
            if zone == .hand, !isMine {
                launch = fanSlot(seat: seat, handCount: handCount, fromEnd: cards.count - 1 - index)
            } else {
                launch = launchAnchor(for: card, seat: seat, zone: zone)
            }
            var flight = newFlyingCard(card, backName: isMine ? nil : game.cardBack(forSeat: seat), from: launch ?? target, faceUp: isMine || zone == .faceUp)
            flight.isDown = false
            return flight
        }

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { //hide the source in the same update that shows the flights
            flyingCards += flights
            hideSource(cards, seat: seat, zone: zone, isMine: isMine, handCount: handCount)
        }
        try await pause(0.02)
        // They land as the pile will show them: the last one in the pile's place, the others showing to its left.
        let runStep = IdiotTableView.runStep(cardHeight: target.height)
        withAnimation(.spring(response: 0.45, dampingFraction: 0.85).speed(motionSpeed)) {
            for (index, flight) in flights.enumerated() {
                updateFlyingCard(flight.id) {
                    $0.center = CGPoint(x: target.center.x + CGFloat(index - (flights.count - 1)) * runStep, y: target.center.y)
                    $0.angle = .zero
                    $0.height = target.height
                    $0.flip = 0
                }
            }
        }
        try await pause(0.48)
        let flightIDs = Set(flights.map(\.id))
        commit(pending) {
            flyingCards.removeAll { flightIDs.contains($0.id) }
            unhideSource(cards, seat: seat, zone: zone, isMine: isMine)
            for flight in flights { arrivingBacks[flight.card.id] = flight.backName }
        }
    }

    /// Cards travel from the stock (`.drew`, face down, turning face up for the viewer) or the pile (`.pickedUp`, turning
    /// face down for an opponent) into a seat's hand. The step commits first, with the flying cards hidden at their
    /// landing slots, so the hand has already made room by the time they arrive. Only the last few cards of a big
    /// pick-up fly; the rest simply join the hand. A face-down fan draws eight backs at most, so only the slots it
    /// gains are hidden for the landing: a flight to a slot that was already drawn lands on the back that is there.
    private func flyIntoHand(seat: Int, from source: IdiotFrameSlot, pending: IdiotManager.PendingStep, dwell: Double) async throws {
        try await pause(0.016) //a frame, so anchors reflect the current layout
        let isMine = seat == game.mySeat
        let hands = game.displayTable.hands
        let afterHand = pending.step.after.hands.indices.contains(seat) ? pending.step.after.hands[seat] : []
        let beforeIDs = Set((hands.indices.contains(seat) ? hands[seat] : []).map(\.id))
        let arriving = afterHand.filter { !beforeIDs.contains($0.id) }
        // The viewer's fly in the order their sorted hand overlaps, so each comes down on the card it lands beside.
        let last = arriving.suffix(source == .stock ? 3 : 6)
        let flown = isMine ? IdiotManager.sorted(Array(last)) : Array(last)
        let gainedSlots = min(afterHand.count, IdiotFaceDownFan.visualCap) - min(beforeIDs.count, IdiotFaceDownFan.visualCap)
        let landing = isMine ? flown : Array(flown.suffix(max(0, gainedSlots))) //the cards whose place in the hand is new on screen
        guard let origin = anchors[source], !flown.isEmpty else {
            commit(pending)
            try await pause(dwell)
            return
        }
        let fromPile = source == .pile
        let backName = isMine ? nil : game.cardBack(forSeat: seat)
        // A card drawn by someone else leaves the stock wearing the stock's back, and takes its owner's on the way.
        let flights = flown.map { newFlyingCard($0, backName: isMine || fromPile ? backName : CurrentTheme.shared.selectedName, from: origin, faceUp: fromPile) }

        commit(pending) {
            flyingCards += flights
            hideSource(landing, seat: seat, zone: .hand, isMine: isMine, handCount: afterHand.count)
        }
        try await pause(0.05) //the hand has re-laid out around the hidden slots
        for (index, flight) in flights.enumerated() {
            let target = isMine ? anchors[.playerCard(flight.card.id)] : fanSlot(seat: seat, handCount: afterHand.count, fromEnd: flights.count - 1 - index)
            withAnimation(.spring(response: 0.45, dampingFraction: 0.85).delay(Double(index) * 0.06).speed(motionSpeed)) {
                updateFlyingCard(flight.id) {
                    if let target {
                        $0.center = target.center
                        $0.angle = target.angle
                        $0.height = target.height
                    }
                    $0.backName = backName
                    $0.flip = isMine ? 0 : 180
                }
            }
        }
        try await pause(0.5 + 0.06 * Double(flights.count - 1))
        // The cards of the hand appear under the flights, and the flights fade: in the hand they lie under their
        // neighbours, so taken away at once they would seem to drop between them.
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            unhideSource(landing, seat: seat, zone: .hand, isMine: isMine)
        }
        let fade = 0.12
        withAnimation(.easeOut(duration: fade).speed(motionSpeed)) {
            for flight in flights { updateFlyingCard(flight.id) { $0.opacity = 0 } }
        }
        try await pause(fade)
        let flightIDs = Set(flights.map(\.id))
        withTransaction(transaction) { flyingCards.removeAll { flightIDs.contains($0.id) } }
        try await pause(max(0, dwell - 0.5 - fade))
    }

    /// A face-down slot's card turns over in place (a red flash if it can't be played), then crosses to the pile, where the
    /// step commits. An illegal card is already on the pile in `after`, so the `.pickedUp` step that follows sweeps it into
    /// the hand with the rest.
    private func flipBlind(seat: Int, index: Int, card: Card, legal: Bool, pending: IdiotManager.PendingStep) async throws {
        try await pause(0.016) //a frame, so anchors reflect the current layout
        let isMine = seat == game.mySeat
        guard let origin = anchors[isMine ? .playerBlind(index) : .opponentBlind(seat: seat, index: index)], let target = anchors[.pile] else {
            commit(pending)
            try await pause(0.7)
            return
        }
        var flight = newFlyingCard(card, backName: isMine ? nil : game.cardBack(forSeat: seat), from: origin, faceUp: false)
        flight.isDown = false
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { //hide the slot in the same update that shows the flight
            flyingCards.append(flight)
            if isMine { hiddenPlayerBlindIndices.insert(index) } else { hiddenSeatBlindIndices[seat, default: []].insert(index) }
            arrivingBacks[card.id] = nil //it lands already turned
        }
        try await pause(0.02)
        withAnimation(.easeInOut(duration: 0.25).speed(motionSpeed)) {
            updateFlyingCard(flight.id) { $0.flip = 0 }
        }
        try await pause(0.27)
        if !legal {
            withAnimation(.easeOut(duration: 0.2).speed(motionSpeed)) {
                updateFlyingCard(flight.id) { $0.redFlash = 1 }
            }
            HapticManager.instance.playErrorFeedback()
            try await pause(0.3)
        } else {
            try await pause(0.1)
        }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.85).speed(motionSpeed)) {
            updateFlyingCard(flight.id) {
                $0.center = target.center
                $0.angle = .zero
                $0.height = target.height
                $0.redFlash = 0
                $0.isDown = true
            }
        }
        try await pause(0.42)
        commit(pending) {
            flyingCards.removeAll { $0.id == flight.id }
            if isMine { hiddenPlayerBlindIndices.remove(index) } else { hiddenSeatBlindIndices[seat]?.remove(index) }
        }
    }

    /// Vändtia: the face-down card whose cover was just played turns over where it lies and stays there, face up.
    private func turnUp(seat: Int, index: Int, card: Card, pending: IdiotManager.PendingStep) async throws {
        try await pause(0.016) //a frame, so anchors reflect the current layout
        let isMine = seat == game.mySeat
        guard let origin = anchors[isMine ? .playerBlind(index) : .opponentBlind(seat: seat, index: index)] else {
            commit(pending)
            try await pause(0.5)
            return
        }
        let flight = newFlyingCard(card, backName: isMine ? nil : game.cardBack(forSeat: seat), from: origin, faceUp: false)
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { //hide the slot in the same update that shows the flight
            flyingCards.append(flight)
            if isMine { hiddenPlayerBlindIndices.insert(index) } else { hiddenSeatBlindIndices[seat, default: []].insert(index) }
        }
        try await pause(0.02)
        withAnimation(.easeInOut(duration: 0.3).speed(motionSpeed)) {
            updateFlyingCard(flight.id) { $0.flip = 0 }
        }
        try await pause(0.32)
        withTransaction(transaction) { //the committed card lies exactly where the flight is, so swap them without a fade
            game.commitStep(id: pending.id)
            flyingCards.removeAll { $0.id == flight.id }
            if isMine { hiddenPlayerBlindIndices.remove(index) } else { hiddenSeatBlindIndices[seat]?.remove(index) }
        }
        try await pause(0.2)
    }

    /// A 2 resets the pile: it commits (the requirement label goes back to "Any card"), then the top card pulses.
    private func pulsePile(_ pending: IdiotManager.PendingStep) async throws {
        commit(pending)
        withAnimation(.spring(response: 0.18, dampingFraction: 0.6).speed(motionSpeed)) {
            pileEffect.scale = 1.14
            pileEffect.glow = 0.5
        }
        try await pause(0.16)
        withAnimation(.spring(response: 0.25, dampingFraction: 0.8).speed(motionSpeed)) {
            pileEffect = IdiotPileEffect()
        }
        try await pause(0.24)
    }

    /// The pile lights up and dissolves (fade + scale, no flames) before the step empties it.
    private func burnPile(_ pending: IdiotManager.PendingStep) async throws {
        withAnimation(.easeOut(duration: 0.22).speed(motionSpeed)) {
            pileEffect.glow = 1
            pileEffect.scale = 1.08
        }
        try await pause(0.25)
        withAnimation(.easeIn(duration: 0.3).speed(motionSpeed)) {
            pileEffect.scale = 1.4
            pileEffect.opacity = 0
        }
        try await pause(0.32)
        commit(pending) {
            pileEffect = IdiotPileEffect() //the pile is empty now, so nothing shows the reset
        }
        try await pause(0.13)
    }

    private func hideSource(_ cards: [Card], seat: Int, zone: IdiotZone, isMine: Bool, handCount: Int) {
        if zone == .faceUp {
            if isMine { hiddenPlayerFaceUpIDs.formUnion(cards.map(\.id)) }
            else { hiddenSeatFaceUpIDs[seat, default: []].formUnion(cards.map(\.id)) }
        } else if isMine {
            hiddenPlayerCardIDs.formUnion(cards.map(\.id))
        } else {
            hiddenSeatCards[seat] = min(handCount, (hiddenSeatCards[seat] ?? 0) + cards.count)
        }
    }

    private func unhideSource(_ cards: [Card], seat: Int, zone: IdiotZone, isMine: Bool) {
        if zone == .faceUp {
            if isMine { hiddenPlayerFaceUpIDs.subtract(cards.map(\.id)) }
            else { hiddenSeatFaceUpIDs[seat]?.subtract(cards.map(\.id)) }
        } else if isMine {
            hiddenPlayerCardIDs.subtract(cards.map(\.id))
        } else {
            hiddenSeatCards[seat] = max(0, (hiddenSeatCards[seat] ?? 0) - cards.count)
        }
    }

    /// Always `try await`: a cancelled driver must never fall through to a commit.
    @MainActor
    private func pause(_ seconds: Double) async throws {
        try await Task.sleep(nanoseconds: UInt64(seconds / motionSpeed * 1_000_000_000))
    }
}
