//
//  EuchreTranscriptPlayerHand.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// The cards in a transcript bubble, face up: the viewer's remaining hand, sorted like the game view's fan, or for
/// someone with none to play the cards lying on the table (`EuchreTranscriptV2.shownCards`).
struct EuchreTranscriptPlayerHand: View {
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

    /// One seat's hand in the order the game view shows it (matches `EuchreManager.displayedPlayerHand`): suit, then rank
    /// high to low with Ace high; once trump is named the trump suit comes first and the left bower sorts with it.
    static func contents(of table: EuchreTable, seat: Int) -> [Card] {
        guard table.hands.indices.contains(seat) else { return [] }
        func suitOrder(_ card: Card) -> Int {
            let suit = table.effectiveSuit(of: card)
            return suit == table.trump ? -1 : suit.rawValue
        }
        func strength(_ card: Card) -> Int {
            guard let trump = table.trump else { return EuchreTable.euchreStrength(card.rank) }
            if EuchreTable.isRightBower(card, trump: trump) { return 100 }
            if EuchreTable.isLeftBower(card, trump: trump) { return 99 }
            return EuchreTable.euchreStrength(card.rank)
        }
        return table.hands[seat].sorted { (suitOrder($0), strength($1)) < (suitOrder($1), strength($0)) }
    }
}
