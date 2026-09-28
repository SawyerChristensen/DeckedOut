//
//  ScopaOpponentsView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/28/26.
//

import SwiftUI

/// The other one to three seats across the top, left to right in table order. Each shows a face-down fan, a name
/// plate, the size of its capture pile and its scopa tally. In a four-player game the partner sits in a tinted plate.
struct ScopaOpponentsView: View {
    @EnvironmentObject var game: ScopaManager

    let width: CGFloat
    let scale: CGFloat
    let hiddenFromEnd: [Int: Int]  // seat → cards at the end of its fan that are in flight
    let onAnchor: (ScopaFrameSlot, CribbageCardAnchor) -> Void

    private var seats: [Int] { game.opponentSeats }
    private var fanScale: CGFloat { 0.34 * scale }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(seats.enumerated()), id: \.element) { index, seat in
                seatView(seat: seat, tilt: tilt(forIndex: index), drop: seats.count > 1 && index != 1 ? 10 * scale : 0)
                    .frame(maxWidth: .infinity)
            }
        }
        .frame(width: width)
    }

    /// Outer seats of a row of three lean outward, as around a real table.
    private func tilt(forIndex index: Int) -> Double {
        guard seats.count == 3 else { return 0 }
        return index == 0 ? -12 : (index == 2 ? 12 : 0)
    }

    private func seatView(seat: Int, tilt: Double, drop: CGFloat) -> some View {
        let table = game.displayTable
        let cards = table.hands.indices.contains(seat) ? table.hands[seat] : []
        let relativeTeam = game.relativeTeam(ofSeat: seat)
        let isPartner = game.mySeat != nil && seat == game.partnerSeat
        let isToAct = table.actor == seat
        let captured = table.captured.indices.contains(seat) ? table.captured[seat].count : 0
        let scope = table.scope.indices.contains(seat) ? table.scope[seat] : 0

        return VStack(spacing: 4) {
            ScopaFaceDownFan(
                cards: cards,
                backName: game.cardBack(forSeat: seat),
                sizeScale: fanScale,
                availableWidth: width / CGFloat(max(seats.count, 2)) - 16,
                rotation: tilt,
                revealed: game.displayIsGameOver,
                seat: seat,
                hiddenFromEnd: hiddenFromEnd[seat] ?? 0,
                onAnchor: onAnchor
            )
            .frame(height: 150 * fanScale + 14)
            .offset(y: drop)

            HStack(spacing: 4) {
                Image(systemName: CribbageSeatStyle.glyph(forRelativeTeam: relativeTeam))
                    .foregroundStyle(CribbageSeatStyle.color(forRelativeTeam: relativeTeam))
                Text(verbatim: game.seatName(seat))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if seat == table.dealer {
                    Image(systemName: "d.circle.fill") //this seat dealt the round
                        .foregroundStyle(.white.opacity(0.7))
                }
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.white.opacity(0.9))
            .offset(y: drop)

            HStack(spacing: 8) {
                HStack(spacing: 2) {
                    Image(systemName: "rectangle.stack.fill")
                        .reportsCribbageAnchor(height: 20) { onAnchor(.capturePile(seat: seat), $0) }
                    Text(verbatim: "\(captured)").monospacedDigit()
                }
                if scope > 0 {
                    HStack(spacing: 2) {
                        Image(systemName: "star.fill")
                        Text(verbatim: "\(scope)").monospacedDigit()
                    }
                    .foregroundStyle(Color.winYellow)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
                }
            }
            .font(.caption2.weight(.bold))
            .foregroundStyle(.white.opacity(0.7))
            .lineLimit(1)
            .offset(y: drop)
        }
        .padding(.horizontal, 6)
        .padding(.top, 4)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(isPartner ? CribbageSeatStyle.color(forRelativeTeam: 0).opacity(0.14) : .clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.white.opacity(isToAct ? 0.55 : 0), lineWidth: 1.5) //whose turn it is
        )
        .animation(.easeInOut(duration: 0.25), value: isToAct)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: ScopaManager.cardsLabel(game.seatName(seat), cards.count)))
        .accessibilityValue(Text(verbatim: accessibilityValue(captured: captured, scope: scope)))
    }

    private func accessibilityValue(captured: Int, scope: Int) -> String {
        var parts = [String(localized: "Captured: \(captured)", comment: "Scopa VoiceOver: how many cards a seat has captured this round")]
        if scope > 0 {
            parts.append(String(localized: "Scopas: \(scope)", comment: "Scopa VoiceOver: how many scopas (table sweeps) a seat has made this round"))
        }
        return parts.joined(separator: ", ")
    }
}

/// A face-down fan for a seat the viewer can't see into. Flips face up when the game is over.
struct ScopaFaceDownFan: View {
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
    var onAnchor: ((ScopaFrameSlot, CribbageCardAnchor) -> Void)? = nil

    private var cardWidth: CGFloat { 105 * sizeScale } // 150 * 0.7
    private var cardHeight: CGFloat { 150 * sizeScale }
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
