//
//  IdiotTableView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/25/26.
//

import SwiftUI

/// Table centre (SPEC §5): the stock (a small back-stack with its count) and the pile. The pile shows what a
/// player plans around: how many cards a pick-up would cost, the equal cards lying on top (a fourth burns it), and
/// what the next play has to reach. The burn/reset effects (`.reset`/`.burned`) are driven through `pileEffect` by
/// the step driver.
struct IdiotTableView: View {
    @EnvironmentObject var game: IdiotManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 }

    let cardHeight: CGFloat
    let pageWidth: CGFloat // the table's width: the stock and the pile stand in its middle
    var pileEffect = IdiotPileEffect() // `.reset` pulse, `.burned` glow and poof
    var arrivingBacks: [Int: String] = [:] // the deck each card another seat put on the pile came from
    let onAnchor: (IdiotFrameSlot, IdiotCardAnchor) -> Void

    private var cardWidth: CGFloat { cardHeight * 0.7 }
    private var gap: CGFloat { cardWidth * Self.gapPerCardWidth }
    private static let gapPerCardWidth: CGFloat = 0.62 // room for the pile's equal cards to show beside it
    static func width(cardHeight: CGFloat) -> CGFloat { cardHeight * 0.7 * (2 + gapPerCardWidth) }
    private var table: IdiotTable { game.displayTable }

    /// The requirement's room under the pile. Its text keeps its size when the cards get small, and nothing else
    /// stands in its row (the stock ends above it), so it may reach as far as the page's nearer edge, less 8.
    private var requirementWidth: CGFloat {
        let pileFromMiddle = (cardWidth + gap) / 2
        return max(cardWidth * 2.1, pageWidth - 2 * pileFromMiddle - 16)
    }

    /// How far each equal card under the pile's top card peeks out to its left.
    static func runStep(cardHeight: CGFloat) -> CGFloat { cardHeight * 0.7 * 0.24 }

    var body: some View {
        HStack(alignment: .top, spacing: gap) {
            stock
            pile
        }
    }

    private var stock: some View {
        ZStack {
            CardOutline()
                .strokeBorder(Color.white.opacity(table.stock.isEmpty ? 0.14 : 0), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                .frame(width: cardWidth * 0.9, height: cardHeight * 0.9)
            ForEach(0..<min(table.stock.count, 4), id: \.self) { index in
                CardView(frontImage: "", backImageName: CurrentTheme.shared.selectedName, cardHeight: cardHeight * 0.9, rotation: 180)
                    .frame(width: cardWidth * 0.9, height: cardHeight * 0.9)
                    .shadow(color: .black.opacity(0.3), radius: 4)
                    .offset(x: CGFloat(index) * 1.5, y: CGFloat(index) * -1.5)
            }
        }
        .frame(width: cardWidth, height: cardHeight)
        .reportsIdiotAnchor(height: cardHeight * 0.9) { onAnchor(.stock, $0) }
        .overlay(alignment: .bottomTrailing) { // inside the stock's own frame, and gone with the last card
            if !table.stock.isEmpty {
                IdiotCountBadge(text: "\(table.stock.count)")
                    .padding(3)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Draw pile", comment: "Idiot VoiceOver label for the face-down stock cards are drawn from during play"))
        .accessibilityValue(Text(verbatim: IdiotManager.cardCountText(table.stock.count)))
    }

    private var pile: some View {
        let run = game.pileTopRun
        let step = Self.runStep(cardHeight: cardHeight)
        return VStack(spacing: 4) {
            ZStack {
                CardOutline()
                    .strokeBorder(Color.white.opacity(0.14), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .frame(width: cardWidth, height: cardHeight)
                // The equal cards on top, the newest in the pile's own place and the others showing to its left.
                ForEach(Array(run.enumerated()), id: \.element.id) { index, card in
                    LandedCardView(frontImage: card.imageName, ownerBack: arrivingBacks[card.id], cardHeight: cardHeight, justLanded: true)
                        .frame(width: cardWidth, height: cardHeight)
                        .shadow(color: .black.opacity(0.3), radius: 5)
                        .shadow(color: .white.opacity(pileEffect.glow), radius: 16)
                        .offset(x: CGFloat(index - (run.count - 1)) * step)
                        .transition(.asymmetric(insertion: .identity, removal: .opacity)) // a flying card is already on this spot when it lands
                }
                .scaleEffect(pileEffect.scale)
                .opacity(pileEffect.opacity)
            }
            .frame(width: cardWidth, height: cardHeight)
            .reportsIdiotAnchor(height: cardHeight) { onAnchor(.pile, $0) }
            .overlay(alignment: .bottomTrailing) {
                if !table.pile.isEmpty {
                    IdiotCountBadge(text: "\(table.pile.count)")
                        .padding(3)
                        .opacity(pileEffect.opacity)
                }
            }

            Text(verbatim: IdiotManager.requirementText(for: table))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: requirementWidth)
                .opacity(game.waitingForPlayers || table.isOver ? 0 : 1) // nothing is played before everyone is in, and the waiting pill stands here; nor once it is over
                .animation(.easeInOut(duration: 0.2).speed(motionSpeed), value: table.requirement)
        }
        .frame(width: cardWidth)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Discard pile", comment: "Idiot VoiceOver label for the pile of cards in the middle of the table"))
        .accessibilityValue(Text(verbatim: game.pileDescription))
    }
}
