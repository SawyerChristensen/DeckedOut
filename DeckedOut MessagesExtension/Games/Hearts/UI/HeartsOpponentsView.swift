//
//  HeartsOpponentsView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// The three other seats across the top: left, across the table, right. Everyone plays for themselves, so no seat is tinted;
/// each shows the points it has captured this hand, since capturing them is the whole point.
struct HeartsOpponentsView: View {
    @EnvironmentObject var game: HeartsManager

    let width: CGFloat
    let scale: CGFloat
    let hiddenFromEnd: [Int: Int]  // seat → cards at the end of its fan that are in flight
    let onAnchor: (HeartsFrameSlot, CribbageCardAnchor) -> Void

    private var seats: [Int] { [game.leftOpponentSeat, game.acrossOpponentSeat, game.rightOpponentSeat] }
    private var fanScale: CGFloat { 0.34 * scale }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(seats.enumerated()), id: \.element) { index, seat in
                seatView(seat: seat, tilt: index == 0 ? -12 : (index == 2 ? 12 : 0), drop: index == 1 ? 0 : 10 * scale)
                    .frame(maxWidth: .infinity)
            }
        }
        .frame(width: width)
    }

    private func seatView(seat: Int, tilt: Double, drop: CGFloat) -> some View {
        let cards = game.displayTable.hands.indices.contains(seat) ? game.displayTable.hands[seat] : []
        let relativeSeat = game.relativeSeat(of: seat)
        let isToAct = game.displayTable.actor == seat

        return VStack(spacing: 4) {
            HeartsFaceDownFan(
                cards: cards,
                backName: game.cardBack(forSeat: seat),
                sizeScale: fanScale,
                availableWidth: width / 3 - 16,
                rotation: tilt,
                revealed: game.displayIsGameOver,
                seat: seat,
                hiddenFromEnd: hiddenFromEnd[seat] ?? 0,
                onAnchor: onAnchor
            )
            .frame(height: 150 * fanScale + 14)
            .offset(y: drop)

            HStack(spacing: 4) {
                Image(systemName: HeartsSeatStyle.glyph(forRelativeSeat: relativeSeat))
                    .foregroundStyle(HeartsSeatStyle.color(forRelativeSeat: relativeSeat))
                Text(verbatim: game.seatName(seat))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if seat == game.displayTable.dealer {
                    Image(systemName: "d.circle.fill") //this seat dealt the hand
                        .foregroundStyle(.white.opacity(0.7))
                }
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.white.opacity(0.9))
            .offset(y: drop)

            HeartsPointsBadge(points: game.displayTable.handPoints.indices.contains(seat) ? game.displayTable.handPoints[seat] : 0)
                .offset(y: drop)
        }
        .padding(.horizontal, 6)
        .padding(.top, 4)
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.white.opacity(isToAct ? 0.55 : 0), lineWidth: 1.5) //whose turn it is
        )
        .animation(.easeInOut(duration: 0.25), value: isToAct)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: HeartsManager.cardsLabel(game.seatName(seat), cards.count)))
        .accessibilityValue(Text(verbatim: HeartsManager.pointsThisHand(game.displayTable.handPoints.indices.contains(seat) ? game.displayTable.handPoints[seat] : 0)))
    }
}

/// The hearts glyph and the points a seat has captured so far this hand. Dim at zero, bumps when the count rises, and pulses harder for the Queen of Spades.
struct HeartsPointsBadge: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    let points: Int
    @State private var pulse: CGFloat = 1

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "heart.fill")
            Text(verbatim: "\(points)")
                .monospacedDigit()
        }
        .font(.caption2.weight(.bold))
        .foregroundStyle(points > 0 ? Color.lossRed : .white.opacity(0.4))
        .padding(.horizontal, 6)
        .padding(.vertical, 1)
        .background(Capsule().fill(.white.opacity(points > 0 ? 0.18 : 0.08)))
        .scaleEffect((points > 0 ? 1 : 0.92) * pulse)
        .animation(.spring(response: 0.35, dampingFraction: 0.5).speed(motionSpeed), value: points)
        .onChange(of: points) { oldPoints, newPoints in
            guard newPoints - oldPoints >= 13 else { return } //no trick without the Queen of Spades is worth that much
            withAnimation(.spring(response: 0.25, dampingFraction: 0.4).speed(motionSpeed)) { pulse = 1.5 }
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: UInt64(350_000_000.0 / motionSpeed))
                withAnimation(.spring(response: 0.4, dampingFraction: 0.6).speed(motionSpeed)) { pulse = 1 }
            }
        }
        .accessibilityHidden(true)
    }
}

/// A face-down fan for a seat the viewer can't see into. Flips face up when the game is over.
struct HeartsFaceDownFan: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    let cards: [Card]
    let backName: String
    let sizeScale: CGFloat
    let availableWidth: CGFloat
    var rotation: Double = 0
    var revealed: Bool = false
    var seat: Int? = nil           // set where a flight can launch from this fan
    var hiddenFromEnd: Int = 0     // cards at the end of the fan that are in flight
    var onAnchor: ((HeartsFrameSlot, CribbageCardAnchor) -> Void)? = nil

    private var cardWidth: CGFloat { 105 * sizeScale } // 150 * 0.7
    private var cardHeight: CGFloat { 150 * sizeScale }
    /// How far apart the cards sit: a comfortable overlap, squeezed so a full 13 still fits the seat's share of the width.
    private var step: CGFloat {
        guard cards.count > 1 else { return cardWidth }
        return min(cardWidth * 0.4, (availableWidth - cardWidth) / CGFloat(cards.count - 1))
    }

    var body: some View {
        RotatedHandLayout(
            rotation: .degrees(rotation),
            spacing: step - cardWidth,
            sizeScale: sizeScale,
            cardWidth: cardWidth,
            cardHeight: cardHeight
        ) {
            ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                let centerOffset = Double(cards.count - 1) / 2.0
                let angle = Angle.degrees((Double(index) - centerOffset) * -2.5 + rotation)

                CardView(frontImage: card.imageName, backImageName: backName, cardHeight: cardHeight, rotation: revealed ? 360 : 180)
                    .frame(width: cardWidth, height: cardHeight)
                    .rotationEffect(angle)
                    .shadow(color: .black.opacity(0.25), radius: 6)
                    .opacity(index >= cards.count - hiddenFromEnd ? 0 : 1)
                    .animation(.spring(response: 0.6, dampingFraction: 0.7).delay(Double(index) * 0.05).speed(motionSpeed), value: revealed)
                    .reportsCribbageAnchor(angle: angle, height: cardHeight) { anchor in
                        if let seat { onAnchor?(.opponentSlot(seat: seat, index: index), anchor) }
                    }
                    .modifier(CribbageDealEntrance(index: index))
            }
        }
    }
}
