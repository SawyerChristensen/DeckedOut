//
//  HeartsTranscriptPlayerHand.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// The viewer's remaining cards in a transcript bubble: face up and sorted like the game view's fan.
struct HeartsTranscriptPlayerHand: View {
    let cards: [Card]

    // Constants tuned for the small iMessage bubble
    private let cardWidth: CGFloat = 84 //120 * 0.7
    private let cardHeight: CGFloat = 120
    private var spacing: CGFloat {
        let baseSpacing: CGFloat = -55
        guard cards.count > 5 else { return baseSpacing }
        return baseSpacing - CGFloat(cards.count - 5) * 2.0
    }
    private let fanningAngle: Double = 5.0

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
            }
        }
    }

    /// One seat's hand in the order the game view shows it: suit, then rank high to low with Ace high (matches `HeartsManager.displayedPlayerHand`).
    static func contents(of table: HeartsTable, seat: Int) -> [Card] {
        guard table.hands.indices.contains(seat) else { return [] }
        func strength(_ card: Card) -> Int { card.rank == .ace ? 14 : card.rank.rawValue + 1 }
        return table.hands[seat].sorted { ($0.suit.rawValue, strength($1)) < ($1.suit.rawValue, strength($0)) }
    }
}
