//
//  CribbageOpponentsView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/11/26.
//

import SwiftUI

/// The other seats across the top: head to head one hand as large as the viewer's own, or left / partner / right in a
/// gentle arc of smaller fans for group games. Only a partner's hand has its name under it (`CribbageManager.isNamed`);
/// in a group the hand that owns the crib says so there too.
struct CribbageOpponentsView: View {
    @EnvironmentObject var game: CribbageManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    let seats: [Int]               // left to right
    let width: CGFloat
    let cardHeight: CGFloat        // of the table's own cards, before `scale`
    let scale: CGFloat
    let hiddenFromEnd: [Int: Int]  // seat → cards at the end of its fan that are in flight
    let speakingSeat: Int?         // its words hang under its hand, where its label is otherwise
    let onAnchor: (CribbageAnchorSlot, CribbageCardAnchor) -> Void

    private var isHeadToHead: Bool { game.facesOneOpponent }
    private var sizes: Sizes { Sizes(seats: seats.count, isHeadToHead: isHeadToHead, cardHeight: cardHeight, width: width) }
    private var fanScale: CGFloat { sizes.fanScale * scale }

    /// What a seat takes on a table drawn at its full size; the game view's layout sums count on it.
    struct Sizes {
        let fanScale: CGFloat     // of its cards, against full ones of 150 points
        let topMargin: CGFloat    // for the ends of the fan, which are turned and stand higher than its middle
        let bottomMargin: CGFloat // for the corners of the outer fans, which are turned and hang lower
        static let nameGap: CGFloat = 4
        static let nameLineLimit: CGFloat = 26 // a name at the largest text it takes
        static let outerDrop: CGFloat = 12     // how far the outer two of three seats hang below the middle one

        /// How much of a covered card shows in a group's fans once a seat has thrown to the crib, against its width. The
        /// cards a seat has played lie face up in its fan, and all four can be: each has to show its rank and suit.
        static let shownPart: CGFloat = 0.4

        /// A group's fans are as large as they can be side by side with four cards spread that far.
        init(seats: Int, isHeadToHead: Bool, cardHeight: CGFloat, width: CGFloat) {
            guard !isHeadToHead else {
                (fanScale, topMargin, bottomMargin) = (cardHeight / 150, 22 * cardHeight / 150, 0) //as large as the viewer's own
                return
            }
            let across = (0..<seats).map { Self.fanWidth(tilt: Self.tilt(of: $0, seats: seats)) }.reduce(0, +)
            let largest: CGFloat = seats == 3 ? 0.6 : 0.7
            fanScale = min(largest, max(0.3, (width - 8 * CGFloat(seats + 1)) / across / 105))
            (topMargin, bottomMargin) = seats == 2 ? (20, 7) : (11, 7)
        }

        /// Tilts the outer fans toward the table, so a group reads as an arc.
        static func tilt(of index: Int, seats: Int) -> Double {
            guard seats > 1, seats == 2 || index != 1 else { return 0 }
            return index == 0 ? -10 : 10
        }

        /// What a fan of four takes of the table's width, in widths of its cards.
        static func fanWidth(tilt: Double) -> CGFloat {
            let turn = abs(tilt) * .pi / 180
            return (1 + 3 * shownPart) * cos(turn) + sin(turn) / 0.7 + 0.15 //the last for the end cards' own turn
        }

        var fanHeight: CGFloat { topMargin + 150 * fanScale + bottomMargin }
    }

    var body: some View {
        let shares = seats.indices.map { Sizes.fanWidth(tilt: Sizes.tilt(of: $0, seats: seats.count)) } //a turned fan is wider
        return HStack(alignment: .top, spacing: 0) {
            ForEach(Array(seats.enumerated()), id: \.element) { index, seat in
                seatView(seat: seat, index: index)
                    .frame(width: width * shares[index] / shares.reduce(0, +))
            }
        }
        .frame(width: width)
    }

    private func seatView(seat: Int, index: Int) -> some View {
        let drop = seats.count == 3 && index != 1 ? Sizes.outerDrop * scale : 0
        let cards = game.displayTable.hands.indices.contains(seat) ? game.displayTable.hands[seat] : []
        // Whose move the table is waiting for, where it isn't obvious: a group's turn skips seats that have discarded or said go.
        let isActing = seats.count > 1 && game.lobbyIsFull && game.pendingSteps.isEmpty && seat == game.displayTable.actor

        return VStack(spacing: Sizes.nameGap) {
            CribbageFaceDownFan(
                seat: seat,
                cards: cards,
                played: game.earlierPlayedCards(ofSeat: seat),
                dealKey: game.dealKey,
                backName: game.cardBack(forSeat: seat),
                sizeScale: fanScale,
                rotation: Sizes.tilt(of: index, seats: seats.count),
                availableWidth: isHeadToHead ? width - 16 : nil,
                hiddenFromEnd: hiddenFromEnd[seat] ?? 0,
                revealed: game.displayIsGameOver,
                isSmall: !isHeadToHead,
                onAnchor: onAnchor
            )
            // The hand lights up as a raised card does; the button row says whom the table waits for in words.
            .shadow(color: .white.opacity(isActing ? 0.9 : 0), radius: isActing ? 9 : 0)
            .animation(.easeInOut(duration: 0.25).speed(motionSpeed), value: isActing)
            .frame(height: 150 * fanScale)
            .reportsCribbageAnchor(height: 150 * fanScale) { onAnchor(.seatHand(seat), $0) }
            .padding(.top, sizes.topMargin)
            .padding(.bottom, sizes.bottomMargin)

            if !isHeadToHead { //head to head the crib's own caption is enough
                label(of: seat)
                    .opacity(speakingSeat == seat ? 0 : 1)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: game.seatLabel(seat)))
        .accessibilityValue(Text(verbatim: game.playedValue(seat)))
        .offset(y: drop) //the whole seat: its cards, its label and the outline VoiceOver draws
    }

    /// Whose hand this is, where that needs saying, and whose crib: "Partner", "Partner's Crib", or under an opponent's
    /// hand only "Crib". That one comes and goes with the deal, so it takes no room: it hangs in the gap over the board.
    @ViewBuilder
    private func label(of seat: Int) -> some View {
        let isDealer = seat == game.displayTable.dealer && !game.waitingForPlayers
        if game.isNamed(seat) {
            let relativeTeam = game.relativeTeam(ofSeat: seat)
            let glyph = CribbageSeatStyle.glyph(forRelativeTeam: relativeTeam)
            let color = CribbageSeatStyle.color(forRelativeTeam: relativeTeam)
            ViewThatFits(in: .horizontal) {
                if isDealer { labelLine(glyph, color, Text(verbatim: game.cribTitle(seat))) }
                labelLine(glyph, color, Text(verbatim: game.seatName(seat)), ownsCrib: isDealer) //where the language needs more words than there is room for
                labelLine(glyph, color, Text(verbatim: game.seatName(seat)), ownsCrib: isDealer, isCompact: true) //larger text: all of it smaller, not the name alone
            }
            .fixedSize(horizontal: false, vertical: true) //a full table must not squeeze it
        } else if isDealer {
            labelLine(Self.cribSymbol, .white, Text("Crib", comment: "Cribbage button that puts the selected cards into the crib (the dealer's bonus hand)"))
                .fixedSize(horizontal: false, vertical: true)
                .frame(height: 0, alignment: .top)
                .transition(.opacity)
        }
    }

    private static let cribSymbol = "tray.full.fill"

    private func labelLine(_ glyph: String, _ color: Color, _ words: Text, ownsCrib: Bool = false, isCompact: Bool = false) -> some View {
        HStack(spacing: 4) {
            Image(systemName: glyph)
                .foregroundStyle(color)
            words
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if ownsCrib { Image(systemName: Self.cribSymbol) }
        }
        .font(isCompact ? .system(size: 15, weight: .semibold) : .subheadline.weight(.semibold))
        .foregroundStyle(.white.opacity(0.9))
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge) //three seats share the width of the table
        .padding(.horizontal, 4)
    }
}

/// A fan for a seat the viewer can't see into: the cards it still holds face down, then the ones it laid in earlier
/// counts face up and dimmed. Reports every slot, so a card can launch from the one being hidden.
struct CribbageFaceDownFan: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    let seat: Int
    let cards: [Card]
    var played: [Card] = []
    let dealKey: Int  // names the deal these cards are from (`CribbageManager.dealKey`)
    let backName: String
    let sizeScale: CGFloat
    var rotation: Double = 0
    var availableWidth: CGFloat? = nil // spreads the fan as the viewer's own hand is spread across this width; nil = closed up
    var hiddenFromEnd: Int = 0
    var revealed: Bool = false
    var isSmall = true // its face-up cards are drawn to be read at this size: with large letters, and hardly dimmed
    let onAnchor: (CribbageAnchorSlot, CribbageCardAnchor) -> Void

    private var cardWidth: CGFloat { 105 * sizeScale } // 150 * 0.7
    private var cardHeight: CGFloat { 150 * sizeScale }
    private var spacing: CGFloat {
        guard let availableWidth else { //closed up: with more than four cards, before the discards, only as wide as four
            let shown = CribbageOpponentsView.Sizes.shownPart * min(1, 3 / CGFloat(max(cards.count + played.count - 1, 1)))
            return cardWidth * (shown - 1)
        }
        return CribbageFan.spacing(count: cards.count + played.count, cardHeight: cardHeight, availableWidth: availableWidth)
    }

    var body: some View {
        RotatedHandLayout(
            rotation: .degrees(rotation),
            spacing: spacing,
            sizeScale: sizeScale,
            cardWidth: cardWidth,
            cardHeight: cardHeight
        ) {
            // The held cards keep the first slots, so a flight still launches from the last of them.
            ForEach(Array((cards + played).enumerated()), id: \.element.id) { index, card in
                let centerOffset = Double(cards.count + played.count - 1) / 2.0
                let angle = Angle.degrees((Double(index) - centerOffset) * -CribbageFan.degreesPerCard + rotation)
                let isPlayed = index >= cards.count
                let turn: Double = revealed || isPlayed ? 360 : 180

                // Face up (laid in an earlier count, or the hand once the game is over), it is drawn in the viewer's deck.
                ArrivingCardView(frontImage: card.imageName, ownerBack: backName, isDown: revealed || isPlayed, cardHeight: cardHeight, rotation: turn, alwaysEnlarged: isSmall, upsideDown: true)
                    .modifier(OpponentFanOrder(index: index, rotation: turn, alwaysEnlarged: isSmall))
                    .frame(width: cardWidth, height: cardHeight)
                    .brightness(isPlayed ? (isSmall ? -0.08 : -0.3) : 0)
                    .rotationEffect(angle)
                    .shadow(color: .black.opacity(0.25), radius: 6)
                    .opacity(!isPlayed && index >= cards.count - hiddenFromEnd ? 0 : 1)
                    .animation(.spring(response: 0.6, dampingFraction: 0.7).delay(Double(index) * 0.1).speed(motionSpeed), value: revealed)
                    .reportsCribbageAnchor(angle: angle, height: cardHeight) { onAnchor(.seatSlot(seat: seat, index: index), $0) }
                    .modifier(CribbageDealEntrance(index: index))
            }
        }
        // A new deal is a new fan. The cards a seat played lie face up in its fan until the next hand is dealt, and
        // that hand can hold one of them again: going by the card alone it would stay and turn face down where it
        // lay, which tells the table that the seat was dealt it.
        .id(dealKey)
    }
}
