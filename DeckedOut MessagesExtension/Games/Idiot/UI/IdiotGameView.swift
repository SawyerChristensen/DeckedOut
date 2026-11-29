//
//  IdiotGameView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

struct IdiotGameView: View {
    @EnvironmentObject var game: IdiotManager
    @Environment(\.accessibilityShowButtonShapes) private var showButtonShapes
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @ScaledMetric(relativeTo: .largeTitle) var buttonSize: CGFloat = 36
    private var iconSize: CGFloat { showButtonShapes ? buttonSize * 0.7 : buttonSize }

    @State private var viewSize: CGSize = .zero

    // The step driver (SPEC §5.3)
    @State private var stepTask: Task<Void, Never>? = nil
    @State private var driverToken: Int = 0

    // Card flights (SPEC §5.3): anchors are measured in `CribbageSpace`, the overlay layer draws in the same space.
    @State private var anchors: [IdiotFrameSlot: CribbageCardAnchor] = [:]
    @State private var flyingCards: [IdiotFlyingCard] = []
    @State private var transientID: Int = 0
    @State private var hiddenPlayerCardIDs: Set<Int> = []       // viewer's hand cards in flight
    @State private var hiddenPlayerFaceUpIDs: Set<Int> = []     // viewer's face-up cards in flight
    @State private var hiddenSeatCards: [Int: Int] = [:]        // opponent seat → hand-fan cards in flight, from the end
    @State private var hiddenSeatFaceUpIDs: [Int: Set<Int>] = [:] // opponent seat → face-up card ids in flight
    @State private var hiddenPlayerBlindIndices: Set<Int> = []  // viewer's face-down slots whose card is in flight
    @State private var hiddenSeatBlindIndices: [Int: Set<Int>] = [:] // opponent seat → face-down slots whose card is in flight
    @State private var pileEffect = IdiotPileEffect()             // `.reset` pulse, `.burned` glow and poof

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
                    IdiotOpponentsView(width: width, scale: scale, hiddenFromEnd: hiddenSeatCards, hiddenFaceUpIDs: hiddenSeatFaceUpIDs, hiddenFaceDownIndices: hiddenSeatBlindIndices, onAnchor: recordAnchor)
                        .allowsHitTesting(false)
                        .padding(.top, 8)
                        .zIndex(2)
                    Spacer(minLength: 4)
                    IdiotTableView(cardHeight: 84 * scale, pileEffect: pileEffect, onAnchor: recordAnchor)
                        .zIndex(1)
                    Spacer(minLength: 4)
                    utilityButtonSection
                        .padding(.horizontal, showButtonShapes ? 8 : 24)
                    playerZone(scale: scale, width: width)
                        .padding(.bottom, 12)
                }
                .frame(width: width)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                flyingCardLayer
            }
            .coordinateSpace(.named(CribbageSpace.name))
            .onAppear { viewSize = proxy.size }
            .onChange(of: proxy.size) { _, newSize in viewSize = newSize }
        }
        .background(FeltBackgroundView())
        .overlay { statusOverlay }
        .accessibilityHidden(showRules)
        .overlay {
            if showRules {
                RulesView(gameType: .idiot, idiotVariant: game.variant, isExpanded: true, onDismiss: { showRules = false })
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
        let plateHeight: CGFloat = 190 // fan + name row + scaled 3+3 stack, from IdiotOpponentsView's own sizing
        let opponents = plateHeight * CGFloat(opponentRows) + (opponentRows > 1 ? 10 : 0)
        let table: CGFloat = 84 + 4 + 18 // stock/pile card height, plus the requirement label
        let utilityRow: CGFloat = 48
        let stacks: CGFloat = 90 * 1.24 // the viewer's own 3+3 stack
        let hand: CGFloat = 130 + IdiotPlayerHandView.lift + 24
        let designHeight = opponents + table + utilityRow + stacks + hand + 40
        return min(1, max(0.7, height / designHeight))
    }

    // MARK: - View Sections
    private var utilityButtonSection: some View {
        HStack(spacing: showButtonShapes ? buttonSize / 3 : buttonSize / 2) {
            rulesButton
            IdiotModeBarView()
                .frame(maxWidth: .infinity, alignment: .leading)
                .transition(.opacity)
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
    private func playerZone(scale: CGFloat, width: CGFloat) -> some View {
        let stackCardHeight = 90 * scale
        let handCardHeight = 130 * scale
        VStack(spacing: 6) {
            if let seat = game.mySeat {
                IdiotStacksView(
                    isViewer: true,
                    seat: seat,
                    faceDown: game.displayTable.faceDown[seat],
                    faceUp: game.displayTable.faceUp[seat],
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
            } else { //a watcher sits "in" seat 0, whose hand and blind cards stay face down
                IdiotStacksView(
                    isViewer: false,
                    seat: game.viewerSeat,
                    faceDown: game.displayTable.faceDown[game.viewerSeat],
                    faceUp: game.displayTable.faceUp[game.viewerSeat],
                    faceUpSlots: game.displayTable.faceUpSlots?[game.viewerSeat],
                    backName: game.cardBack(forSeat: game.viewerSeat),
                    cardHeight: stackCardHeight,
                    revealFaceDown: game.displayIsGameOver
                )
                IdiotFaceDownFan(
                    cards: game.displayTable.hands[game.viewerSeat],
                    backName: game.cardBack(forSeat: game.viewerSeat),
                    sizeScale: 0.6 * scale,
                    availableWidth: width - 32
                )
            }
        }
        .frame(maxWidth: .infinity)
        .overlay(alignment: .topTrailing) { //the viewer has no plate, so their own place badge sits over their stacks
            if let seat = game.mySeat, let place = game.placeLabel(forSeat: seat) {
                IdiotPlaceBadge(place: place)
                    .padding(.trailing, 16)
                    .accessibilityLabel(Text(verbatim: place))
            }
        }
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

    private var flyingCardLayer: some View {
        ZStack(alignment: .topLeading) {
            ForEach(flyingCards) { flying in
                CardView(frontImage: flying.card.imageName, backImageName: flying.backName, cardHeight: flying.height, rotation: flying.flip)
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

    private var dimmedCardIDs: Set<Int> {
        guard game.phase == .playPhase, game.viewerZone == .hand else { return [] }
        return Set(game.displayedPlayerHand.map(\.id)).subtracting(game.legalCardIDs)
    }

    private var selectedHandCardIDs: Set<Int> {
        if game.phase == .swapPhase, let pending = game.pendingSwapHand { return [pending.id] }
        if game.phase == .playPhase, game.viewerZone == .hand { return Set(game.selectedCards.map(\.id)) }
        return []
    }

    private var dimmedFaceUpCardIDs: Set<Int> {
        guard let seat = game.mySeat, game.phase == .playPhase, game.viewerZone == .faceUp else { return [] }
        return Set(game.displayTable.faceUp[seat].map(\.id)).subtracting(game.legalCardIDs)
    }

    private var selectedFaceUpCardIDs: Set<Int> {
        guard game.phase == .playPhase, game.viewerZone == .faceUp else { return [] }
        return Set(game.selectedCards.map(\.id))
    }

    // MARK: - Overlays
    @ViewBuilder
    private var statusOverlay: some View {
        if game.requiresUpdate {
            updateNotice
                .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
        } else if game.phase == .idlePhase && !isFinishedGameForWatcher {
            WaitingOverlayView(
                joinedCount: game.waitingForPlayers ? game.seats.filter { $0 != IdiotManager.unclaimedSeat }.count : nil,
                totalCount: game.waitingForPlayers ? game.seats.count : nil,
                is1v1: false,
                verticalOffset: max(0, viewSize.height / 2 - 110) // over the hand, not the table
            )
            .allowsHitTesting(false)
            .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
        } else if game.phase == .gameEndPhase {
            WinScreenView(playerHasWon: game.displayPlayerHasWon, winMessage: winMessage, detail: winDetail,
                          lines: game.placingLines, showsResultLine: game.displayPlayerHasWon)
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
            Text("Update the app to keep playing", comment: "Idiot notice when a game message came from a newer version of the app")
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

    /// The Idiot's own device gets the loss framing (SPEC §5.5); everyone else is told they made it out.
    private var winMessage: String {
        if game.displayOpponentHasWon { // the viewer is the Idiot
            return game.variant.lastPlaceMessage
        }
        return String(localized: "You made it out!", comment: "Idiot win screen message when the local player isn't the Idiot; their finishing place shows beneath it")
    }

    /// The viewer's finishing place, under the message; the Idiot's own place is always last, so the message says enough.
    private var winDetail: String? {
        game.displayOpponentHasWon ? nil : game.placeLabel(forSeat: game.viewerSeat)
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

    private func recordAnchor(_ slot: IdiotFrameSlot, _ anchor: CribbageCardAnchor) {
        anchors[slot] = anchor
    }

    private func newFlyingCard(_ card: Card, backName: String?, from anchor: CribbageCardAnchor, faceUp: Bool) -> IdiotFlyingCard {
        transientID += 1
        return IdiotFlyingCard(id: transientID, card: card, backName: backName, center: anchor.center, angle: anchor.angle, height: anchor.height, flip: faceUp ? 0 : 180)
    }

    private func updateFlyingCard(_ id: Int, _ change: (inout IdiotFlyingCard) -> Void) {
        guard let index = flyingCards.firstIndex(where: { $0.id == id }) else { return }
        change(&flyingCards[index])
    }

    /// Where a seat's card takes off: the viewer's own card, or a slot near the end of a face-down fan / among the
    /// face-up row (both zones stay in table order, so a slot found now is still valid a frame later).
    private func launchAnchor(for card: Card, seat: Int, zone: IdiotZone) -> CribbageCardAnchor? {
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
    private func fanSlot(seat: Int, handCount: Int, fromEnd: Int) -> CribbageCardAnchor? {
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
            let launch: CribbageCardAnchor?
            if zone == .hand, !isMine {
                launch = fanSlot(seat: seat, handCount: handCount, fromEnd: cards.count - 1 - index)
            } else {
                launch = launchAnchor(for: card, seat: seat, zone: zone)
            }
            return newFlyingCard(card, backName: isMine ? nil : game.cardBack(forSeat: seat), from: launch ?? target, faceUp: isMine || zone == .faceUp)
        }

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { //hide the source in the same update that shows the flights
            flyingCards += flights
            hideSource(cards, seat: seat, zone: zone, isMine: isMine, handCount: handCount)
        }
        try await pause(0.02)
        withAnimation(.spring(response: 0.45, dampingFraction: 0.85).speed(motionSpeed)) {
            for (index, flight) in flights.enumerated() {
                let spread = Double(index) - Double(flights.count - 1) / 2
                updateFlyingCard(flight.id) {
                    $0.center = CGPoint(x: target.center.x + spread * 6, y: target.center.y)
                    $0.angle = .degrees(spread * 6)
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
        }
    }

    /// Cards travel from the stock (`.drew`, face down, turning face up for the viewer) or the pile (`.pickedUp`, turning
    /// face down for an opponent) into a seat's hand. The step commits first, with the flying cards hidden at their
    /// landing slots, so the hand has already made room by the time they arrive. Only the last few cards of a big
    /// pick-up fly; the rest simply join the hand.
    private func flyIntoHand(seat: Int, from source: IdiotFrameSlot, pending: IdiotManager.PendingStep, dwell: Double) async throws {
        try await pause(0.016) //a frame, so anchors reflect the current layout
        let isMine = seat == game.mySeat
        let hands = game.displayTable.hands
        let afterHand = pending.step.after.hands.indices.contains(seat) ? pending.step.after.hands[seat] : []
        let beforeIDs = Set((hands.indices.contains(seat) ? hands[seat] : []).map(\.id))
        let arriving = afterHand.filter { !beforeIDs.contains($0.id) }
        let flown = Array(arriving.suffix(source == .stock ? 3 : 6))
        guard let origin = anchors[source], !flown.isEmpty, isMine || game.opponentSeats.contains(seat) else {
            commit(pending)
            try await pause(dwell)
            return
        }
        let fromPile = source == .pile
        let backName = isMine ? nil : game.cardBack(forSeat: seat)
        let flights = flown.map { newFlyingCard($0, backName: backName, from: origin, faceUp: fromPile) }

        commit(pending) {
            flyingCards += flights
            hideSource(flown, seat: seat, zone: .hand, isMine: isMine, handCount: afterHand.count)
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
                    $0.flip = isMine ? 0 : 180
                }
            }
        }
        try await pause(0.5 + 0.06 * Double(flights.count - 1))
        let flightIDs = Set(flights.map(\.id))
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            flyingCards.removeAll { flightIDs.contains($0.id) }
            unhideSource(flown, seat: seat, zone: .hand, isMine: isMine)
        }
        try await pause(max(0.05, dwell - 0.5))
    }

    /// A face-down slot's card turns over in place (a red flash if it can't be played), then crosses to the pile, where the
    /// step commits. An illegal card is already on the pile in `after`, so the `.pickedUp` step that follows sweeps it into
    /// the hand with the rest. A watcher's own seat has no slot anchors, so it commits and dwells.
    private func flipBlind(seat: Int, index: Int, card: Card, legal: Bool, pending: IdiotManager.PendingStep) async throws {
        try await pause(0.016) //a frame, so anchors reflect the current layout
        let isMine = seat == game.mySeat
        guard let origin = anchors[isMine ? .playerBlind(index) : .opponentBlind(seat: seat, index: index)], let target = anchors[.pile] else {
            commit(pending)
            try await pause(0.7)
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
            }
        }
        try await pause(0.42)
        commit(pending) {
            flyingCards.removeAll { $0.id == flight.id }
            if isMine { hiddenPlayerBlindIndices.remove(index) } else { hiddenSeatBlindIndices[seat]?.remove(index) }
        }
    }

    /// Vändtia: the face-down card whose cover was just played turns over where it lies and stays there, face up. A
    /// watcher's own seat has no slot anchors, so it commits and dwells.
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
