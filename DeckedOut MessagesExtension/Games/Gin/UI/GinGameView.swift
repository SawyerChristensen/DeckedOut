//
//  GinGameView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 11/17/25.
//

import Foundation
import SwiftUI

struct GinGameView: View {
    @EnvironmentObject var game: GinRummyManager
    //@Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor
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
    @State private var handShadowRadius: CGFloat = 5
    @ScaledMetric(relativeTo: .largeTitle) private var scaledButtonSize: CGFloat = 36
    private var buttonSize: CGFloat { shape.isDuo ? min(scaledButtonSize, 46) : scaledButtonSize } //larger, one of the `SideButtons` would reach the next
    private var iconSize: CGFloat { showButtonShapes ? buttonSize * 0.7 : buttonSize }

    private var isMyTurn: Bool { game.phase == .drawPhase || game.phase == .discardPhase }
    
    // MARK: - Main Body
    var body: some View {
        ZStack {
            TableStack(shape: shape, spacing: nil, seatsAround: true, ownHeight: Self.ownHeight) {
                opponentsHand
                    .tablePart(.seats)
                if shape.isSideways {
                    Color.clear //the opponents' part: see SeatArc.reach
                        .frame(height: SeatArc.reach(of: max(game.seats.count - 1, 1)))
                }
                Group {
                    Spacer()
                        .frame(maxWidth: shape.size.width)
                    deckAndDiscard
                    if shape.isDuo { //the buttons are at the side
                        Spacer()
                            .frame(maxWidth: shape.size.width) //in a frame as the one above is, or that would take all the space
                    } else {
                        utilityButtonSection
                    }
                }
                .tablePart(shape.crease == nil ? .table : .hand) //half folded, the deck lies on the lower half with the player's hand
                playersHand
                    .tablePart(.hand)
            }

            sideButtons
        }
        .coordinateSpace(.named(CribbageSpace.name)) //what the flights are measured in: the table's own points, whatever size it's drawn at
        .background(FeltBackgroundView())
        .overlay {
            if game.phase == .idlePhase {
                WaitingOverlayView(
                    joinedCount: game.isJoiningPhase ? game.seats.filter { $0 != GinRummyManager.unclaimedSeat }.count : nil,
                    totalCount: game.isJoiningPhase ? game.seats.count : nil,
                    is1v1: game.is1v1
                )
                    .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
            }
            else if game.phase == .gameEndPhase {
                WinScreenView(playerHasWon: game.playerHasWon, winMessage: String(localized: "Gin Rummy!", comment: "Win screen message for Gin Rummy"))
                    .transition(.opacity.animation(.easeInOut(duration: 0.5).speed(motionSpeed)))
            }
        }
        .rulesSheet(isPresented: $showRules, for: .ginRummy, showsGinKnockRules: game.shouldShowKnockRules)
        .onChange(of: game.turnNumber) { lastTurn, newTurn in
            Task {
                if game.phase == .animationPhase || game.isAnimatingOpponentTurn {
                    await showOpponentsTurn()
                }
            }
        }
        .task { //triggers the first time the view is presented
            if !game.hasPerformedInitialLoad {
                do { try await Task.sleep(nanoseconds: 500_000_000) } catch { } // 0.5s
            }
            await showOpponentsTurn()
        }
    }
    
    
    // MARK: - View Sections
    /// The player's own part of a table on its side: the hand.
    private static let ownHeight: CGFloat = 186

    private var topPadding: CGFloat {
        if shape.pose == .open && game.seats.count <= 2 { return 45 } //cards drawn this large would reach past the sheet's top
        return !shape.splitsTable || game.seats.count <= 2 ? 25 : 0
    }

    /// What the opponents have over the deck, where it isn't up to their hands.
    private var opponentsHeight: CGFloat? {
        shape.crease?.upperHeight ?? (shape.isDuo && !shape.isSideways && game.seats.count <= 2 ? SeatArc.reach(of: 1) + topPadding - 25 : nil)
    }

    private var opponentsHand: some View {
        GinOpponentsArcView(discardPileZone: discardFrame, deckZone: deckFrame, around: shape.isSideways ? shape.heightAbove(own: Self.ownHeight) : nil)
            .padding(.top, topPadding)
            .frame(height: opponentsHeight, alignment: shape.crease == nil ? .top : .center)
            .zIndex(2)
    }
    
    private var deckAndDiscard: some View {
        HStack {
            Spacer()
            Spacer()
            Spacer()
            
            theDeck

            Spacer()
            Spacer()

            discardPile
            
            Spacer()
            Spacer()
            Spacer()
        }
        .frame(maxWidth: shape.splitsTable ? 420 : nil)
        .zIndex(1)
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
                .frame(height: 150)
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
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Deck", comment: "Voice Control label for drawing a card from the deck"))
        .accessibilityHint(Text("Draws a card into your hand.", comment: "Context for VoiceOver users"))
        .accessibilityInputLabels([
            Text("Deck", comment: "Voice Control input label"),
            Text("the deck", comment: "Voice Control input label"),
            Text("Draw from the deck", comment: "Voice Control input label"),
            Text("Draw from deck", comment: "Voice Control input label")
        ])
        .accessibilityAddTraits([.isImage, .isButton])
        .accessibilityAction { handleDeckTap() }
    }
    
    private var discardPile: some View {
        ZStack {
            Color.clear // A ghost view reserves the space so Spacers don't collapse when discardPile.count == 0
                .frame(width: 105, height: 150) // 105 = 150 * 0.7
                .background(
                    GeometryReader { geo in
                        Color.clear
                            .onAppear { discardFrame = geo.frame(in: .named(CribbageSpace.name)) }
                            .onChange(of: geo.frame(in: .named(CribbageSpace.name))) { _, newFrame in
                                discardFrame = newFrame
                            }
                    }
                )
            
            if let topCard = game.discardPile.last { // we have cards in the discard pile; display the top one
                CrossfadingDiscardCard(frontImage: topCard.imageName, crossfadeFromBack: $game.discardCrossfadeFromBack)
                    .onTapGesture { handleDiscardTap() }
                    .shadow(color: game.phase == .discardPhase && isHoveringDiscard ? .white : .black.opacity(0.2),
                            radius: game.phase == .discardPhase && isHoveringDiscard ? 15 : 5)
                    .scaleEffect(game.phase == .discardPhase && isHoveringDiscard ? 1.05 : 1.0)
                    .animation(.easeInOut(duration: 0.2).speed(motionSpeed), value: isHoveringDiscard)
            } else { // display an outline of where a discarded card *should* go
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Color.white.opacity(0.2), lineWidth: 2)
                    .frame(width: 105, height: 150)
            }
        }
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
    
    private var utilityButtonSection: some View {
        Spacer()
            .frame(maxWidth: shape.size.width)
            .overlay(
                HStack(spacing: showButtonShapes ? buttonSize/3 : buttonSize/2) {
                    rulesButton
                    sortButton
                    knockButton
                        .padding(.leading, showButtonShapes ? 0 : 5)
                    Spacer()
                    cardSizeButton //at the row's far end, away from the sort button
                }
                .animation(.spring(response: 0.5, dampingFraction: 0.7), value: game.canPlayerKnock)
                .padding(.top, 10)
                .padding(.horizontal, showButtonShapes ? 8 : 40)
            )
    }
    
    private var playersHand: some View {
        GinPlayerHandView(
            cards: $game.playerHand,
            discardPileZone: discardFrame,
            deckZone: deckFrame,
            lastDrawSource: lastDrawSource,
            onDragChanged: { card, location in
                handleDragChanged(card: card, location: location)
            },
            onDragEnded: { card, location in
                handleDragEnded(card: card, location: location)
            }
        )
        .padding(.bottom, shape.sideBar == nil ? 40 : 24)
        .shadow(color: game.playerHasWon ? Color.winYellow : .black.opacity(0.25), radius: handShadowRadius, x: (handShadowRadius - 5) / 2) //when handShadowRadius is 15 or 5 it results in offsets of 5 and 0
        .onAppear {
            if game.playerHasWon {
                withAnimation(.linear(duration: 1).speed(motionSpeed)) {
                    handShadowRadius = 15
                }
            }
        }
        .onChange(of: game.playerHasWon) { _, hasWon in
            if hasWon {
                withAnimation(.linear(duration: 0.33).speed(motionSpeed)) {
                    handShadowRadius = 15
                }
            } else { //is this else necessary? its initialized to 0 anyway
                handShadowRadius = 5
            }
        }
        .zIndex(1)
    }
    
    // MARK: - Utility Buttons
    private var sideButtons: some View {
        SideButtons {
            rulesButton
            sortButton
            cardSizeButton
        } passing: {
            knockButton
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.7), value: game.canPlayerKnock)
    }

    /// On an iPhone Duo they stand one under the other (`SideButtons`), with no room for their words.
    private var showsButtonWords: Bool { showButtonShapes && !shape.isDuo }

    private var cardSizeButton: some View {
        CardSizeButton(iconSize: iconSize, showsLabel: !shape.isDuo)
    }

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

                if showsButtonWords {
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
            .sideButtonLabel()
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
            withAnimation(.spring(response: 0.5, dampingFraction: 1)) {
                game.sortPlayerHand(sortState: game.handSort.next.rawValue)
            }
        }) {
            HStack {
                Image(systemName: game.handSort == .dealt ? "arrow.left.arrow.right" : (game.handSort == .suitThenRank ? "arrow.up.right" : "arrow.right"))
                    .font(.system(size: iconSize))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: iconSize, height: iconSize, alignment: .center)

                if showsButtonWords {
                    Text(game.handSort == .dealt ? "Sort" : (game.handSort == .suitThenRank ? "Suit/Rank" : "Rank"))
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
            .sideButtonLabel()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Sort hand", comment: "Voice Control label for sorting the player's hand"))
        .accessibilityHint(Text("Cycles between the original order, sorted by suit and rank, and sorted by rank.", comment: "VoiceOver hint for the sort button"))
        .accessibilityInputLabels([
            Text("Sort", comment: "Voice Control input label"),
            Text("Sort hand", comment: "Voice Control input label"),
            Text("Sort cards", comment: "Voice Control input label")
        ])
    }

    @ViewBuilder
    private var knockButton: some View {
        if game.canPlayerKnock {
            // The player declares knock before discarding; the discard action resolves the round.
            Button(action: {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) {
                    game.requestKnock()
                }
            }) {
                HStack {
                    Image(game.isKnockArmed ? "hand.knocking.primed" : "hand.knocking")
                        .font(.system(size: iconSize))
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: iconSize, height: iconSize, alignment: .center)

                    if showsButtonWords {
                        Text("Knock")
                            .font(.headline)
                            .fontWeight(.semibold)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
                .foregroundStyle(.white.opacity(showButtonShapes ? 1.0 : 0.9)) // game.isKnockArmed ? .white : .white.opacity(0.9)
                .padding(showButtonShapes ? EdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10) : EdgeInsets())
                .background(knockButtonBackground)
                .sideButtonLabel()
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Knock", comment: "VoiceOver accessibility label for the knock button in Gin Rummy"))
            .accessibilityHint(Text(game.isKnockArmed ? "Knock is activated. Discard a card to knock." : "Declare a knock, then discard to end the round.", comment: "VoiceOver hint for the knock button in Gin Rummy"))
            .accessibilityInputLabels([
                Text("Knock", comment: "Voice Control input label for the knock button in Gin Rummy"),
                Text("Declare knock", comment: "Voice Control input label for declaring a knock in Gin Rummy"),
                Text("Call knock", comment: "Voice Control input label for declaring a knock in Gin Rummy")
            ])
            .transition(.scale.combined(with: .opacity))
        }
    }

    @ViewBuilder
    private var knockButtonBackground: some View {
        if showButtonShapes {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay {
                    if game.isKnockArmed {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.green.opacity(0.35))
                    }
                }
        }
    }
    
    
    // MARK: - Helper Functions
    private func handleDeckTap() {
        if game.phase == .drawPhase {
            game.drawFromDeck()
            lastDrawSource = .deck
            SoundManager.instance.playCardDeal()
        } else {
            HapticManager.instance.playErrorFeedback()
        }
    }
    
    private func handleDiscardTap() {
        if game.phase == .drawPhase {
            game.drawFromDiscard()
            lastDrawSource = .discard
            SoundManager.instance.playCardDeal()
        } else {
            HapticManager.instance.playErrorFeedback()
        }
    }

    /// Starts showing a turn, unless that has begun: a move that arrives in the half second before the table's first look
    /// at the turn is started by its own arrival.
    private func showOpponentsTurn() async {
        guard !isShowingTurn else { return }
        let hasTurnToShow = game.phase == .animationPhase || game.isAnimatingOpponentTurn //with none, a move that arrives meanwhile isn't held up
        if hasTurnToShow { isShowingTurn = true }
        await animateOpponentsTurn()
        if hasTurnToShow { isShowingTurn = false }
    }

    private func animateOpponentsTurn() async { //modifies backend, which triggers animation in opponentHandView
        guard game.phase == .animationPhase || game.isAnimatingOpponentTurn else {
            game.hasPerformedInitialLoad = true
            return
        }
        if game.opponentDrewFromDeck {
            game.opponentDrawFromDeck()
        } else {
            game.opponentDrawFromDiscard()
        }
        do { try await Task.sleep(nanoseconds: UInt64(1_500_000_000.0 / motionSpeed)) } catch { } // wait for draw (0.7s) + discard (0.6s) animations
        game.hasPerformedInitialLoad = true
    }
    
    private func calculateProperDeckZone(from frame: CGRect) -> CGRect {
        var newFrame = frame
        let topIndex = 4
        let offsetPerCard: CGFloat = -2
        
        let totalOffset = CGFloat(topIndex) * offsetPerCard
        
        newFrame.origin.x += totalOffset
        newFrame.origin.y += totalOffset * 4.5
        
        return newFrame
    }
    
    private func handleDragChanged(card: Card, location: CGPoint) {
        if discardFrame.contains(location) {
            isHoveringDiscard = true
        } else {
            isHoveringDiscard = false
        }
    }

    private func handleDragEnded(card: Card, location: CGPoint) {
        if discardFrame.contains(location) {
            if game.phase == .discardPhase {
                game.discardCard(card: card)
            } else {
                HapticManager.instance.playErrorFeedback()
            }
        } else {
            //print("Drop → No zone, card returns")
        }
        isHoveringDiscard = false
        
    }
    
}

enum DrawSource {
    case deck
    case discard
    case none
}
