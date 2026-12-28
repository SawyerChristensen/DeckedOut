//
//  WhotTranscriptPlayerHand.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// The viewer's hand in a transcript bubble: face up, sorted like the game view, at most `visualCap` of them
/// (a hand grows with every draw) with a `+N` badge for the rest.
struct WhotTranscriptPlayerHand: View {
    let cards: [WhotCard]

    static let visualCap = 8

    // Constants tuned for the small iMessage bubble
    private let cardHeight: CGFloat = 120
    private var shown: [WhotCard] { Array(cards.prefix(Self.visualCap)) }
    private var overflow: Int { max(0, cards.count - Self.visualCap) }
    private var spacing: CGFloat {
        let baseSpacing: CGFloat = -55
        guard shown.count > 5 else { return baseSpacing }
        return baseSpacing - CGFloat(shown.count - 5) * 2.0
    }
    private let fanningAngle: Double = 5.0

    /// Whether the cards are in the bubble yet.
    @State private var isDealt = false

    var body: some View {
        HStack(spacing: spacing) {
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, card in
                let multiplier = Double(index) - Double(shown.count - 1) / 2.0

                WhotCardFaceView(card: card, cardHeight: cardHeight)
                    .zIndex(Double(index))
                    .rotationEffect(.degrees(multiplier * fanningAngle))
                    .offset(y: CGFloat(abs(multiplier * 5.0)))
                    .shadow(color: .black.opacity(0.15), radius: 10)
                    .dealtIn(isDealt, index: index, count: shown.count, fromMiddle: multiplier * (cardHeight * 0.7 + spacing), lean: multiplier * fanningAngle)
            }
        }
        .overlay(alignment: .topTrailing) {
            if overflow > 0 {
                Text(verbatim: "+\(overflow)")
                    .font(.system(.subheadline, design: .serif, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(.black.opacity(0.45)))
                    .zIndex(100)
                    .opacity(isDealt ? 1 : 0) //counts what the hand has no room for, once there is a hand
            }
        }
        .environment(\.layoutDirection, .leftToRight) // a fan overlaps left to right so every card's corner shows; mirrored, each card would cover the next one's
        .dealsIn($isDealt, count: shown.count)
    }

    /// The viewer's cards, sorted like `WhotManager.displayedHand`: suit (a Whot card sorts last), then number.
    static func contents(of table: WhotTable, seat: Int) -> [WhotCard] {
        guard table.hands.indices.contains(seat) else { return [] }
        return table.hands[seat].sorted {
            ($0.suit?.rawValue ?? Int.max, $0.number) < ($1.suit?.rawValue ?? Int.max, $1.number)
        }
    }
}
