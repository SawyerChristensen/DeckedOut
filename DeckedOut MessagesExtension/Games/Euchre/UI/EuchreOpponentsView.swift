//
//  EuchreOpponentsView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// The three other seats across the top: left opponent, partner across the table, right opponent.
/// The partner's fan sits in a tinted plate in the viewer's team colour, so the partnerships read at a glance.
/// The maker's plate carries the trump badge, the dealer's a chip, and a sitting-out seat's fan is dimmed.
struct EuchreOpponentsView: View {
    @EnvironmentObject var game: EuchreManager

    let width: CGFloat
    let scale: CGFloat
    let hiddenFromEnd: [Int: Int]  // seat → cards at the end of its fan that are in flight
    var passingSeat: Int? = nil    // the seat whose transient "Pass" pill is showing
    let onAnchor: (EuchreFrameSlot, CribbageCardAnchor) -> Void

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
        let isToAct = game.displayTable.actor == seat
        let isSittingOut = game.displayTable.sitOut == seat

        return VStack(spacing: 4) {
            EuchreFaceDownFan(
                cards: cards,
                backName: game.cardBack(forSeat: seat),
                sizeScale: fanScale,
                availableWidth: width / 3 - 16,
                rotation: tilt,
                revealed: game.displayIsGameOver,
                seat: seat,
                hiddenFromEnd: hiddenFromEnd[seat] ?? 0,
                onAnchor: onAnchor
            )
            .frame(height: 150 * fanScale + 14)
            .opacity(isSittingOut ? 0.3 : 1) //sits this hand out: the fan slides back and dims
            .scaleEffect(isSittingOut ? 0.85 : 1, anchor: .top)
            .offset(y: drop - (isSittingOut ? 14 * scale : 0))

            HStack(spacing: 4) {
                Image(systemName: CribbageSeatStyle.glyph(forRelativeTeam: relativeTeam))
                    .foregroundStyle(CribbageSeatStyle.color(forRelativeTeam: relativeTeam))
                Text(verbatim: game.seatName(seat))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if seat == game.displayTable.dealer {
                    Image(systemName: "d.circle.fill") //this seat dealt the hand
                        .foregroundStyle(.white.opacity(0.7))
                }
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.white.opacity(0.9))
            .offset(y: drop)

            ZStack { //the badge pops in when the seat names trump, the pill when it passes; the slot keeps its height while empty
                Text(verbatim: " ")
                if passingSeat == seat {
                    passPill
                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                }
                if game.makerSeat == seat, let trump = game.trumpSuit {
                    makerBadge(trump: trump, alone: game.displayTable.alone)
                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                }
            }
            .font(.caption2.weight(.bold))
            .foregroundStyle(.white.opacity(0.85))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .offset(y: drop)
        }
        .padding(.horizontal, 6)
        .padding(.top, 4)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(isPartner ? CribbageSeatStyle.color(forRelativeTeam: 0).opacity(0.14) : .clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.white.opacity(isToAct ? 0.55 : 0), lineWidth: 1.5) //whose turn it is
        )
        .animation(.easeInOut(duration: 0.25), value: isToAct)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: EuchreManager.cardsLabel(game.seatName(seat), cards.count)))
        .accessibilityValue(Text(verbatim: game.callText(forSeat: seat) ?? ""))
    }

    /// A brief "Pass" pill on the seat that just declined the up-card or the call.
    private var passPill: some View {
        Text(verbatim: game.passText)
            .foregroundStyle(.black.opacity(0.8))
            .padding(.horizontal, 6)
            .background(Capsule().fill(.white.opacity(0.9)))
    }

    /// The trump the maker named, in a light capsule so red suits read on the felt; "Alone" follows when they play without a partner.
    private func makerBadge(trump: Suit, alone: Bool) -> some View {
        HStack(spacing: 3) {
            Image(systemName: trump.sfSymbolName)
                .foregroundStyle(trump == .hearts || trump == .diamonds ? Color.lossRed : Color.black)
            if alone {
                Text(verbatim: game.aloneText)
                    .foregroundStyle(.black.opacity(0.8))
            }
        }
        .padding(.horizontal, 6)
        .background(Capsule().fill(.white.opacity(0.9)))
    }
}

/// A face-down fan for a seat the viewer can't see into. Flips face up when the game is over.
struct EuchreFaceDownFan: View {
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
    var onAnchor: ((EuchreFrameSlot, CribbageCardAnchor) -> Void)? = nil

    private var cardWidth: CGFloat { 105 * sizeScale } // 150 * 0.7
    private var cardHeight: CGFloat { 150 * sizeScale }
    /// How far apart the cards sit: a comfortable overlap, squeezed so a full 6 still fits the seat's share of the width.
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
