//
//  GolfOpponentsSectionView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 5/10/26.
//

import SwiftUI

struct GolfOpponentsSectionView: View {
    @EnvironmentObject var game: GolfManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    let discardPileZone: CGRect
    let deckZone: CGRect
    var seating: GolfSeating? = nil // around the piles, on a table in two parts
    @Environment(\.tableShape) private var shape

    private var opponentCount: Int { max(game.seats.count - 1, 1) }
    private var opponentSeats: [Int] {
        guard game.seats.count > 2 else { return [] }
        var result: [Int] = []
        for i in 1..<game.seats.count {
            result.append((game.mySeatIndex + i) % game.seats.count)
        }
        return result
    }

    private var handScale: CGFloat {
        if let seating { return seating.scale }
        switch opponentCount {
        case 0...4:
            return 0.5
        case 5...6:
            return 0.35
        default:
            return 0.2
        }
    }
    private var screenWidth: CGFloat {
        shape.size.width
    }
    /// Seats to a row. A shut iPhone Duo is too low for three rows of them.
    private var columns: Int { shape.pose == .narrow && opponentCount > 4 ? 3 : 2 }
    // Vertical padding applied above AND below the horizontal row divider.
    // Negative values pull rows closer together. Tweak this to control row spacing for 5–6 opponents.
    private var rowDividerVerticalPadding: CGFloat {
        opponentCount > 4 ? -10 : 0
    }
    private var frameHeight: CGFloat {
        let cardH: CGFloat = 100 * handScale
        let spacingV: CGFloat = 12 * handScale
        let singleHandHeight = (cardH * 2) + spacingV + 60
        let rowCount = CGFloat((opponentCount + columns - 1) / columns)
        let verticalPadding: CGFloat = 30 + (15 * max(0, rowCount - 1))
        let dividerCount = max(0, rowCount - 1)
        // Each row divider contributes 2pt (its own height) + 2 × verticalPadding
        let dividerContribution: CGFloat = dividerCount * (2 + 2 * rowDividerVerticalPadding)

        return (singleHandHeight * rowCount) + verticalPadding + dividerContribution
    }

    // MARK: 1v1 view
    var body: some View {
        if game.is1v1 || game.seats.count <= 2 {
            let opponentSeat = game.seats.indices.contains(game.mySeatIndex)
                ? (game.mySeatIndex + 1) % max(game.seats.count, 1)
                : 0
            GolfOpponentHandView(
                cards: game.opponentHand,
                faceUpIndices: game.opponentFaceUpIndices,
                discardPileZone: discardPileZone,
                deckZone: deckZone,
                sizeScale: seating?.scale ?? 1,
                cardBackName: game.is1v1 ? game.opponentCardBack : game.cardBack(forSeat: opponentSeat)
            )
            .padding(.vertical, seating == nil ? 30 : 0)
            .frame(maxHeight: seating == nil ? nil : .infinity)

        } else if let seating {
            seatsAroundPiles(seating)
        } else {
            multiOpponentGrid
        }
    }

    // MARK: On a table in two parts
    private func seatsAroundPiles(_ seating: GolfSeating) -> some View {
        let seats = opponentSeats
        let left = Array(seats.prefix(seating.onLeft))
        let above = Array(seats.dropFirst(seating.onLeft).prefix(seating.above))
        let right = Array(seats.dropFirst(seating.onLeft + seating.above))
        return HStack(spacing: 0) {
            if !left.isEmpty { seatGrid(seating.rows(of: left, onLeft: true)) }
            HStack(spacing: 0) {
                ForEach(above, id: \.self) { handContainer(forIndex: 0, seatIndex: $0).frame(maxWidth: .infinity) }
                if above.isEmpty { Color.clear }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .padding(.top, GolfSeating.topPadding)
            .frame(width: left.isEmpty ? nil : seating.pilesWidth)
            if !right.isEmpty { seatGrid(seating.rows(of: right, onLeft: false)) }
        }
        .frame(width: screenWidth)
    }

    private func seatGrid(_ rows: [[Int]]) -> some View {
        VStack(spacing: 0) {
            ForEach(rows, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(row, id: \.self) { handContainer(forIndex: 0, seatIndex: $0).frame(maxWidth: .infinity) }
                }
                .frame(maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var multiOpponentGrid: some View {
        let seats = opponentSeats
        let rows = stride(from: 0, to: seats.count, by: columns).map {
            Array(seats[$0..<min($0 + columns, seats.count)])
        }
        
        VStack(spacing: 10) {
            ForEach(Array(rows.enumerated()), id: \.offset) { rowIndex, rowSeats in
                HStack(spacing: 0) {
                    ForEach(Array(rowSeats.enumerated()), id: \.element) { column, seatIndex in
                        if column > 0 {
                            // Divider between columns
                            Divider()
                                .frame(width: 2)
                                .overlay(Color.white.opacity(0.3))
                                .padding(.vertical, 5)
                        }
                        handContainer(forIndex: rowIndex * columns + column, seatIndex: seatIndex)
                            .frame(maxWidth: .infinity)
                    } //else {
                        // Keep grid balanced if there is an odd number of opponents (fills empty right space)
                        //Color.clear
                            //.frame(maxWidth: .infinity)
                    //}
                }
                
                // Add horizontal divider between rows, unless it's the last row
                if rowIndex < rows.count - 1 {
                    Divider()
                        .frame(height: 2)
                        .overlay(Color.white.opacity(0.3))
                        .padding(.horizontal, 10)
                        //.padding(.vertical, 5)
                }
            }
        }
        .padding(.top, 10)
        .padding(.vertical, opponentCount > 4 && columns == 2 ? 50 : 10)
        //.padding(.bottom, 5)
        .frame(width: screenWidth, height: frameHeight)
    }
    
    // MARK: Individual Hand Container
    @ViewBuilder
    private func handContainer(forIndex index: Int, seatIndex: Int) -> some View {
        let showAnimatedActive = (
            game.phase == .animationPhase ||
            game.isAnimatingOpponentTurn ||
            game.phase == .gameEndPhase && game.opponentHasWon)
        let isActive = showAnimatedActive && seatIndex == game.animatingOpponentSeat

        Group {
            if isActive {
                GolfOpponentHandView(
                    cards: game.opponentHand,
                    faceUpIndices: game.opponentFaceUpIndices,
                    discardPileZone: discardPileZone,
                    deckZone: deckZone,
                    sizeScale: handScale,
                    handRotation: 0, // grid layout never rotates the hand; mirrors arc-view API
                    cardBackName: game.cardBack(forSeat: seatIndex)
                )
            } else if seatIndex < game.allHands.count {
                staticOpponentHand(
                    cards: game.allHands[seatIndex],
                    faceUpIndices: game.allFaceUpIndices[seatIndex],
                    cardBackName: game.cardBack(forSeat: seatIndex)
                )
            }
        }
        .zIndex(isActive ? 1 : 0)
    }

    // MARK: Static Opponent Hand (2x3 Grid)
    @ViewBuilder
    private func staticOpponentHand(cards: [Card], faceUpIndices: Set<Int>, cardBackName: String = "cardBackRed") -> some View {
        let cardW: CGFloat = 91 * handScale
        let cardH: CGFloat = 130 * handScale
        let spacingH: CGFloat = 24 * handScale
        let spacingV: CGFloat = 12 * handScale
        let revealAll = game.isGameOver

        var cancelledSet: Set<Int> {
            guard cards.count == 6 else { return [] }
            var result: Set<Int> = []
            for (top, bottom) in [(0, 3), (1, 4), (2, 5)] {
                if faceUpIndices.contains(top) && faceUpIndices.contains(bottom) && cards[top].rank == cards[bottom].rank {
                    result.insert(top)
                    result.insert(bottom)
                }
            }
            return result
        }

        VStack(spacing: spacingV) {
            ForEach(0..<2, id: \.self) { row in
                HStack(spacing: spacingH) {
                    ForEach(0..<3, id: \.self) { col in
                        let index = row * 3 + col
                        if index < cards.count {
                            let isFaceUp = faceUpIndices.contains(index)
                            // Base rotation for individual cards if needed, container handles the 90/-90 macro rotation
                            let cardFlip: Double = (revealAll || isFaceUp) ? 0 : -180
                            let isCancelled = cancelledSet.contains(index)

                            CardView(frontImage: cards[index].imageName, backImageName: cardBackName, cardHeight: cardH, rotation: cardFlip)
                                .frame(width: cardW, height: cardH)
                                .opacity(isCancelled ? 0.8 : 1.0)
                                .shadow(color: .black.opacity(0.25), radius: 4)
                                .animation(
                                    .spring(response: 0.6, dampingFraction: 0.7).delay(Double(index) * 0.1).speed(motionSpeed),
                                    value: revealAll
                                )
                        }
                    }
                }
            }
        }
        .frame(width: cardW * 3 + spacingH * 2, height: cardH * 2 + spacingV)
    }
}
