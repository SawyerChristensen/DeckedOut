//
//  CribbageGameState.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/11/26.
//

import Foundation

// The message payload is the one every table game sends (`SeatedEnvelope`, Utility/SeatedTable.swift), holding a
// `CribbageTable`. Two people play head to head with no lobby, a chat of three plays three-handed, and a bigger
// one seats four in partnerships while everyone else watches.
//
// Rules for changing it: bump `schemaVersion` when older apps can no longer play a payload correctly, and make
// every new field of the table or a decision Optional so older payloads still decode.

typealias CribbageV2GameState = SeatedEnvelope<CribbageTable>

extension CribbageStep: SeatedStep {}

extension CribbageTable: SeatedTable {
    static var schemaVersion: Int { 1 }
    var seatCount: Int { playerCount }
    var isOver: Bool { phase == .gameOver }

    /// A table as the engine leaves it between decisions. Anything else (a payload someone altered, or one a
    /// later version wrote differently) is refused before a view or the engine can index into it.
    var isWellFormed: Bool {
        guard (2...4).contains(playerCount), (0..<Self.handLimit).contains(handNumber) else { return false }
        let seats = 0..<playerCount
        let teams = 0..<teamCount
        guard seats.contains(dealer),
              hands.count == playerCount, keptHands.count == playerCount, playedCards.count == playerCount, saidGo.count == playerCount,
              scores.count == teamCount, previousScores.count == teamCount else { return false }
        guard nextToPlay.map(seats.contains) ?? true, lastPlayer.map(seats.contains) ?? true,
              winningTeam.map(teams.contains) ?? true else { return false }

        // The back peg trails the front one. The game ends at the first 121, and only then is there a winner. Every
        // hand that was finished pegged at least a point for its last card.
        guard zip(scores, previousScores).allSatisfy({ score, previous in
            (0...Self.winningScore).contains(score) && (score == 0 ? previous == 0 : (0..<score).contains(previous))
        }) else { return false }
        guard teams.allSatisfy({ (scores[$0] == Self.winningScore) == (winningTeam == $0) }),
              (winningTeam != nil) == (phase == .gameOver), handNumber <= scores.reduce(0, +) else { return false }

        // Every card is in one place only: a hand, the cards its seat has played, the crib, or the cut (which is
        // the starter once it is turned).
        guard hands.allSatisfy({ $0.count <= handSize }), playedCards.allSatisfy({ $0.count <= 4 }), (0...31).contains(count) else { return false }
        var seen = Set<Int>()
        for card in Array(hands.joined()) + Array(playedCards.joined()) + crib + [cutCard] {
            guard seen.insert(card.id).inserted else { return false }
        }
        guard starter == nil || starter == cutCard else { return false }

        // A seat that has discarded kept four cards, which are the ones it holds and has played. The crib holds
        // what was discarded to it (and the deck's card, with three players).
        let discarded = seats.filter { !keptHands[$0].isEmpty }
        guard crib.count == (playerCount == 3 ? 1 : 0) + cardsToDiscard * discarded.count,
              discarded.allSatisfy({ seat in
                  keptHands[seat].count == 4 && hands[seat].count + playedCards[seat].count == 4
                      && Set(keptHands[seat].map(\.id)) == Set((hands[seat] + playedCards[seat]).map(\.id))
              }) else { return false }

        // The count is what its cards add up to. They were all played this hand, the newest by the last seat to play.
        let playedIDs = Set(playedCards.joined().map(\.id))
        guard Set(countCards.map(\.id)).count == countCards.count, countCards.allSatisfy({ playedIDs.contains($0.id) }),
              count == countCards.reduce(0, { $0 + CribbageScorer.countingValue($1) }),
              (lastPlayer == nil) == playedIDs.isEmpty else { return false }
        if let newest = countCards.last, lastPlayer.map({ playedCards[$0].last == newest }) != true { return false }

        switch phase {
        case .discarding:
            // Someone still has to discard, each seat holds a full hand or the four it kept, and nothing has been cut or played.
            guard starter == nil, actor != nil, nextToPlay == nil, playedIDs.isEmpty else { return false }
            return seats.allSatisfy { keptHands[$0].isEmpty ? hands[$0].count == handSize : hands[$0] == keptHands[$0] }
        case .pegging:
            // The seat to play always has a card it can lay: the engine never leaves the turn with one that doesn't.
            return starter != nil && discarded.count == playerCount && nextToPlay.map(canPlay) == true
        case .gameOver:
            // No game ends before the cut: the first points anyone can score are for the starter.
            return starter != nil && discarded.count == playerCount && nextToPlay == nil
        }
    }

    /// More hands than a game to 121 can last (every hand pegs at least one point, and at most three sides can be
    /// short of 121 when one gets there); keeps a hand number from a payload inside what the shuffle can take.
    private static let handLimit = 400
}
