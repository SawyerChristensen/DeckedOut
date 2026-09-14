//
//  CribbageTranscriptPlayerHand.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/11/26.
//

import SwiftUI

/// The viewer's cards in a transcript bubble: face up, with already-played cards dimmed. No letter flip,
/// so which cards are spent stays readable (SPEC A24).
struct CribbageTranscriptPlayerHand: View {
    let cards: [Card]
    var dimmedCardIDs: Set<Int> = []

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
                    .brightness(dimmedCardIDs.contains(card.id) ? -0.3 : 0)
                    .zIndex(Double(index))
                    .rotationEffect(.degrees(multiplier * fanningAngle))
                    .offset(y: CGFloat(abs(multiplier * 5.0)))
                    .shadow(color: .black.opacity(0.15), radius: 10)
            }
        }
    }

    /// What a seat's transcript hand shows: the cards still held while discarding, or the kept four during the play with the played ones dimmed.
    static func contents(of table: CribbageTable, seat: Int) -> (cards: [Card], dimmed: Set<Int>) {
        guard table.hands.indices.contains(seat) else { return ([], []) }
        if table.phase == .discarding || table.keptHands[seat].isEmpty {
            return (table.hands[seat], [])
        }
        return (table.keptHands[seat], Set(table.playedCards[seat].map(\.id)))
    }
}
