//
//  SpadesTranscriptPlayerHand.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// The viewer's remaining cards in a transcript bubble: face up and sorted like the game view's fan.
struct SpadesTranscriptPlayerHand: View {
    let cards: [Card]
    let availableWidth: CGFloat // the bubble's

    @ObservedObject private var theme = CurrentTheme.shared

    // Constants tuned for the small iMessage bubble
    private static let fullWidth: CGFloat = 84 //120 * 0.7
    private var cardWidth: CGFloat { showsLetters ? letterCardWidth : Self.fullWidth }
    private var cardHeight: CGFloat { cardWidth / 0.7 }
    private var spacing: CGFloat {
        guard !showsLetters else { return letterStride - cardWidth }
        let baseSpacing: CGFloat = -55
        guard cards.count > 5 else { return baseSpacing }
        return baseSpacing - CGFloat(cards.count - 5) * 2.2
    }

    // Letter faces (`CardFace`) carry a rank as wide as a third of the card, or of 64 pt on a card wider than that. A
    // painted card's small index shows whole in the 11 pt a full hand leaves it here, a letter doesn't: those cards
    // take the bubble's whole width and get smaller as the hand gets fuller, so that each one's rank can be read.
    private var showsLetters: Bool { theme.drawsFronts }
    private static let rankShare: CGFloat = 0.36
    private var gaps: CGFloat { CGFloat(max(cards.count - 1, 1)) }
    private var room: CGFloat { availableWidth - 22 } //the turned end cards reach further out than the row they stand in
    private var letterCardWidth: CGFloat {
        let largest = max(room / (1 + Self.rankShare * gaps), room - Self.rankShare * 64 * gaps)
        return min(Self.fullWidth, max(30, largest))
    }
    private var letterStride: CGFloat { min(Self.fullWidth - 55, (room - letterCardWidth) / gaps) }

    /// Five degrees a card, as the smaller hands of other games fan, until the whole fan would open past 36 degrees:
    /// a full hand of thirteen is flattened to that, so its outer cards don't swing out of the bubble.
    private var fanningAngle: Double {
        guard cards.count > 1 else { return 0 }
        return min(5.0, 36.0 / Double(cards.count - 1))
    }

    /// Whether the cards are in the bubble yet.
    @State private var isDealt = false

    var body: some View {
        HStack(spacing: spacing) {
            ForEach(Array(cards.enumerated()), id: \.offset) { index, card in
                let multiplier = Double(index) - Double(cards.count - 1) / 2.0

                CardView(frontImage: card.imageName, cardHeight: cardHeight)
                    .frame(width: cardWidth, height: cardHeight)
                    .zIndex(Double(index))
                    .rotationEffect(.degrees(multiplier * fanningAngle))
                    .offset(y: CGFloat(abs(multiplier * fanningAngle)))
                    .shadow(color: .black.opacity(0.15), radius: 10)
                    .dealtIn(isDealt, index: index, count: cards.count, fromMiddle: multiplier * (cardWidth + spacing), lean: multiplier * fanningAngle)
            }
        }
        .environment(\.layoutDirection, .leftToRight) //fanned to show the cards' upright corners
        .dealsIn($isDealt, count: cards.count)
    }

    /// One seat's hand in the order the game view shows it: suit, then rank high to low with Ace high.
    static func contents(of table: SpadesTable, seat: Int) -> [Card] {
        guard table.hands.indices.contains(seat) else { return [] }
        func strength(_ card: Card) -> Int { card.rank == .ace ? 13 : card.rank.rawValue }
        return table.hands[seat].sorted { ($0.suit.rawValue, strength($1)) < ($1.suit.rawValue, strength($0)) }
    }
}
