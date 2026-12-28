//
//  YanivTranscriptPlayerHand.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// The viewer's hand in a transcript bubble: face up, in the game view's order. A Yaniv hand is five cards at most.
struct YanivTranscriptPlayerHand: View {
    let cards: [YanivCard]

    // Constants tuned for the small iMessage bubble
    private let cardWidth: CGFloat = 84 //120 * 0.7
    private let cardHeight: CGFloat = 120
    private let spacing: CGFloat = -55
    private let fanningAngle: Double = 5.0

    /// Whether the cards are in the bubble yet.
    @State private var isDealt = false

    var body: some View {
        HStack(spacing: spacing) {
            ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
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

    /// The viewer's cards in the order the game view shows them (`YanivManager.displayedHand`: suit then rank, jokers last).
    static func contents(of table: YanivTable, seat: Int) -> [YanivCard] {
        guard table.hands.indices.contains(seat) else { return [] }
        return table.hands[seat].sorted {
            let lhs = $0.card, rhs = $1.card
            return (lhs == nil ? 1 : 0, lhs?.suit.rawValue ?? 0, lhs?.rank.rawValue ?? 0) < (rhs == nil ? 1 : 0, rhs?.suit.rawValue ?? 0, rhs?.rank.rawValue ?? 0)
        }
    }
}
