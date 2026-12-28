//
//  SpadesPlayerHandView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// The player's fan, always sorted. A tap plays the card; the ones that would break the follow-suit or
/// spades-not-broken rules are dimmed but still tappable, so they answer with error feedback (SPEC §5.1).
/// The cards overlap, and a tap goes to the one drawn on top where it lands.
struct SpadesPlayerHandView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    let cards: [Card]
    let cardHeight: CGFloat
    let availableWidth: CGFloat
    let dimmedCardIDs: Set<Int>  // can't be played to this trick
    let hiddenCardIDs: Set<Int>  // in flight
    let onAnchor: (Int, CribbageCardAnchor) -> Void
    let onTap: (Card) -> Void

    static let lift: CGFloat = 12 // headroom inside the frame for the fan's arc

    private var cardWidth: CGFloat { cardHeight * 0.7 }
    private var spacing: CGFloat {
        guard cards.count > 1 else { return 0 }
        let comfortable = -cardWidth * 0.5 // about half of each card showing
        let fitting = (availableWidth - cardWidth) / CGFloat(cards.count - 1) - cardWidth
        return min(comfortable, fitting)
    }

    var body: some View {
        HStack(spacing: spacing) {
            ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                let centerOffset = Double(cards.count - 1) / 2.0
                let angle = Angle.degrees((Double(index) - centerOffset) * 2.5)
                let isDimmed = dimmedCardIDs.contains(card.id)
                let yOffset = CGFloat(abs((Double(index) - centerOffset) * 3))

                CardView(frontImage: card.imageName, cardHeight: cardHeight)
                    .frame(width: cardWidth, height: cardHeight)
                    .brightness(isDimmed ? -0.25 : 0)
                    .shadow(color: .black.opacity(0.25), radius: 5)
                    .contentShape(Rectangle()) //taken before the card is turned and dropped, so a tap lands on the card drawn under it
                    .onTapGesture { onTap(card) }
                    .rotationEffect(angle)
                    .offset(y: yOffset)
                    .opacity(hiddenCardIDs.contains(card.id) ? 0 : 1)
                    .frame(width: cardWidth, height: cardHeight + Self.lift, alignment: .bottom)
                    .reportsCribbageAnchor(offset: CGSize(width: 0, height: Self.lift / 2 + yOffset), angle: angle, height: cardHeight) { onAnchor(card.id, $0) }
                    .modifier(CribbageDealEntrance(index: index))
                    .zIndex(Double(index))

                    // Accessibility configuration: Voice Control and VoiceOver act in a single step
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: SpadesManager.cardName(card)))
                    .accessibilityValue(isDimmed
                        ? Text("Can't play this card", comment: "Spades VoiceOver value for a card in hand that isn't allowed on the current trick")
                        : Text(verbatim: ""))
                    .accessibilityInputLabels(accessibilityInputLabels(for: card))
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { onTap(card) }
            }
        }
        .frame(height: cardHeight + Self.lift + 12)
        .animation(.spring(response: 0.4, dampingFraction: 0.75).speed(motionSpeed), value: cards.map(\.id))
    }

    private func accessibilityInputLabels(for card: Card) -> [Text] {
        let rank = card.rank.localizedName
        let suit = card.suit.localizedName
        let base = SpadesManager.cardName(card)
        let bare = "\(rank) \(suit)"
        return [
            Text(verbatim: base),
            Text("the \(base)", comment: "Voice Control input label for a card in hand prefixed with the article 'the', e.g. 'the Queen of Hearts'"),
            Text(verbatim: bare),
        ]
    }
}
