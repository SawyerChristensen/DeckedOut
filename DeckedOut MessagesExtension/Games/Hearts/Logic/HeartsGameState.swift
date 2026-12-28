//
//  HeartsGameState.swift
//  DeckedOut
//

import Foundation

// The message payload is the one every table game sends (`SeatedEnvelope`, Utility/SeatedTable.swift), holding a
// `HeartsTable`. Hearts needs exactly 4 players, so it is only ever made in a conversation of four or more.
//
// Rules for changing it: bump `schemaVersion` when older apps can no longer play a payload correctly, and make
// every new field of the table or a decision Optional so older payloads still decode.

typealias HeartsV2GameState = SeatedEnvelope<HeartsTable>

extension HeartsStep: SeatedStep {}

extension HeartsTable: SeatedTable {
    static var schemaVersion: Int { 1 }
    var seatCount: Int { 4 }
    var isOver: Bool { phase == .gameOver }

    /// More hands than any game lasts (random play ends within 20), and few enough that no total can overflow.
    /// A table at the limit is still good; the one its hand would lead to is not, so a game brought there by
    /// hand stops being readable instead of ever counting past it.
    static let handLimit = 100_000
    static let targetScoreRange = 1...1000

    /// A table the engine could have left between two decisions: the views, the bubble and `apply` index it by
    /// seat and count on its cards and counters adding up. Playing on from one leaves another (short of `handLimit`).
    var isWellFormed: Bool {
        let seats = 0..<4
        guard hands.count == 4, passes.count == 4, receivedCards.count == 4, currentTrick.count == 4,
              handPoints.count == 4, scores.count == 4 else { return false }
        guard (0...Self.handLimit).contains(handNumber), seats.contains(dealer), seats.contains(trickLeader),
              Self.targetScoreRange.contains(targetScore) else { return false }
        // A seat can gain at most 26 a hand, so a total says how many hands it took at the least.
        let scoredHands = handNumber + (phase == .gameOver ? 1 : 0)
        guard scores.allSatisfy({ (0...26 * scoredHands).contains($0) }),
              handPoints.allSatisfy({ (0...26).contains($0) }) else { return false }
        // Between them the totals grew by 26 every scored hand, or by 78 when someone shot the moon.
        let total = scores.reduce(0, +)
        guard total % 26 == 0, (scoredHands...3 * scoredHands).contains(total / 26),
              (total / 26 - scoredHands) % 2 == 0 else { return false }
        // A hand is only dealt while nobody has reached the target, or to break a tie for the lowest total.
        let lowest = scores.min() ?? 0
        let lowestIsShared = scores.filter { $0 == lowest }.count > 1
        let targetReached = (scores.max() ?? 0) >= targetScore
        guard phase == .gameOver || !targetReached || lowestIsShared else { return false }
        guard receivedCards.allSatisfy({ $0.isEmpty }) || receivedCards.allSatisfy({ $0.count == 3 }) else { return false }

        // No card twice, in the hands or on the table.
        let trick = currentTrick.compactMap { $0 }
        let live = hands.joined().map(\.id) + trick.map(\.id)
        guard Set(live).count == live.count else { return false }
        let livePoints = hands.joined().reduce(0) { $0 + Self.pointValue(of: $1) } + trick.reduce(0) { $0 + Self.pointValue(of: $1) }

        switch phase {
        case .passing:
            // Everything is still in the hands, and the seats that have passed are the first of the pass order.
            guard passDirection != .hold, winningSeat == nil, trickNumber == 0, trick.isEmpty,
                  hands.allSatisfy({ $0.count == 13 }), handPoints.allSatisfy({ $0 == 0 }),
                  receivedCards.allSatisfy({ $0.isEmpty }) else { return false }
            let passed = passOrder.map { passes[$0] }
            let passedCount = passed.prefix { $0 != nil }.count
            guard passedCount < 4, passed.dropFirst(passedCount).allSatisfy({ $0 == nil }) else { return false }
            return seats.allSatisfy { seat in
                guard let cards = passes[seat] else { return true }
                return cards.count == 3 && Set(cards.map(\.id)).count == 3 && cards.allSatisfy { hands[seat].contains($0) }
            }

        case .playing:
            // The seats that have played to the trick are the first after its leader, and each holds one card fewer.
            guard winningSeat == nil, (0...12).contains(trickNumber), passes.allSatisfy({ $0 == nil }) else { return false }
            let order = seats.map { (trickLeader + $0) % 4 }
            let playedCount = order.prefix { currentTrick[$0] != nil }.count
            guard playedCount < 4, order.dropFirst(playedCount).allSatisfy({ currentTrick[$0] == nil }) else { return false }
            guard order.enumerated().allSatisfy({ hands[$1].count == 13 - trickNumber - ($0 < playedCount ? 1 : 0) }) else { return false }
            guard handPoints.reduce(0, +) == 26 - livePoints else { return false } //every point card not still in play has been taken
            guard (passDirection == .hold) == receivedCards.allSatisfy({ $0.isEmpty }) else { return false }
            guard let actor else { return false }
            return !legalPlays(forSeat: actor).isEmpty //the hand opens with the 2♣, so its holder must be the one leading

        case .gameOver:
            guard let winner = winningSeat, seats.contains(winner), trickNumber == 13, live.isEmpty,
                  passes.allSatisfy({ $0 == nil }), handPoints.reduce(0, +) == 26 else { return false }
            return targetReached && scores[winner] == lowest && !lowestIsShared
        }
    }
}
