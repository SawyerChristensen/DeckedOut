//
//  IdiotTranscriptPlayerHand.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/28/26.
//

import SwiftUI

/// The viewer's playable cards in a transcript bubble: face up, in the game view's order, at most `visualCap` of them
/// (a hand grows with every pick-up) with a `+N` badge for the rest.
struct IdiotTranscriptPlayerHand: View {
    let cards: [Card]

    static let visualCap = 8

    // Constants tuned for the small iMessage bubble
    private let cardWidth: CGFloat = 84 //120 * 0.7
    private let cardHeight: CGFloat = 120
    private var shown: [Card] { Array(cards.prefix(Self.visualCap)) }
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

    /// The cards the viewer can act on, in the order the game view shows them (ace high, matching `IdiotManager.displayedPlayerHand`):
    /// the hand, or the face-up cards once the hand is gone. While swapping, the hand followed by the face-up cards.
    static func contents(of table: IdiotTable, seat: Int) -> [Card] {
        guard table.hands.indices.contains(seat), table.faceUp.indices.contains(seat) else { return [] }
        func sorted(_ cards: [Card]) -> [Card] {
            cards.sorted { (idiotStrength($0.rank), $0.suit.rawValue) < (idiotStrength($1.rank), $1.suit.rawValue) }
        }
        switch table.phase {
        case .swapping:
            return sorted(table.hands[seat]) + sorted(table.faceUp[seat])
        case .playing:
            switch table.zoneInPlay(forSeat: seat) {
            case .hand?:   return sorted(table.hands[seat])
            case .faceUp?: return sorted(table.faceUp[seat])
            default:       return [] //blind cards, or out of the game: nothing to show
            }
        case .gameOver:
            return []
        }
    }
}
