//
//  ScopaOpponentsView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/28/26.
//

import SwiftUI

/// The other one to three seats across the top, left to right in table order. Each shows a face-down fan, a name
/// plate and what its side has taken this round. In a four-player game the partner sits in a tinted plate.
struct ScopaOpponentsView: View {
    @EnvironmentObject var game: ScopaManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    let width: CGFloat
    let scale: CGFloat
    let hiddenFromEnd: [Int: Int]  // seat → cards at the end of its fan that are in flight
    let onAnchor: (ScopaFrameSlot, CribbageCardAnchor) -> Void

    private var seats: [Int] { game.opponentSeats }
    private var fanScale: CGFloat { 0.34 * scale }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(seats.enumerated()), id: \.element) { index, seat in
                seatView(seat: seat, tilt: tilt(forIndex: index), drop: drop(forIndex: index))
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 4) //the outline round an outer seat stays clear of the screen's edge
        .frame(width: width)
    }

    /// Outer seats of a row of three lean outward, as around a real table.
    private func tilt(forIndex index: Int) -> Double {
        guard seats.count == 3 else { return 0 }
        return index == 0 ? -12 : (index == 2 ? 12 : 0)
    }

    /// They also sit a little lower than the partner between them. One or two opponents sit level.
    private func drop(forIndex index: Int) -> CGFloat {
        seats.count == 3 && index != 1 ? 10 * scale : 0
    }

    private func seatView(seat: Int, tilt: Double, drop: CGFloat) -> some View {
        let table = game.displayTable
        let cards = table.hands.indices.contains(seat) ? table.hands[seat] : []
        let isPartner = game.mySeat != nil && seat == game.partnerSeat
        let isToAct = table.actor == seat && game.lobbyIsFull //nobody is to act while a seat is still open

        return VStack(spacing: 4) {
            ScopaFaceDownFan(
                cards: cards,
                dealKey: game.dealKey,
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

            ScopaSeatNameRow(seat: seat)

            ScopaSeatTally(seat: seat, isCompact: seats.count > 2, onAnchor: onAnchor)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(isPartner && !cards.isEmpty ? CribbageSeatStyle.color(forRelativeTeam: 0).opacity(0.14) : .clear) //with no cards on it, it would be an empty box
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.white.opacity(isToAct ? 0.55 : 0), lineWidth: 1.5) //whose turn it is
        )
        .animation(.easeInOut(duration: 0.25).speed(motionSpeed), value: isToAct)
        .animation(.easeInOut(duration: 0.25).speed(motionSpeed), value: cards.isEmpty)
        .padding(.top, drop) //the whole plate moves down, its tint and its outline with it
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: ScopaManager.cardsLabel(game.seatName(seat), cards.count)))
        .accessibilityValue(Text(verbatim: game.tallyDescription(forSeat: seat)))
    }
}

/// A seat's team glyph and name, with a badge on the seat that dealt the round (it plays last).
struct ScopaSeatNameRow: View {
    @EnvironmentObject var game: ScopaManager
    let seat: Int

    var body: some View {
        let relativeTeam = game.relativeTeam(ofSeat: seat)
        HStack(spacing: 4) {
            Image(systemName: CribbageSeatStyle.glyph(forRelativeTeam: relativeTeam))
                .foregroundStyle(CribbageSeatStyle.color(forRelativeTeam: relativeTeam))
            ScopaFittedName(text: game.seatName(seat), alignment: .leading)
                .fixedSize(horizontal: false, vertical: true) //its second line is never given up for height
            if seat == game.displayTable.dealer {
                Image(systemName: "d.circle.fill") //this seat dealt the round
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.white.opacity(0.9))
    }
}

/// A face-down fan for a seat the viewer can't see into. Flips face up when the game is over.
struct ScopaFaceDownFan: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    let cards: [Card]
    let dealKey: Int               // names the deal these cards are from (`ScopaManager.dealKey`)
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
        .id(dealKey) //a new deal is a new fan: every card grows in again, one this seat held in an earlier deal too
    }
}
