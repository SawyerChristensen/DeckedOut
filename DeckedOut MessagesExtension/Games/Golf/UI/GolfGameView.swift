//
//  GolfGameView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 4/15/26.
//

import Foundation
import SwiftUI

struct GolfGameView: View {
    @EnvironmentObject var game: GolfManager
    @Environment(\.accessibilityShowButtonShapes) private var showButtonShapes
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @ObservedObject private var cardBackSelection = CurrentTheme.shared

    @Environment(\.tableShape) private var shape

    @State private var isShowingTurn = false //the opponent's turn is being shown
    @State private var deckFrame: CGRect = .zero
    @State private var discardFrame: CGRect = .zero
    @State private var lastDrawSource: DrawSource = .none
    @State private var isHoveringDiscard: Bool = false
    @State private var showRules: Bool = false
    @State private var playerSlotFrames: [Int: CGRect] = [:]
    @State private var isDraggingFromSource: Bool = false
    @State private var dragLocation: CGPoint = .zero
    @State private var hoveringCardOffset: CGSize = .zero
    @State private var wobblePhase: Bool = false
    @State private var departingIndex: Int? = nil
    @State private var departingOffset: CGSize = .zero
    @State private var isAnimatingPlacement: Bool = false
    @State private var overlayCenter: CGPoint = .zero
    @State private var hoveringFlipRotation: Double = 0
    @State private var deckToDiscardCard: Card? = nil
    @State private var deckToDiscardOffset: CGSize = .zero
    @State private var deckToDiscardRotation: Double = 0
    @State private var deckToDiscardShadowRadius: CGFloat = 10
    @State private var hideTopDiscard: Bool = false
    @State private var hoveringShadowRadius: CGFloat = 20
    @State private var winGlowRadius: CGFloat = 0
    @ScaledMetric(relativeTo: .largeTitle) private var scaledButtonSize: CGFloat = 36
    private var rulesButtonSize: CGFloat { shape.isDuo ? min(scaledButtonSize, 46) : scaledButtonSize } //larger, one of the `SideButtons` would reach the next
    
    /// During the opponent draw-from-discard animation, show the card underneath instead of the top
    private var visibleDiscardCard: Card? {
        if hideTopDiscard {
            if game.discardPile.count >= 2 {
                return game.discardPile[game.discardPile.count - 2]
            } else if game.discardPile.count == 1 { //(could also just be "else {", this should be the only other possibility)
                return nil
            }
        }
        return game.discardPile.last
    }

    
    var body: some View {
        ZStack {
            TableStack(shape: shape, spacing: nil, seatsAround: true, ownHeight: ownHeight) {
                opponentsHand
                    .tablePart(.seats)
                if let seating {
                    Color.clear //the opponents' part, with any seats that are above the piles
                        .frame(height: seating.reach)
                }
                Spacer()
                deckAndDiscard
                Spacer()
                if shape.crease != nil {
                    Spacer()
                        .isOpenFelt()
                }
                playerHand
                    .padding(.bottom, ownBottomPadding)
                    .tablePart(.hand)
            }

            SideButtons {
                rulesButton
                cardSizeButton
            } passing: {
                EmptyView()
            }
            if shape.isSideways {
                Color.clear
                    .frame(width: 91, height: 130)
                    .isOpenFelt()
                    .offset(hoverSpot)
                    .allowsHitTesting(false)
            }

            // Hovering card overlay
            hoveringCardOverlay
            
            // Opponent deck-to-discard animation overlay
            if let card = deckToDiscardCard {
                CardView(frontImage: card.imageName, backImageName: game.opponentDeckCardBack, rotation: deckToDiscardRotation)
                    .frame(width: 91, height: 130)
                    .shadow(color: .black.opacity(0.25), radius: deckToDiscardShadowRadius)
                    .offset(deckToDiscardOffset)
                    .zIndex(4)
            }
        }
        .background(FeltBackgroundView())
        .background(
            GeometryReader { geo in
                Color.clear
                    .onAppear {
                        let frame = geo.frame(in: .named(CribbageSpace.name))
                        overlayCenter = CGPoint(x: frame.midX, y: frame.midY)
                    }
                    .onChange(of: geo.frame(in: .named(CribbageSpace.name))) { _, newFrame in
                        overlayCenter = CGPoint(x: newFrame.midX, y: newFrame.midY)
                    }
            }
        )
        .coordinateSpace(.named(CribbageSpace.name)) //what the flights are measured in: the table's own points, whatever size it's drawn at
        .overlay {
            if game.phase == .idlePhase {
                WaitingOverlayView(
                    joinedCount: game.isJoiningPhase ? game.seats.filter { $0 != GolfManager.unclaimedSeat }.count : nil,
                    totalCount: game.isJoiningPhase ? game.seats.count : nil,
                    is1v1: game.is1v1
                )
                    .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
            }
            else if game.phase == .gameEndPhase {
                WinScreenView(playerHasWon: game.playerHasWon, winMessage: String(localized: "You: \(game.playerScore)\nBest: \(game.opponentScore)", comment: "Win screen message for Golf"))
                    .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
            }
        }
        .rulesSheet(isPresented: $showRules, for: .golf)
        .onChange(of: game.turnNumber) { lastTurn, newTurn in
            Task {
                if game.phase == .animationPhase || game.isAnimatingOpponentTurn {
                    await showOpponentsTurn()
                }
            }
        }
        .onChange(of: game.opponentDepartingFromIndex) { _, newValue in
            if newValue == nil { hideTopDiscard = false }
        }
        .task { //triggers the first time the view is presented
            if !game.hasPerformedInitialLoad {
                do { try await Task.sleep(nanoseconds: 500_000_000) } catch { } // 0.5s
            }
            await showOpponentsTurn()
        }
    }
    
    
    // MARK: - View Sections
    private var deckAndDiscard: some View {
        HStack {
            if !shape.splitsTable {
                Spacer()
                Spacer()
            }

            theDeck

            if let seating {
                Color.clear
                    .frame(width: seating.pileGap, height: 1)
            } else {
                Spacer()
                if !shape.isDuo {
                    rulesButtonSection
                        .padding(.horizontal)
                }
                Spacer()
            }

            discardPile

            if !shape.splitsTable {
                Spacer()
                Spacer()
            }
        }
        .zIndex(1)
    }

    // On a table in two parts the opponents sit around the piles, and the player's own cards have the drawn card on
    // their left.
    private var ownHeight: CGFloat { GolfSeating.grid.height + ownBottomPadding + 8 }
    private var ownBottomPadding: CGFloat { shape.isDuo && shape.sideBar == nil ? 40 : 20 }

    private var seating: GolfSeating? {
        shape.heightAbove(own: ownHeight).map { GolfSeating(opponents: max(game.seats.count - 1, 1), width: shape.size.width, height: $0) }
    }

    /// Where a drawn card floats until it is placed, from the middle of the table.
    private var hoverSpot: CGSize {
        guard shape.splitsTable else { return CGSize(width: 0, height: -75) }
        return CGSize(width: -(shape.size.width + GolfSeating.grid.width) / 4, height: (shape.size.height - GolfSeating.grid.height) / 2 - ownBottomPadding)
    }
    
    private var isMyTurn: Bool {
        game.phase == .drawPhase || game.phase == .placementPhase
    }

    private var theDeck: some View {
        ZStack {
            ForEach(0..<5) { i in
                ZStack {
                    CrossfadingBackImage(name: cardBackSelection.selectedName)
                        .opacity(isMyTurn ? 1 : 0)
                    CrossfadingBackImage(name: game.opponentDeckCardBack)
                        .opacity(isMyTurn ? 0 : 1)
                }
                .frame(height: 130)
                .offset(x: CGFloat(-i) * 3, y: CGFloat(-i) * 3)
                .shadow(radius: i == 4 ? 1 : 8)
                .animation(cardBackSelection.selectedName == game.opponentDeckCardBack ? nil : .easeInOut(duration: 0.4).speed(motionSpeed), value: isMyTurn)
                .background {
                    if i == 4 { // 4 is top card, the stack proceeds up-left, not down-right
                        GeometryReader { geo in
                            Color.clear
                                .onAppear {
                                    deckFrame = calculateProperDeckZone(from: geo.frame(in: .named(CribbageSpace.name)))
                                }
                                .onChange(of: geo.frame(in: .named(CribbageSpace.name))) { _, newFrame in
                                    deckFrame = calculateProperDeckZone(from: newFrame)
                                }
                        }
                    }
                }
            }
        }
        .onTapGesture { handleDeckTap() }
        .gesture(
            DragGesture(minimumDistance: 10, coordinateSpace: .named(CribbageSpace.name))
                .onChanged { value in
                    handleSourceDrag(source: .deck, location: value.location)
                }
                .onEnded { value in
                    handleSourceDragEnd(at: value.location)
                }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Deck", comment: "Voice Control label for drawing a card from the deck"))
        .accessibilityHint(Text("Draws a card.", comment: "Context for VoiceOver users"))
        .accessibilityInputLabels([
            Text("Deck", comment: "Voice Control input label"),
            Text("the deck", comment: "Voice Control input label"),
            Text("Draw from the deck", comment: "Voice Control input label"),
            Text("Draw from deck", comment: "Voice Control input label")
        ])
        .accessibilityAddTraits([.isImage, .isButton])
        .accessibilityAction { handleDeckTap() }
    }
    
    private func handleDeckTap() {
        if game.phase == .drawPhase {
            // Start offset at deck position, compensating for where the card floats
            hoveringCardOffset = CGSize(
                width: deckFrame.midX - overlayCenter.x - hoverSpot.width,
                height: deckFrame.midY - overlayCenter.y - hoverSpot.height
            )
            hoveringFlipRotation = -180
            game.drawFromDeck()
            lastDrawSource = .deck
            SoundManager.instance.playCardDeal()
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8).speed(motionSpeed)) {
                hoveringCardOffset = .zero
                hoveringFlipRotation = 0
            }
        } else {
            HapticManager.instance.playErrorFeedback()
        }
    }

    private var discardPile: some View {
        ZStack {
            Color.clear // A ghost view reserves the space so Spacers don't collapse when discardPile.count == 0
                .frame(width: 91, height: 130) // 91 = 130 * 0.7
                .background(
                    GeometryReader { geo in
                        Color.clear
                            .onAppear { discardFrame = geo.frame(in: .named(CribbageSpace.name)) }
                            .onChange(of: geo.frame(in: .named(CribbageSpace.name))) { _, newFrame in
                                discardFrame = newFrame
                            }
                    }
                )
            
            if let topCard = visibleDiscardCard { // we have cards in the discard pile; display the top one
                CrossfadingDiscardCard(frontImage: topCard.imageName, crossfadeFromBack: $game.discardCrossfadeFromBack, cardHeight: 130)
                    .aspectRatio(0.7, contentMode: .fit)
                    .frame(width: 91, height: 130)
                    .onTapGesture { handleDiscardTap() }
            } else { // display an outline of where a discarded card *should* go
                CardOutline()
                    .strokeBorder(Color.white.opacity(0.2), lineWidth: 2)
                    .frame(width: 91, height: 130)
            }
        }
        .gesture(
            DragGesture(minimumDistance: 10, coordinateSpace: .named(CribbageSpace.name))
                .onChanged { value in
                    handleSourceDrag(source: .discard, location: value.location)
                }
                .onEnded { value in
                    handleSourceDragEnd(at: value.location)
                }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Discard pile", comment: "Voice Control label for drawing a card from the discard pile"))
        .accessibilityInputLabels([
            Text("Discard pile", comment: "Voice Control input label"),
            Text("the discard pile", comment: "Voice Control input label"),
            Text("Draw from the discard pile", comment: "Voice Control input label"),
            Text("Draw from discard pile", comment: "Voice Control input label")
        ])
        .accessibilityAddTraits([.isImage, .isButton])
        .accessibilityAction { handleDiscardTap() }
    }
    
    private func handleDiscardTap() {
        if game.phase == .drawPhase {
            hoveringCardOffset = CGSize(
                width: discardFrame.midX - overlayCenter.x - hoverSpot.width,
                height: discardFrame.midY - overlayCenter.y - hoverSpot.height
            )
            hoveringFlipRotation = 0
            game.drawFromDiscard()
            lastDrawSource = .discard
            SoundManager.instance.playCardDeal()
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8).speed(motionSpeed)) {
                hoveringCardOffset = .zero
            }
        } else if game.phase == .placementPhase && game.drewFromDeck {
            animateDiscard()
        } else {
            HapticManager.instance.playErrorFeedback()
        }
    }
    
    private func animateDiscard() {
        guard !isAnimatingPlacement else { return }
        isAnimatingPlacement = true

        withAnimation(.spring(response: 0.35, dampingFraction: 0.85).speed(motionSpeed)) {
            hoveringCardOffset = CGSize(
                width: discardFrame.midX - overlayCenter.x,
                height: discardFrame.midY - overlayCenter.y
            )
            hoveringShadowRadius = 0
        }

        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(350_000_000.0 / motionSpeed))
            game.discardDrawnCard()
            hoveringCardOffset = .zero
            hoveringFlipRotation = 0
            hoveringShadowRadius = 20
            isAnimatingPlacement = false
        }
    }
    
    /// The rules button, low between the deck and the discard pile, with the card size switch under it.
    private var rulesButtonSection: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: rulesButtonSize / 3) {
                rulesButton
                cardSizeButton
            }
        }
        .frame(height: 130)
    }

    private var cardSizeButton: some View {
        CardSizeButton(iconSize: rulesButtonSize, framesIcon: false, showsLabel: false, horizontalPadding: 8, verticalPadding: 8)
    }

    private var rulesButton: some View {
        Button(action: {
            let impact = UIImpactFeedbackGenerator(style: .light)
            impact.impactOccurred()
            showRules = true
        }) {
            Image(systemName: "text.book.closed")
                .font(.system(size: rulesButtonSize))
                .foregroundStyle(.white.opacity(showButtonShapes ? 1.0 : 0.5))
                .sideButtonLabel()
        }
        .padding(showButtonShapes ? EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8) : EdgeInsets())
        .background(
            Group {
                if showButtonShapes {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(.ultraThinMaterial)
                }
            }
        )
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
    
    private var isHovering: Bool {
        !isDraggingFromSource && !isAnimatingPlacement
    }

    @ViewBuilder
    private var hoveringCardOverlay: some View {
        if let hoveringCard = game.hoveringCard {
            CardView(frontImage: hoveringCard.imageName, rotation: hoveringFlipRotation)
                .frame(width: 91, height: 130)
                .shadow(color: .black.opacity(0.6), radius: hoveringShadowRadius)
                .scaleEffect(isHovering ? 1.1 : 1.0)
                .rotationEffect(.degrees(isHovering ? (wobblePhase ? 2 : -2) : 0))
                .animation(.easeInOut(duration: 1).repeatForever(autoreverses: true).speed(motionSpeed), value: wobblePhase)
                .offset(
                    isDraggingFromSource
                        ? CGSize(width: dragLocation.x - overlayCenter.x, height: dragLocation.y - overlayCenter.y)
                        : CGSize(width: hoveringCardOffset.width + (isHovering ? hoverSpot.width : 0), height: hoveringCardOffset.height + (isHovering ? hoverSpot.height : 0))
                )
                .animation(.spring(response: 0.35, dampingFraction: 0.85).speed(motionSpeed), value: isAnimatingPlacement)
                .zIndex(3)
                .transition(.scale(scale: 0.8).combined(with: .opacity))
                .onAppear {
                    wobblePhase = true
                }
                .onDisappear {
                    wobblePhase = false
                }
        }
    }

    private var opponentsHand: some View {
        GolfOpponentsSectionView(discardPileZone: discardFrame, deckZone: deckFrame, seating: seating)
            //.padding(.top, 15)
            .allowsHitTesting(false)
            .zIndex(2)
    }

    private var playerHand: some View {
        GolfPlayerHandView(
            cards: $game.playerHand,
            faceUpIndices: game.playerFaceUpIndices,
            discardPileZone: discardFrame,
            deckZone: deckFrame,
            lastDrawSource: lastDrawSource,
            departingIndex: departingIndex,
            departingOffset: departingOffset,
            onDragChanged: { card, location in
                handleDragChanged(card: card, location: location)
            },
            onDragEnded: { index, location in
                handleDragEnded(index: index, location: location)
            },
            onCardTapped: { index in
                handleCardTapped(at: index)
            },
            onSlotFrameChanged: { index, frame in
                playerSlotFrames[index] = frame
            }
        )
        .shadow(color: game.playerHasWon ? Color.winYellow : .clear, radius: winGlowRadius)
        .shadow(color: game.playerHasWon ? Color.winYellow.opacity(0.5) : .clear, radius: winGlowRadius) //to increase the yellow's intensity
        .onAppear {
            if game.playerHasWon {
                withAnimation(.linear(duration: 0.67).speed(motionSpeed)) {
                    winGlowRadius = 10
                }
            }
        }
        .onChange(of: game.playerHasWon) { _, hasWon in
            if hasWon {
                withAnimation(.linear(duration: 0.33).speed(motionSpeed)) {
                    winGlowRadius = 10
                }
            } else { //is this else necessary? its initialized to 0 anyway
                winGlowRadius = 0
            }
        }
        .zIndex(2)
    }
    
    
    // MARK: - Helper functions
    /// Starts showing a turn, unless that has begun: a move that arrives in the half second before the table's first look
    /// at the turn is started by its own arrival.
    private func showOpponentsTurn() async {
        guard !isShowingTurn else { return }
        let hasTurnToShow = game.phase == .animationPhase || game.isAnimatingOpponentTurn //with none, a move that arrives meanwhile isn't held up
        if hasTurnToShow { isShowingTurn = true }
        await animateOpponentsTurn()
        if hasTurnToShow { isShowingTurn = false }
    }

    private func animateOpponentsTurn() async { //sets trigger, animation is handled in opponentHandView
        if game.phase == .animationPhase || game.isAnimatingOpponentTurn {
            if let replaceIndex = game.indexReplaced {
                if !game.drewFromDeck { hideTopDiscard = true }
                game.opponentDepartingFromIndex = replaceIndex
            } else if let card = game.deck.last {
                // Opponent drew from deck and discarded — animate deck → discard
                animateDeckToDiscard(card: card)
            } else {
                game.opponentReplaceCard()
            }
        } else {
            game.opponentReplaceCard()
        }
        do { try await Task.sleep(nanoseconds: UInt64(800_000_000.0 / motionSpeed)) } catch { } // wait for swap animation
        game.hasPerformedInitialLoad = true
    }
    
    private func animateDeckToDiscard(card: Card) {
        deckToDiscardCard = card
        deckToDiscardRotation = -180 // face down at start
        deckToDiscardShadowRadius = 10
        deckToDiscardOffset = CGSize(
            width: deckFrame.midX - overlayCenter.x,
            height: deckFrame.midY - overlayCenter.y
        )
        
        DispatchQueue.main.async {
            CardFlight.toDiscard(speed: motionSpeed) {
                deckToDiscardOffset = CGSize(
                    width: discardFrame.midX - overlayCenter.x,
                    height: discardFrame.midY - overlayCenter.y
                )
                deckToDiscardRotation = 0 // flip to face up
                deckToDiscardShadowRadius = 0
            } landed: {
                game.opponentReplaceCard()
                deckToDiscardCard = nil
                deckToDiscardOffset = .zero
                deckToDiscardRotation = 0
                deckToDiscardShadowRadius = 10
            }
        }
    }
    
    private func calculateProperDeckZone(from frame: CGRect) -> CGRect {
        var newFrame = frame
        // The top card (i=4) is visually offset by (-12, -12) via .offset(x: -i*3, y: -i*3)
        // but .offset doesn't change the layout frame, so we correct manually
        let visualOffset: CGFloat = -12
        newFrame.origin.x += visualOffset
        newFrame.origin.y += visualOffset
        return newFrame
    }
 
    private func handleDragChanged(card: Card, location: CGPoint) {
        /*if discardFrame.contains(location) {
            isHoveringDiscard = true
        } else {
            isHoveringDiscard = false
        }*/
    }

    private func handleDragEnded(index: Int, location: CGPoint) {
        if discardFrame.contains(location) {
            if game.phase == .placementPhase {
                animatePlacement(at: index)
            } else {
                HapticManager.instance.playErrorFeedback()
            }
        }
    }

    private func handleCardTapped(at index: Int) {
        if game.phase == .placementPhase {
            animatePlacement(at: index)
        } else {
            HapticManager.instance.playErrorFeedback()
        }
    }

    private func animatePlacement(at index: Int) {
        guard !isAnimatingPlacement else { return }
        isAnimatingPlacement = true

        // Animate hovering card toward the target slot
        if let slotFrame = playerSlotFrames[index] {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85).speed(motionSpeed)) {
                hoveringCardOffset = CGSize(
                    width: slotFrame.midX - overlayCenter.x,
                    height: slotFrame.midY - overlayCenter.y
                )
                hoveringShadowRadius = 0
            }
        }

        // Animate the tapped card toward the discard pile
        if let slotFrame = playerSlotFrames[index] {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85).speed(motionSpeed)) {
                departingIndex = index
                departingOffset = CGSize(
                    width: discardFrame.midX - slotFrame.midX,
                    height: discardFrame.midY - slotFrame.midY
                )
            }
        }

        // Commit the swap after animations land
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(350_000_000.0 / motionSpeed))
            game.replaceCard(at: index)
            departingIndex = nil
            departingOffset = .zero
            hoveringCardOffset = .zero
            hoveringFlipRotation = 0
            hoveringShadowRadius = 20
            isAnimatingPlacement = false
        }
    }

    private func handleSourceDrag(source: DrawSource, location: CGPoint) {
        if !isDraggingFromSource && game.phase == .drawPhase {
            // First drag movement — draw the card
            if source == .deck {
                hoveringFlipRotation = -180
                game.drawFromDeck()
                lastDrawSource = .deck
                withAnimation(.easeOut(duration: 0.3).speed(motionSpeed)) {
                    hoveringFlipRotation = 0
                }
            } else {
                hoveringFlipRotation = 0
                game.drawFromDiscard()
                lastDrawSource = .discard
            }
            isDraggingFromSource = true
            SoundManager.instance.playCardDeal()
        }
        dragLocation = location
    }

    private func handleSourceDragEnd(at location: CGPoint) {
        guard isDraggingFromSource else { return }

        // Transfer drag position into hoveringCardOffset before switching modes
        hoveringCardOffset = CGSize(
            width: location.x - overlayCenter.x,
            height: location.y - overlayCenter.y
        )
        isDraggingFromSource = false

        // Check if dropped on the discard pile (only if drew from deck)
        if discardFrame.contains(location) && game.drewFromDeck {
            animateDiscard()
            return
        }

        // Check if dropped on a player hand slot
        for (index, frame) in playerSlotFrames {
            if frame.contains(location) {
                animatePlacement(at: index)
                return
            }
        }

        // Not dropped on a slot — back to where a drawn card floats, from where it was let go
        hoveringCardOffset.width -= hoverSpot.width
        hoveringCardOffset.height -= hoverSpot.height
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8).speed(motionSpeed)) {
            hoveringCardOffset = .zero
        }
    }

}
