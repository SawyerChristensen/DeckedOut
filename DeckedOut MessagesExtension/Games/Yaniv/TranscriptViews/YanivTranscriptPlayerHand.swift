//
//  YanivTranscriptPlayerHand.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// The viewer's hand in a transcript bubble: face up, in the game view's order, at most `visualCap` of them
/// (a hand can grow past a standard deal via pickups) with a `+N` badge for the rest.
struct YanivTranscriptPlayerHand: View {
    let cards: [YanivCard]

    static let visualCap = 8

    // Constants tuned for the small iMessage bubble
    private let cardWidth: CGFloat = 84 //120 * 0.7
    private let cardHeight: CGFloat = 120
    private var shown: [YanivCard] { Array(cards.prefix(Self.visualCap)) }
    private var overflow: Int { max(0, cards.count - Self.visualCap) }
    private var spacing: CGFloat {
        let baseSpacing: CGFloat = -55
        guard shown.count > 5 else { return baseSpacing }
        return baseSpacing - CGFloat(shown.count - 5) * 2.0
    }
    private let fanningAngle: Double = 5.0

    var body: some View {
        HStack(spacing: spacing) {
            ForEach(Array(shown.enumerated()), id: \.offset) { index, card in
                let multiplier = Double(index) - Double(shown.count - 1) / 2.0

                CardView(frontImage: card.imageName)
                    .frame(width: cardWidth, height: cardHeight)
                    .zIndex(Double(index))
                    .rotationEffect(.degrees(multiplier * fanningAngle))
                    .offset(y: CGFloat(abs(multiplier * 5.0)))
                    .shadow(color: .black.opacity(0.15), radius: 10)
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
            }
        }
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
