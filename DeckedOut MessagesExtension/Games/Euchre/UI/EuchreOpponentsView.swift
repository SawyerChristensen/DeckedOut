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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    let width: CGFloat
    let scale: CGFloat
    let hiddenFromEnd: [Int: Int]  // seat → cards at the end of its fan that are in flight
    var passingSeat: Int? = nil    // the seat whose transient "Pass" pill is showing
    var wrapsNames: Bool = false   // the side seats' names are too long for one line here (`EuchreSeatCaption.wraps`)
    let onAnchor: (EuchreFrameSlot, CribbageCardAnchor) -> Void

    private var seats: [Int] { [game.leftOpponentSeat, game.partnerSeat, game.rightOpponentSeat] }
    private var fanScale: CGFloat { 0.34 * scale }
    static let plateMargin: CGFloat = 6 // between a plate's edge and what is on it, left and right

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
        let isPartner = game.mySeat != nil && seat == game.partnerSeat
        let isToAct = game.isToAct(seat)
        let isSittingOut = game.displayTable.sitOut == seat
        let tiltRoom = tilt == 0 ? 0 : 5 * scale // a tilted fan's high corner, which stays inside the ring too
        let isUnclaimed = game.seats.indices.contains(seat) && game.seats[seat] == EuchreManager.unclaimedSeat //nobody has joined into it yet

        return VStack(spacing: 4) {
            EuchreFaceDownFan(
                cards: cards,
                dealKey: game.dealKey,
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
            .opacity(isSittingOut || isUnclaimed ? 0.3 : 1) //sits this hand out: the fan slides back and dims. An empty seat's waits dimmed too
            .scaleEffect(isSittingOut ? 0.85 : 1, anchor: .top)
            .offset(y: isSittingOut ? -drop : 0) //only as far as the seat hangs lower than the partner's, which is at the table's edge already

            EuchreSeatCaption(seat: seat, passingSeat: passingSeat, wrapsName: wrapsNames)
        }
        .padding(.horizontal, Self.plateMargin)
        .padding(.vertical, 4)
        .padding(.top, tiltRoom)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(isPartner && !cards.isEmpty ? CribbageSeatStyle.color(forRelativeTeam: 0).opacity(0.14) : .clear) //it goes with the last card: round a name alone it is an empty box
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.white.opacity(isToAct ? 0.85 : 0), lineWidth: 2) //whose turn it is
        )
        .animation(.easeInOut(duration: 0.25).speed(motionSpeed), value: isToAct)
        .padding(.top, drop - tiltRoom) //outside the ring, which goes down with the side seats
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: EuchreManager.cardsLabel(game.seatName(seat), cards.count)))
        .accessibilityValue(Text(verbatim: game.plateValue(forSeat: seat)))
    }
}

/// What is written under a seat's fan: its team's glyph, its name and a mark if it dealt, and under them the slot
/// where its "Pass" pill and its trump badge pop in. The three plates across the top carry one each, and so does the
/// seat at the bottom for someone watching, who has no hand of their own there.
struct EuchreSeatCaption: View {
    @EnvironmentObject var game: EuchreManager

    let seat: Int
    var passingSeat: Int? = nil    // the seat whose transient "Pass" pill is showing
    var wrapsName: Bool = false    // a name of several words takes two lines

    /// Three of these share the table's width, a third each, and a longer name can only shrink: past this size the
    /// words would get smaller as the setting got larger. VoiceOver reads the plate whole at any size.
    static let textLimit = DynamicTypeSize.xLarge
    /// The height of one of its two lines at that limit, for the game view's sum of what doesn't shrink with the cards.
    static let lineHeightLimit: CGFloat = 16

    /// Whether one of the names would have to shrink by more than a fifth to fit its line of a plate `width` wide,
    /// between its glyph and the dealer's mark. In the languages where one does, the names get a second line
    /// instead ("Adversaire de gauche" was drawn at 7 points). Asked once for the whole table and with the mark
    /// always allowed for, so the plates don't change height as the deal goes round.
    static func wraps(_ names: [String], width: CGFloat, lineHeight: CGFloat) -> Bool {
        let font = UIFont.systemFont(ofSize: lineHeight * 11 / 13, weight: .semibold) //caption2, as large as the table shows it
        let room = width - 2 * (font.pointSize * 1.2 + 4)
        return names.contains { ($0 as NSString).size(withAttributes: [.font: font]).width * 0.8 > room }
    }

    /// The name's lines: one, or two broken at the space nearest its middle.
    private var nameLines: [Substring] {
        let name = Substring(game.seatName(seat))
        func distance(_ index: Substring.Index) -> Int { abs(name.distance(from: name.startIndex, to: index) * 2 - name.count) }
        guard wrapsName, let space = name.indices.filter({ name[$0] == " " }).min(by: { distance($0) < distance($1) }) else { return [name] }
        return [name[..<space], name[name.index(after: space)...]]
    }

    var body: some View {
        let relativeTeam = game.relativeTeam(ofSeat: seat)
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: CribbageSeatStyle.glyph(forRelativeTeam: relativeTeam))
                    .foregroundStyle(CribbageSeatStyle.color(forRelativeTeam: relativeTeam))
                VStack(spacing: 0) {
                    ForEach(nameLines, id: \.self) { line in
                        Text(line)
                            .lineLimit(1)
                            .minimumScaleFactor(0.45)
                    }
                }
                if seat == game.displayTable.dealer {
                    Image(systemName: "d.circle.fill") //this seat dealt the hand
                        .foregroundStyle(.white.opacity(0.7))
                }
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.white.opacity(0.9))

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
        }
        .dynamicTypeSize(...Self.textLimit)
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
/// Each deal's cards grow in one after another; the up-card a dealer takes arrives by its flight and is not dealt in again.
struct EuchreFaceDownFan: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    let cards: [Card]
    let dealKey: Int               // names the deal these cards are from (`EuchreManager.dealKey`)
    let backName: String
    let sizeScale: CGFloat
    let availableWidth: CGFloat
    var rotation: Double = 0
    var revealed: Bool = false
    var seat: Int? = nil           // set where a flight can launch from this fan
    var hiddenFromEnd: Int = 0     // cards at the end of the fan that are in flight
    var onAnchor: ((EuchreFrameSlot, CribbageCardAnchor) -> Void)? = nil

    @State private var dealtKey: Int? = nil //the deal whose cards have been dealt in here; one that joins them later has flown in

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
                    .modifier(CribbageDealEntrance(index: index, isDealing: dealtKey != dealKey))
                    .transition(.asymmetric(insertion: .identity, removal: .opacity)) //nothing fades in: a dealt card grows in by its entrance, a flown one is already on its spot
            }
        }
        .onAppear {
            // After this pass, so the cards already here get their entrance and nothing that comes later does.
            let dealt = dealKey
            DispatchQueue.main.async { dealtKey = dealt }
        }
        .id(dealKey) //a new deal is a new fan: every card grows in again, one this seat held in the last hand too
    }
}
