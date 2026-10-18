//
//  IdiotOpponentsView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/25/26.
//

import SwiftUI

/// The 1-4 other seats (SPEC §5): 2 players → one plate centred; 3 → two side by side; 4 → three across; 5 → four
/// in a 2x2 grid. Each plate shows the seat's name, a to-act ring, its hand as a capped fan of backs, its 3+3
/// stacks (`IdiotStacksView`, scaled down and non-interactive), and a finished-place badge once it's out.
struct IdiotOpponentsView: View {
    @EnvironmentObject var game: IdiotManager

    let width: CGFloat
    let scale: CGFloat
    let hiddenFromEnd: [Int: Int]  // seat → cards at the end of its hand fan that are in flight
    var hiddenFaceUpIDs: [Int: Set<Int>] = [:]  // seat → face-up card ids in flight
    var hiddenFaceDownIndices: [Int: Set<Int>] = [:]  // seat → flipped blind slots in flight
    let onAnchor: (IdiotFrameSlot, CribbageCardAnchor) -> Void

    private var seats: [Int] { game.opponentSeats }
    private var stackScale: CGFloat { 0.58 * scale }
    private var fanScale: CGFloat { 0.3 * scale }
    /// Each plate's share of its row: 1-3 plates side by side, or two per row in the 2x2 grid.
    private var plateWidth: CGFloat { width / CGFloat(seats.count <= 3 ? max(seats.count, 1) : 2) }
    /// The 3+3 stack at its design size, shrunk until it fits the plate (three plates in a row leave little room).
    private var stackCardHeight: CGFloat { min(150 * stackScale, (plateWidth - 16) / IdiotStacksView.widthPerCardHeight) }

    var body: some View {
        Group {
            if seats.count <= 3 {
                row(seats)
            } else {
                VStack(spacing: 10 * scale) {
                    row(Array(seats.prefix(2)))
                    row(Array(seats.suffix(from: 2)))
                }
            }
        }
        .frame(width: width)
    }

    private func row(_ rowSeats: [Int]) -> some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(rowSeats.enumerated()), id: \.element) { index, seat in
                plate(seat: seat, tilt: tilt(index: index, of: rowSeats.count))
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func tilt(index: Int, of count: Int) -> Double {
        guard count > 1 else { return 0 }
        let mid = Double(count - 1) / 2
        return (Double(index) - mid) * 10
    }

    private func plate(seat: Int, tilt: Double) -> some View {
        let table = game.displayTable
        let hand = table.hands.indices.contains(seat) ? table.hands[seat] : []
        let faceUp = table.faceUp.indices.contains(seat) ? table.faceUp[seat] : []
        let faceDown = table.faceDown.indices.contains(seat) ? table.faceDown[seat] : []
        let faceUpSlots = table.faceUpSlots.flatMap { $0.indices.contains(seat) ? $0[seat] : nil }
        let relativeSeat = game.relativeSeat(of: seat)
        let isToAct = table.actor == seat
        let place = game.placeLabel(forSeat: seat)

        return VStack(spacing: 4) {
            IdiotFaceDownFan(
                cards: hand,
                backName: game.cardBack(forSeat: seat),
                sizeScale: fanScale,
                availableWidth: plateWidth - 16,
                rotation: tilt,
                seat: seat,
                hiddenFromEnd: hiddenFromEnd[seat] ?? 0,
                onAnchor: onAnchor
            )
            .frame(height: 150 * fanScale + 14)

            nameRow(seat: seat, relativeSeat: relativeSeat, place: place)

            IdiotStacksView(
                isViewer: false,
                seat: seat,
                faceDown: faceDown,
                faceUp: faceUp,
                faceUpSlots: faceUpSlots,
                backName: game.cardBack(forSeat: seat),
                cardHeight: stackCardHeight,
                activeZone: table.zoneInPlay(forSeat: seat),
                revealFaceDown: game.displayIsGameOver,
                hiddenFaceUpIDs: hiddenFaceUpIDs[seat] ?? [],
                hiddenFaceDownIndices: hiddenFaceDownIndices[seat] ?? [],
                onAnchor: onAnchor
            )
        }
        .padding(.horizontal, 6)
        .padding(.top, 4)
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.white.opacity(isToAct ? 0.55 : 0), lineWidth: 1.5) //whose turn it is
        )
        .animation(.easeInOut(duration: 0.25), value: isToAct)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: IdiotManager.cardsLabel(game.seatName(seat), hand.count)))
        .accessibilityValue(Text(verbatim: place ?? ""))
    }

    private func nameRow(seat: Int, relativeSeat: Int, place: String?) -> some View {
        HStack(spacing: 4) {
            Image(systemName: IdiotSeatStyle.glyph(forRelativeSeat: relativeSeat))
                .foregroundStyle(IdiotSeatStyle.color(forRelativeSeat: relativeSeat))
            Text(verbatim: game.seatName(seat))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if let place {
                IdiotPlaceBadge(place: place)
            }
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.white.opacity(0.9))
    }
}

/// A face-down fan for a seat the viewer can't see into, capped visually at ~8 cards with a count badge for more.
/// Flips face up when the game is over.
struct IdiotFaceDownFan: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 }

    let cards: [Card]
    let backName: String
    let sizeScale: CGFloat
    let availableWidth: CGFloat
    var rotation: Double = 0
    var seat: Int? = nil           // set where a flight can launch from this fan
    var hiddenFromEnd: Int = 0     // cards at the end of the fan that are in flight
    var onAnchor: ((IdiotFrameSlot, CribbageCardAnchor) -> Void)? = nil

    static let visualCap = 8
    private var visibleCards: [Card] { Array(cards.suffix(Self.visualCap)) }
    private var overflow: Int { max(0, cards.count - Self.visualCap) }
    private var cardWidth: CGFloat { 105 * sizeScale }
    private var cardHeight: CGFloat { 150 * sizeScale }
    private var step: CGFloat {
        guard visibleCards.count > 1 else { return cardWidth }
        return min(cardWidth * 0.4, (availableWidth - cardWidth) / CGFloat(visibleCards.count - 1))
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            RotatedHandLayout(
                rotation: .degrees(rotation),
                spacing: step - cardWidth,
                sizeScale: sizeScale,
                cardWidth: cardWidth,
                cardHeight: cardHeight
            ) {
                ForEach(Array(visibleCards.enumerated()), id: \.element.id) { index, card in
                    let centerOffset = Double(visibleCards.count - 1) / 2.0
                    let angle = Angle.degrees((Double(index) - centerOffset) * -2.5 + rotation)

                    CardView(frontImage: card.imageName, backImageName: backName, cardHeight: cardHeight, rotation: 180)
                        .frame(width: cardWidth, height: cardHeight)
                        .rotationEffect(angle)
                        .shadow(color: .black.opacity(0.25), radius: 6)
                        .opacity(index >= visibleCards.count - hiddenFromEnd ? 0 : 1)
                        .reportsCribbageAnchor(angle: angle, height: cardHeight) { anchor in
                            if let seat { onAnchor?(.opponentSlot(seat: seat, index: index), anchor) }
                        }
                        .modifier(CribbageDealEntrance(index: index))
                }
            }
            if overflow > 0 {
                Text(verbatim: "+\(overflow)")
                    .font(.caption2.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.9))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(.black.opacity(0.35)))
            }
        }
    }
}
