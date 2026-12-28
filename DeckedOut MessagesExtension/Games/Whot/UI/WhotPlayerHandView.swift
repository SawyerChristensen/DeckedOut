//
//  WhotPlayerHandView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// The viewer's hand, always sorted. A tap raises a legal card and a second tap lowers it; cards the pile doesn't
/// allow are dimmed but still tappable, so they answer with error feedback like every other game's hand.
///
/// A Whot hand grows (every pick, General Market and failed draw adds to it), so the fan has two shapes. While each
/// covered card can keep a strip wide enough for its corner index, it is one row. Past that it becomes two rows of
/// smaller cards, the second lying over the lower half of the first, in the same space on the table.
///
/// Every card is placed in one layer and keyed by its id, so a card keeps its view when the hand grows into a second
/// row or the rows' split moves: it slides to its new place instead of being dealt in again.
struct WhotPlayerHandView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    let cards: [WhotCard]
    let cardHeight: CGFloat
    let availableWidth: CGFloat
    let dimmedCardIDs: Set<Int>  // can't be played right now
    var selectedCardIDs: Set<Int> = [] // raised to play
    var hiddenCardIDs: Set<Int> = []   // in flight: their slots are kept, their faces not drawn
    let onAnchor: (Int, CribbageCardAnchor) -> Void
    let onTap: (WhotCard) -> Void

    /// The cards this hand held when it appeared are dealt in; one that arrives later lands as a flight.
    @State private var hasDealt = false

    static let lift: CGFloat = 12 // headroom inside the frame for the fan's arc
    private static let selectedRise: CGFloat = 16 // how far a raised card rises
    private static let stripFloor: CGFloat = 0.28 // the least of a covered card left showing, as a share of its width: its corner index
    private static let twoRowScale: CGFloat = 0.72 // card size in two rows, which then stand as tall as one
    private static let rowCover: CGFloat = 0.5 // how much of the back row the front row covers
    private static let dropPerDegree: CGFloat = 1.2 // how much lower a card lies for each degree it leans
    private static let roomBelow: CGFloat = 8 // how far the outer cards may reach below the frame: the table leaves 12 there

    /// One row while every covered card can show its index, otherwise two.
    private var usesTwoRows: Bool {
        guard cards.count > 2 else { return false }
        let cardWidth = cardHeight * 0.7
        return (availableWidth - cardWidth) / CGFloat(cards.count - 1) < cardWidth * Self.stripFloor
    }

    private var rowCardHeight: CGFloat { usesTwoRows ? cardHeight * Self.twoRowScale : cardHeight }
    private var cardWidth: CGFloat { rowCardHeight * 0.7 }

    /// How many cards lie in each row, back row first (it reads first, and holds the lower shapes).
    private var rowCounts: [Int] {
        guard usesTwoRows else { return [cards.count] }
        let backCount = cards.count / 2
        return [backCount, cards.count - backCount]
    }

    /// The distance between neighbouring cards' centres in a row of `count`.
    private func step(for count: Int) -> CGFloat {
        guard count > 1 else { return 0 }
        let comfortable = cardWidth * 0.5 // about half of each card showing
        let fitting = (availableWidth - cardWidth) / CGFloat(count - 1)
        return min(comfortable, fitting)
    }

    /// Degrees between neighbours in a row of `count`. A long row doesn't fan wider than a short one, and two rows
    /// lie flatter than one: the lower of them has little room for its outer cards to hang into.
    private func fanStep(for count: Int) -> Double {
        min(2.5, (usesTwoRows ? 12.0 : 24.0) / Double(max(count - 1, 1)))
    }

    /// How far the outer cards of a row of `count` reach below its middle one: they lie lower, and lean.
    private func hang(of count: Int) -> CGFloat {
        let degrees = Double(max(count - 1, 0)) / 2 * fanStep(for: count)
        let lean = degrees * .pi / 180
        return CGFloat(degrees) * Self.dropPerDegree + (rowCardHeight * cos(lean) + cardWidth * sin(lean) - rowCardHeight) / 2
    }

    private func rowWidth(_ count: Int) -> CGFloat {
        count > 0 ? cardWidth + step(for: count) * CGFloat(count - 1) : 0
    }

    var body: some View {
        let counts = rowCounts
        let frameHeight = cardHeight + Self.lift + 12
        let rowHeight = rowCardHeight + Self.lift
        let rowStep = rowCardHeight * (1 - Self.rowCover) // how far below the back row the front row starts
        let rowsHeight = rowHeight + rowStep * CGFloat(counts.count - 1)
        // The rows stand centred in the frame, or as much higher as keeps the lowest corner on the table.
        let top = min((frameHeight - rowsHeight) / 2, frameHeight + Self.roomBelow - hang(of: counts[counts.count - 1]) - rowsHeight)
        let width = counts.map(rowWidth).max() ?? 0

        ZStack {
            ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                // The sorted hand fills the back row first, then the front one.
                let row = index < counts[0] ? 0 : 1
                let count = counts[row]
                let fromCenter = Double(row == 0 ? index : index - counts[0]) - Double(count - 1) / 2.0

                cardView(card, index: index, fromCenter: fromCenter, count: count)
                    .position(x: width / 2 + CGFloat(fromCenter) * step(for: count), y: top + rowStep * CGFloat(row) + rowHeight / 2)
                    .zIndex(Double(index))
            }
        }
        .frame(width: width, height: frameHeight)
        .accessibilityElement(children: .contain)
        .animation(.spring(response: 0.4, dampingFraction: 0.75).speed(motionSpeed), value: cards.map(\.id))
        .animation(.spring(response: 0.3, dampingFraction: 0.75).speed(motionSpeed), value: selectedCardIDs)
        .onAppear {
            // After this pass, so the cards already here get their entrance and nothing that comes later does.
            DispatchQueue.main.async { hasDealt = true }
        }
    }

    /// One card of a row of `count`, `fromCenter` places from the row's middle; `index` is its place in the whole hand.
    private func cardView(_ card: WhotCard, index: Int, fromCenter: Double, count: Int) -> some View {
        let angle = Angle.degrees(fromCenter * fanStep(for: count))
        let isDimmed = dimmedCardIDs.contains(card.id)
        let isSelected = selectedCardIDs.contains(card.id)
        let yOffset = CGFloat(abs(angle.degrees)) * Self.dropPerDegree - (isSelected ? Self.selectedRise : 0)

        return WhotCardFaceView(card: card, cardHeight: rowCardHeight)
            .brightness(isDimmed ? -0.25 : 0)
            .shadow(color: .black.opacity(0.25), radius: 5)
            .opacity(hiddenCardIDs.contains(card.id) ? 0 : 1)
            .contentShape(Rectangle())
            .onTapGesture { onTap(card) }
            .rotationEffect(angle)
            .offset(y: yOffset)
            .frame(width: cardWidth, height: rowCardHeight + Self.lift, alignment: .bottom)
            .reportsCribbageAnchor(offset: CGSize(width: 0, height: Self.lift / 2 + yOffset), angle: angle, height: rowCardHeight) { onAnchor(card.id, $0) }
            .modifier(WhotDealEntrance(order: index, isDealing: !hasDealt))

            // Accessibility configuration: Voice Control and VoiceOver act in a single step
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: WhotManager.cardName(card)))
            .accessibilityValue(accessibilityValue(isDimmed: isDimmed, isSelected: isSelected))
            .accessibilityInputLabels(accessibilityInputLabels(for: card))
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { onTap(card) }
            .accessibilitySortPriority(Double(cards.count - index)) // read in sorted order, whichever row a card lies in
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
