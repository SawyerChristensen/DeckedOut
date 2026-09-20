//
//  EuchreTrickView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// The trick in progress: up to four cards around a small centre, each in its seat's place relative to the viewer
/// (viewer at the bottom, partner on top, opponents at the sides). A sitting-out seat's slot stays empty.
struct EuchreTrickView: View {
    @EnvironmentObject var game: EuchreManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    let cardHeight: CGFloat
    var hiddenSeats: Set<Int> = []  // cards in flight to the winner's pile
    var winningSeat: Int? = nil     // glows just before the sweep
    let onAnchor: (EuchreFrameSlot, CribbageCardAnchor) -> Void

    private var cardWidth: CGFloat { cardHeight * 0.7 }
    private var table: EuchreTable { game.displayTable }

    var body: some View {
        ZStack {
            ForEach(0..<4, id: \.self) { relative in
                slot(relative: relative)
            }
        }
        .frame(width: cardWidth * 3 + 16, height: cardHeight * 1.7)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Current trick", comment: "Euchre VoiceOver label for the cards played to the trick in progress"))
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
        let isSittingOut = seat == table.sitOut
        let position = offset(forRelative: relative)

        return ZStack {
            RoundedRectangle(cornerRadius: cardHeight * 0.08, style: .continuous)
                .strokeBorder(Color.white.opacity(isSittingOut ? 0 : 0.14), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                .frame(width: cardWidth, height: cardHeight)
            if let card {
                CardView(frontImage: card.imageName, cardHeight: cardHeight)
                    .frame(width: cardWidth, height: cardHeight)
                    .shadow(color: isWinning ? Color.winYellow : (isLeader ? .white.opacity(0.55) : .black.opacity(0.3)), radius: isWinning ? 12 : (isLeader ? 8 : 5)) //the lead is marked
                    .opacity(hiddenSeats.contains(seat) ? 0 : 1)
                    .transition(.identity) //the flying card is already on this spot when it lands
            }
        }
        .reportsCribbageAnchor(offset: position, height: cardHeight) { onAnchor(.trickSlot(seat: seat), $0) }
        .offset(position)
        .zIndex(relative == 0 || relative == 3 ? 1 : 0) //the bottom and right cards lie on top where they overlap
        .animation(.easeInOut(duration: 0.2).speed(motionSpeed), value: isWinning)
    }

    private var accessibilityValue: String {
        let plays = (0..<4).compactMap { relative -> String? in
            let seat = (game.viewerSeat + relative) % 4
            guard table.currentTrick.indices.contains(seat), let card = table.currentTrick[seat] else { return nil }
            return EuchreManager.labeled(game.seatName(seat), EuchreManager.cardName(card))
        }
        return plays.isEmpty
            ? String(localized: "No cards played", comment: "Euchre VoiceOver value for an empty trick")
            : plays.joined(separator: ". ")
    }
}
