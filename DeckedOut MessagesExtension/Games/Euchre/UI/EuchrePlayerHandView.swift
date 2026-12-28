//
//  EuchrePlayerHandView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// The player's fan, always sorted (5 cards, or 6 for the dealer while discarding). A tap plays the card in the play
/// phase, where the ones that would break the follow-suit rule are dimmed but still tappable so they answer with error
/// feedback, and picks the discard in the discard phase, where the chosen card is raised (SPEC §5).
/// A viewer sitting out sees the whole hand dimmed. Each deal's cards grow in one after another; the up-card a
/// dealer takes arrives by its flight and is not dealt in again.
struct EuchrePlayerHandView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    let cards: [Card]
    let dealKey: Int               // names the deal these cards are from (`EuchreManager.dealKey`)
    let cardHeight: CGFloat
    let availableWidth: CGFloat
    let dimmedCardIDs: Set<Int>    // can't be played to this trick
    let selectedCardIDs: Set<Int>  // raised: the card picked to discard
    let hiddenCardIDs: Set<Int>    // in flight
    var trumpCardIDs: Set<Int> = [] // trump this hand, the left bower included: VoiceOver says so
    let isSittingOut: Bool
    let onAnchor: (Int, CribbageCardAnchor) -> Void
    let onTap: (Card) -> Void

    static let lift: CGFloat = 12       // headroom inside the frame for the fan's arc
    static let selectionRise: CGFloat = 16 // how far a picked card lifts

    /// The deal whose cards have been dealt in here. A card that joins the same deal's hand afterwards is the
    /// up-card the dealer takes: its flight has already brought it, and it is simply there when it lands.
    @State private var dealtKey: Int? = nil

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
                let isDimmed = isSittingOut || dimmedCardIDs.contains(card.id)
                let rise = selectedCardIDs.contains(card.id) ? Self.selectionRise : 0
                let yOffset = CGFloat(abs((Double(index) - centerOffset) * 3)) - rise

                CardView(frontImage: card.imageName, cardHeight: cardHeight)
                    .frame(width: cardWidth, height: cardHeight)
                    .brightness(isDimmed ? -0.25 : 0)
                    .shadow(color: .black.opacity(0.25), radius: 5)
                    .contentShape(Rectangle())
                    .onTapGesture { onTap(card) } //before the card is turned, dropped or raised: the card under the finger is the one that answers
                    .rotationEffect(angle)
                    .offset(y: yOffset)
                    .opacity(hiddenCardIDs.contains(card.id) ? 0 : 1)
                    .frame(width: cardWidth, height: cardHeight + Self.lift + Self.selectionRise, alignment: .bottom)
                    .reportsCribbageAnchor(offset: CGSize(width: 0, height: (Self.lift + Self.selectionRise) / 2 + yOffset), angle: angle, height: cardHeight) { onAnchor(card.id, $0) }
                    .modifier(CribbageDealEntrance(index: index, isDealing: dealtKey != dealKey))
                    .transition(.asymmetric(insertion: .identity, removal: .opacity)) //nothing fades in: a dealt card grows in by its entrance, a flown one is already on its spot
                    .zIndex(Double(index))

                    // Accessibility configuration: Voice Control and VoiceOver act in a single step
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: EuchreManager.cardName(card)))
                    .accessibilityValue(Text(verbatim: accessibilityValue(isTrump: trumpCardIDs.contains(card.id), isDimmed: isDimmed, isSelected: rise > 0)))
                    .accessibilityInputLabels(accessibilityInputLabels(for: card))
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { onTap(card) }
            }
        }
        .onAppear {
            // After this pass, so the cards already here get their entrance and nothing that comes later does.
            let dealt = dealKey
            DispatchQueue.main.async { dealtKey = dealt }
        }
        .id(dealKey) //a new deal is a new fan: every card grows in again, one this seat held in the last hand too
        .frame(height: cardHeight + Self.lift + Self.selectionRise + 12)
        .animation(.spring(response: 0.4, dampingFraction: 0.75).speed(motionSpeed), value: cards.map(\.id))
        .animation(.spring(response: 0.3, dampingFraction: 0.8).speed(motionSpeed), value: selectedCardIDs)
    }

    /// "Trump", then "Selected" or "Can't play this card": what a sighted player reads from the suit, the lift and the dimming.
    private func accessibilityValue(isTrump: Bool, isDimmed: Bool, isSelected: Bool) -> String {
        var parts: [String] = []
        if isTrump { parts.append(String(localized: "Trump", comment: "Euchre VoiceOver value for a card in hand that belongs to the trump suit this hand, the left bower included")) }
        if isSelected {
            parts.append(String(localized: "Selected", comment: "Euchre VoiceOver value for the card picked to discard"))
        } else if isDimmed {
            parts.append(String(localized: "Can't play this card", comment: "Euchre VoiceOver value for a card in hand that isn't allowed on the current trick"))
        }
        return parts.joined(separator: ", ")
    }

    private func accessibilityInputLabels(for card: Card) -> [Text] {
        let rank = card.rank.localizedName
        let suit = card.suit.localizedName
        let base = EuchreManager.cardName(card)
        let bare = "\(rank) \(suit)"
        return [
            Text(verbatim: base),
            Text("the \(base)", comment: "Voice Control input label for a card in hand prefixed with the article 'the', e.g. 'the Queen of Hearts'"),
            Text(verbatim: bare),
        ]
    }
}
