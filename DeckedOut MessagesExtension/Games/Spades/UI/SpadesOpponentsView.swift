//
//  SpadesOpponentsView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// The three other seats across the top: left opponent, partner across the table, right opponent.
/// The partner's fan sits on a tinted plate in the viewer's team colour, so the partnerships read at a glance.
struct SpadesOpponentsView: View {
    @EnvironmentObject var game: SpadesManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    let width: CGFloat
    let scale: CGFloat
    let hiddenFromEnd: [Int: Int]  // seat → cards at the end of its fan that are in flight
    let onAnchor: (SpadesFrameSlot, CribbageCardAnchor) -> Void

    private var seats: [Int] { [game.leftOpponentSeat, game.partnerSeat, game.rightOpponentSeat] }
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
        let relativeTeam = game.relativeTeam(ofSeat: seat)
        let isPartner = game.mySeat != nil && seat == game.partnerSeat
        let isToAct = game.isAwaited(seat)
        let isDealer = seat == game.displayTable.dealer
        let badge = game.seatBadge(forSeat: seat)
        let name = game.seatName(seat)
        let hidden = hiddenFromEnd[seat] ?? 0

        return VStack(spacing: 4) {
            SpadesFaceDownFan(
                cards: cards,
                backName: game.cardBack(forSeat: seat),
                sizeScale: fanScale,
                availableWidth: width / 3 - 16,
                rotation: tilt,
                revealed: game.displayIsGameOver,
                seat: seat,
                hiddenFromEnd: hidden,
                onAnchor: onAnchor
            )
            .frame(height: 150 * fanScale + 14)

            HStack(spacing: 4) {
                Image(systemName: CribbageSeatStyle.glyph(forRelativeTeam: relativeTeam))
                    .foregroundStyle(CribbageSeatStyle.color(forRelativeTeam: relativeTeam))
                Text(verbatim: name)
                    .lineLimit(name.contains(" ") ? 2 : 1) //a long name takes a second line before it gets smaller; a single word is never split over two
                    .minimumScaleFactor(0.6)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true) //only a want of width makes it smaller, so the names match whether or not the seat has a badge
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.white.opacity(0.9))

            HStack(spacing: 4) { //the badge pops in when the seat's bid is committed; the slot keeps its height while empty
                Text(verbatim: " ")
                    .font(.caption2.weight(.bold))
                    .frame(width: 0)
                if let badge {
                    SpadesSeatBadgeView(badge: badge)
                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                }
                if isDealer {
                    Image(systemName: "d.circle.fill") //this seat dealt the hand; beside the bid, where it takes no room from the name
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.7))
                }
            }
        }
        .padding(.horizontal, 4)
        .padding(.top, 4)
        .padding(.bottom, 3)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(isPartner && cards.count > hidden ? CribbageSeatStyle.color(forRelativeTeam: 0).opacity(0.14) : .clear) //it lies under the partner's cards, and goes with the last of them
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.white.opacity(isToAct ? 0.55 : 0), lineWidth: 1.5) //whose turn it is
        )
        .animation(.easeInOut(duration: 0.25).speed(motionSpeed), value: isToAct)
        .padding(.horizontal, 2) //keeps the ring off the screen's edge when a name fills its seat's share of the width
        .padding(.top, drop) //the side seats sit a little lower, the ring with everything it goes round
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: SpadesManager.cardsLabel(game.seatName(seat), cards.count)))
        .accessibilityValue(Text(verbatim: game.seatSpokenState(seat)))
    }
}

/// A seat's bid, then its tricks against it. A Nil that has taken a trick is struck through, with the count beside it.
struct SpadesSeatBadgeView: View {
    let badge: SpadesSeatBadge

    var body: some View {
        HStack(spacing: 3) {
            Text(verbatim: badge.text)
                .strikethrough(badge.isBrokenNil, color: Color.lossRed)
            if let taken = badge.tricksTaken {
                Text(verbatim: taken)
                    .monospacedDigit()
            }
        }
        .font(.caption2.weight(.bold))
        .monospacedDigit()
        .foregroundStyle(.white.opacity(0.85))
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 6)
        .background(Capsule().fill(badge.isBrokenNil ? Color.lossRed.opacity(0.3) : .white.opacity(0.18)))
    }
}

/// A face-down fan for a seat the viewer can't see into. Flips face up when the game is over.
struct SpadesFaceDownFan: View {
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
    var onAnchor: ((SpadesFrameSlot, CribbageCardAnchor) -> Void)? = nil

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
