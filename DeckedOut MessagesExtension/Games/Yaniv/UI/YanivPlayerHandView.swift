//
//  YanivPlayerHandView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// The viewer's hand fan, always sorted (SPEC §5). A tap raises a card into the discard being built, or lowers it
/// again. A card that no discard could hold together with the raised ones is dimmed; it can still be tapped, which
/// raises it too, and the button row then says the cards are not a combo. Where the order of a discard is the
/// player's to choose (a set of three or more), each raised card carries its position.
struct YanivPlayerHandView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    let cards: [YanivCard]
    let deal: Int                // the round these cards were dealt for
    let cardHeight: CGFloat
    let availableWidth: CGFloat
    let dimmedCardIDs: Set<Int>  // no discard holds this card together with the raised ones
    let hiddenCardIDs: Set<Int>  // in flight
    var selectedCardIDs: Set<Int> = [] // raised, part of the combo being built
    var layOrder: [Int: Int] = [:]     // card id → where it will lie, from 1, when the order is the player's to choose
    let onAnchor: (Int, CribbageCardAnchor) -> Void
    let onTap: (YanivCard) -> Void

    static let lift: CGFloat = 16 // headroom inside the frame for the fan's arc and a raised card
    private static let selectedRise: CGFloat = 16 // how far a raised card rises

    private var cardWidth: CGFloat { cardHeight * 0.7 }
    private var spacing: CGFloat {
        guard cards.count > 1 else { return 0 }
        let comfortable = max(cardWidth * 0.5, min(44, cardWidth)) - cardWidth // about half of each card showing, and never less than a finger's width
        let fitting = (availableWidth - cardWidth) / CGFloat(cards.count - 1) - cardWidth
        return min(comfortable, fitting)
    }

    /// Where a raised card's number sits: under the corner index, the enlarged one too, by the edge that no
    /// neighbour ever covers.
    private var badgeOffset: CGSize { CGSize(width: cardHeight * 0.03, height: cardHeight * 0.48) }

    var body: some View {
        YanivDealt(deal: deal) { isDealing in
            HStack(spacing: spacing) {
                ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                    let centerOffset = Double(cards.count - 1) / 2.0
                    let angle = Angle.degrees((Double(index) - centerOffset) * 2.5)
                    let isDimmed = dimmedCardIDs.contains(card.id)
                    let isSelected = selectedCardIDs.contains(card.id)
                    let yOffset = CGFloat(abs((Double(index) - centerOffset) * 3)) - (isSelected ? Self.selectedRise : 0)

                    CardView(frontImage: card.imageName, cardHeight: cardHeight)
                        .frame(width: cardWidth, height: cardHeight)
                        .brightness(isDimmed ? -0.25 : 0)
                        .overlay(alignment: .topLeading) {
                            if let position = layOrder[card.id] {
                                let size = cardHeight * 0.2
                                YanivLayOrderBadge(position: position, size: size)
                                    .offset(badgeOffset)
                                    .transition(.scale.combined(with: .opacity))
                            }
                        }
                        .shadow(color: isSelected ? .white.opacity(0.6) : .black.opacity(0.25), radius: isSelected ? 9 : 5)
                        .contentShape(Rectangle()) // before the turn and the rise, so a tap lands on the card where it is drawn
                        .onTapGesture { onTap(card) }
                        .rotationEffect(angle)
                        .offset(y: yOffset)
                        .opacity(hiddenCardIDs.contains(card.id) ? 0 : 1)
                        .frame(width: cardWidth, height: cardHeight + Self.lift, alignment: .bottom)
                        .reportsCribbageAnchor(offset: CGSize(width: 0, height: Self.lift / 2 + yOffset), angle: angle, height: cardHeight) { onAnchor(card.id, $0) }
                        .modifier(CribbageDealEntrance(index: index, isDealing: isDealing)) //a drawn card lands as a flight
                        .zIndex(Double(index))

                        // Accessibility configuration: Voice Control and VoiceOver act in a single step
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text(verbatim: YanivManager.cardName(card)))
                        .accessibilityValue(accessibilityValue(isDimmed: isDimmed, isSelected: isSelected, position: layOrder[card.id]))
                        .accessibilityInputLabels(accessibilityInputLabels(for: card))
                        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                        .accessibilityAction { onTap(card) }
                }
            }
        }
        .frame(height: cardHeight + Self.lift + 12)
        .animation(.spring(response: 0.4, dampingFraction: 0.75).speed(motionSpeed), value: cards.map(\.id))
        .animation(.spring(response: 0.3, dampingFraction: 0.75).speed(motionSpeed), value: selectedCardIDs)
        .animation(.spring(response: 0.3, dampingFraction: 0.75).speed(motionSpeed), value: layOrder)
    }

    private func accessibilityValue(isDimmed: Bool, isSelected: Bool, position: Int?) -> Text {
        if let position {
            return Text("Selected, number \(position) of \(layOrder.count)", comment: "Yaniv VoiceOver value for a raised hand card in a set of three or more matching cards: where it will lie in the discard. The first and the last card are the ones the next player may take. The first %lld is the card's position, the second how many cards are raised")
        }
        if isSelected { return Text("Selected", comment: "Yaniv VoiceOver value for a hand card currently raised as part of the combo being built") }
        if isDimmed { return Text("Can't play this card", comment: "Yaniv VoiceOver value for a hand card that no discard could hold together with the cards already raised") }
        return Text(verbatim: "")
    }

    private func accessibilityInputLabels(for card: YanivCard) -> [Text] {
        let name = YanivManager.cardName(card)
        guard let base = card.card else { return [Text(verbatim: name)] }
        let bare = "\(base.rank.localizedName) \(base.suit.localizedName)"
        return [
            Text(verbatim: name),
            Text("the \(name)", comment: "Voice Control input label for a card in hand prefixed with the article 'the', e.g. 'the Queen of Hearts'"),
            Text(verbatim: bare),
        ]
    }
}
