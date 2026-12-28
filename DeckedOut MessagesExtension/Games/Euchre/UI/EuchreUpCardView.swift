//
//  EuchreUpCardView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// Centre-table dressing while trump is being decided (SPEC §5): the kitty as a small face-down stack with the up-card face up
/// on top. When round 1 ends the up-card is turned down: it slides aside and darkens, but stays readable, because everyone saw
/// it and its suit is the one that can no longer be named. Once the dealer has picked it up (or trump is named) it disappears;
/// the game view flies the pickup and discard cards itself and sets `hidesUpCard` while the up-card is in flight. Laid over
/// `EuchreTrickView`, so it shares that view's centre.
struct EuchreUpCardView: View {
    @EnvironmentObject var game: EuchreManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    let cardHeight: CGFloat
    let hidesUpCard: Bool
    let onAnchor: (EuchreFrameSlot, CribbageCardAnchor) -> Void

    @State private var hasAppeared = false //an up-card turned from here on has only now come up; one already there is simply shown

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
        .onAppear { hasAppeared = true }
        .accessibilityElement(children: .ignore)
        .accessibilityHidden(upCard == nil) //the kitty alone (the dealer has taken the card and is discarding) has nothing to read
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
        //Turned up from another seat's deck, it dissolves into the viewer's, so its suit can be read before bidding on it.
        return LandedCardView(frontImage: card.imageName, ownerBack: table.dealer == game.mySeat ? nil : backName, cardHeight: cardHeight * 0.9, justLanded: hasAppeared)
            .id(card.id)
            .frame(width: cardWidth * 0.9, height: cardHeight * 0.9)
            .brightness(down ? -0.35 : 0) //turned down: out of the bidding, still on record
            .shadow(color: .black.opacity(0.35), radius: 5)
            .rotationEffect(.degrees(down ? 14 : 5))
            .offset(x: down ? cardWidth * 0.55 : 6, y: down ? -cardHeight * 0.08 : -4) //aside and a little up: the bid prompt and the "Go alone" toggle lie along the bottom
            .reportsCribbageAnchor(offset: CGSize(width: down ? cardWidth * 0.55 : 6, height: down ? -cardHeight * 0.08 : -4), height: cardHeight * 0.9) { onAnchor(.upCard, $0) }
    }

    private var accessibilityValue: String {
        guard let upCard else { return "" }
        return isTurnedDown
            ? "\(EuchreManager.cardName(upCard)), \(EuchreManager.turnedDownText)"
            : EuchreManager.cardName(upCard)
    }
}

/// The trump suit and who named it, beside the trick once trump is set. It stays for the whole hand, and goes when
/// the game ends: the win card would cover all of it but an edge.
struct EuchreTrumpBadge: View {
    @EnvironmentObject var game: EuchreManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    var body: some View {
        Group {
            if let trump = game.trumpSuit, let maker = game.makerSeat, !game.displayIsGameOver {
                HStack(spacing: 3) {
                    Image(systemName: trump.sfSymbolName)
                        .foregroundStyle(trump == .hearts || trump == .diamonds ? Color.lossRed : Color.black)
                    Text(verbatim: game.seatName(maker))
                        .foregroundStyle(.black.opacity(0.8))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(.white.opacity(0.9)))
                .transition(.scale.combined(with: .opacity))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: EuchreManager.labeled(game.seatName(maker), game.callText(forSeat: maker) ?? "")))
            }
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.75).speed(motionSpeed), value: game.trumpSuit)
    }
}

/// The up-card the dealer took into their hand, kept in sight for the rest of the hand: everyone saw it go, and
/// which trump the dealer holds is something a player who opens the game later is entitled to know too.
struct EuchrePickedUpChip: View {
    @EnvironmentObject var game: EuchreManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    @ScaledMetric(relativeTo: .caption2) private var plusSize: CGFloat = 7

    private var card: Card? {
        switch game.displayTable.phase {
        case .dealerDiscard, .playing: return game.displayTable.pickedUp
        case .biddingRound1, .biddingRound2, .gameOver: return nil
        }
    }

    var body: some View {
        Group {
            if let card {
                HStack(spacing: 2) {
                    Image(systemName: "d.circle.fill") //the dealer's mark, as on the seat plates
                        .foregroundStyle(.black.opacity(0.6))
                    Image(systemName: "plus")
                        .font(.system(size: plusSize, weight: .bold))
                        .foregroundStyle(.black.opacity(0.5))
                    Text(verbatim: Self.index(of: card.rank))
                        .foregroundStyle(.black.opacity(0.85))
                    Image(systemName: card.suit.sfSymbolName)
                        .foregroundStyle(card.suit == .hearts || card.suit == .diamonds ? Color.lossRed : Color.black)
                }
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(.white.opacity(0.9)))
                .transition(.scale.combined(with: .opacity))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: EuchreManager.labeled(game.seatName(game.displayTable.dealer), EuchreManager.pickedUpText(card))))
            }
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.75).speed(motionSpeed), value: card?.id)
    }

    /// The index printed in a card's corner, which is the same in every language.
    private static func index(of rank: Rank) -> String {
        switch rank {
        case .ace:   return "A"
        case .jack:  return "J"
        case .queen: return "Q"
        case .king:  return "K"
        default:     return String(rank.rawValue + 1)
        }
    }
}
