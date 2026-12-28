//
//  IdiotTranscriptPlayerHand.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/28/26.
//

import SwiftUI

/// The viewer's playable cards in a transcript bubble: face up, in the game view's order, at most `visualCap` of them
/// (a hand grows with every pick-up) with a `+N` badge for the rest. The face-down cards a player is left with at
/// the end are drawn as backs.
struct IdiotTranscriptPlayerHand: View {
    let cards: [Card]
    var isFaceDown: Bool = false

    static let visualCap = 8

    // Constants tuned for the small iMessage bubble
    private let cardWidth: CGFloat = 84 //120 * 0.7
    private let cardHeight: CGFloat = 120
    private var shown: [Card] { Array(cards.prefix(Self.visualCap)) }
    private var overflow: Int { max(0, cards.count - Self.visualCap) }
    private let fanningAngle: Double = 5.0
    /// How far apart the cards lie: 29 points, or in a fuller fan what keeps its turned end cards inside the
    /// narrowest bubble (260 points), with a little felt beside them.
    private var step: CGFloat {
        guard shown.count > 1 else { return 0 }
        let fromCentre = CGFloat(shown.count - 1) / 2
        let turn = Angle.degrees(Double(fromCentre) * fanningAngle).radians
        let endCard = (cardWidth * CGFloat(cos(turn)) + cardHeight * CGFloat(sin(turn))) / 2
        return min(29, (126 - endCard) / fromCentre)
    }

    /// Whether the cards are in the bubble yet.
    @State private var isDealt = false

    var body: some View {
        HStack(spacing: step - cardWidth) {
            ForEach(Array(shown.enumerated()), id: \.offset) { index, card in
                let multiplier = Double(index) - Double(shown.count - 1) / 2.0

                CardView(frontImage: card.imageName, rotation: isFaceDown ? 180 : 0)
                    .frame(width: cardWidth, height: cardHeight)
                    .zIndex(Double(index))
                    .rotationEffect(.degrees(multiplier * fanningAngle))
                    .offset(y: CGFloat(abs(multiplier * 5.0)))
                    .shadow(color: .black.opacity(0.15), radius: 10)
                    .dealtIn(isDealt, index: index, count: shown.count, fromMiddle: multiplier * step, lean: multiplier * fanningAngle)
            }
        }
        .overlay(alignment: .topTrailing) {
            if overflow > 0 {
                Text(verbatim: "+\(overflow)")
                    .font(.system(.subheadline, design: .serif, weight: .bold))
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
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

    /// The cards the viewer can act on, in the order the game view shows them (ace high, as `IdiotManager.sorted` has them):
    /// the hand, or the face-up cards once the hand is gone. While swapping it is the hand alone: the face-up cards
    /// lie on the table, and a fan of all six would read as a six-card hand.
    static func contents(of table: IdiotTable, seat: Int) -> [Card] {
        guard table.hands.indices.contains(seat), table.faceUp.indices.contains(seat) else { return [] }
        switch table.phase {
        case .swapping:
            return IdiotManager.sorted(table.hands[seat])
        case .playing:
            switch table.zoneInPlay(forSeat: seat) {
            case .hand?:   return IdiotManager.sorted(table.hands[seat])
            case .faceUp?: return IdiotManager.sorted(table.faceUp[seat])
            default:       return [] //blind cards, or out of the game: no faces to show
            }
        case .gameOver:
            return []
        }
    }
}
