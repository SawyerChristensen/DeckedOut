//
//  WhotPlayerHandView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// The viewer's hand fan, always sorted (SPEC §5). A tap raises a legal card; illegal cards are dimmed but still
/// tappable, so they answer with error feedback, exactly like every other game's hand view. Confirming the raised
/// card (and the Whot suit picker) is W5b's `WhotModeBarView`/`WhotSuitPickerView`.
struct WhotPlayerHandView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    let cards: [WhotCard]
    let cardHeight: CGFloat
    let availableWidth: CGFloat
    let dimmedCardIDs: Set<Int>  // can't be played right now
    var selectedCardIDs: Set<Int> = [] // raised to play
    var hiddenCardIDs: Set<Int> = []   // in flight (W5c)
    let onAnchor: (Int, CribbageCardAnchor) -> Void
    let onTap: (WhotCard) -> Void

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

                WhotCardFaceView(card: card, cardHeight: cardHeight)
                    .brightness(isDimmed ? -0.25 : 0)
                    .shadow(color: .black.opacity(0.25), radius: 5)
                    .rotationEffect(angle)
                    .offset(y: yOffset)
                    .frame(width: cardWidth, height: cardHeight + Self.lift, alignment: .bottom)
                    .reportsCribbageAnchor(offset: CGSize(width: 0, height: Self.lift / 2 + yOffset), angle: angle, height: cardHeight) { onAnchor(card.id, $0) }
                    .contentShape(Rectangle())
                    .onTapGesture { onTap(card) }
                    .modifier(CribbageDealEntrance(index: index))
                    .zIndex(Double(index))

                    // Accessibility configuration: Voice Control and VoiceOver act in a single step
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: WhotManager.cardName(card)))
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
        if isSelected { return Text("Selected", comment: "Whot VoiceOver value for the hand card currently raised to play") }
        if isDimmed { return Text("Can't play this card", comment: "Whot VoiceOver value for a hand card that isn't allowed on the current pile") }
        return Text(verbatim: "")
    }

    private func accessibilityInputLabels(for card: WhotCard) -> [Text] {
        let base = WhotManager.cardName(card)
        return [
            Text(verbatim: base),
            Text("the \(base)", comment: "Voice Control input label for a card in hand prefixed with the article 'the', e.g. 'the Circle 4'")
        ]
    }
}
