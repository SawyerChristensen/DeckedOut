//
//  ScopaGameState.swift
//  DeckedOut
//

import Foundation

// The message payload is the one every table game sends (`SeatedEnvelope`, Utility/SeatedTable.swift), holding a
// `ScopaTable`: two fixed seats and no lobby in a two-person conversation, a lobby of 3 or 4 seats in a group.
//
// Rules for changing it: bump `schemaVersion` when older apps can no longer play a payload correctly, and make
// every new field of the table or a decision Optional so older payloads still decode.

typealias ScopaV2GameState = SeatedEnvelope<ScopaTable>

extension ScopaStep: SeatedStep {}

extension ScopaTable: SeatedTable {
    static var schemaVersion: Int { 1 }
    var seatCount: Int { playerCount }
    var isOver: Bool { phase == .gameOver }

    /// More rounds than any game lasts (random play ends within 20), and few enough that no total can overflow.
    static let roundLimit = 100_000
    static let targetScoreRange = 1...1000
    /// The most scopas a side can hold: each one puts at least two cards on its pile, and there are 40 cards.
    static let scopaLimit = 20
    /// The most one side can add to its total in a round: the four shared points and its scopas.
    static let roundScoreLimit = 4 + scopaLimit

    private static let deckIDs = Set(scopaDeck().map(\.id))

    /// A table the engine could have left between two decisions, and nothing else: the views, the bubble and
    /// `apply` index it by seat and by team, and count on its cards and counters adding up.
    var isWellFormed: Bool {
        let n = playerCount
        guard (2...4).contains(n), hands.count == n, captured.count == n, scope.count == n, scores.count == teamCount else { return false }
        let seats = 0..<n
        // The deal passes to the next seat every round, starting with seat 0.
        guard (0...Self.roundLimit).contains(roundNumber), dealer == roundNumber % n, seats.contains(currentSeat),
              Self.targetScoreRange.contains(targetScore) else { return false }

        // The 40 cards of the deck, each in exactly one place.
        let cards = hands.joined().map(\.id) + tableCards.map(\.id) + stock.map(\.id) + captured.joined().map(\.id)
        guard cards.count == 40, Set(cards) == Self.deckIDs else { return false }

        // A pile grows by the card played and at least one taken, and only a capture can be a scopa.
        let capturedCount = captured.reduce(0) { $0 + $1.count }
        guard (lastCapturer == nil) == (capturedCount == 0) else { return false }
        if let last = lastCapturer, !(seats.contains(last) && captured[last].count >= 2) { return false }
        guard seats.allSatisfy({ captured[$0].count != 1 && (0...captured[$0].count / 2).contains(scope[$0]) }) else { return false }

        let held = hands.reduce(0) { $0 + $1.count }
        let top = scores.max() ?? 0
        let hasWinner = top >= targetScore && scores.filter { $0 == top }.count == 1

        switch phase {
        case .playing:
            // Hands are dealt three at a time and played one card at a time round the table from the seat after
            // the dealer, so what is still held says how far the deal has gone and whose turn it is.
            let played = 3 * n - held
            guard winningTeam == nil, (0..<3 * n).contains(played) else { return false }
            let order = seats.map { (dealer + 1 + $0) % n }
            guard order.enumerated().allSatisfy({ hands[$1].count == 3 - played / n - ($0 < played % n ? 1 : 0) }),
                  currentSeat == order[played % n] else { return false }
            // The four table cards and at least one deal have left the stock, and the rest goes three to a seat.
            guard stock.count % (3 * n) == 0, stock.count <= 36 - 3 * n else { return false }
            // The engine ends the game as soon as a round leaves one side alone in the lead at the target.
            guard scores.allSatisfy({ (0...Self.roundScoreLimit * roundNumber).contains($0) }), !hasWinner else { return false }
            guard let lastRound else { return roundNumber == 0 }
            return roundNumber > 0 && isWellFormed(lastRound)

        case .roundOver:
            return false //only ever inside a turn's steps: no message is sent from here

        case .gameOver:
            // The last round was played out and scored: every card is in a pile.
            guard let winner = winningTeam, scores.indices.contains(winner), held == 0, stock.isEmpty, tableCards.isEmpty,
                  currentSeat == (dealer + 1) % n, let lastRound, isWellFormed(lastRound) else { return false }
            return scores.allSatisfy { (0...Self.roundScoreLimit * (roundNumber + 1)).contains($0) } && hasWinner && scores[winner] == top
        }
    }

    /// A scored round the results panel can show: a row per team, and points that add up.
    private func isWellFormed(_ round: ScopaRoundResult) -> Bool {
        let teams = round.teams
        guard teams.count == teamCount, teams.indices.allSatisfy({ scores[$0] >= teams[$0].total }) else { return false }
        guard teams.allSatisfy({ team in
            (0...40).contains(team.cards) && (0...10).contains(team.coins) && (0...Self.scopaLimit).contains(team.scope)
                && [team.carte, team.denari, team.settebello, team.primieraPoint].allSatisfy { (0...1).contains($0) }
                && (team.primiera.map { (40...84).contains($0) } ?? true)
                && team.settebello == (team.hasSettebello ? 1 : 0)
                && team.total == team.carte + team.denari + team.settebello + team.primieraPoint + team.scope
        }) else { return false }
        // Every card was captured by the end, the seven of coins by one side, and each shared point goes to one side at most.
        return teams.reduce(0) { $0 + $1.cards } == 40 && teams.reduce(0) { $0 + $1.coins } == 10
            && teams.filter(\.hasSettebello).count == 1
            && teams.reduce(0) { $0 + $1.carte } <= 1 && teams.reduce(0) { $0 + $1.denari } <= 1
            && teams.reduce(0) { $0 + $1.primieraPoint } <= 1
    }
}
