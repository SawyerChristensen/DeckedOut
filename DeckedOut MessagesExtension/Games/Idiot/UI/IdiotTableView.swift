//
//  IdiotTableView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/25/26.
//

import SwiftUI

/// Table centre (SPEC §5): the stock (a small back-stack with a count badge) and the pile (its top card plus a
/// requirement hint). The burn/reset effects (`.reset`/`.burned`) are driven through `pileEffect` by the step driver.
struct IdiotTableView: View {
    @EnvironmentObject var game: IdiotManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 }

    let cardHeight: CGFloat
    var hidesPileTop: Bool = false // the top card is in flight
    var pileEffect = IdiotPileEffect() // `.reset` pulse, `.burned` glow and poof
    let onAnchor: (IdiotFrameSlot, CribbageCardAnchor) -> Void

    private var cardWidth: CGFloat { cardHeight * 0.7 }
    private var table: IdiotTable { game.displayTable }

    var body: some View {
        HStack(spacing: cardWidth * 0.5) {
            stock
            pile
        }
    }

    private var stock: some View {
        ZStack {
            ForEach(0..<max(min(table.stock.count, 4), 1), id: \.self) { index in
                CardView(frontImage: "", backImageName: CurrentTheme.shared.selectedName, cardHeight: cardHeight * 0.9, rotation: 180)
                    .frame(width: cardWidth * 0.9, height: cardHeight * 0.9)
                    .shadow(color: .black.opacity(0.3), radius: 4)
                    .offset(x: CGFloat(index) * 1.5, y: CGFloat(index) * -1.5)
                    .opacity(table.stock.isEmpty ? 0 : 1)
            }
        }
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
        .accessibilityLabel(Text("Draw pile", comment: "Idiot VoiceOver label for the face-down stock cards are drawn from during play"))
        .accessibilityValue(Text(verbatim: "\(table.stock.count)"))
    }

    private var pile: some View {
        VStack(spacing: 4) {
            ZStack {
                RoundedRectangle(cornerRadius: cardHeight * 0.08, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.14), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .frame(width: cardWidth, height: cardHeight)
                if let top = table.pile.last {
                    CardView(frontImage: top.imageName, cardHeight: cardHeight)
                        .frame(width: cardWidth, height: cardHeight)
                        .shadow(color: .black.opacity(0.3), radius: 5)
                        .shadow(color: .white.opacity(pileEffect.glow), radius: 16)
                        .scaleEffect(pileEffect.scale)
                        .opacity(hidesPileTop ? 0 : pileEffect.opacity)
                        .transition(.identity) // a flying card is already on this spot when it lands
                }
            }
            .reportsCribbageAnchor(height: cardHeight) { onAnchor(.pile, $0) }

            Text(verbatim: game.requirementText(table.requirement))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .animation(.easeInOut(duration: 0.2).speed(motionSpeed), value: table.requirement)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Discard pile", comment: "Idiot VoiceOver label for the pile of cards in the middle of the table"))
        .accessibilityValue(Text(verbatim: pileAccessibilityValue))
    }

    private var pileAccessibilityValue: String {
        guard let top = table.pile.last else {
            return IdiotManager.labeled(String(localized: "Discard pile", comment: "Idiot VoiceOver label for the pile of cards in the middle of the table"), game.requirementText(table.requirement))
        }
        return IdiotManager.labeled(IdiotManager.cardName(top), game.requirementText(table.requirement))
    }
}
