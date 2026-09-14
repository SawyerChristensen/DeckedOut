//
//  CribbagePlayerHandView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/11/26.
//

import SwiftUI

/// The player's fan. Taps pick crib cards while discarding and raise-then-play during the play (SPEC A17); the game view decides which.
struct CribbagePlayerHandView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    let cards: [Card]
    let cardHeight: CGFloat
    let availableWidth: CGFloat
    let raisedCardIDs: Set<Int>  // crib picks, or the card raised to play
    let dimmedCardIDs: Set<Int>  // can't be played on the current count
    let hiddenCardIDs: Set<Int>  // in flight
    let onTap: (Card) -> Void
    let onAccessibilityActivate: (Card) -> Void
    let onAnchor: (Int, CribbageCardAnchor) -> Void

    static let raise: CGFloat = 22

    private var cardWidth: CGFloat { cardHeight * 0.7 }
    private var spacing: CGFloat {
        guard cards.count > 1 else { return 0 }
        let comfortable = -cardWidth * 0.52 // ~48% of each card showing: plenty to aim a tap at
        let fitting = (availableWidth - cardWidth) / CGFloat(cards.count - 1) - cardWidth
        return min(comfortable, fitting)
    }

    var body: some View {
        HStack(spacing: spacing) {
            ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                let centerOffset = Double(cards.count - 1) / 2.0
                let angle = Angle.degrees((Double(index) - centerOffset) * 4) // fanningAngle = 4
                let isRaised = raisedCardIDs.contains(card.id)
                let isDimmed = dimmedCardIDs.contains(card.id)
                let yOffset = CGFloat(abs((Double(index) - centerOffset) * 5)) - (isRaised ? Self.raise : 0) // fanningOffset = 5

                CardView(frontImage: card.imageName, cardHeight: cardHeight)
                    .frame(width: cardWidth, height: cardHeight)
                    .brightness(isDimmed ? -0.25 : 0)
                    .shadow(color: isRaised ? .white.opacity(0.9) : .black.opacity(0.25), radius: isRaised ? 10 : 5)
                    .rotationEffect(angle)
                    .offset(y: yOffset)
                    .opacity(hiddenCardIDs.contains(card.id) ? 0 : 1)
                    .frame(width: cardWidth, height: cardHeight + Self.raise, alignment: .bottom) // the raise stays inside the frame (SPEC A15)
                    .reportsCribbageAnchor(offset: CGSize(width: 0, height: Self.raise / 2 + yOffset), angle: angle, height: cardHeight) { onAnchor(card.id, $0) }
                    .contentShape(Rectangle())
                    .onTapGesture { onTap(card) }
                    .animation(.spring(response: 0.3, dampingFraction: 0.7).speed(motionSpeed), value: isRaised)
                    .modifier(CribbageDealEntrance(index: index))
                    .zIndex(Double(index))

                    // Accessibility configuration: Voice Control and VoiceOver act in a single step
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: CribbageManager.cardName(card)))
                    .accessibilityValue(isDimmed
                        ? Text("Can't play, the count would go over 31", comment: "Cribbage VoiceOver value for a card in hand that can't be played on the current count")
                        : Text(verbatim: ""))
                    .accessibilityInputLabels(accessibilityInputLabels(for: card))
                    .accessibilityAddTraits(isRaised ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { onAccessibilityActivate(card) }
            }
        }
        .frame(height: cardHeight + Self.raise + 12)
        .animation(.spring(response: 0.4, dampingFraction: 0.75).speed(motionSpeed), value: cards.map(\.id))
    }

    private func accessibilityInputLabels(for card: Card) -> [Text] {
        let rank = card.rank.localizedName
        let suit = card.suit.localizedName
        let base = CribbageManager.cardName(card)
        let bare = "\(rank) \(suit)"
        return [
            Text(verbatim: base),
            Text("the \(base)", comment: "Voice Control input label for a card in hand prefixed with the article 'the', e.g. 'the Queen of Hearts'"),
            Text(verbatim: bare),
        ]
    }
}
