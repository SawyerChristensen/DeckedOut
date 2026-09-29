//
//  WhotTableView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// Table centre (SPEC §5): the stock (a small back-stack with a count badge), the discard pile's single face-up top
/// card, and a called-suit badge shown whenever the top card is a Whot (its own face doesn't say what's legal).
struct WhotTableView: View {
    @EnvironmentObject var game: WhotManager

    let cardHeight: CGFloat
    var stockEffect: WhotStockEffect = WhotStockEffect()  // `.marketReshuffled`'s shimmer (W5c)
    let onAnchor: (WhotFrameSlot, CribbageCardAnchor) -> Void

    private var cardWidth: CGFloat { cardHeight * 0.7 }
    private var table: WhotTable { game.displayTable }

    var body: some View {
        HStack(spacing: cardWidth * 0.5) {
            stock
            pile
        }
    }

    private var stock: some View {
        ZStack {
            ForEach(0..<max(min(table.stock.count, 4), 1), id: \.self) { index in
                CrossfadingBackImage(name: CurrentTheme.shared.selectedName)
                    .frame(width: cardWidth * 0.9, height: cardHeight * 0.9)
                    .shadow(color: .black.opacity(0.3), radius: 4)
                    .offset(x: CGFloat(index) * 1.5, y: CGFloat(index) * -1.5)
                    .opacity(table.stock.isEmpty ? 0 : 1)
            }
        }
        .brightness(stockEffect.glow * 0.4)
        .reportsCribbageAnchor(height: cardHeight * 0.9) { onAnchor(.stock, $0) }
        .overlay(alignment: .bottom) {
            Text(verbatim: "\(table.stock.count)")
                .font(.caption2.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.9))
                .padding(.horizontal, 6)
                .padding(.vertical, 1)
                .background(Capsule().fill(.black.opacity(0.35)))
                .offset(y: cardHeight * 0.55)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Draw pile", comment: "Whot VoiceOver label for the face-down stock cards are drawn from during play"))
        .accessibilityValue(Text(verbatim: "\(table.stock.count)"))
    }

    private var pile: some View {
        let top = table.topCard
        return VStack(spacing: 4) {
            ZStack(alignment: .topTrailing) {
                if let top {
                    WhotCardFaceView(card: top, cardHeight: cardHeight)
                        .shadow(color: .black.opacity(0.3), radius: 5)
                        .transition(.identity) // a flying card is already on this spot when it lands
                } else {
                    RoundedRectangle(cornerRadius: cardHeight * 0.08, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.14), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        .frame(width: cardWidth, height: cardHeight)
                }
                if top?.isWhot == true, let calledSuit = table.calledSuit {
                    Image(systemName: calledSuit.sfSymbolName)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(5)
                        .background(Circle().fill(.black.opacity(0.55)))
                        .offset(x: 6, y: -6)
                }
            }
            .reportsCribbageAnchor(height: cardHeight) { onAnchor(.discardTop, $0) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Discard pile", comment: "Whot VoiceOver label for the pile of cards in the middle of the table"))
        .accessibilityValue(Text(verbatim: pileAccessibilityValue))
    }

    private var pileAccessibilityValue: String {
        guard let top = table.topCard else {
            return String(localized: "Empty", comment: "Whot VoiceOver value for the discard pile before any card has been played")
        }
        if top.isWhot, let calledSuit = table.calledSuit {
            return WhotManager.labeled(WhotManager.cardName(top), calledSuit.localizedName)
        }
        return WhotManager.cardName(top)
    }
}
