//
//  YanivOpponentsView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// The 1-4 other seats (SPEC §5): 2 players → one plate centred; 3 → two side by side; 4 → three across; 5 → four
/// in a 2x2 grid (Idiot's layout rules verbatim). Each plate shows the seat's name, a to-act ring, its hand as a
/// capped fan of backs, a hand-count badge, its running score, and — once eliminated — a dimmed "Eliminated" badge.
struct YanivOpponentsView: View {
    @EnvironmentObject var game: YanivManager

    let width: CGFloat
    let scale: CGFloat
    let hiddenFromEnd: [Int: Int]  // seat → cards at the end of its hand fan that are in flight
    let onAnchor: (YanivFrameSlot, CribbageCardAnchor) -> Void

    private var seats: [Int] { game.opponentSeats }
    private var fanScale: CGFloat { 0.32 * scale }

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
        let isActive = table.activeSeats.indices.contains(seat) ? table.activeSeats[seat] : true
        let score = table.scores.indices.contains(seat) ? table.scores[seat] : 0

        return VStack(spacing: 4) {
            YanivFaceDownFan(
                cards: hand,
                backName: game.cardBack(forSeat: seat),
                sizeScale: fanScale,
                availableWidth: width / CGFloat(seats.count <= 3 ? max(seats.count, 1) : 2) - 16,
                rotation: tilt,
                seat: seat,
                hiddenFromEnd: hiddenFromEnd[seat] ?? 0,
                onAnchor: onAnchor
            )
            .frame(height: 150 * fanScale + 14)

            HStack(spacing: 4) {
                Image(systemName: IdiotSeatStyle.glyph(forRelativeSeat: relativeSeat))
                    .foregroundStyle(IdiotSeatStyle.color(forRelativeSeat: relativeSeat))
                Text(verbatim: game.seatName(seat))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.white.opacity(0.9))

            HStack(spacing: 8) {
                HStack(spacing: 2) {
                    Image(systemName: "rectangle.stack.fill")
                    Text(verbatim: "\(hand.count)").monospacedDigit()
                }
                if isActive {
                    Text(verbatim: "\(score)").fontWeight(.heavy)
                } else {
                    YanivEliminatedBadge()
                }
            }
            .font(.caption2.weight(.bold))
            .foregroundStyle(.white.opacity(isActive ? 0.75 : 0.55))
        }
        .padding(.horizontal, 6)
        .padding(.top, 4)
        .opacity(isActive ? 1 : 0.55)
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.white.opacity(isToAct ? 0.55 : 0), lineWidth: 1.5) //whose turn it is
        )
        .animation(.easeInOut(duration: 0.25), value: isToAct)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: YanivManager.cardsLabel(game.seatName(seat), hand.count)))
        .accessibilityValue(Text(verbatim: isActive
            ? String(localized: "Score: \(score)", comment: "Yaniv VoiceOver value for a seat's plate: their current cumulative score")
            : String(localized: "Eliminated", comment: "Yaniv VoiceOver value for a seat's plate once they've been eliminated")))
    }
}

/// A face-down fan for a seat the viewer can't see into, capped visually at ~8 cards with a count badge for more.
struct YanivFaceDownFan: View {
    let cards: [YanivCard]
    let backName: String
    let sizeScale: CGFloat
    let availableWidth: CGFloat
    var rotation: Double = 0
    var seat: Int? = nil           // set where a flight can launch from this fan
    var hiddenFromEnd: Int = 0     // cards at the end of the fan that are in flight
    var onAnchor: ((YanivFrameSlot, CribbageCardAnchor) -> Void)? = nil

    static let visualCap = 8
    private var visibleCards: [YanivCard] { Array(cards.suffix(Self.visualCap)) }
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
