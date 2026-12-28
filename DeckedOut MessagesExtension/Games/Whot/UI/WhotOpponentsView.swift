//
//  WhotOpponentsView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// The 1-4 other seats: one plate centred with two players, two side by side with three, three across with four,
/// and with five a 2x2 grid whose lower row is the viewer's neighbours and whose upper row is the two further
/// round the table, so every plate sits where its name says ("Top Left Opponent" over "Left Opponent").
struct WhotOpponentsView: View {
    @EnvironmentObject var game: WhotManager
    @Environment(\.tableShape) private var shape

    let width: CGFloat
    let scale: CGFloat
    var hiddenFromEnd: [Int: Int] = [:]   // seat → cards at the end of its hand fan that are in flight
    var flashingSeats: Set<Int> = []      // seats an 8 is passing over right now
    let onAnchor: (WhotFrameSlot, CribbageCardAnchor) -> Void

    /// Rows of plates, top first; within a row, clockwise from the viewer's left.
    private var rows: [[Int]] {
        let seats = game.opponentSeats
        guard seats.count == 4, !shape.splitsTable else { return [seats] } //a split table has the width for four side by side
        return [[seats[1], seats[2]], [seats[0], seats[3]]]
    }

    var body: some View {
        VStack(spacing: 4 * scale) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, rowSeats in
                HStack(alignment: .top, spacing: 0) {
                    ForEach(Array(rowSeats.enumerated()), id: \.element) { index, seat in
                        WhotSeatPlate(
                            seat: seat,
                            rowSeats: rowSeats,
                            fanScale: WhotSeatPlate.fanScale * scale,
                            availableWidth: width / CGFloat(max(rowSeats.count, 1)) - 20,
                            tilt: tilt(index: index, of: rowSeats.count),
                            steepestTilt: tilt(index: rowSeats.count - 1, of: rowSeats.count),
                            hiddenFromEnd: hiddenFromEnd[seat] ?? 0,
                            isFlashing: flashingSeats.contains(seat),
                            onAnchor: onAnchor
                        )
                        .padding(.horizontal, 2) //a long name shrinks before it pushes the ring against the side of the screen
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .frame(width: width)
    }

    private func tilt(index: Int, of count: Int) -> Double {
        guard count > 1 else { return 0 }
        let mid = Double(count - 1) / 2
        return (Double(index) - mid) * 10
    }
}

/// One seat the viewer can't see into: its hand as a face-down fan with the number of cards on it, a red "+N" while
/// it owes a pick, "Last card!" in place of the number at one card, and its name on a line of its own. A ring says
/// whose turn it is, and a gold one who won; the plate leaves room over the fan for its raised end, so that the ring
/// goes round the whole of it.
struct WhotSeatPlate: View {
    @EnvironmentObject var game: WhotManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    let seat: Int
    var rowSeats: [Int] = [] // the seats side by side in this plate's row, itself included
    let fanScale: CGFloat
    let availableWidth: CGFloat
    var tilt: Double = 0
    var steepestTilt: Double = 0 // of the plates in this row: they all leave the room it needs, so their hands and names stay level
    var hiddenFromEnd: Int = 0
    var isFlashing: Bool = false
    let onAnchor: (WhotFrameSlot, CribbageCardAnchor) -> Void

    static let fanScale: CGFloat = 0.42 // of an opponent's cards, on a table drawn at its full size
    private static let fanMargin: CGFloat = 7 // over and under the fan's cards: the badges hang into the lower one
    private static let nameGap: CGFloat = 3
    private static let bottomPadding: CGFloat = 4
    /// What a plate takes beside its fan and its name, whatever the size of its cards.
    static let fixedHeight: CGFloat = fanMargin * 2 + nameGap + bottomPadding

    private var table: WhotTable { game.displayTable }
    private var cardCount: Int { table.hands.indices.contains(seat) ? table.hands[seat].count : 0 }
    private var isToAct: Bool { game.lobbyIsFull && table.actor == seat }
    private var owed: Int? { isToAct ? table.pendingPenalty?.amount : nil }
    private var isOnLastCard: Bool { cardCount == 1 && !table.isOver }
    private var hasWon: Bool { table.isOver && table.winningSeat == seat }

    var body: some View {
        VStack(spacing: Self.nameGap) {
            WhotFaceDownFan(
                cardCount: cardCount,
                backName: game.backName(forSeat: seat),
                sizeScale: fanScale,
                availableWidth: availableWidth,
                rotation: tilt,
                seat: seat,
                hiddenFromEnd: hiddenFromEnd,
                onAnchor: onAnchor
            )
            .frame(height: 150 * fanScale + Self.fanMargin * 2)
            .overlay(alignment: .bottom) { badges }

            nameRow
        }
        .padding(.horizontal, 8)
        .padding(.top, max(4, WhotFaceDownFan.overhang(sizeScale: fanScale, availableWidth: availableWidth, rotation: steepestTilt) - Self.fanMargin + 3))
        .padding(.bottom, Self.bottomPadding)
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.lossRed.opacity(isFlashing ? 0.35 : 0)) //passed over by an 8; the notice over the button row says so in words
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(hasWon ? Color.winYellow : Color.white.opacity(isToAct ? 0.55 : 0), lineWidth: hasWon ? 2 : 1.5)
        )
        .animation(.easeInOut(duration: 0.25).speed(motionSpeed), value: isToAct)
        .animation(.easeInOut(duration: 0.15).speed(motionSpeed), value: isFlashing)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: WhotManager.cardsLabel(game.seatName(seat), cardCount)))
        .accessibilityValue(Text(verbatim: accessibilityValue))
    }

    private var badges: some View {
        HStack(spacing: 4) {
            if isOnLastCard {
                WhotBadge(text: WhotManager.lastCardText, fill: Color.winYellow, foreground: .black)
            } else if cardCount > 0 {
                WhotBadge(text: cardCount.formatted())
            }
            if let owed {
                WhotBadge(text: "+\(owed.formatted())", fill: Color.lossRed)
            }
        }
        .frame(maxWidth: availableWidth)
    }

    /// Three plates side by side are too narrow for "Left Opponent" in many languages, so there a name can take a
    /// second line (a table with one row of plates has the height for it), in text that stops growing while the
    /// longest word still fits. Every name in the row then takes the room of the tallest.
    @ViewBuilder
    private var nameRow: some View {
        if rowSeats.count < 3 {
            name(of: seat, lines: 1)
        } else {
            ZStack {
                ForEach(rowSeats, id: \.self) { name(of: $0, lines: 2).hidden() }
                name(of: seat, lines: 2)
            }
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
        }
    }

    private func name(of seat: Int, lines: Int) -> some View {
        HStack(spacing: 4) {
            Image(systemName: WhotSeatStyle.glyph(forRelativeSeat: game.relativeSeat(of: seat)))
                .foregroundStyle(WhotSeatStyle.color(forRelativeSeat: game.relativeSeat(of: seat)))
            Text(verbatim: game.seatName(seat))
                .lineLimit(lines)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.45) //"Top Right Opponent" is twice as long in some languages, and cut short it could be either neighbour
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.white.opacity(0.9))
        .padding(.horizontal, -5) //unlike the fan, a name can come close to the ring
    }

    /// What the plate shows beyond the count: that it is this seat's turn, what it owes, that it is on a last card.
    private var accessibilityValue: String {
        var parts: [String] = []
        if hasWon, let headline = game.winnerHeadline { parts.append(headline) }
        if isToAct { parts.append(WhotManager.theirTurnText) }
        if let owed { parts.append(WhotManager.owedText(owed)) }
        if isOnLastCard { parts.append(WhotManager.lastCardText) }
        return parts.joined(separator: ", ")
    }
}

/// Each seat's colour and the mark beside its name, counted clockwise from the viewer (0 = the viewer's own seat,
/// which only someone watching sees as a plate). The marks are deliberately not circles, triangles, crosses, squares
/// or stars: in this game those are the cards.
enum WhotSeatStyle {
    static func color(forRelativeSeat relative: Int) -> Color {
        switch relative {
        case 0:  return Color(red: 0.95, green: 0.55, blue: 0.5)  // coral
        case 1:  return Color(red: 0.45, green: 0.72, blue: 1.0)  // light blue
        case 2:  return Color(red: 0.98, green: 0.82, blue: 0.32) // gold
        case 3:  return Color(red: 0.42, green: 0.82, blue: 0.5)  // green
        default: return Color(red: 0.72, green: 0.5, blue: 0.95)  // purple
        }
    }

    static func glyph(forRelativeSeat relative: Int) -> String {
        switch relative {
        case 0:  return "capsule.fill"
        case 1:  return "diamond.fill"
        case 2:  return "pentagon.fill"
        case 3:  return "hexagon.fill"
        default: return "shield.fill"
        }
    }
}

/// A face-down fan for a hand the viewer can't see into. It draws at most `visualCap` backs however many cards the
/// hand holds; the number on the plate is the count.
struct WhotFaceDownFan: View {
    let cardCount: Int
    let backName: String
    let sizeScale: CGFloat
    let availableWidth: CGFloat
    var rotation: Double = 0
    var seat: Int? = nil           // set where a flight can launch from this fan
    var hiddenFromEnd: Int = 0     // cards at the end of the fan that are in flight
    var onAnchor: ((WhotFrameSlot, CribbageCardAnchor) -> Void)? = nil

    /// The backs this fan held when it appeared are dealt in; one that arrives later lands as a flight.
    @State private var hasDealt = false

    static let visualCap = 8
    private static let lean = 2.5 // degrees between neighbouring backs
    private var visibleCount: Int { min(cardCount, Self.visualCap) }
    private var cardWidth: CGFloat { 105 * sizeScale }
    private var cardHeight: CGFloat { 150 * sizeScale }
    private var step: CGFloat { Self.step(for: visibleCount, cardWidth: cardWidth, availableWidth: availableWidth) }

    private static func step(for count: Int, cardWidth: CGFloat, availableWidth: CGFloat) -> CGFloat {
        guard count > 1 else { return cardWidth }
        return min(cardWidth * 0.4, (availableWidth - cardWidth) / CGFloat(count - 1))
    }

    /// How far a fan reaches above the box it is laid out in, which is one upright card tall: the outer backs ride
    /// higher than the middle one (`RotatedHandLayout`) and lean outward, and a tilt lifts one end further. Worked
    /// out for a fan at its cap whatever the hand holds, so that a plate keeps its height as cards come and go.
    static func overhang(sizeScale: CGFloat, availableWidth: CGFloat, rotation: Double) -> CGFloat {
        let width = 105 * sizeScale, height = 150 * sizeScale
        let fromMiddle = CGFloat(visualCap - 1) / 2 // the end card's place
        let tilt = abs(rotation) * .pi / 180
        let leaning = tilt + Double(fromMiddle) * lean * .pi / 180
        let centre = fromMiddle * step(for: visualCap, cardWidth: width, availableWidth: availableWidth) * sin(tilt)
            + fromMiddle * HandMetrics.fanRisePerCard * sizeScale * cos(tilt)
        return centre + (height * cos(leaning) + width * sin(leaning) - height) / 2
    }

    var body: some View {
        RotatedHandLayout(
            rotation: .degrees(rotation),
            spacing: step - cardWidth,
            sizeScale: sizeScale,
            cardWidth: cardWidth,
            cardHeight: cardHeight
        ) {
            ForEach(0..<visibleCount, id: \.self) { index in
                let centerOffset = Double(visibleCount - 1) / 2.0
                let angle = Angle.degrees((Double(index) - centerOffset) * -Self.lean + rotation)

                CrossfadingBackImage(name: backName)
                    .frame(width: cardWidth, height: cardHeight)
                    .rotationEffect(angle)
                    .shadow(color: .black.opacity(0.25), radius: 6)
                    .opacity(index >= visibleCount - hiddenFromEnd ? 0 : 1)
                    .reportsCribbageAnchor(angle: angle, height: cardHeight) { anchor in
                        if let seat { onAnchor?(.opponentSlot(seat: seat, index: index), anchor) }
                    }
                    .modifier(WhotDealEntrance(order: index, isDealing: !hasDealt))
            }
        }
        .accessibilityHidden(true) //the plate, or the bubble, says whose cards these are and how many
        .onAppear {
            // After this pass, so the backs already here get their entrance and nothing that comes later does.
            DispatchQueue.main.async { hasDealt = true }
        }
    }
}
