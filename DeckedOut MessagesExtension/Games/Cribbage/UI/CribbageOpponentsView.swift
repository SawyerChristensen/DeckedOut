//
//  CribbageOpponentsView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/11/26.
//

import SwiftUI

/// The other seats across the top: one fan in 1v1, or left / partner / right in a gentle arc for group games.
struct CribbageOpponentsView: View {
    @EnvironmentObject var game: CribbageManager

    let seats: [Int]               // left to right
    let width: CGFloat
    let scale: CGFloat
    let hiddenFromEnd: [Int: Int]  // seat → cards at the end of its fan that are in flight
    let onAnchor: (CribbageAnchorSlot, CribbageCardAnchor) -> Void

    private var fanScale: CGFloat { (seats.count == 1 ? 0.55 : 0.42) * scale }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(seats.enumerated()), id: \.element) { index, seat in
                seatView(seat: seat, placement: placement(for: index))
                    .frame(maxWidth: .infinity)
            }
        }
        .frame(width: width)
    }

    /// Tilts the outer fans toward the table so a group reads as an arc without the fans leaving their frame (SPEC A15).
    private func placement(for index: Int) -> (tilt: Double, drop: CGFloat) {
        switch seats.count {
        case 2:  return (index == 0 ? -10 : 10, 0)
        case 3:  return index == 1 ? (0, 0) : (index == 0 ? -16 : 16, 12 * scale)
        default: return (0, 0)
        }
    }

    private func seatView(seat: Int, placement: (tilt: Double, drop: CGFloat)) -> some View {
        let cards = game.displayTable.hands.indices.contains(seat) ? game.displayTable.hands[seat] : []
        let relativeTeam = game.relativeTeam(ofSeat: seat)

        return VStack(spacing: 4) {
            CribbageFaceDownFan(
                seat: seat,
                cards: cards,
                backName: game.cardBack(forSeat: seat),
                sizeScale: fanScale,
                rotation: placement.tilt,
                hiddenFromEnd: hiddenFromEnd[seat] ?? 0,
                revealed: game.displayIsGameOver,
                onAnchor: onAnchor
            )
            .frame(height: 150 * fanScale + 14)
            .offset(y: placement.drop)

            HStack(spacing: 4) {
                Image(systemName: CribbageSeatStyle.glyph(forRelativeTeam: relativeTeam))
                    .foregroundStyle(CribbageSeatStyle.color(forRelativeTeam: relativeTeam))
                Text(verbatim: game.seatName(seat))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if seat == game.displayTable.dealer {
                    Image(systemName: "tray.full.fill") //this seat owns the crib
                        .foregroundStyle(.white.opacity(0.7))
                }
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.white.opacity(0.9))
            .offset(y: placement.drop)
        }
        .reportsCribbageAnchor(height: 150 * fanScale) { onAnchor(.seatHand(seat), $0) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: CribbageManager.cardsLabel(game.seatName(seat), cards.count)))
    }
}

/// A face-down fan for a seat the viewer can't see into. Reports every slot, so a card can launch from the one being hidden.
struct CribbageFaceDownFan: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    let seat: Int
    let cards: [Card]
    let backName: String
    let sizeScale: CGFloat
    var rotation: Double = 0
    var hiddenFromEnd: Int = 0
    var revealed: Bool = false
    let onAnchor: (CribbageAnchorSlot, CribbageCardAnchor) -> Void

    private var cardWidth: CGFloat { 105 * sizeScale } // 150 * 0.7
    private var cardHeight: CGFloat { 150 * sizeScale }
    private let fanningAngle: Double = 4

    var body: some View {
        RotatedHandLayout(
            rotation: .degrees(rotation),
            spacing: -66 * sizeScale,
            sizeScale: sizeScale,
            cardWidth: cardWidth,
            cardHeight: cardHeight
        ) {
            ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                let centerOffset = Double(cards.count - 1) / 2.0
                let angle = Angle.degrees((Double(index) - centerOffset) * -fanningAngle + rotation)

                CardView(frontImage: card.imageName, backImageName: backName, cardHeight: cardHeight, rotation: revealed ? 360 : 180, upsideDown: true)
                    .modifier(OpponentFanOrder(index: index, rotation: revealed ? 360 : 180))
                    .frame(width: cardWidth, height: cardHeight)
                    .rotationEffect(angle)
                    .shadow(color: .black.opacity(0.25), radius: 6)
                    .opacity(index >= cards.count - hiddenFromEnd ? 0 : 1)
                    .animation(.spring(response: 0.6, dampingFraction: 0.7).delay(Double(index) * 0.1).speed(motionSpeed), value: revealed)
                    .reportsCribbageAnchor(angle: angle, height: cardHeight) { onAnchor(.seatSlot(seat: seat, index: index), $0) }
                    .modifier(CribbageDealEntrance(index: index))
            }
        }
    }
}
