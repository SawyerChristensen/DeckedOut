//
//  IdiotOpponentsView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/25/26.
//

import SwiftUI

/// The 1-4 other seats (SPEC §5): 2 players → one plate centred; 3 → two side by side; 4 → three across; 5 → four
/// in a 2x2 grid that goes round the table as the turn does: up the left side, across the top, down the right.
/// Each plate shows the seat's hand as a capped fan of backs, its name, its 3+3 stacks (`IdiotStacksView`, scaled
/// down and non-interactive), a ring round all of that while the table waits on it, and once it's out its place,
/// where its hand was: beside the name neither of the two could be read in full.
struct IdiotOpponentsView: View {
    @EnvironmentObject var game: IdiotManager
    @Environment(\.tableShape) private var shape

    let width: CGFloat
    let scale: CGFloat
    var columnWidth: CGFloat? = nil // set where four seats stand beside the pile, two on each side
    let hiddenFromEnd: [Int: Int]  // seat → cards at the end of its hand fan that are in flight
    var hiddenFaceUpIDs: [Int: Set<Int>] = [:]  // seat → face-up card ids in flight
    var hiddenFaceDownIndices: [Int: Set<Int>] = [:]  // seat → flipped blind slots in flight
    let onAnchor: (IdiotFrameSlot, IdiotCardAnchor) -> Void

    private var seats: [Int] { game.opponentSeats }
    private var fanScale: CGFloat { IdiotTableLayout.plateFanCard / 150 * scale }
    /// Each plate's share of its row: 1-3 plates side by side, or two per row in the 2x2 grid.
    private var plateWidth: CGFloat { columnWidth ?? width / CGFloat(standsInOneRow ? max(seats.count, 1) : 2) }
    private var standsInOneRow: Bool { seats.count <= 3 || shape.splitsTable } // a split table has the width for four
    /// The 3+3 stack at its design size, shrunk until it fits the plate (three plates in a row leave little room).
    private var stackCardHeight: CGFloat {
        min(IdiotTableLayout.plateStackCard * scale, (plateWidth - 2 * IdiotTableLayout.plateSidePadding) / IdiotStacksView.widthPerCardHeight)
    }

    var body: some View {
        Group {
            if let columnWidth {
                SeatColumns(seats: seats, columnWidth: columnWidth) { seat, side in
                    plate(seat: seat, tilt: side == .leading ? -5 : 5, rowSeats: side == .leading ? Array(seats.prefix(2)) : Array(seats.suffix(2)))
                }
            } else if standsInOneRow {
                row(seats)
            } else {
                VStack(spacing: IdiotTableLayout.plateRowSpacing * scale) {
                    row([seats[1], seats[2]]) // the two further round the table
                    row([seats[0], seats[3]]) // the viewer's neighbours: next to play on the left, last on the right
                }
            }
        }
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

    /// A seat's name over its cards. Every name in a row takes the room of the tallest, whoever's turn it is, so that
    /// the cards under them stay level. Three plates side by side are too narrow for "Left Opponent" in many languages:
    /// there a name can take a second line (the tables with three have the height for it), in text that stops growing
    /// while the longest word still fits.
    private func nameRow(seat: Int, isToAct: Bool, rowSeats: [Int]) -> some View {
        let isNarrow = rowSeats.count > 2
        return ZStack {
            ForEach(rowSeats, id: \.self) { other in
                IdiotSeatNameRow(name: game.seatName(other), relativeSeat: game.relativeSeat(of: other), isToAct: true, lines: isNarrow ? 2 : 1)
                    .hidden()
            }
            IdiotSeatNameRow(name: game.seatName(seat), relativeSeat: game.relativeSeat(of: seat), isToAct: isToAct, lines: isNarrow ? 2 : 1)
        }
        .dynamicTypeSize(...(isNarrow ? DynamicTypeSize.xLarge : .accessibility5))
    }

    private func plate(seat: Int, tilt: Double, rowSeats: [Int]) -> some View {
        let table = game.displayTable
        let hand = table.hands.indices.contains(seat) ? table.hands[seat] : []
        let faceUp = table.faceUp.indices.contains(seat) ? table.faceUp[seat] : []
        let faceDown = table.faceDown.indices.contains(seat) ? table.faceDown[seat] : []
        let faceUpSlots = table.faceUpSlots.flatMap { $0.indices.contains(seat) ? $0[seat] : nil }
        let isToAct = table.actor == seat && game.lobbyIsFull && game.sessionID != nil //no session: a message that couldn't be read, with the placeholder deal behind it

        return VStack(spacing: 4) {
            IdiotFaceDownFan(
                cardCount: hand.count,
                backName: game.cardBack(forSeat: seat),
                sizeScale: fanScale,
                availableWidth: plateWidth - 2 * IdiotTableLayout.plateSidePadding,
                rotation: tilt,
                seat: seat,
                hiddenFromEnd: hiddenFromEnd[seat] ?? 0,
                showsCount: game.placeLabel(forSeat: seat) == nil,
                onAnchor: onAnchor
            )
            .frame(height: IdiotTableLayout.plateFanCard * scale + IdiotTableLayout.fanHeadroom)
            .overlay {
                if let place = game.placeLabel(forSeat: seat) {
                    IdiotPlaceBadge(place: place)
                        .frame(width: plateWidth - 2 * IdiotTableLayout.plateSidePadding) //an empty fan is one card wide
                }
            }

            nameRow(seat: seat, isToAct: isToAct, rowSeats: rowSeats)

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
        .idiotTurnRing(isOn: isToAct)
        .animation(.easeInOut(duration: 0.25), value: isToAct)
        // One element per seat: how many cards it holds, then what lies in front of it.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: IdiotManager.cardsLabel(game.seatName(seat), hand.count)))
        .accessibilityValue(Text(verbatim: game.tableCardsDescription(forSeat: seat)))
    }
}

/// A face-down fan for a seat the viewer can't see into, capped visually at 8 cards with a count badge for more.
/// The backs are told apart by position alone, so a hand that changes (a pile picked up) keeps the cards it shows.
struct IdiotFaceDownFan: View {
    let cardCount: Int
    let backName: String
    let sizeScale: CGFloat
    let availableWidth: CGFloat
    var rotation: Double = 0
    var seat: Int? = nil           // set where a flight can launch from this fan
    var hiddenFromEnd: Int = 0     // cards at the end of the fan that are in flight
    var showsCount = true          // false under a place badge, which would cover half the number
    var onAnchor: ((IdiotFrameSlot, IdiotCardAnchor) -> Void)? = nil

    /// The cards this fan held when it appeared are dealt in; later arrivals land as flights.
    @State private var hasDealt = false

    static let visualCap = 8
    private var visibleCount: Int { min(cardCount, Self.visualCap) }
    private var cardWidth: CGFloat { 105 * sizeScale }
    private var cardHeight: CGFloat { 150 * sizeScale }
    private var fromCentre: Double { Double(max(visibleCount - 1, 0)) / 2 } // the end cards' distance from the middle one, in cards
    private func angle(of index: Int) -> Angle { .degrees((Double(index) - fromCentre) * -2.5 + rotation) }
    /// Half the width and half the height a card covers once it is turned.
    private func halfExtent(_ angle: Angle) -> CGSize {
        let (c, s) = (CGFloat(abs(cos(angle.radians))), CGFloat(abs(sin(angle.radians))))
        return CGSize(width: (cardWidth * c + cardHeight * s) / 2, height: (cardHeight * c + cardWidth * s) / 2)
    }

    /// The distance between two cards: under half a card, or what keeps the turned end cards inside the plate.
    private var step: CGFloat {
        guard visibleCount > 1 else { return cardWidth }
        let ends = [angle(of: 0), angle(of: visibleCount - 1)].map { halfExtent($0).width }.max() ?? cardWidth / 2
        let turn = Angle.degrees(rotation).radians
        let rise = CGFloat(fromCentre) * HandMetrics.fanRisePerCard * sizeScale
        let room = availableWidth / 2 - ends - rise * CGFloat(abs(sin(turn)))
        return min(cardWidth * 0.4, room / (CGFloat(fromCentre) * CGFloat(cos(turn))))
    }

    /// The ends of the fan ride up, and a turned fan has one end higher still: what it takes to bring all of it back
    /// to the middle of its frame, and so inside the ring.
    private var drop: CGFloat {
        let turn = Angle.degrees(rotation).radians
        var top: CGFloat = 0, bottom: CGFloat = 0
        for index in 0..<visibleCount {
            let x = CGFloat(Double(index) - fromCentre) * step
            let rise = CGFloat(abs(Double(index) - fromCentre)) * HandMetrics.fanRisePerCard * sizeScale
            let y = x * CGFloat(sin(turn)) - rise * CGFloat(cos(turn)) // where `RotatedHandLayout` puts the card
            let half = halfExtent(angle(of: index)).height
            top = min(top, y - half)
            bottom = max(bottom, y + half)
        }
        return -(top + bottom) / 2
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
                ForEach(0..<visibleCount, id: \.self) { index in
                    let angle = angle(of: index)

                    CardView(frontImage: "", backImageName: backName, cardHeight: cardHeight, rotation: 180)
                        .frame(width: cardWidth, height: cardHeight)
                        .rotationEffect(angle)
                        .shadow(color: .black.opacity(0.25), radius: 6)
                        .opacity(index >= visibleCount - hiddenFromEnd ? 0 : 1)
                        .reportsIdiotAnchor(angle: angle, height: cardHeight) { anchor in
                            if let seat { onAnchor?(.opponentSlot(seat: seat, index: index), anchor) }
                        }
                        .modifier(IdiotDealEntrance(order: index, isDealing: !hasDealt))
                }
            }
            if showsCount, cardCount > Self.visualCap {
                IdiotCountBadge(text: "\(cardCount)")
            }
        }
        .offset(y: drop)
        .onAppear {
            // After this pass, so the cards already here get their entrance and nothing that comes later does.
            DispatchQueue.main.async { hasDealt = true }
        }
    }
}
