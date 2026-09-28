//
//  ScopaTableView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/28/26.
//

import SwiftUI

/// The middle of the table: the stock with its count on the left, the face-up cards in a wrapping grid on the right.
/// The grid shrinks its cards as the count grows (down to a size that is still tappable) so it never outgrows its frame.
struct ScopaTableView: View {
    @EnvironmentObject var game: ScopaManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    let maxCardHeight: CGFloat
    var hiddenCardIDs: Set<Int> = []  // in flight
    var isDealing: Bool = false       // a round's table cards are arriving
    let onAnchor: (ScopaFrameSlot, CribbageCardAnchor) -> Void

    private static let gap: CGFloat = 6
    private static let minCardHeight: CGFloat = 44

    private var table: ScopaTable { game.displayTable }

    var body: some View {
        GeometryReader { geo in
            let stockWidth = maxCardHeight * 0.7 + 22
            let gridSize = CGSize(width: max(geo.size.width - stockWidth - 8, 1), height: geo.size.height)
            let cardHeight = fittingCardHeight(count: table.tableCards.count, in: gridSize)

            HStack(spacing: 8) {
                stock
                    .frame(width: stockWidth)
                ScopaFlowLayout(spacing: Self.gap) {
                    ForEach(Array(table.tableCards.enumerated()), id: \.element.id) { index, card in
                        tableCard(card, height: cardHeight)
                            .modifier(ScopaTableDealEntrance(index: index, isDealing: isDealing))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .animation(.spring(response: 0.45, dampingFraction: 0.82).speed(motionSpeed), value: table.tableCards.map(\.id))
        }
    }

    private func tableCard(_ card: Card, height: CGFloat) -> some View {
        let isSelected = game.selectedTableCards.contains(card)
        let isHighlighted = game.highlightedTableCards.contains(card.id)
        let lift = isSelected ? height * 0.1 : 0
        return CardView(frontImage: card.imageName, cardHeight: height)
            .frame(width: height * 0.7, height: height)
            .shadow(color: isSelected ? .white.opacity(0.7) : (isHighlighted ? Color.winYellow.opacity(0.75) : .black.opacity(0.3)),
                    radius: isSelected ? 9 : (isHighlighted ? 7 : 4))
            .offset(y: -lift)
            .opacity(hiddenCardIDs.contains(card.id) ? 0 : 1)
            .reportsCribbageAnchor(offset: CGSize(width: 0, height: -lift), height: height) { onAnchor(.tableCard(card.id), $0) }
            .transition(.identity) //a flying card is already on this spot when it lands
            .contentShape(Rectangle())
            .onTapGesture { game.tapTable(card) }
            .animation(.spring(response: 0.3, dampingFraction: 0.7).speed(motionSpeed), value: isSelected)
            .animation(.easeInOut(duration: 0.2).speed(motionSpeed), value: isHighlighted)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: ScopaManager.cardName(card)))
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { game.tapTable(card) }
    }

    /// The largest card height (capped at `maxCardHeight`) whose wrapped rows still fit the grid's frame.
    private func fittingCardHeight(count: Int, in size: CGSize) -> CGFloat {
        var height = maxCardHeight
        while height > Self.minCardHeight {
            let cardWidth = height * 0.7
            let columns = max(1, Int((size.width + Self.gap) / (cardWidth + Self.gap)))
            let rows = max(1, Int((Double(count) / Double(columns)).rounded(.up)))
            if CGFloat(rows) * height + CGFloat(rows - 1) * Self.gap <= size.height { return height }
            height -= 2
        }
        return Self.minCardHeight
    }

    // MARK: Stock
    private var stock: some View {
        let cardHeight = maxCardHeight
        let cardWidth = cardHeight * 0.7
        let count = table.stock.count
        let back = CurrentTheme.existingBackName(game.cardBack(forSeat: game.viewerSeat))

        return VStack(spacing: 4) {
            ZStack {
                if count > 0 {
                    ForEach(0..<min(4, max(1, (count + 9) / 10)), id: \.self) { layer in
                        CrossfadingBackImage(name: back)
                            .frame(width: cardWidth, height: cardHeight)
                            .offset(x: CGFloat(-layer) * 2, y: CGFloat(-layer) * 2)
                            .shadow(radius: layer == 0 ? 4 : 1)
                    }
                } else {
                    RoundedRectangle(cornerRadius: cardHeight * 0.08, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.14), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        .frame(width: cardWidth, height: cardHeight)
                }
                Color.clear
                    .frame(width: cardWidth, height: cardHeight)
                    .reportsCribbageAnchor(height: cardHeight) { onAnchor(.stock, $0) }
            }
            .frame(width: cardWidth + 8, height: cardHeight + 8)

            Text(verbatim: "\(count)")
                .font(.caption.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.8))
                .padding(.horizontal, 8)
                .padding(.vertical, 1)
                .background(Capsule().fill(Color.white.opacity(0.14)))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Stock", comment: "Scopa VoiceOver label for the face-down draw pile"))
        .accessibilityValue(Text(verbatim: "\(count)"))
    }
}
