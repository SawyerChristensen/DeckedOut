//
//  Crazy8sTranscriptPlayerHand.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 2/23/26.
//

import SwiftUI

struct Crazy8sTranscriptPlayerHand: View {
    let cards: [Card]
    /// The game's variant, from the payload. Drives which name is spelled across the card backs.
    var variant: Crazy8sVariant = .crazy8s
    private var crazy8sTitle: [String] { variant.titleLetters }
    
    @State private var cardFlipTrigger: Bool = false
    @State private var cardsAreExpanded: Bool = false
    /// Whether the cards are in the bubble yet.
    @State private var isDealt = false
    
    // Constants tuned for the small iMessage bubble
    private let cardWidth: CGFloat = 84 //120 * 0.7
    private let cardHeight: CGFloat = 120
    private var dynamicSpacing: CGFloat {
        let baseSpacing: CGFloat = -55
        let expandAmount: CGFloat = 25.0
        if cards.count > 5 {
            let compression = CGFloat(cards.count - 5) * 2.0
            return baseSpacing - compression + (cardsAreExpanded ? expandAmount : 0)
        }
        return baseSpacing + (cardsAreExpanded ? expandAmount : 0)
    }
    private let fanningAngle: Double = 5.0

    var body: some View {
        HStack(spacing: dynamicSpacing) {
            ForEach(Array(cards.enumerated()), id: \.offset) { index, card in
                
                CardView(
                    frontImage: card.imageName,
                    backLetter: backLetter(for: index),
                    rotation: cardFlipTrigger ? 180.0 : 0.0
                )
                .frame(width: cardWidth, height: cardHeight)
                .background { CardShadow(cardHeight: cardHeight, turn: cardFlipTrigger ? 180 : 0, lean: angle(for: index).degrees, isInBubble: true) }
                .zIndex(Double(index))
                .rotationEffect(angle(for: index))
                .offset(y: yOffset(for: index))
                .animation(
                    .spring(response: 0.6, dampingFraction: 0.7)
                    .delay(Double(index) * 0.2),
                    value: cardFlipTrigger
                )
                .dealtIn(isDealt, index: index, count: cards.count, fromMiddle: (Double(index) - centerOffset()) * (cardWidth + dynamicSpacing), lean: angle(for: index).degrees)
            }
        }
        .offset(y: cardsAreExpanded ? -10 : 0)
        .animation(.spring(response: 0.8, dampingFraction: 1), value: cardsAreExpanded)
        .environment(\.layoutDirection, .leftToRight) // fanned to show the cards' upright corners; `backLetter` sees to which way the name runs
        .dealsIn($isDealt, count: cards.count, pause: 5, every: 5) { handleAnimationTriggers() }
    }
    
    // MARK: - Extracted Helper Methods
    private func centerOffset() -> Double {
        return Double(cards.count - 1) / 2.0
    }
    
    private func angle(for index: Int) -> Angle {
        let multiplier = Double(index) - centerOffset()
        return Angle.degrees(multiplier * fanningAngle)
    }
    
    private func yOffset(for index: Int) -> CGFloat {
        let multiplier = Double(index) - centerOffset()
        return CGFloat(abs(multiplier * 5.0))
    }
    
    private func backLetter(for index: Int) -> String? {
        // A Hebrew name starts on the rightmost card.
        let place = DeckInviteChant.direction(of: crazy8sTitle) == .rightToLeft ? cards.count - 1 - index : index
        guard crazy8sTitle.indices.contains(place) else { return nil }
        return crazy8sTitle[place] ///Only return a letter for the first 7 cards
    }
    
    private func handleAnimationTriggers() {
        if !cardFlipTrigger {
            cardFlipTrigger = true
            
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 1_200_000_000)
                cardsAreExpanded = true
            }
        } else {
            cardsAreExpanded = false

            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 400_000_000)
                cardFlipTrigger = false
            }
        }
    }
}
