//
//  IdiotPlayerHandView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/25/26.
//

import SwiftUI

/// The viewer's hand, always sorted (SPEC §5). A pile picked up can leave 20 or 30 cards here, so the hand never
/// squeezes a card below a strip a finger can hit: past what one fanned row holds it becomes two, then three,
/// straight rows of smaller cards inside the same frame, lowest ranks at the back.
///
/// Play mode: a tap raises a legal card, adds a same-rank card to the raise or lowers a raised one; cards the pile
/// refuses are dimmed but still tappable, so they answer with error feedback. Swap mode: a tap picks a hand card
/// to change places with a face-up card.
struct IdiotPlayerHandView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    let cards: [Card]
    let cardHeight: CGFloat      // a single row's card height; more rows draw smaller cards
    let availableWidth: CGFloat
    let dimmedCardIDs: Set<Int>  // can't be played right now
    let hiddenCardIDs: Set<Int>  // in flight
    var selectedCardIDs: Set<Int> = [] // raised to play or swap
    let onAnchor: (Int, IdiotCardAnchor) -> Void
    let onTap: (Card) -> Void

    /// The cards this hand held when it appeared are dealt in; later arrivals land as flights.
    @State private var hasDealt = false

    /// The least of a card left showing beside its neighbour: enough to read its index and to tap it.
    static let minimumStrip: CGFloat = 28

    /// The cards, with headroom inside the frame for the fan's arc and a raised card.
    static func frameHeight(cardHeight: CGFloat) -> CGFloat { cardHeight + IdiotTableLayout.handHeadroom }

    /// Where every card of a hand of `count` goes.
    struct Arrangement {
        let rows: [Range<Int>]     // card indices per row, back row first
        let cardHeight: CGFloat
        let columnStep: [CGFloat]  // per row: the distance between neighbouring cards' centres
        let rowStep: CGFloat       // the distance between rows' tops
        let rise: CGFloat          // how far a raised card rises
        var cardWidth: CGFloat { cardHeight * 0.7 }

        func row(of index: Int) -> Int { rows.firstIndex { $0.contains(index) } ?? 0 }
    }

    static func arrangement(count: Int, cardHeight: CGFloat, availableWidth: CGFloat) -> Arrangement {
        let frame = frameHeight(cardHeight: cardHeight)
        let scales: [CGFloat] = [1, 0.8, 0.66]
        func capacity(_ scale: CGFloat) -> Int { max(1, Int((availableWidth - cardHeight * scale * 0.7) / minimumStrip) + 1) }
        let rowCount = scales.indices.first { capacity(scales[$0]) * ($0 + 1) >= count }.map { $0 + 1 } ?? scales.count
        let height = cardHeight * scales[rowCount - 1]
        let width = height * 0.7
        let rise: CGFloat = rowCount == 1 ? 16 : 12

        // The back rows take the odd cards, so the front row (drawn whole) is never the crowded one.
        var rows: [Range<Int>] = []
        var next = 0
        for row in 0..<rowCount {
            let size = count / rowCount + (row < count % rowCount ? 1 : 0)
            rows.append(next..<(next + size))
            next += size
        }
        let steps = rows.map { row -> CGFloat in
            guard row.count > 1 else { return 0 }
            return min(width * 0.5, (availableWidth - width) / CGFloat(row.count - 1)) // about half of each card showing, or whatever fits
        }
        let rowStep = rowCount > 1 ? (frame - height - rise) / CGFloat(rowCount - 1) : 0
        return Arrangement(rows: rows, cardHeight: height, columnStep: steps, rowStep: rowStep, rise: rise)
    }

    var body: some View {
        let arrangement = Self.arrangement(count: cards.count, cardHeight: cardHeight, availableWidth: availableWidth)
        let frameHeight = Self.frameHeight(cardHeight: cardHeight)
        let cardWidth = arrangement.cardWidth
        let isFan = arrangement.rows.count == 1

        ZStack {
            ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                let row = arrangement.row(of: index)
                let column = index - arrangement.rows[row].lowerBound
                let fromCentre = Double(column) - Double(arrangement.rows[row].count - 1) / 2.0
                // One row fans, its spread capped however many cards it holds; several rows lie straight.
                let angle = Angle.degrees(isFan ? fromCentre * min(2.5, 22.0 / Double(max(cards.count, 1))) : 0)
                let drop = isFan ? CGFloat(abs(fromCentre)) * min(3, 28 / CGFloat(max(cards.count, 1))) : 0
                let isDimmed = dimmedCardIDs.contains(card.id)
                let isSelected = selectedCardIDs.contains(card.id)
                let yOffset = drop - (isSelected ? arrangement.rise : 0)
                let top = isFan ? frameHeight - arrangement.cardHeight - 12 : arrangement.rise + CGFloat(row) * arrangement.rowStep

                CardView(frontImage: card.imageName, cardHeight: arrangement.cardHeight)
                    .frame(width: cardWidth, height: arrangement.cardHeight)
                    .brightness(isDimmed ? -0.25 : 0)
                    .shadow(color: .black.opacity(0.25), radius: 5)
                    // Before the card is turned and raised, so what answers the tap is the card as it is drawn. The back
                    // row shows only its cards' tops, and takes the room kept free above them for a raised card as well.
                    .contentShape(IdiotCardTapShape(above: isFan || row > 0 || isSelected ? 0 : arrangement.rise))
                    .onTapGesture { onTap(card) }
                    .rotationEffect(angle)
                    .offset(y: yOffset)
                    .opacity(hiddenCardIDs.contains(card.id) ? 0 : 1)
                    .reportsIdiotAnchor(offset: CGSize(width: 0, height: yOffset), angle: angle, height: arrangement.cardHeight) { onAnchor(card.id, $0) }
                    .modifier(IdiotDealEntrance(order: index, isDealing: !hasDealt))

                    // Accessibility configuration: Voice Control and VoiceOver act in a single step
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: IdiotManager.cardName(card)))
                    .accessibilityValue(accessibilityValue(isDimmed: isDimmed, isSelected: isSelected))
                    .accessibilityInputLabels(accessibilityInputLabels(for: card))
                    .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { onTap(card) }
                    .accessibilitySortPriority(Double(cards.count - index)) // read in sorted order, whichever row a card lies in

                    .position(x: availableWidth / 2 + CGFloat(fromCentre) * arrangement.columnStep[row], y: top + arrangement.cardHeight / 2)
                    .zIndex(Double(index))
            }
        }
        .frame(width: availableWidth, height: frameHeight)
        .accessibilityElement(children: .contain)
        .animation(.spring(response: 0.4, dampingFraction: 0.75).speed(motionSpeed), value: cards.map(\.id))
        .animation(.spring(response: 0.3, dampingFraction: 0.75).speed(motionSpeed), value: selectedCardIDs)
        .onAppear {
            // After this pass, so the cards already here get their entrance and nothing that comes later does.
            DispatchQueue.main.async { hasDealt = true }
        }
    }

    private func accessibilityValue(isDimmed: Bool, isSelected: Bool) -> Text {
        if isSelected { return Text("Selected", comment: "Idiot VoiceOver value for the face-up or hand card currently raised to play or swap") }
        if isDimmed { return Text("Can't play this card", comment: "Idiot VoiceOver value for a hand card that isn't allowed on the current pile") }
        return Text(verbatim: "")
    }

    private func accessibilityInputLabels(for card: Card) -> [Text] {
        let rank = card.rank.localizedName
        let suit = card.suit.localizedName
        let base = IdiotManager.cardName(card)
        let bare = "\(rank) \(suit)"
        return [
            Text(verbatim: base),
            Text("the \(base)", comment: "Voice Control input label for a card in hand prefixed with the article 'the', e.g. 'the Queen of Hearts'"),
            Text(verbatim: bare),
        ]
    }
}
