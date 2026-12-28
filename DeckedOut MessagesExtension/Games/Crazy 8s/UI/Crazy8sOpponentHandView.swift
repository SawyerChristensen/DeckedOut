//
//  Crazy8sOpponentHandView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 2/23/26.
//

import SwiftUI

struct Crazy8sOpponentHandView: View {
    @EnvironmentObject var game: Crazy8sManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    //Passed Arguments
    let cards: [Card]
    var discardPileZone: CGRect? = nil
    var deckZone: CGRect? = nil
    var sizeScale: CGFloat = 1.0
    var availableWidth: CGFloat? = nil // of the table's width; all of it unless told otherwise
    @Environment(\.tableShape) private var shape
    var handRotation: Double = 0 // parent rotation in degrees (z-axis); used to correct animation offsets
    var cardBackName: String = "cardBackRed"

    init(cards: [Card], discardPileZone: CGRect, deckZone: CGRect, sizeScale: CGFloat = 1.0, handRotation: Double = 0, availableWidth: CGFloat? = nil, cardBackName: String = "cardBackRed") {
        self.cards = cards
        self.discardPileZone = discardPileZone
        self.deckZone = deckZone
        self.sizeScale = sizeScale
        self.handRotation = handRotation
        self.availableWidth = availableWidth
        self.cardBackName = cardBackName
    }
    
    // For animating from deck/discard
    @State private var slotFrames: [Int: CGRect] = [:]
    @State private var animatingCard: Card?
    @State private var animationOffset: CGSize = .zero
    @State private var animationRotationCorrection: Angle = .zero
    @State private var animatingRotation: Double = 0 //for when the card is being animated
    @State private var normalRotation: Double = 180 //default to face down
    @State private var cardWaitingToAnimate: Card?
    @State private var animatingShadowRadius: CGFloat = 0
    @State private var animatingScaleCorrection: CGFloat = 1.0
    
    // Card sizing — solved against the width on screen so the fan never runs past the edges. The budget
    // is divided by sizeScale because the whole hand is shrunk by that factor after it has been laid out.
    private var metrics: HandMetrics.Metrics {
        HandMetrics.metrics(
            count: cards.count,
            availableWidth: (availableWidth ?? shape.size.width) / sizeScale,
            scale: sizeScale
        )
    }
    private var cardWidth: CGFloat { metrics.width }
    private var cardHeight: CGFloat { metrics.height }
    private var spacing: CGFloat { metrics.spacing }
    private var centerOffset: Double { Double(cards.count - 1) / 2.0 }
    private var fanningAngle: Double { metrics.fanStep }
    
    var body: some View {
        RotatedHandLayout(
            rotation: .degrees(handRotation),
            spacing: spacing,
            sizeScale: sizeScale,
            cardWidth: cardWidth,
            cardHeight: cardHeight
        ) {
            ForEach(cards) { card in
                let isAnimating = (animatingCard == card)
                let index = cards.firstIndex(of: card)!
                let angle = Angle.degrees((Double(index) - centerOffset) * -fanningAngle)
                let revealRotation = game.opponentHasWon || game.playerHasWon ? 360 : normalRotation
                let restingRotation = angle + .degrees(handRotation)
                
                CardView(frontImage: card.imageName, backImageName: cardBackName, cardHeight: cardHeight, rotation: isAnimating ? animatingRotation : revealRotation, upsideDown: !isAnimating) //the pile it flies to or from is upright
                    .scaleEffect(isAnimating ? animatingScaleCorrection : 1.0)
                    .modifier(OpponentFanOrder(index: index, rotation: revealRotation))
                    .opacity(cardWaitingToAnimate == card ? 0 : 1)
                    .rotationEffect(isAnimating ? animationRotationCorrection : restingRotation)
                    .offset(isAnimating ? animationOffset : .zero)
                    .shadow(color: .black.opacity(0.25), radius: isAnimating ? animatingShadowRadius : 20)
                    .animation(.spring(response: 0.6, dampingFraction: 0.7).delay(Double(index) * 0.1).speed(motionSpeed),
                        value: game.opponentHasWon || game.playerHasWon // trigger when this value changes
                    )
                    .animation(.spring(response: 0.5, dampingFraction: 0.7).speed(motionSpeed), value: cards.count)
                    .background( // capture the global frame of this specific slot
                        GeometryReader { geo in
                            Color.clear
                                .onAppear { slotFrames[index] = geo.frame(in: .named(CribbageSpace.name)) }
                                .onChange(of: geo.frame(in: .named(CribbageSpace.name))) { _, newFrame in
                                    slotFrames[index] = newFrame
                                }
                        }
                    )
                    .frame(width: cardWidth, height: cardHeight)
            }
        }
        .onChange(of: game.opponentCardAnimatingFromDeck) { _, card in
            guard let card = card else { return }
            guard let drawIndex = cards.firstIndex(of: card) else { return }
            
            cardWaitingToAnimate = card
            
            // Wait a frame for the GeometryReader to report the new slot's frame
            DispatchQueue.main.async {
                guard let targetFrame = slotFrames[drawIndex],
                      let zone = deckZone else {
                    cardWaitingToAnimate = nil
                    return
                }
                
                let exactCenterOffset = Double(cards.count - 1) / 2.0
                let finalAngle = Angle.degrees((Double(drawIndex) - exactCenterOffset) * -fanningAngle)
                
                self.animatingCard = card
                animateDraw(cardFrame: targetFrame, drawZone: zone, fanAngle: finalAngle)
            }
        }
        
        .onChange(of: game.opponentCardAnimatingToDiscard) { _, pendingCard in
            guard let card = pendingCard else { return }

            // Wait a frame for the GeometryReader to report this hand's current slot frames.
            // Reading synchronously here can grab a stale frame (or none) when the play is the
            // first replayed action, launching the card from the wrong slot — the same reason the
            // draw handler above defers. Deferring makes plain cards fly from their true slot.
            DispatchQueue.main.async {
                guard let discardedIndex = cards.firstIndex(of: card) else { return }
                let discardFrame = slotFrames[discardedIndex] ?? deckZone ?? .zero

                // Use exact centerOffset here too!
                let exactCenterOffset = Double(cards.count - 1) / 2.0
                let discardAngle = Angle.degrees((Double(discardedIndex) - exactCenterOffset) * -fanningAngle)

                self.animatingCard = card
                animateDiscard(card: card, cardFrame: discardFrame, fanAngle: discardAngle)
            }
        }
    }
    
    private func animateDraw(cardFrame: CGRect, drawZone: CGRect, fanAngle: Angle) { //automatically calls the animateDiscard function as well...
        // Calculate offset from card's natural position to discard pile (in screen space)
        let offsetToDraw = CGSize(
                width: drawZone.midX - cardFrame.midX,
                height: drawZone.midY - cardFrame.midY + cardHeight/5)

        // initial state: card appears at full size at the deck (un-rotated on screen)
        animationOffset = offsetToDraw
        animatingRotation = 180
        animationRotationCorrection = .zero
        animatingShadowRadius = 0
        animatingScaleCorrection = 1.0 / sizeScale
        self.cardWaitingToAnimate = nil

        withAnimation(.spring(response: 0.5, dampingFraction: 0.7).speed(motionSpeed)) {
            animationOffset = .zero
            animationRotationCorrection = fanAngle + .degrees(handRotation)
            animatingRotation = 180
            animatingShadowRadius = 20
            animatingScaleCorrection = 1.0
        }

        // Clear draw animation state
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(500_000_000.0 / motionSpeed))
            self.animatingCard = nil
        }
    }
    
    private func animateDiscard(card: Card, cardFrame: CGRect, fanAngle: Angle) {
        // Calculate offset from card's natural position to discard pile (in screen space)
        let offsetToDiscard = CGSize(
            width: discardPileZone!.midX - cardFrame.midX,
            height: discardPileZone!.midY - cardFrame.midY
        )

        // initial state: card is at hand scale
        animatingRotation = -180 //card is face down
        animationOffset = .zero
        animationRotationCorrection = fanAngle + .degrees(handRotation)
        animatingShadowRadius = 20
        animatingScaleCorrection = 1.0

        //The chosen suit is revealed by animateOpponentsTurn (on the .chooseSuit action and the
        //end-of-turn reconciliation), so the discard animation itself no longer touches it.
        CardFlight.toDiscard(speed: motionSpeed) {
            animatingRotation = 0 //card gets discarded face up
            animationOffset = offsetToDiscard
            animationRotationCorrection = .zero
            animatingShadowRadius = 0
            animatingScaleCorrection = 1.0 / sizeScale
        } landed: { // the pile takes the card over, and it slaps
            animatingCard = nil
            animationOffset = .zero
            game.opponentDiscardCard(card: card)
            game.opponentCardAnimatingToDiscard = nil
        }
    }
}


struct RotatedHandLayout: Layout {
    var rotation: Angle
    var spacing: CGFloat
    var sizeScale: CGFloat
    var cardWidth: CGFloat
    var cardHeight: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        // We report the base, un-rotated size to the parent.
        // The layout will naturally draw outside these bounds, which is standard for card UIs.
        let totalWidth = cardWidth + max(0, CGFloat(subviews.count - 1)) * (cardWidth + spacing)
        return CGSize(width: totalWidth, height: cardHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard !subviews.isEmpty else { return }
        
        let centerIndex = Double(subviews.count - 1) / 2.0
        let radians = rotation.radians
        let c = cos(radians)
        let s = sin(radians)
        
        for (index, subview) in subviews.enumerated() {
            // 1. Calculate base local layout (mimicking HStack + your arc yOffset)
            let baseX = (Double(index) - centerIndex) * Double(cardWidth + spacing)
            let baseY = -abs((Double(index) - centerIndex) * Double(HandMetrics.fanRisePerCard) * Double(sizeScale))
            
            // 2. Rotate coordinates mathematically
            let rotatedX = baseX * c - baseY * s
            let rotatedY = baseX * s + baseY * c
            
            // 3. Place exactly where it belongs inside the global frame
            let point = CGPoint(
                x: bounds.midX + CGFloat(rotatedX),
                y: bounds.midY + CGFloat(rotatedY)
            )
            
            subview.place(at: point, anchor: .center, proposal: ProposedViewSize(width: cardWidth, height: cardHeight))
        }
    }
}
