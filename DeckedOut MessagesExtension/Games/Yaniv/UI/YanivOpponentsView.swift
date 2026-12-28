//
//  YanivOpponentsView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// The 1-4 other seats (SPEC §5): 2 players → one plate centred; 3 → two side by side; 4 → three across; 5 → four
/// in two rows, the neighbours below and the two further round the table above them, which is what their names say
/// (Left, Top Left, Top Right, Right). Each plate shows the seat's hand as a fan of backs, its name, a ring while
/// the table waits on it, its hand count, and its running score or, once it is out, an "Eliminated" badge.
struct YanivOpponentsView: View {
    @EnvironmentObject var game: YanivManager
    @Environment(\.tableShape) private var shape
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    let width: CGFloat
    let scale: CGFloat
    let hiddenFromEnd: [Int: Int]  // seat → cards at the end of its hand fan that are in flight
    let onAnchor: (YanivFrameSlot, CribbageCardAnchor) -> Void

    static let rowSpacing: CGFloat = 8

    private var seats: [Int] { game.opponentSeats }
    private var fanScale: CGFloat { 0.32 * scale }
    private var standsInOneRow: Bool { seats.count <= 3 || shape.splitsTable } //a split table has the width for four
    private var columns: Int { standsInOneRow ? max(seats.count, 1) : 2 }

    var body: some View {
        Group {
            if standsInOneRow {
                row(seats)
            } else {
                VStack(spacing: Self.rowSpacing) {
                    row([seats[1], seats[2]])
                    row([seats[0], seats[3]])
                }
            }
        }
        .padding(.horizontal, 4) //the outline round an outer seat stays clear of the screen's edge
        .frame(width: width)
    }

    private func row(_ rowSeats: [Int]) -> some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(rowSeats.enumerated()), id: \.element) { index, seat in
                plate(seat: seat, tilt: tilt(index: index, of: rowSeats.count), rowSeats: rowSeats)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func tilt(index: Int, of count: Int) -> Double {
        guard count > 1 else { return 0 }
        let mid = Double(count - 1) / 2
        return (Double(index) - mid) * 10
    }

    /// Every name in a row takes the room of the tallest, so that the numbers under them stay level.
    private func nameRow(seat: Int, rowSeats: [Int]) -> some View {
        ZStack {
            ForEach(rowSeats, id: \.self) { name(ofSeat: $0).hidden() }
            name(ofSeat: seat)
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.white.opacity(0.9))
    }

    private func name(ofSeat seat: Int) -> some View {
        let relativeSeat = game.relativeSeat(of: seat)
        return HStack(spacing: 4) {
            Image(systemName: IdiotSeatStyle.glyph(forRelativeSeat: relativeSeat))
                .foregroundStyle(IdiotSeatStyle.color(forRelativeSeat: relativeSeat))
            Text(verbatim: game.seatName(seat))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .fixedSize(horizontal: false, vertical: true) //only a want of width makes it smaller, so the names on both sides match
        }
    }

    private func plate(seat: Int, tilt: Double, rowSeats: [Int]) -> some View {
        let table = game.displayTable
        let hand = table.hands.indices.contains(seat) ? table.hands[seat] : []
        let isToAct = game.lobbyIsFull && !table.isOver && table.actor == seat //in the lobby nobody is being waited on to play
        let isActive = table.activeSeats.indices.contains(seat) ? table.activeSeats[seat] : true
        let score = table.scores.indices.contains(seat) ? table.scores[seat] : 0

        return VStack(spacing: 4) {
            YanivFaceDownFan(
                cards: hand,
                deal: table.roundNumber,
                backName: game.cardBack(forSeat: seat),
                sizeScale: fanScale,
                availableWidth: width / CGFloat(columns) - 16,
                rotation: tilt,
                seat: seat,
                hiddenFromEnd: hiddenFromEnd[seat] ?? 0,
                onAnchor: onAnchor
            )
            .frame(height: 150 * fanScale + 14)

            nameRow(seat: seat, rowSeats: rowSeats)

            HStack(spacing: 8) {
                if isActive {
                    HStack(spacing: 2) {
                        Image(systemName: "rectangle.stack.fill")
                        Text(verbatim: hand.count.formatted()).monospacedDigit()
                    }
                    Text(verbatim: score.formatted()).fontWeight(.heavy).monospacedDigit()
                } else {
                    Text(verbatim: score.formatted()).monospacedDigit()
                    YanivEliminatedBadge()
                }
            }
            .font(.caption2.weight(.bold))
            .foregroundStyle(.white.opacity(isActive ? 0.75 : 0.55))
            .lineLimit(1)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .opacity(isActive ? 1 : 0.55)
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.white.opacity(isToAct ? 0.55 : 0), lineWidth: 1.5) //whose turn it is
        )
        .animation(.easeInOut(duration: 0.25).speed(motionSpeed), value: isToAct)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: YanivManager.cardsLabel(game.seatName(seat), hand.count)))
        .accessibilityValue(Text(verbatim: game.seatAccessibilityValue(seat)))
    }
}

/// A face-down fan for a seat the viewer can't see into. A Yaniv hand never holds more than five cards.
struct YanivFaceDownFan: View {
    let cards: [YanivCard]
    let deal: Int                  // the round these cards were dealt for
    let backName: String
    let sizeScale: CGFloat
    let availableWidth: CGFloat
    var rotation: Double = 0
    var seat: Int? = nil           // set where a flight can launch from this fan
    var hiddenFromEnd: Int = 0     // cards at the end of the fan that are in flight
    var onAnchor: ((YanivFrameSlot, CribbageCardAnchor) -> Void)? = nil

    private var cardWidth: CGFloat { 105 * sizeScale }
    private var cardHeight: CGFloat { 150 * sizeScale }
    private var step: CGFloat {
        guard cards.count > 1 else { return cardWidth }
        return min(cardWidth * 0.4, (availableWidth - cardWidth) / CGFloat(cards.count - 1))
    }

    var body: some View {
        YanivDealt(deal: deal) { isDealing in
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

                    CardView(frontImage: card.imageName, backImageName: backName, cardHeight: cardHeight, rotation: 180)
                        .frame(width: cardWidth, height: cardHeight)
                        .rotationEffect(angle)
                        .shadow(color: .black.opacity(0.25), radius: 6)
                        .opacity(index >= cards.count - hiddenFromEnd ? 0 : 1)
                        .reportsCribbageAnchor(angle: angle, height: cardHeight) { anchor in
                            if let seat { onAnchor?(.opponentSlot(seat: seat, index: index), anchor) }
                        }
                        .modifier(CribbageDealEntrance(index: index, isDealing: isDealing)) //a drawn card lands as a flight
                }
            }
        }
    }
}
