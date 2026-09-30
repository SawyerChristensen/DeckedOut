//
//  YanivDiscardView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// The middle of the table: the stock with its count on the left, the current `lastPlay` fanned on the right so
/// both its first and last card are visible (SPEC §5 — both ends matter for pickup).
struct YanivDiscardView: View {
    @EnvironmentObject var game: YanivManager

    let maxCardHeight: CGFloat
    var hiddenCardIDs: Set<Int> = []  // in flight
    var stockEffect: YanivStockEffect = YanivStockEffect()  // `.stockReshuffled`'s shimmer
    let onAnchor: (YanivFrameSlot, CribbageCardAnchor) -> Void

    private var table: YanivTable { game.displayTable }

    var body: some View {
        GeometryReader { geo in
            let stockWidth = maxCardHeight * 0.7 + 22
            let fanWidth = max(geo.size.width - stockWidth - 8, 1)

            HStack(spacing: 8) {
                stock
                    .frame(width: stockWidth)
                discardFan(width: fanWidth)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private func discardFan(width: CGFloat) -> some View {
        let cards = table.lastPlay
        let cardWidth = maxCardHeight * 0.7
        let spacing: CGFloat = {
            guard cards.count > 1 else { return 0 }
            let comfortable = -cardWidth * 0.5
            let fitting = (width - cardWidth) / CGFloat(cards.count - 1) - cardWidth
            return min(comfortable, fitting)
        }()

        return HStack(spacing: spacing) {
            ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                CardView(frontImage: card.imageName, cardHeight: maxCardHeight)
                    .frame(width: cardWidth, height: maxCardHeight)
                    .shadow(color: .black.opacity(0.3), radius: 4)
                    .opacity(hiddenCardIDs.contains(card.id) ? 0 : 1)
                    .zIndex(Double(index))
                    .reportsCribbageAnchor(height: maxCardHeight) { onAnchor(.discardCard(card.id), $0) }
                    .transition(.identity) //a flying card is already on this spot when it lands
                    .modifier(CribbageDealEntrance(index: index)) //the round's starting discard card deals in staggered with the hands
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: YanivManager.cardName(card)))
            }
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.82), value: cards.map(\.id))
        .frame(maxWidth: .infinity, alignment: .center)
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
            .brightness(stockEffect.glow * 0.4)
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
        .accessibilityLabel(Text("Stock", comment: "Yaniv VoiceOver label for the face-down draw pile"))
        .accessibilityValue(Text(verbatim: "\(count)"))
    }
}
