//
//  ScopaTranscriptPlayerHand.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/28/26.
//

import SwiftUI

/// The viewer's hand in a transcript bubble: face up, in the game view's order (at most three cards).
struct ScopaTranscriptPlayerHand: View {
    let cards: [Card]

    // Constants tuned for the small iMessage bubble
    private let cardWidth: CGFloat = 84 //120 * 0.7
    private let cardHeight: CGFloat = 120
    private let spacing: CGFloat = -55
    private let fanningAngle: Double = 5.0

    /// Whether the cards are in the bubble yet.
    @State private var isDealt = false

    var body: some View {
        HStack(spacing: spacing) {
            ForEach(Array(cards.enumerated()), id: \.offset) { index, card in
                let multiplier = Double(index) - Double(cards.count - 1) / 2.0

                CardView(frontImage: card.imageName)
                    .frame(width: cardWidth, height: cardHeight)
                    .zIndex(Double(index))
                    .rotationEffect(.degrees(multiplier * fanningAngle))
                    .offset(y: CGFloat(abs(multiplier * 5.0)))
                    .shadow(color: .black.opacity(0.15), radius: 10)
                    .dealtIn(isDealt, index: index, count: cards.count, fromMiddle: multiplier * (cardWidth + spacing), lean: multiplier * fanningAngle)
            }
        }
        .environment(\.layoutDirection, .leftToRight) // a fan overlaps left to right so every card's corner shows; mirrored, each card would cover the next one's
        .dealsIn($isDealt, count: cards.count)
    }

    /// The viewer's cards in the order the game view shows them (`ScopaManager.displayedHand`: suit, then rank).
    static func contents(of table: ScopaTable, seat: Int) -> [Card] {
        guard table.hands.indices.contains(seat) else { return [] }
        return table.hands[seat].sorted { ($0.suit.rawValue, $0.rank.rawValue) < ($1.suit.rawValue, $1.rank.rawValue) }
    }
}
