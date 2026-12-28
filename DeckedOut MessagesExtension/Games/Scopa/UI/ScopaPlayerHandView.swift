//
//  ScopaPlayerHandView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/28/26.
//

import SwiftUI

/// The player's hand of up to three cards, always sorted. Three cards never need to overlap, so it is a plain row
/// with a slight arc. Tapping picks a card and it lifts.
struct ScopaPlayerHandView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    let cards: [Card]
    let dealKey: Int             // names the deal these cards are from (`ScopaManager.dealKey`)
    let cardHeight: CGFloat
    let selectedCardID: Int?
    let hiddenCardIDs: Set<Int>  // in flight
    let onAnchor: (Int, CribbageCardAnchor) -> Void
    let onTap: (Card) -> Void

    static let lift: CGFloat = 12 // headroom inside the frame for the arc and the selected card's rise

    private var cardWidth: CGFloat { cardHeight * 0.7 }

    var body: some View {
        HStack(spacing: -cardWidth * 0.12) {
            ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                let centerOffset = Double(cards.count - 1) / 2.0
                let angle = Angle.degrees((Double(index) - centerOffset) * 2.5)
                let isSelected = selectedCardID == card.id
                let yOffset = CGFloat(abs((Double(index) - centerOffset) * 3)) - (isSelected ? Self.lift : 0)

                CardView(frontImage: card.imageName, cardHeight: cardHeight)
                    .frame(width: cardWidth, height: cardHeight)
                    .modifier(ScopaValueBadge(card: card, cardHeight: cardHeight))
                    .shadow(color: isSelected ? .white.opacity(0.6) : .black.opacity(0.25), radius: isSelected ? 9 : 5)
                    .contentShape(Rectangle()) //taken before the card is turned, dropped or raised, so a tap lands on the card drawn under it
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
                    .accessibilityLabel(Text(verbatim: ScopaManager.spokenCardName(card)))
                    .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { onTap(card) }
                    .accessibilityInputLabels([Text(verbatim: ScopaManager.cardName(card))])
            }
        }
        .id(dealKey) //a new deal is a new hand: every card grows in again, one this seat held in an earlier deal too
        .frame(height: cardHeight + Self.lift + 12)
        .animation(.spring(response: 0.4, dampingFraction: 0.75).speed(motionSpeed), value: cards.map(\.id))
        .animation(.spring(response: 0.3, dampingFraction: 0.7).speed(motionSpeed), value: selectedCardID)
    }
}
