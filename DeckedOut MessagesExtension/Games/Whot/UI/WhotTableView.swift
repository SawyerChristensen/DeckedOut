//
//  WhotTableView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// The middle of the table: the market (a small stack of backs with the number of cards left in it), the pile's
/// face-up top card, and beside the pile what the top card alone doesn't say: the shape called for a Whot, large,
/// in its colour and by name, or the cards a Pick Two or Pick Three has built up for whoever plays next.
/// While the viewer has to draw, the market is a button too.
struct WhotTableView: View {
    @EnvironmentObject var game: WhotManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    let cardHeight: CGFloat
    var stockEffect: WhotStockEffect = WhotStockEffect()  // the brightening as the played cards are turned over into the market
    let onAnchor: (WhotFrameSlot, CribbageCardAnchor) -> Void

    private var cardWidth: CGFloat { cardHeight * 0.7 }
    private let noteWidth: CGFloat = 88 // one and a half full-size cards; its words don't shrink with the cards on a small sheet
    private var table: WhotTable { game.displayTable }
    private var calledShape: WhotSuit? { !table.isOver && table.topCard?.isWhot == true ? table.calledSuit : nil }
    private var owed: Int? { table.isOver ? nil : table.pendingPenalty?.amount }

    var body: some View {
        HStack(spacing: cardWidth * 0.3) {
            Color.clear
                .frame(maxWidth: noteWidth, maxHeight: 1) // balances the note, so the two piles stay in the middle
            stock
            pile
            ZStack { note }
                .frame(maxWidth: noteWidth, alignment: .leading)
        }
        .animation(.easeInOut(duration: 0.2).speed(motionSpeed), value: calledShape)
        .animation(.easeInOut(duration: 0.2).speed(motionSpeed), value: owed)
    }

    private var stock: some View {
        let canDraw = game.mustDrawForViewer
        return ZStack {
            CardOutline()
                .strokeBorder(Color.white.opacity(0.4), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                .frame(width: cardWidth * 0.9, height: cardHeight * 0.9)
                .opacity(table.stock.isEmpty ? 1 : 0)
            ForEach(0..<max(min(table.stock.count, 4), 1), id: \.self) { index in
                CrossfadingBackImage(name: CurrentTheme.shared.selectedName)
                    .frame(width: cardWidth * 0.9, height: cardHeight * 0.9)
                    .shadow(color: .black.opacity(0.3), radius: 4)
                    .offset(x: CGFloat(index) * 1.5, y: CGFloat(index) * -1.5)
                    .opacity(table.stock.isEmpty ? 0 : 1)
            }
        }
        .brightness(stockEffect.glow * 0.4)
        .shadow(color: canDraw ? Color.white.opacity(0.7) : .clear, radius: 8) //the market is what to tap
        .reportsCribbageAnchor(height: cardHeight * 0.9) { onAnchor(.stock, $0) }
        .overlay(alignment: .bottom) {
            if !table.stock.isEmpty { //an empty market is its outline
                WhotBadge(text: table.stock.count.formatted())
                    .offset(y: 7)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { game.drawCard() } //refused with a buzz while a card can be played, like a card the pile doesn't allow
        .animation(.easeInOut(duration: 0.25).speed(motionSpeed), value: canDraw)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Draw pile", comment: "Whot VoiceOver label for the face-down stock cards are drawn from during play"))
        .accessibilityValue(Text(verbatim: table.stock.count.formatted()))
        .accessibilityAddTraits(canDraw ? .isButton : [])
        .accessibilityHint(marketHint(canDraw: canDraw))
        .accessibilityAction {
            if canDraw { game.drawCard() }
        }
    }

    /// What tapping the market does, while it can be tapped: it draws, or (the warning the line over the buttons
    /// shows) the draw is one the market can't cover and ends the game.
    private func marketHint(canDraw: Bool) -> Text {
        guard canDraw else { return Text(verbatim: "") }
        if game.nextTapEndsGameOnCount { return Text(verbatim: WhotManager.endsGameHint) }
        return Text("Draws from the market.", comment: "Whot VoiceOver hint for the draw button")
    }

    private var pile: some View {
        ZStack {
            if let top = table.topCard {
                WhotCardFaceView(card: top, cardHeight: cardHeight)
                    .shadow(color: .black.opacity(0.3), radius: 5)
                    .transition(.identity) // a flying card is already on this spot when it lands
                    .id(top.id) // each card its own view: the face under the landing card changes at once, with nothing of the last card fading through it
            } else {
                CardOutline()
                    .strokeBorder(Color.white.opacity(0.4), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                    .frame(width: cardWidth, height: cardHeight)
            }
        }
        .reportsCribbageAnchor(height: cardHeight) { onAnchor(.discardTop, $0) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Discard pile", comment: "Whot VoiceOver label for the pile of cards in the middle of the table"))
        .accessibilityValue(Text(verbatim: pileAccessibilityValue))
    }

    /// Beside the pile: the called shape, or what is owed. Never both: a pick is owed on a 2 or a 5, not on a Whot.
    @ViewBuilder
    private var note: some View {
        if let calledShape {
            VStack(spacing: 3) {
                Circle()
                    .fill(Color.white.opacity(0.92))
                    .frame(width: cardHeight * 0.44, height: cardHeight * 0.44)
                    .overlay {
                        Image(systemName: calledShape.sfSymbolName)
                            .font(.system(size: cardHeight * 0.22, weight: .bold))
                            .foregroundStyle(WhotCardFaceView.accentColor(for: calledShape))
                    }
                    .shadow(color: .black.opacity(0.3), radius: 4)
                Text(verbatim: calledShape.localizedName)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .transition(.opacity.combined(with: .scale(scale: 0.8)))
            .accessibilityHidden(true) //the pile's value names the shape
        } else if let owed {
            Text(verbatim: "+\(owed.formatted())")
                .font(.title3.weight(.heavy))
                .monospacedDigit()
                .fixedSize()
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color.lossRed))
                .shadow(color: .black.opacity(0.3), radius: 4)
                .transition(.opacity.combined(with: .scale(scale: 0.8)))
                .accessibilityHidden(true) //the pile's value says what is owed
        }
    }

    private var pileAccessibilityValue: String {
        guard let top = table.topCard else {
            return String(localized: "Empty", comment: "Whot VoiceOver value for the discard pile before any card has been played")
        }
        var parts = [WhotManager.cardName(top)]
        if let calledShape { parts = [WhotManager.labeled(WhotManager.cardName(top), calledShape.localizedName)] }
        if let owed { parts.append(WhotManager.owedText(owed)) }
        return parts.joined(separator: ", ")
    }
}
