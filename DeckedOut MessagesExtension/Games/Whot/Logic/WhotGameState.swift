//
//  WhotGameState.swift
//  DeckedOut
//

import Foundation

// The message payload is the one every table game sends (`SeatedEnvelope`, Utility/SeatedTable.swift), holding a
// `WhotTable`: two fixed seats and no lobby in a two-person conversation, a lobby of 3 to 5 seats in a group.
//
// Rules for changing it: bump `schemaVersion` when older apps can no longer play a payload correctly, and make
// every new field of the table or a decision Optional so older payloads still decode.

typealias WhotV2GameState = SeatedEnvelope<WhotTable>

extension WhotStep: SeatedStep {}

extension WhotTable: SeatedTable {
    static var schemaVersion: Int { 1 }
    var seatCount: Int { playerCount }
    var isOver: Bool { phase == .gameOver }

    /// A table the engine could have left between two decisions, and nothing else: the views, the bubble and
    /// `apply` index it by seat and count on each of the 54 cards being in exactly one place.
    var isWellFormed: Bool {
        guard (2...5).contains(playerCount), hands.count == playerCount, hands.indices.contains(currentSeat),
              (0...Self.marketRefills).contains(marketRefillsLeft) else { return false }
        let cards = hands.joined().map(\.id) + stock.map(\.id) + discard.map(\.id)
        guard cards.count == WhotCard.canonicalDeck.count, Set(cards).count == cards.count else { return false }

        // What the pile asks for follows from its top card: its own shape, or the one named for a Whot.
        if let top = topCard {
            if let suit = top.suit, calledSuit != suit { return false }
        } else {
            // Nothing has been played: the deal is untouched and the first card can be anything.
            guard phase == .playing, calledSuit == nil, pendingPenalty == nil, hands.allSatisfy({ $0.count == 6 }) else { return false }
        }
        if let penalty = pendingPenalty {
            // Owed by whoever is to play: two for each 2 on top of the pile, or three for each 5, played in a row.
            let (number, unit) = penalty.kind == .pickTwo ? (2, 2) : (5, 3)
            guard phase == .playing, penalty.amount >= unit, penalty.amount % unit == 0, penalty.amount / unit <= discard.count,
                  discard.suffix(penalty.amount / unit).allSatisfy({ $0.number == number }) else { return false }
        }

        switch phase {
        case .playing:
            guard winningSeat == nil, hands.allSatisfy({ !$0.isEmpty }) else { return false }
            return !(topCard?.isWhot == true && calledSuit == nil) // a Whot that isn't a last card always names a shape
        case .gameOver:
            guard let winner = winningSeat, hands.indices.contains(winner) else { return false }
            if hands[winner].isEmpty {
                // Went out: on their own turn, and nobody else has.
                return currentSeat == winner && hands.filter({ $0.isEmpty }).count == 1
            }
            // Settled on the count: the market could give nothing more, and the winner is the one the count names.
            return hands.allSatisfy({ !$0.isEmpty }) && stock.isEmpty && (marketRefillsLeft == 0 || discard.count <= 1)
                && winner == countWinner(turnOf: currentSeat)
        }
    }
}
