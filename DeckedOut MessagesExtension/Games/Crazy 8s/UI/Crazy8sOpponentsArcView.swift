//
//  Crazy8sOpponentsArcView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 5/5/26.
//

import SwiftUI

struct Crazy8sOpponentsArcView: View {
    @EnvironmentObject var game: Crazy8sManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    let discardPileZone: CGRect
    let deckZone: CGRect
    var around: CGFloat? = nil // the height they share with the deck, which they sit around, on a split table
    @Environment(\.tableShape) private var shape

    private var opponentCount: Int { max(game.seats.count - 1, 1) }

    // All opponent seats in clockwise order starting from the player's left
    private var opponentSeats: [Int] {
        guard game.seats.count > 2 else { return [] }
        var result: [Int] = []
        for i in 1..<game.seats.count {
            result.append((game.mySeatIndex + i) % game.seats.count)
        }
        return result
    }

    /// Over the deck and the player's own hand on an iPhone Duo, or on a half folded one's upper half.
    private var rows: SeatRows? {
        guard shape.isDuo, around == nil else { return nil }
        return SeatRows(count: opponentCount, width: screenWidth, height: shape.crease.map { $0.upperHeight - 36 } ?? shape.size.height - (shape.pose == .narrow ? 424 : 410)) //there the selected suit's text comes between them and the discard pile
    }
    private var handScale: CGFloat { return rows?.handScale ?? (around == nil ? 1.0 / sqrt(CGFloat(opponentCount)) : SeatArc.handScale(of: opponentCount)) } // 1 = 1.0, 2 = 0.71, 3 = 0.58, 4 = 0.5, 5 = 0.45...
    private var scaledCardHeight: CGFloat { 150 * handScale }
    private var screenWidth: CGFloat {
        shape.size.width
    }
    private var frameHeight: CGFloat {
        return around ?? rows?.height ?? (100 / handScale) + 20 // the addition for spacing beyond the arc
    }
    /// What one hand has of it: on a split table two stand side by side, and with more the outer ones stand upright.
    private var handWidth: CGFloat {
        guard let around else { return rows?.handWidth ?? screenWidth }
        if opponentCount == 2 { return screenWidth / 2 - 10 }
        return min(around - 16, arcAroundDeck.length / CGFloat(opponentCount - 1) - scaledCardHeight * 0.4)
    }
    private var arcAroundDeck: SeatArc {
        SeatArc(rx: (screenWidth - scaledCardHeight) / 2 - 34, ry: (frameHeight - scaledCardHeight) / 2 - 20) // the outer hands are level with the middle of it all
    }

    // MARK: 1v1 view
    var body: some View {
        if game.is1v1 || game.seats.count <= 2 {
            let opponentSeat = game.seats.indices.contains(game.mySeatIndex)
                ? (game.mySeatIndex + 1) % max(game.seats.count, 1)
                : 0
            Crazy8sOpponentHandView(
                cards: game.opponentHand,
                discardPileZone: discardPileZone,
                deckZone: deckZone,
                cardBackName: game.is1v1 ? game.opponentCardBack : game.cardBack(forSeat: opponentSeat)
            )
        } else {
            multiOpponentArc
        }
    }

    // MARK: Groupchat view
    private var multiOpponentArc: some View {
        let seats = opponentSeats
        let count = seats.count
        let showAnimatedActive = (
            game.phase == .animationPhase ||
            game.phase == .mainPhase || //not completely sure why we need main phase here
            game.isAnimatingOpponentTurn || game.phase == .gameEndPhase)

        return ZStack {
            ForEach(Array(seats.enumerated()), id: \.element) { index, seatIndex in
                let pos = placement(for: index, count: count)
                let isActive = showAnimatedActive && seatIndex == game.animatingOpponentSeat

                Group {
                    if isActive {
                        Crazy8sOpponentHandView(
                            cards: game.opponentHand,
                            discardPileZone: discardPileZone,
                            deckZone: deckZone,
                            sizeScale: handScale,
                            handRotation: pos.rotation,
                            availableWidth: handWidth,
                            cardBackName: game.cardBack(forSeat: seatIndex)
                        )
                    } else if seatIndex < game.allHands.count {
                        staticOpponentHand(cards: game.allHands[seatIndex], cardBackName: game.cardBack(forSeat: seatIndex))
                            .rotationEffect(.degrees(pos.rotation))
                    }
                }
                .offset(x: pos.x, y: pos.y)
                .zIndex(isActive ? 1 : 0)
            }
        }
        .frame(width: screenWidth, height: frameHeight)
    }

    // MARK: Placement
    private struct OpponentPlacement {
        let x: CGFloat       // horizontal offset from ZStack center
        let y: CGFloat       // vertical offset from ZStack center
        let rotation: Double // z-axis rotation in degrees, positive = clockwise
    }

    // Dynamic Distribution Rule:
    // N == 1: Center
    // N == 2: Sweeps from -45° to 45° to create a /\ shape
    // N >= 3: Sweeps from -90° to 90° to create a П shape, evenly spaced
    private func placement(for index: Int, count: Int) -> OpponentPlacement {
        if count == 1 {
            return OpponentPlacement(x: 0, y: 0, rotation: 0)
        }

        if around != nil && count == 2 { //side by side over the deck
            let side: CGFloat = index == 0 ? -1 : 1
            return OpponentPlacement(x: side * screenWidth / 4, y: (scaledCardHeight - frameHeight) / 2 + 22, rotation: Double(side) * 5)
        }

        if around != nil {
            let seat = arcAroundDeck.seat(index, of: count)
            return OpponentPlacement(x: seat.x, y: seat.y, rotation: seat.degrees)
        }

        if let seat = rows?.seat(index) {
            return OpponentPlacement(x: seat.x, y: seat.y, rotation: seat.degrees)
        }

        // 1. Determine the maximum angle spread
        let maxAngle: Double = count == 2 ? 60 : 90.0

        // 2. Calculate this specific opponent's angle mapping (theta)
        let fraction = Double(index) / Double(count - 1)
        let thetaDegrees = -maxAngle + fraction * (2 * maxAngle)
        let thetaRadians = thetaDegrees * .pi / 180.0

        // 3. Define the bounds of our elliptical arc
        let edgeInset: CGFloat = 30
        let rx = (screenWidth / 2) - (scaledCardHeight / 2) - edgeInset //width
        let ry = 70 / handScale //height
        
        // 4. Calculate the center pivot point (cy) for the ellipse
        // The top of the arc should sit near the top of the frame.
        let topY = (-frameHeight / 2) + (scaledCardHeight / 2) + 10
        let cy = topY + ry

        // 5. Calculate X and Y using parametric equation for an ellipse
        let x = rx * CGFloat(sin(thetaRadians))
        // We subtract from `cy` because in SwiftUI, smaller Y values go UP towards the top of the screen.
        let y = cy - ry * CGFloat(cos(thetaRadians))

        return OpponentPlacement(x: x, y: y, rotation: thetaDegrees)
    }

    @ViewBuilder
    private func staticOpponentHand(cards: [Card], cardBackName: String = "cardBackRed") -> some View {
        let m = HandMetrics.metrics(count: cards.count, availableWidth: handWidth / handScale, scale: handScale)
        let cardW: CGFloat = m.width
        let cardH: CGFloat = m.height
        let sp: CGFloat = m.spacing
        let center = Double(cards.count - 1) / 2.0
        let fan: Double = m.fanStep
        let yMult = Double(m.riseStep)

        HStack(spacing: sp) {
            ForEach(cards) { card in
                let idx = cards.firstIndex(of: card)!
                let angle = Angle.degrees((Double(idx) - center) * -fan)
                let yOff = -abs((Double(idx) - center) * yMult)
                let reveal: Double = game.isGameOver ? 360 : 180

                CardView(frontImage: card.imageName, backImageName: cardBackName, cardHeight: cardH, rotation: reveal, upsideDown: true)
                    .modifier(OpponentFanOrder(index: idx, rotation: reveal))
                    .rotationEffect(angle)
                    .offset(y: yOff)
                    .shadow(color: .black.opacity(0.25), radius: 20)
                    .animation(
                        .spring(response: 0.6, dampingFraction: 0.7).delay(Double(idx) * 0.1).speed(motionSpeed),
                        value: game.isGameOver
                    )
            }
            .frame(width: cardW, height: cardH)
        }
        .frame(height: cardH)
    }
}
