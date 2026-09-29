//
//  WhotOpponentsView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// The 1-4 other seats (SPEC §5), copying `IdiotOpponentsView`'s layout rules verbatim: 2 players → one plate
/// centred; 3 → two side by side; 4 → three across; 5 → four in a 2x2 grid. Each plate shows the seat's name, a
/// to-act ring, its hand as a capped face-down fan, a hand-count badge, and — while a pick penalty targets that
/// seat — a red "+N" warning. Unlike Idiot there are no face-up/face-down stacks to draw.
struct WhotOpponentsView: View {
    @EnvironmentObject var game: WhotManager

    let width: CGFloat
    let scale: CGFloat
    var hiddenFromEnd: [Int: Int] = [:]   // seat → cards at the end of its hand fan that are in flight (W5c)
    var flashingSeats: Set<Int> = []      // seats a `.skipped` step is flashing (W5c)
    let onAnchor: (WhotFrameSlot, CribbageCardAnchor) -> Void

    private var seats: [Int] { game.opponentSeats }
    private var fanScale: CGFloat { 0.42 * scale }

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
        let relativeSeat = game.relativeSeat(of: seat)
        let isToAct = table.actor == seat
        let pendingWarning: Int? = (table.actor == seat) ? table.pendingPenalty?.amount : nil

        return VStack(spacing: 4) {
            WhotFaceDownFan(
                cardCount: hand.count,
                backName: game.cardBack(forSeat: seat),
                sizeScale: fanScale,
                availableWidth: width / CGFloat(seats.count <= 3 ? max(seats.count, 1) : 2) - 16,
                rotation: tilt,
                seat: seat,
                hiddenFromEnd: hiddenFromEnd[seat] ?? 0,
                onAnchor: onAnchor
            )
            .frame(height: 150 * fanScale + 14)

            nameRow(seat: seat, relativeSeat: relativeSeat, count: hand.count, warning: pendingWarning)
        }
        .padding(.horizontal, 6)
        .padding(.top, 4)
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.lossRed.opacity(flashingSeats.contains(seat) ? 0.35 : 0)) //`.skipped` flash (W5c)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.white.opacity(isToAct ? 0.55 : 0), lineWidth: 1.5) //whose turn it is
        )
        .animation(.easeInOut(duration: 0.25), value: isToAct)
        .animation(.easeInOut(duration: 0.15), value: flashingSeats)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: WhotManager.cardsLabel(game.seatName(seat), hand.count)))
    }

    private func nameRow(seat: Int, relativeSeat: Int, count: Int, warning: Int?) -> some View {
        HStack(spacing: 4) {
            Image(systemName: IdiotSeatStyle.glyph(forRelativeSeat: relativeSeat))
                .foregroundStyle(IdiotSeatStyle.color(forRelativeSeat: relativeSeat))
            Text(verbatim: game.seatName(seat))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(verbatim: "\(count)")
                .monospacedDigit()
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(Capsule().fill(.black.opacity(0.35)))
            if let warning {
                Text(verbatim: "+\(warning)")
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(Color.lossRed.opacity(0.75)))
            }
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.white.opacity(0.9))
    }
}

/// A face-down fan for a seat the viewer can't see into, capped visually at ~8 cards with a count badge for more.
/// Unlike Idiot's version (which needs the actual `Card`s for their face art), Whot's back rendering only needs a
/// count: card backs aren't suit-specific (SPEC §5), so there's nothing to draw per card until it's played.
struct WhotFaceDownFan: View {
    let cardCount: Int
    let backName: String
    let sizeScale: CGFloat
    let availableWidth: CGFloat
    var rotation: Double = 0
    var seat: Int? = nil           // set where a flight can launch from this fan
    var hiddenFromEnd: Int = 0     // cards at the end of the fan that are in flight (W5c)
    var onAnchor: ((WhotFrameSlot, CribbageCardAnchor) -> Void)? = nil

    static let visualCap = 8
    private var visibleCount: Int { min(cardCount, Self.visualCap) }
    private var overflow: Int { max(0, cardCount - Self.visualCap) }
    private var cardWidth: CGFloat { 105 * sizeScale }
    private var cardHeight: CGFloat { 150 * sizeScale }
    private var step: CGFloat {
        guard visibleCount > 1 else { return cardWidth }
        return min(cardWidth * 0.4, (availableWidth - cardWidth) / CGFloat(visibleCount - 1))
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
                    let centerOffset = Double(visibleCount - 1) / 2.0
                    let angle = Angle.degrees((Double(index) - centerOffset) * -2.5 + rotation)

                    CrossfadingBackImage(name: backName)
                        .frame(width: cardWidth, height: cardHeight)
                        .rotationEffect(angle)
                        .shadow(color: .black.opacity(0.25), radius: 6)
                        .opacity(index >= visibleCount - hiddenFromEnd ? 0 : 1)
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
