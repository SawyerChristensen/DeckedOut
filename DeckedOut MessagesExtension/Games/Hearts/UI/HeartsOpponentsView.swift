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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    let width: CGFloat
    let scale: CGFloat
    let hiddenFromEnd: [Int: Int]  // seat → cards at the end of its fan that are in flight
    let onAnchor: (HeartsFrameSlot, CribbageCardAnchor) -> Void

    private var seats: [Int] { [game.leftOpponentSeat, game.acrossOpponentSeat, game.rightOpponentSeat] }
    private var fanScale: CGFloat { 0.34 * scale }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(seats.enumerated()), id: \.element) { index, seat in
                seatView(seat: seat, tilt: index == 0 ? -12 : (index == 2 ? 12 : 0))
            }
        }
        .frame(width: width)
    }

    private func seatView(seat: Int, tilt: Double) -> some View {
        let cards = game.displayTable.hands.indices.contains(seat) ? game.displayTable.hands[seat] : []
        let relativeSeat = game.relativeSeat(of: seat)
        let isToAct = game.sessionID != nil && game.lobbyIsFull && !game.displayTable.isOver && game.displayTable.actor == seat //nobody is to act while a seat is still open, or with no game loaded
        // Cards a seat has passed stay in its hand until the exchange: they are out of its fan from the moment they're passed.
        let hidden = max(game.passedCardCount(forSeat: seat), hiddenFromEnd[seat] ?? 0)
        let fanWidth = width / 3 - 28 //inside the ring at both ends, its turned end cards included
        let reach = HeartsFaceDownFan.reach(sizeScale: fanScale, availableWidth: fanWidth, rotation: tilt)
        let name = game.seatName(seat)

        return VStack(spacing: 4) {
            HeartsFaceDownFan(
                cards: cards,
                dealKey: game.displayTable.handNumber,
                backName: game.cardBack(forSeat: seat),
                sizeScale: fanScale,
                availableWidth: fanWidth,
                rotation: tilt,
                revealed: game.displayIsGameOver,
                seat: seat,
                hiddenFromEnd: hidden,
                onAnchor: onAnchor
            )
            .padding(.top, reach.up - 75 * fanScale) //the room the fan really takes: its cards stand out of the frame it reports, a side seat's further than the middle's, which also sets that seat lower
            .padding(.bottom, reach.down - 75 * fanScale)

            HStack(spacing: 4) {
                Image(systemName: HeartsSeatStyle.glyph(forRelativeSeat: relativeSeat))
                    .foregroundStyle(HeartsSeatStyle.color(forRelativeSeat: relativeSeat))
                Text(verbatim: name)
                    .lineLimit(name.contains(" ") ? 2 : 1) //a long name takes a second line before it gets smaller; a single word is never split over two
                    .minimumScaleFactor(0.6)
                    .multilineTextAlignment(.center)
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.white.opacity(0.9))

            HStack(spacing: 4) {
                HeartsPointsBadge(points: game.displayTable.handPoints.indices.contains(seat) ? game.displayTable.handPoints[seat] : 0)
                if seat == game.displayTable.dealer {
                    Image(systemName: "d.circle.fill") //this seat dealt the hand; beside the points, where it takes no room from the name
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.7))
                }
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(isToAct ? 0.12 : 0)) //whose turn it is: the seat lights up, with a ring round it
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.white.opacity(isToAct ? 0.7 : 0), lineWidth: 2)
        )
        .animation(.easeInOut(duration: 0.25).speed(motionSpeed), value: isToAct)
        .padding(.horizontal, 2) //between one seat's ring and the next's
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: HeartsManager.cardsLabel(name, max(0, cards.count - game.passedCardCount(forSeat: seat)))))
        .accessibilityValue(Text(verbatim: game.seatAccessibilityValue(seat)))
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
            Text(verbatim: points.formatted())
                .monospacedDigit()
        }
        .font(.caption2.weight(.bold))
        .foregroundStyle(.white.opacity(points > 0 ? 1 : 0.4))
        .padding(.horizontal, 6)
        .padding(.vertical, 1)
        .background(Capsule().fill(points > 0 ? HeartsSeatStyle.pointsRed : .white.opacity(0.08)))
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
    let dealKey: Int               // the hand being played: each one is a deal of its own
    let backName: String
    let sizeScale: CGFloat
    let availableWidth: CGFloat
    var rotation: Double = 0
    var revealed: Bool = false
    var seat: Int? = nil           // set where a flight can launch from this fan
    var hiddenFromEnd: Int = 0     // cards at the end of the fan that are in flight
    var onAnchor: ((HeartsFrameSlot, CribbageCardAnchor) -> Void)? = nil

    /// The deal whose backs have had their entrance. The three a seat gets in the pass join a fan that has been
    /// dealt, where the flight that brought them faded out: they are simply there as the exchange lands. Growing
    /// them in as well, most of a second later at the end of the fan, would make them land, vanish and come back.
    @State private var dealtKey: Int? = nil

    private var cardWidth: CGFloat { 105 * sizeScale } // 150 * 0.7
    private var cardHeight: CGFloat { 150 * sizeScale }
    private var step: CGFloat { Self.step(count: cards.count, cardWidth: cardWidth, availableWidth: availableWidth) }

    /// How far apart the cards sit: a comfortable overlap, squeezed so a full 13 still fits the seat's share of the width.
    private static func step(count: Int, cardWidth: CGFloat, availableWidth: CGFloat) -> CGFloat {
        guard count > 1 else { return cardWidth }
        return min(cardWidth * 0.4, (availableWidth - cardWidth) / CGFloat(count - 1))
    }

    /// Each card's own turn, over the fan's.
    private static func cardAngle(_ placeFromMiddle: Double) -> Double { placeFromMiddle * -2.5 }

    /// How far a full hand of 13 reaches above and below the fan's middle, corners included. `RotatedHandLayout` reports
    /// one upright card's height, and a turned fan's end cards stand well clear of that. It is the full hand's reach
    /// whatever is left of it, so nothing under the fan moves as cards are played.
    static func reach(sizeScale: CGFloat, availableWidth: CGFloat, rotation: Double) -> (up: CGFloat, down: CGFloat) {
        let width = 105 * sizeScale, height = 150 * sizeScale
        let step = step(count: 13, cardWidth: width, availableWidth: availableWidth)
        let turn = rotation * .pi / 180
        var up: CGFloat = 0, down: CGFloat = 0
        for place in -6...6 {
            let x = CGFloat(place) * step, y = -abs(CGFloat(place)) * HandMetrics.fanRisePerCard * sizeScale
            let middle = x * sin(turn) + y * cos(turn)
            let angle = (rotation + cardAngle(Double(place))) * .pi / 180
            let halfHeight = (abs(width * sin(angle)) + abs(height * cos(angle))) / 2
            up = max(up, halfHeight - middle)
            down = max(down, halfHeight + middle)
        }
        return (up, down)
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
                let angle = Angle.degrees(Self.cardAngle(Double(index) - centerOffset) + rotation)

                CardView(frontImage: card.imageName, backImageName: backName, cardHeight: cardHeight, rotation: revealed ? 360 : 180)
                    .frame(width: cardWidth, height: cardHeight)
                    .rotationEffect(angle)
                    .shadow(color: .black.opacity(0.25), radius: 6)
                    .opacity(index >= cards.count - hiddenFromEnd ? 0 : 1)
                    .animation(.spring(response: 0.6, dampingFraction: 0.7).delay(Double(index) * 0.05).speed(motionSpeed), value: revealed)
                    .reportsCribbageAnchor(angle: angle, height: cardHeight) { anchor in
                        if let seat { onAnchor?(.opponentSlot(seat: seat, index: index), anchor) }
                    }
                    .modifier(CribbageDealEntrance(index: index, isDealing: dealtKey != dealKey))
            }
        }
        .onAppear { markDealt(dealKey) }
        .onChange(of: dealKey) { _, key in markDealt(key) }
    }

    /// After this pass, so the backs of the deal that is on screen now get their entrance and none that comes later in it does.
    private func markDealt(_ key: Int) {
        DispatchQueue.main.async { dealtKey = key }
    }
}
