//
//  EuchreGameState.swift
//  DeckedOut
//

import Foundation

// The message payload is the one every table game sends (`SeatedEnvelope`, Utility/SeatedTable.swift), holding a
// `EuchreTable`. Euchre needs exactly 4 players, so it is only ever made in a conversation of four or more.
// Foundation-only (like EuchreEngine), so the engine harness can check real payloads.
//
// Rules for changing it: bump `schemaVersion` when older apps can no longer play a payload correctly, and make
// every new field of the table or a decision Optional so older payloads still decode.

typealias EuchreV2GameState = SeatedEnvelope<EuchreTable>

extension EuchreStep: SeatedStep {}

extension EuchreTable: SeatedTable {
    static var schemaVersion: Int { 1 }
    var seatCount: Int { 4 }
    var isOver: Bool { phase == .gameOver }

    // Far past anything a real game reaches; it keeps a hand-edited payload from overflowing the engine's arithmetic.
    // (The hand number's own limit is the engine's, `handLimit`: the count starts over there.)
    private static let targetLimit = 1_000

    /// A table between two turns, as a payload carries it: every array the engine and the views index has its
    /// length, every seat and counter is in range, no card is there twice, and the phase has the cards and the
    /// facts it needs to be played on from. A payload is plain JSON that anyone in the chat can alter, and the
    /// engine force-unwraps what a real game always has; nothing that passes here can make it trap.
    var isWellFormed: Bool {
        let seats = 0..<4
        guard hands.count == 4, currentTrick.count == 4, tricksWon.count == 4, scores.count == 2 else { return false }
        guard (0..<Self.handLimit).contains(handNumber), seats.contains(dealer), seats.contains(trickLeader),
              (0...3).contains(passesThisRound), (3...4).contains(kitty.count), hands.allSatisfy({ $0.count <= 6 }) else { return false }
        guard maker.map(seats.contains) ?? true, tricksWon.allSatisfy({ (0...5).contains($0) }), trickNumber <= 5 else { return false }
        guard (1...Self.targetLimit).contains(targetScore), scores.allSatisfy({ $0 >= 0 }) else { return false }

        let played = currentTrick.compactMap { $0 }
        let live = hands.joined() + kitty + played + [upCard].compactMap { $0 }
        guard Set(live.map(\.id)).count == live.count,
              (live + [pickedUp].compactMap { $0 }).allSatisfy({ Self.euchreStrength($0.rank) >= 9 }) else { return false }

        // A game still going has nobody at the target; a finished one has only its winner there, by at most a lone march.
        if phase == .gameOver {
            guard let winner = winningTeam, (0...1).contains(winner), played.isEmpty else { return false }
            return (targetScore..<targetScore + 4).contains(scores[winner]) && scores[1 - winner] < targetScore
        }
        guard winningTeam == nil, scores.allSatisfy({ $0 < targetScore }) else { return false }

        switch phase {
        case .biddingRound1, .biddingRound2:
            return upCard != nil && trump == nil && maker == nil && !alone && trickNumber == 0 && played.isEmpty
                && kitty.count == 3 && hands.allSatisfy { $0.count == 5 }
        case .dealerDiscard:
            return trump != nil && maker != nil && sitOut != dealer && upCard == nil && trickNumber == 0 && played.isEmpty
                && kitty.count == 3 && seats.allSatisfy { hands[$0].count == ($0 == dealer ? 6 : 5) }
        case .playing:
            // A trick under way has its leader's card and never a sitting-out seat's, and a finished one is
            // never left lying: the engine resolves it in the turn that completes it.
            guard trump != nil, maker != nil, trickNumber < 5, trickLeader != sitOut, played.count < trickSize,
                  played.isEmpty || currentTrick[trickLeader] != nil else { return false }
            return seats.allSatisfy { seat in
                if seat == sitOut { return currentTrick[seat] == nil }
                return hands[seat].count == 5 - trickNumber - (currentTrick[seat] == nil ? 0 : 1)
            }
        case .gameOver:
            return false // answered above
        }
    }
}
