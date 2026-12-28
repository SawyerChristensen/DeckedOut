//
//  HeartsPlayerHandView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// The player's fan, always sorted. A tap plays the card (or, while passing, raises it toward the pass); the ones that
/// would break the follow-suit or hearts-not-broken rules are dimmed but still tappable, so they answer with error
/// feedback and a hint in the utility row (SPEC §5.1). Cards that arrived in the pass stand a little proud of the
/// fan, with a marker on their top edge, until the first trick is done.
struct HeartsPlayerHandView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    let cards: [Card]
    let dealKey: Int             // the hand being played: each one is a deal of its own
    let cardHeight: CGFloat
    let availableWidth: CGFloat
    let dimmedCardIDs: Set<Int>  // can't be played to this trick
    let hiddenCardIDs: Set<Int>  // in flight
    var newCardIDs: Set<Int> = [] // received in this hand's exchange
    var selectedCardIDs: Set<Int> = [] // raised for the pass
    let onAnchor: (Int, CribbageCardAnchor) -> Void
    let onTap: (Card) -> Void

    /// The deal whose cards have had their entrance. The three that come in the pass join a hand that has been
    /// dealt: they are simply there as the exchange lands. Growing them in as well, each later by its place in the
    /// fan, would bring them in as a second deal, well after the cards they were swapped for had gone.
    @State private var dealtKey: Int? = nil

    static let lift: CGFloat = 12 // headroom inside the frame for the fan's arc
    private static let selectedRise: CGFloat = 16 // how far a card picked for the pass rises
    private static let receivedRise: CGFloat = 8  // how far a card that came in the pass stands out of the fan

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
                let isNew = newCardIDs.contains(card.id)
                let yOffset = CGFloat(abs((Double(index) - centerOffset) * 3)) - (isSelected ? Self.selectedRise : (isNew ? Self.receivedRise : 0))

                CardView(frontImage: card.imageName, cardHeight: cardHeight)
                    .frame(width: cardWidth, height: cardHeight)
                    .brightness(isDimmed ? -0.25 : 0)
                    .overlay(alignment: .topLeading) { if isNew { newMarker } } //inside the rotation, so it rides the card's own corner
                    .shadow(color: .black.opacity(0.25), radius: 5)
                    .contentShape(Rectangle())
                    .onTapGesture { onTap(card) } //taken before the card is turned, dropped or raised, so a tap lands on the card drawn under it
                    .rotationEffect(angle)
                    .offset(y: yOffset)
                    .opacity(hiddenCardIDs.contains(card.id) ? 0 : 1)
                    .frame(width: cardWidth, height: cardHeight + Self.lift, alignment: .bottom)
                    .reportsCribbageAnchor(offset: CGSize(width: 0, height: Self.lift / 2 + yOffset), angle: angle, height: cardHeight) { onAnchor(card.id, $0) }
                    .modifier(CribbageDealEntrance(index: index, isDealing: dealtKey != dealKey))
                    .zIndex(Double(index))

                    // Accessibility configuration: Voice Control and VoiceOver act in a single step
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: HeartsManager.cardName(card)))
                    .accessibilityValue(Text(verbatim: accessibilityValue(isNew: isNew, isDimmed: isDimmed, isSelected: isSelected)))
                    .accessibilityInputLabels(accessibilityInputLabels(for: card))
                    .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { onTap(card) }
            }
        }
        .frame(height: cardHeight + Self.lift + 12)
        .animation(.spring(response: 0.4, dampingFraction: 0.75).speed(motionSpeed), value: cards.map(\.id))
        .animation(.spring(response: 0.3, dampingFraction: 0.75).speed(motionSpeed), value: selectedCardIDs)
        .animation(.spring(response: 0.3, dampingFraction: 0.75).speed(motionSpeed), value: newCardIDs)
        .onAppear { markDealt(dealKey) }
        .onChange(of: dealKey) { _, key in markDealt(key) }
    }

    /// After this pass, so the cards of the deal that is on screen now get their entrance and none that comes later in it does.
    private func markDealt(_ key: Int) {
        DispatchQueue.main.async { dealtKey = key }
    }

    /// A tab on the card's top edge, over the strip of it the next card leaves showing: a full hand shows about a
    /// quarter of each card, so anything nearer the middle would be covered on every card but the last.
    private var newMarker: some View {
        let size = cardWidth * 0.15
        return Circle()
            .fill(Color.winYellow)
            .overlay(Circle().stroke(Color.black.opacity(0.45), lineWidth: 1))
            .frame(width: size, height: size)
            .offset(x: cardWidth * 0.04, y: -size * 0.6)
            .accessibilityHidden(true)
    }

    private func accessibilityValue(isNew: Bool, isDimmed: Bool, isSelected: Bool) -> String {
        var parts: [String] = []
        if isSelected {
            parts.append(String(localized: "Selected to pass", comment: "Hearts VoiceOver value for a card in hand that is raised to be passed to another player"))
        }
        if isNew {
            parts.append(String(localized: "Received in the pass", comment: "Hearts VoiceOver value for a card in hand that came from another player in the pass"))
        }
        if isDimmed {
            parts.append(String(localized: "Can't play this card", comment: "Hearts VoiceOver value for a card in hand that isn't allowed on the current trick"))
        }
        return HeartsManager.listed(parts)
    }

    private func accessibilityInputLabels(for card: Card) -> [Text] {
        let rank = card.rank.localizedName
        let suit = card.suit.localizedName
        let base = HeartsManager.cardName(card)
        let bare = "\(rank) \(suit)"
        return [
            Text(verbatim: base),
            Text("the \(base)", comment: "Voice Control input label for a card in hand prefixed with the article 'the', e.g. 'the Queen of Hearts'"),
            Text(verbatim: bare),
        ]
    }
}
