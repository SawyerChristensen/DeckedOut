//
//  EuchreUpCardView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// Centre-table dressing while trump is being decided (SPEC §5): the kitty as a small face-down stack with the up-card face up
/// on top. When round 1 ends the up-card flips face down and slides aside. Once the dealer has picked it up (or trump is named)
/// it disappears; the game view flies the pickup and discard cards itself and sets `hidesUpCard` while the up-card is in flight. Laid over `EuchreTrickView`, so it shares that view's centre.
struct EuchreUpCardView: View {
    @EnvironmentObject var game: EuchreManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    let cardHeight: CGFloat
    let hidesUpCard: Bool
    let onAnchor: (EuchreFrameSlot, CribbageCardAnchor) -> Void

    private var cardWidth: CGFloat { cardHeight * 0.7 }
    private var table: EuchreTable { game.displayTable }
    private var backName: String { game.cardBack(forSeat: table.dealer) }

    private var showsKitty: Bool {
        switch table.phase {
        case .biddingRound1, .biddingRound2, .dealerDiscard: return true
        case .playing, .gameOver: return false
        }
    }

    /// The up-card is only on the table during bidding; it stays in the model after a turn-down or a round 2 call.
    private var upCard: Card? {
        if hidesUpCard { return nil }
        switch table.phase {
        case .biddingRound1, .biddingRound2: return table.upCard
        case .dealerDiscard, .playing, .gameOver: return nil
        }
    }

    private var isTurnedDown: Bool { table.phase == .biddingRound2 }

    var body: some View {
        ZStack {
            if showsKitty {
                kitty
                    .transition(.opacity.combined(with: .scale(scale: 0.85)))
            }
            if let upCard {
                upCardView(upCard)
                    .transition(.opacity.combined(with: .scale(scale: 0.85)))
            }
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.82).speed(motionSpeed), value: showsKitty)
        .animation(.spring(response: 0.45, dampingFraction: 0.82).speed(motionSpeed), value: upCard?.id)
        .animation(.spring(response: 0.5, dampingFraction: 0.75).speed(motionSpeed), value: isTurnedDown)
        .accessibilityElement(children: .ignore)
        .accessibilityHidden(!showsKitty)
        .accessibilityLabel(Text("Up-card", comment: "Euchre VoiceOver label for the face-up card the dealer may pick up during the first bidding round"))
        .accessibilityValue(Text(verbatim: accessibilityValue))
        .allowsHitTesting(false)
    }

    /// A tidy pile of the three dead cards; it grows to four once the dealer discards.
    private var kitty: some View {
        ZStack {
            ForEach(0..<max(table.kitty.count, 1), id: \.self) { index in
                CardView(frontImage: "", backImageName: backName, cardHeight: cardHeight * 0.9, rotation: 180)
                    .frame(width: cardWidth * 0.9, height: cardHeight * 0.9)
                    .shadow(color: .black.opacity(0.3), radius: 4)
                    .offset(x: CGFloat(index) * 1.5, y: CGFloat(index) * -1.5)
            }
        }
        .reportsCribbageAnchor(height: cardHeight * 0.9) { onAnchor(.kittySlot, $0) }
    }

    private func upCardView(_ card: Card) -> some View {
        let down = isTurnedDown
        return CardView(frontImage: card.imageName, backImageName: backName, cardHeight: cardHeight * 0.9, rotation: down ? 180 : 0)
            .frame(width: cardWidth * 0.9, height: cardHeight * 0.9)
            .shadow(color: .black.opacity(0.35), radius: 5)
            .rotationEffect(.degrees(down ? 14 : 5))
            .offset(x: down ? cardWidth * 0.55 : 6, y: down ? cardHeight * 0.08 : -4)
            .reportsCribbageAnchor(offset: CGSize(width: down ? cardWidth * 0.55 : 6, height: down ? cardHeight * 0.08 : -4), height: cardHeight * 0.9) { onAnchor(.upCard, $0) }
    }

    private var accessibilityValue: String {
        guard let upCard else { return "" }
        return isTurnedDown
            ? String(localized: "Turned down", comment: "Euchre VoiceOver value for the up-card once every seat passed on it in the first bidding round")
            : EuchreManager.cardName(upCard)
    }
}

/// The trump suit and who named it, in the corner of the trick area once trump is set. It stays for the whole hand.
struct EuchreTrumpBadge: View {
    @EnvironmentObject var game: EuchreManager

    var body: some View {
        Group {
            if let trump = game.trumpSuit, let maker = game.makerSeat {
                HStack(spacing: 3) {
                    Image(systemName: trump.sfSymbolName)
                        .foregroundStyle(trump == .hearts || trump == .diamonds ? Color.lossRed : Color.black)
                    Text(verbatim: game.seatName(maker))
                        .foregroundStyle(.black.opacity(0.8))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
                .font(.system(size: 10, weight: .semibold))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(.white.opacity(0.9)))
                .transition(.scale.combined(with: .opacity))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: EuchreManager.labeled(game.seatName(maker), game.callText(forSeat: maker) ?? "")))
            }
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.75), value: game.trumpSuit)
    }
}
