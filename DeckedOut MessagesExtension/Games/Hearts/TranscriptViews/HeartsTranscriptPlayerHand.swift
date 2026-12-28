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
        return baseSpacing - CGFloat(cards.count - 5) * 2.0
    }

    // Letter faces (`CardFace`) carry a rank as wide as a third of the card, or of 64 pt on a card wider than that. A
    // painted card's small index shows whole in the 13 pt a full hand leaves it here, a letter doesn't: those cards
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

    /// A few cards fan at 5 degrees each. A fuller hand shares one spread between them, so the end cards of a full
    /// 13 don't tip (and drop) out of the bubble's hand area.
    private var fanningAngle: Double { min(5.0, 34.0 / Double(max(cards.count - 1, 1))) }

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
        .environment(\.layoutDirection, .leftToRight) // a fan overlaps left to right so every card's corner shows; mirrored, each card would cover the next one's
        .dealsIn($isDealt, count: cards.count)
    }

    /// One seat's hand in the order the game view shows it: suit, then rank high to low with Ace high (`HeartsManager.sorted`).
    static func contents(of table: HeartsTable, seat: Int) -> [Card] {
        guard table.hands.indices.contains(seat) else { return [] }
        return HeartsManager.sorted(table.hands[seat])
    }
}
