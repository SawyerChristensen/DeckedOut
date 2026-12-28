//
//  HeartsTrickView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// The trick in progress: up to four cards around a small centre, each in its seat's place relative to the viewer
/// (viewer at the bottom, the seat across on top, the other two at the sides).
struct HeartsTrickView: View {
    @EnvironmentObject var game: HeartsManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    let cardHeight: CGFloat
    var hiddenSeats: Set<Int> = []  // cards in flight to the winner's pile
    var winningSeat: Int? = nil     // glows just before the sweep
    let onAnchor: (HeartsFrameSlot, CribbageCardAnchor) -> Void

    private var cardWidth: CGFloat { cardHeight * 0.7 }
    private var table: HeartsTable { game.displayTable }
    @State private var hasAppeared = false //cards already lying when the table opens are simply there; later ones land

    var body: some View {
        ZStack {
            ForEach(0..<4, id: \.self) { relative in
                slot(relative: relative)
            }
            heartsBrokenBadge
        }
        .frame(width: cardWidth * 3 + 16, height: cardHeight * 1.7)
        .onAppear { hasAppeared = true }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Current trick", comment: "Hearts VoiceOver label for the cards played to the trick in progress"))
        .accessibilityValue(Text(verbatim: accessibilityValue))
        .accessibilityAddTraits(.updatesFrequently)
    }

    /// `relative` counts clockwise from the viewer: 0 bottom, 1 left, 2 top, 3 right.
    private func offset(forRelative relative: Int) -> CGSize {
        switch relative {
        case 0:  return CGSize(width: 0, height: cardHeight * 0.36)
        case 1:  return CGSize(width: -cardWidth * 0.95, height: 0)
        case 2:  return CGSize(width: 0, height: -cardHeight * 0.36)
        default: return CGSize(width: cardWidth * 0.95, height: 0)
        }
    }

    private func slot(relative: Int) -> some View {
        let seat = (game.viewerSeat + relative) % 4
        let card = table.currentTrick.indices.contains(seat) ? table.currentTrick[seat] : nil
        let isLeader = card != nil && seat == table.trickLeader
        let isWinning = card != nil && seat == winningSeat
        let position = offset(forRelative: relative)

        return ZStack {
            CardOutline()
                .strokeBorder(Color.white.opacity(0.14), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                .frame(width: cardWidth, height: cardHeight)
            if let card {
                LandedCardView(frontImage: card.imageName, ownerBack: seat == game.mySeat ? nil : game.cardBack(forSeat: seat), cardHeight: cardHeight, justLanded: hasAppeared)
                    .id(card.id)
                    .frame(width: cardWidth, height: cardHeight)
                    .shadow(color: isWinning ? Color.winYellow : (isLeader ? .white.opacity(0.55) : .black.opacity(0.3)), radius: isWinning ? 12 : (isLeader ? 8 : 5)) //the lead is marked
                    .opacity(hiddenSeats.contains(seat) ? 0 : 1)
                    .transition(.identity) //the flying card is already on this spot when it lands
            }
        }
        .reportsCribbageAnchor(height: cardHeight) { onAnchor(.trickSlot(seat: seat), $0) }
        .offset(position)
        .zIndex(relative == 0 || relative == 3 ? 1 : 0) //the bottom and right cards lie on top where they overlap
        .animation(.easeInOut(duration: 0.2).speed(motionSpeed), value: isWinning)
    }

    /// Hearts can't be led until one has been played: lit once they're "broken".
    private var heartsBrokenBadge: some View {
        Image(systemName: "suit.heart.fill")
            .font(.system(size: cardHeight * 0.2))
            .foregroundStyle(table.heartsBroken ? Color.white.opacity(0.85) : Color.white.opacity(0.18))
            .offset(x: cardWidth * 0.95 + cardWidth * 0.6, y: -cardHeight * 0.66)
            .opacity(table.isOver ? 0 : 1) //nothing is led any more, and it would stick out from behind the result
            .animation(.easeInOut(duration: 0.3).speed(motionSpeed), value: table.heartsBroken)
            .accessibilityHidden(true)
    }

    /// The cards in the order they were played, so the first one named is the lead, then whether hearts can be led yet.
    private var accessibilityValue: String {
        let plays = (0..<4).compactMap { offset -> String? in
            let seat = (table.trickLeader + offset) % 4
            guard table.currentTrick.indices.contains(seat), let card = table.currentTrick[seat] else { return nil }
            return HeartsManager.labeled(game.seatName(seat), HeartsManager.cardName(card))
        }
        var parts = plays.isEmpty
            ? [String(localized: "No cards played", comment: "Hearts VoiceOver value for an empty trick")]
            : plays
        if table.heartsBroken, table.phase == .playing {
            parts.append(String(localized: "Hearts are broken", comment: "Hearts VoiceOver: a heart has been played in this hand, so hearts may now be led"))
        }
        return HeartsManager.listed(parts)
    }
}
