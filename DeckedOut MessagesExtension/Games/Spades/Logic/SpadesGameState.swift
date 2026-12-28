//
//  SpadesGameState.swift
//  DeckedOut
//

import Foundation

// The message payload is the one every table game sends (`SeatedEnvelope`, Utility/SeatedTable.swift), holding a
// `SpadesTable`. Spades needs exactly 4 players, so it is only ever made in a conversation of four or more.
//
// Rules for changing it: bump `schemaVersion` when older apps can no longer play a payload correctly, and make
// every new field of the table or a decision Optional so older payloads still decode.

typealias SpadesV2GameState = SeatedEnvelope<SpadesTable>

extension SpadesStep: SeatedStep {}

extension SpadesTable: SeatedTable {
    static var schemaVersion: Int { 1 }
    var seatCount: Int { 4 }
    var isOver: Bool { phase == .gameOver }

    /// A payload is plain JSON that anyone in the chat can alter. Everything the engine, the views and the bubble
    /// index or do arithmetic on is checked here, so a table that passes can be shown and played without a trap.
    var isWellFormed: Bool {
        let seats = 0..<4
        guard hands.count == 4, bids.count == 4, tricksWon.count == 4, currentTrick.count == 4,
              scores.count == 2, bags.count == 2 else { return false }
        guard seats.contains(dealer), seats.contains(trickLeader), (0...1_000_000).contains(handNumber),
              (1...1_000_000).contains(targetScore) else { return false }

        // Bounded, so scoring a hand can never overflow.
        guard tricksWon.allSatisfy({ (0...13).contains($0) }), tricksWon.reduce(0, +) <= 13,
              bags.allSatisfy({ (0...1_000).contains($0) }),
              scores.allSatisfy({ (-10_000_000...10_000_000).contains($0) }) else { return false }
        for case .tricks(let count)? in bids where !(1...13).contains(count) { return false }

        // One deck: no hand larger than a deal, and no card in two places.
        let live = hands.joined().map(\.id) + currentTrick.compactMap { $0?.id }
        guard hands.allSatisfy({ $0.count <= 13 }), Set(live).count == live.count else { return false }

        // Every seat holds what the hand's progress says it does, so whoever is to act has something to play.
        let tricksPlayed = tricksWon.reduce(0, +)
        switch phase {
        case .bidding:
            guard tricksPlayed == 0, currentTrick.allSatisfy({ $0 == nil }), hands.allSatisfy({ $0.count == 13 }) else { return false }
        case .playing:
            guard bids.allSatisfy({ $0 != nil }) else { return false }
            for seat in seats where hands[seat].count != 13 - tricksPlayed - (currentTrick[seat] == nil ? 0 : 1) { return false }
        case .gameOver:
            guard hands.allSatisfy(\.isEmpty) else { return false }
        }

        // The game is over exactly when a team has won it; until then it is waiting on somebody.
        guard (phase == .gameOver) == (winningTeam != nil) else { return false }
        if let winningTeam, !(0...1).contains(winningTeam) { return false }
        return phase == .gameOver || actor != nil
    }
}
