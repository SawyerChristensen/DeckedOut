//
//  YanivGameState.swift
//  DeckedOut
//

import Foundation

// The message payload is the one every table game sends (`SeatedEnvelope`, Utility/SeatedTable.swift), holding a
// `YanivTable`: two fixed seats and no lobby in a two-person conversation, a lobby of 3 to 5 seats in a group.
//
// Rules for changing it: bump `schemaVersion` when older apps can no longer play a payload correctly, and make
// every new field of the table or a decision Optional so older payloads still decode.

typealias YanivV2GameState = SeatedEnvelope<YanivTable>

extension YanivStep: SeatedStep {}

extension YanivTable: SeatedTable {
    static var schemaVersion: Int { 1 }
    var seatCount: Int { playerCount }
    var isOver: Bool { phase == .gameOver }

    /// More rounds than any game lasts (random play ends within a few hundred), and few enough that the counter can't overflow.
    static let roundLimit = 100_000
    /// The rules a table may carry: anything a game could sensibly be played to, and nothing a total could overflow on.
    static let callLimitRange = 0...50
    static let eliminationScoreRange = 20...1000

    /// The most one round can add to a seat: a hand of five tens, or a failed call (a hand within the call limit, plus 30).
    var maxRoundPoints: Int { max(50, rules.callLimit + 30) }

    /// A table the engine could have left between two decisions, and nothing else: the views, the bubble and
    /// `apply` index it by seat and count on its cards and counters adding up.
    var isWellFormed: Bool {
        guard (2...5).contains(playerCount), activeSeats.count == playerCount, scores.count == playerCount, hands.count == playerCount else { return false }
        let seats = 0..<playerCount
        guard Self.callLimitRange.contains(rules.callLimit), Self.eliminationScoreRange.contains(rules.eliminationScore) else { return false }
        guard (0...Self.roundLimit).contains(roundNumber), seats.contains(currentSeat), lastPlaySeat.map({ seats.contains($0) }) ?? true else { return false }

        // Every one of the deck's 54 cards is in exactly one place, nobody holds more than the five they were dealt,
        // and the play on top of the pile is one that a hand could have made.
        let cards = hands.joined().map(\.id) + stock.map(\.id) + discardPile.map(\.id)
        guard cards.count == 54, Set(cards) == Set(0..<54), hands.allSatisfy({ $0.count <= 5 }) else { return false }
        guard lastPlayCount >= 1, lastPlayCount <= min(discardPile.count, 5) else { return false }
        guard scores.allSatisfy({ (0...rules.eliminationScore + maxRoundPoints).contains($0) }) else { return false }

        let stillIn = seats.filter { activeSeats[$0] }
        switch phase {
        case .playing:
            // Two or more seats are still in, one of them to act; each holds cards and is under the limit, and
            // every seat that is out went over it and holds nothing.
            guard winningSeat == nil, stillIn.count >= 2, activeSeats[currentSeat] else { return false }
            return seats.allSatisfy { seat in
                activeSeats[seat] ? !hands[seat].isEmpty && scores[seat] < rules.eliminationScore
                                  : hands[seat].isEmpty && scores[seat] > rules.eliminationScore
            }
        case .gameOver:
            // The one seat left won. A game with nobody left and no winner is only how rules without `lowestBustWins` end.
            guard stillIn.count <= 1, winningSeat == stillIn.first else { return false }
            return !stillIn.isEmpty || !rules.lowestBustWins
        }
    }
}

extension SeatedEnvelope where Table == YanivTable {
    /// The seat whose Yaniv call ended a round in the turn this message carries, while the game goes on.
    ///
    /// The bubble reads this straight off the payload. The envelope's own check refuses a recorded turn that names
    /// a seat outside the table; this keeps its own bound all the same, so whatever reaches a bubble, a seat that
    /// isn't at the table is no caller and there is never a number there for the bubble to do arithmetic on.
    var roundCaller: Int? {
        guard !table.isOver, let turn = turns.last, (0..<table.playerCount).contains(turn.seat),
              turn.decisions.contains(where: \.isYanivCall) else { return nil }
        return turn.seat
    }
}
