//
//  YanivPlayerHandView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// The viewer's hand fan, always sorted (SPEC §5). A tap toggles a card's membership in the combo being built;
/// raised cards make up the current selection (wired to `toggleSelection` in Y5b). A card that would break the
/// selection's combo validity if added is dimmed but still tappable, so it answers with error feedback.
struct YanivPlayerHandView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    let cards: [YanivCard]
    let cardHeight: CGFloat
    let availableWidth: CGFloat
    let dimmedCardIDs: Set<Int>  // would break the current selection's combo validity
    let hiddenCardIDs: Set<Int>  // in flight
    var selectedCardIDs: Set<Int> = [] // raised, part of the combo being built
    let onAnchor: (Int, CribbageCardAnchor) -> Void
    let onTap: (YanivCard) -> Void

    static let lift: CGFloat = 12 // headroom inside the frame for the fan's arc
    private static let selectedRise: CGFloat = 16 // how far a raised card rises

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
                let isSelected = selectedCardIDs.contains(card.id)
                let yOffset = CGFloat(abs((Double(index) - centerOffset) * 3)) - (isSelected ? Self.selectedRise : 0)

                CardView(frontImage: card.imageName, cardHeight: cardHeight)
                    .frame(width: cardWidth, height: cardHeight)
                    .brightness(isDimmed ? -0.25 : 0)
                    .shadow(color: isSelected ? .white.opacity(0.6) : .black.opacity(0.25), radius: isSelected ? 9 : 5)
                    .rotationEffect(angle)
                    .offset(y: yOffset)
                    .opacity(hiddenCardIDs.contains(card.id) ? 0 : 1)
                    .frame(width: cardWidth, height: cardHeight + Self.lift, alignment: .bottom)
                    .reportsCribbageAnchor(offset: CGSize(width: 0, height: Self.lift / 2 + yOffset), angle: angle, height: cardHeight) { onAnchor(card.id, $0) }
                    .contentShape(Rectangle())
                    .onTapGesture { onTap(card) }
                    .modifier(CribbageDealEntrance(index: index))
                    .zIndex(Double(index))

                    // Accessibility configuration: Voice Control and VoiceOver act in a single step
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: YanivManager.cardName(card)))
                    .accessibilityValue(accessibilityValue(isDimmed: isDimmed, isSelected: isSelected))
                    .accessibilityInputLabels(accessibilityInputLabels(for: card))
                    .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { onTap(card) }
            }
        }
        .frame(height: cardHeight + Self.lift + 12)
        .animation(.spring(response: 0.4, dampingFraction: 0.75).speed(motionSpeed), value: cards.map(\.id))
        .animation(.spring(response: 0.3, dampingFraction: 0.75).speed(motionSpeed), value: selectedCardIDs)
    }

    private func accessibilityValue(isDimmed: Bool, isSelected: Bool) -> Text {
        if isSelected { return Text("Selected", comment: "Yaniv VoiceOver value for a hand card currently raised as part of the combo being built") }
        if isDimmed { return Text("Can't play this card", comment: "Yaniv VoiceOver value for a hand card that can't extend the current selection into a valid combo") }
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
