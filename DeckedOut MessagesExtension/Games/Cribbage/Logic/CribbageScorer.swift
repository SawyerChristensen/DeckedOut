//
//  CribbageScorer.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/10/26.
//

import Foundation

/// A single scoring event inside a cribbage hand or the play,
/// e.g. "Fifteen — 2" or "Run of 3 — 3". Kept granular so the show
/// screen can later narrate the count one line at a time.
struct CribbageScoreItem: Equatable {
    enum Category: Equatable {
        case fifteen
        case pair
        case run(length: Int)
        case flush(length: Int)
        case nobs           // Jack in hand matching the starter's suit — 1
        case heels          // starter itself is a Jack — dealer pegs 2 at the cut
        case fifteenPlay    // running total reached 15 during the play — 2
        case thirtyOne      // running total reached 31 during the play — 2
    }

    let category: Category
    let points: Int
    /// The cards responsible for this item (empty for events with no card, e.g. a bare "go").
    let cards: [Card]
}

/// The full breakdown for one scoring pass.
struct CribbageScore: Equatable {
    var items: [CribbageScoreItem]

    var total: Int { items.reduce(0) { $0 + $1.points } }

    static let zero = CribbageScore(items: [])

    mutating func append(_ category: CribbageScoreItem.Category, points: Int, cards: [Card]) {
        items.append(CribbageScoreItem(category: category, points: points, cards: cards))
    }
}

/// Pure cribbage counting logic. No game state, no UI — just cards in, points out.
///
/// Rank ordering follows `Rank.rawValue` (ace low, king high, no wrap), which matches
/// how cribbage runs work. Counting value is face value with all tens/faces worth 10.
enum CribbageScorer {

    /// Face value used for fifteens and the running total in the play (Ace = 1, J/Q/K = 10).
    static func countingValue(_ card: Card) -> Int {
        min(card.rank.rawValue + 1, 10)
    }

    // MARK: - The show (scoring a hand against the starter)

    /// Scores a four-card hand together with the starter card.
    ///
    /// - Parameters:
    ///   - hand: The four cards kept by the player (or the four cards of the crib).
    ///   - starter: The cut card shared by every hand.
    ///   - isCrib: When `true`, a flush only scores if all five cards share a suit.
    static func scoreHand(_ hand: [Card], starter: Card, isCrib: Bool = false) -> CribbageScore {
        var score = CribbageScore.zero
        let all = hand + [starter]

        scoreFifteens(in: all, into: &score)
        scorePairs(in: all, into: &score)
        scoreRuns(in: all, into: &score)
        scoreFlush(hand: hand, starter: starter, isCrib: isCrib, into: &score)
        scoreNobs(hand: hand, starter: starter, into: &score)

        return score
    }

    /// "His heels" / "his nibs": if the cut card is a Jack the dealer pegs 2 immediately.
    static func heels(starter: Card) -> CribbageScore {
        guard starter.rank == .jack else { return .zero }
        return CribbageScore(items: [CribbageScoreItem(category: .heels, points: 2, cards: [starter])])
    }

    // MARK: - The play (pegging)

    /// Scores the card that was just laid onto the running pile.
    ///
    /// - Parameter sequence: Every card played since the count last reset to zero, in play order.
    ///   The caller guarantees the running total is 31 or less.
    /// - Returns: Points earned by `sequence.last` for hitting 15/31, pairing, or completing a run.
    ///   "Go" and last-card points are the game loop's responsibility, not this function's.
    static func scorePlay(sequence: [Card]) -> CribbageScore {
        var score = CribbageScore.zero
        guard let lastCard = sequence.last else { return score }

        let runningTotal = sequence.reduce(0) { $0 + countingValue($1) }
        if runningTotal == 15 {
            score.append(.fifteenPlay, points: 2, cards: sequence)
        } else if runningTotal == 31 {
            score.append(.thirtyOne, points: 2, cards: sequence)
        }

        // Pairs: trailing cards sharing the last card's rank.
        var matching = 0
        for card in sequence.reversed() {
            if card.rank == lastCard.rank { matching += 1 } else { break }
        }
        if matching >= 2 {
            let cards = Array(sequence.suffix(matching))
            score.append(.pair, points: matching * (matching - 1), cards: cards)
        }

        // Runs: the longest suffix (length >= 3) whose ranks are consecutive and distinct.
        if sequence.count >= 3 {
            for length in stride(from: sequence.count, through: 3, by: -1) {
                let window = Array(sequence.suffix(length))
                let ranks = window.map { $0.rank.rawValue }
                let unique = Set(ranks)
                guard unique.count == length,
                      let low = unique.min(), let high = unique.max(),
                      high - low == length - 1 else { continue }
                score.append(.run(length: length), points: length, cards: window)
                break
            }
        }

        return score
    }

    // MARK: - Show helpers

    private static func scoreFifteens(in cards: [Card], into score: inout CribbageScore) {
        let count = cards.count
        // Walk every non-empty subset via its bitmask.
        for mask in 1..<(1 << count) {
            var sum = 0
            var subset: [Card] = []
            for index in 0..<count where mask & (1 << index) != 0 {
                sum += countingValue(cards[index])
                subset.append(cards[index])
            }
            if sum == 15 {
                score.append(.fifteen, points: 2, cards: subset)
            }
        }
    }

    private static func scorePairs(in cards: [Card], into score: inout CribbageScore) {
        for i in 0..<cards.count {
            for j in (i + 1)..<cards.count where cards[i].rank == cards[j].rank {
                score.append(.pair, points: 2, cards: [cards[i], cards[j]])
            }
        }
    }

    private static func scoreRuns(in cards: [Card], into score: inout CribbageScore) {
        // Multiplicity of each rank present.
        var byRank: [Int: [Card]] = [:]
        for card in cards {
            byRank[card.rank.rawValue, default: []].append(card)
        }
        let presentRanks = byRank.keys.sorted()

        // Break the present ranks into maximal consecutive stretches.
        var stretchStart = 0
        while stretchStart < presentRanks.count {
            var stretchEnd = stretchStart
            while stretchEnd + 1 < presentRanks.count,
                  presentRanks[stretchEnd + 1] == presentRanks[stretchEnd] + 1 {
                stretchEnd += 1
            }

            let stretch = Array(presentRanks[stretchStart...stretchEnd])
            if stretch.count >= 3 {
                // One run instance per way of picking a single card from each rank.
                var combinations: [[Card]] = [[]]
                for rank in stretch {
                    let options = byRank[rank] ?? []
                    combinations = combinations.flatMap { partial in
                        options.map { partial + [$0] }
                    }
                }
                for run in combinations {
                    score.append(.run(length: stretch.count), points: stretch.count, cards: run)
                }
            }

            stretchStart = stretchEnd + 1
        }
    }

    private static func scoreFlush(hand: [Card], starter: Card, isCrib: Bool, into score: inout CribbageScore) {
        guard hand.count == 4, let suit = hand.first?.suit else { return }
        guard hand.allSatisfy({ $0.suit == suit }) else { return }

        if starter.suit == suit {
            score.append(.flush(length: 5), points: 5, cards: hand + [starter])
        } else if !isCrib {
            score.append(.flush(length: 4), points: 4, cards: hand)
        }
    }

    private static func scoreNobs(hand: [Card], starter: Card, into score: inout CribbageScore) {
        for card in hand where card.rank == .jack && card.suit == starter.suit {
            score.append(.nobs, points: 1, cards: [card])
        }
    }
}
