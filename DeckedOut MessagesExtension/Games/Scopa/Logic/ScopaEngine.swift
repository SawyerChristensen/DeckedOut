//
//  ScopaEngine.swift
//  DeckedOut
//

import Foundation

/// The score a new game is played to (docs/scopa/SPEC.md §0). Each table carries its own target, so a shorter
/// game is this one line, or a choice passed to `newGame`.
let scopaTargetScore = 11

/// What a card is worth when capturing: A = 1, 2...7 face value, J = 8, Q = 9, K = 10. (`Rank.rawValue` is 0-indexed.)
func scopaValue(_ card: Card) -> Int {
    switch card.rank {
    case .jack: return 8
    case .queen: return 9
    case .king: return 10
    default: return card.rank.rawValue + 1
    }
}

/// What a card is worth in the primiera: 7 = 21, 6 = 18, A = 16, 5 = 15, 4 = 14, 3 = 13, 2 = 12, face cards = 10.
/// 8, 9 and 10 are not in the Scopa deck; they return 0 only so the function is total.
func scopaPrimieraValue(_ card: Card) -> Int {
    switch card.rank {
    case .seven: return 21
    case .six: return 18
    case .ace: return 16
    case .five: return 15
    case .four: return 14
    case .three: return 13
    case .two: return 12
    case .jack, .queen, .king: return 10
    default: return 0
    }
}

/// The 40-card Italian deck from a standard 52: every 8, 9 and 10 removed, in canonical order (suit, then rank).
/// Diamonds stand in for the coin suit (denari); the 7 of diamonds is the settebello.
func scopaDeck() -> [Card] {
    var deck: [Card] = []
    for suit in Suit.allCases {
        for rank in Rank.allCases where rank != .eight && rank != .nine && rank != .ten {
            deck.append(Card(suit: suit, rank: rank))
        }
    }
    return deck
}

/// The only choice a player makes: which card to play and which table cards it takes (none = trail).
struct ScopaDecision: Codable, Equatable {
    let card: Card
    let captures: [Card]
}

enum ScopaRuleError: Error, Equatable {
    case wrongPhase, notYourTurn, cardNotInHand, illegalCapture
}

/// One team's round: the raw counts and the points they earned.
struct ScopaTeamRound: Codable, Equatable {
    var cards: Int
    var coins: Int
    var hasSettebello: Bool
    var primiera: Int?           // nil = the team is missing a suit
    var scope: Int
    var carte: Int               // 0 or 1
    var denari: Int              // 0 or 1
    var settebello: Int          // 0 or 1
    var primieraPoint: Int       // 0 or 1
    var total: Int               // carte + denari + settebello + primieraPoint + scope
}

struct ScopaRoundResult: Codable, Equatable {
    var teams: [ScopaTeamRound]  // index = team
}

/// One visible thing that happened, in order. Everything is already applied in the step's `after` table.
enum ScopaEvent: Equatable {
    case roundBegan(dealer: Int, roundNumber: Int)     // table and first hands dealt; the snapshot has them
    case trailed(seat: Int, card: Card)
    case captured(seat: Int, card: Card, taken: [Card], scopa: Bool)
    case dealt                                         // 3 more cards to every seat
    case sweptRemaining(seat: Int, cards: [Card])      // the last capturer takes the leftovers
    case roundScored(ScopaRoundResult)
    case gameOver(winningTeam: Int)
}

struct ScopaStep: Equatable {
    let event: ScopaEvent
    let after: ScopaTable
}

/// The whole game as plain data: seat-indexed, deterministic, and free of UI.
///
/// Every shuffle comes from `seed` (round 0) or `seed` mixed with the round number, so any device can re-simulate a
/// turn from the table it started on plus the decisions that were made. 2 to 4 seats; at 4 the seats pair up
/// (seat s with s + 2), otherwise everyone plays for themselves. All scoring is per team.
///
/// Any field added to this type later must be Optional so older payloads still decode.
struct ScopaTable: Codable, Equatable {
    /// `.roundOver` only ever appears in the snapshots of the end-of-round steps; a table at rest is `.playing` or `.gameOver`.
    enum Phase: String, Codable { case playing, roundOver, gameOver }

    let seed: UInt64
    let playerCount: Int          // 2...4
    var phase: Phase
    var roundNumber: Int
    var dealer: Int
    var hands: [[Card]]           // per seat
    var tableCards: [Card]        // face-up on the table, in arrival order
    var stock: [Card]             // draw from the end
    var captured: [[Card]]        // per seat, this round
    var scope: [Int]              // per seat, this round
    var lastCapturer: Int?        // this round
    var currentSeat: Int          // valid while .playing (the seat to act)
    var scores: [Int]             // per team, running total across rounds
    var targetScore: Int          // a round that leaves one team alone in the lead with this many points ends the game
    var lastRound: ScopaRoundResult?
    var winningTeam: Int?

    // MARK: - Setup

    static func newGame(playerCount: Int, seed: UInt64, targetScore: Int = scopaTargetScore) -> ScopaTable {
        let count = min(max(playerCount, 2), 4)
        let teams = count == 4 ? 2 : count
        var table = ScopaTable(seed: seed, playerCount: count, phase: .playing, roundNumber: 0, dealer: 0,
                               hands: [], tableCards: [], stock: [], captured: [], scope: [], lastCapturer: nil,
                               currentSeat: 0, scores: Array(repeating: 0, count: teams), targetScore: max(targetScore, 1),
                               lastRound: nil, winningTeam: nil)
        table.dealRound()
        return table
    }

    /// The seed of round `n`'s shuffle: the game seed and the round number put through the mixer once. (Adding a
    /// multiple of the generator's own increment instead would make each round's random stream the last one's
    /// shifted by a step, and deals a few rounds apart would then show it.)
    private static func roundSeed(_ seed: UInt64, round: Int) -> UInt64 {
        var mixer = ScopaSplitMix64(state: seed ^ (UInt64(truncatingIfNeeded: round) &* 0xD6E8_FEB8_6659_FD93))
        return mixer.next()
    }

    /// A 40-card deck shuffled with our own Fisher-Yates, so every app version agrees.
    private static func shuffled(_ rng: inout ScopaSplitMix64) -> [Card] {
        var deck = scopaDeck()
        for i in stride(from: deck.count - 1, to: 0, by: -1) {
            let j = Int(rng.next() % UInt64(i + 1))
            deck.swapAt(i, j)
        }
        return deck
    }

    /// Starts the round `roundNumber` / `dealer` name: 3 cards to each seat from `dealer + 1`, then 4 face-up.
    /// Three or more kings among the table cards reshuffle and deal again from the same random stream.
    private mutating func dealRound() {
        var rng = ScopaSplitMix64(state: Self.roundSeed(seed, round: roundNumber))
        while true {
            var deck = Self.shuffled(&rng)
            var newHands: [[Card]] = Array(repeating: [], count: playerCount)
            for offset in 1...playerCount {
                let seat = (dealer + offset) % playerCount
                for _ in 0..<3 { newHands[seat].append(deck.removeLast()) }
            }
            var faceUp: [Card] = []
            for _ in 0..<4 { faceUp.append(deck.removeLast()) }
            guard faceUp.filter({ $0.rank == .king }).count < 3 else { continue }
            hands = newHands
            tableCards = faceUp
            stock = deck
            break
        }
        captured = Array(repeating: [], count: playerCount)
        scope = Array(repeating: 0, count: playerCount)
        lastCapturer = nil
        currentSeat = (dealer + 1) % playerCount
        phase = .playing
    }

    // MARK: - Derived

    var teamCount: Int { playerCount == 4 ? 2 : playerCount }

    func team(of seat: Int) -> Int { playerCount == 4 ? seat % 2 : seat }

    /// The seat whose decision the game is waiting on, or nil between rounds and once the game is over.
    var actor: Int? { phase == .playing ? currentSeat : nil }

    /// True when the card about to be played is the last one of the round.
    var isLastPlayOfRound: Bool { stock.isEmpty && hands.reduce(0) { $0 + $1.count } == 1 }

    /// The legal `captures` sets for playing `card`: one card of equal value if any is on the table (one option per
    /// such card), otherwise every set of table cards that adds up to the card's value, otherwise `[[]]` (trail).
    func captureOptions(for card: Card) -> [[Card]] {
        let value = scopaValue(card)
        let matches = tableCards.filter { scopaValue($0) == value }
        if !matches.isEmpty { return matches.map { [$0] } }
        var options: [[Card]] = []
        func search(from index: Int, remaining: Int, chosen: [Card]) {
            if remaining == 0 { options.append(chosen); return }
            guard index < tableCards.count else { return }
            for i in index..<tableCards.count where scopaValue(tableCards[i]) <= remaining {
                search(from: i + 1, remaining: remaining - scopaValue(tableCards[i]), chosen: chosen + [tableCards[i]])
            }
        }
        search(from: 0, remaining: value, chosen: [])
        return options.isEmpty ? [[]] : options
    }

    func isLegal(_ decision: ScopaDecision, by seat: Int) -> Bool {
        guard phase == .playing, currentSeat == seat, hands.indices.contains(seat),
              hands[seat].contains(decision.card) else { return false }
        let wanted = decision.captures.map(\.id).sorted()
        return captureOptions(for: decision.card).contains { $0.map(\.id).sorted() == wanted }
    }

    // MARK: - Playing

    /// Applies `decision` for `seat` and everything it triggers (deals, the round-end sweep, scoring, the next
    /// round, the end of the game), returning each visible event in order. Throws without changing the table.
    @discardableResult
    mutating func apply(_ decision: ScopaDecision, by seat: Int) throws -> [ScopaStep] {
        guard phase == .playing else { throw ScopaRuleError.wrongPhase }
        guard currentSeat == seat else { throw ScopaRuleError.notYourTurn }
        guard let handIndex = hands[seat].firstIndex(of: decision.card) else { throw ScopaRuleError.cardNotInHand }
        let wanted = decision.captures.map(\.id).sorted()
        guard captureOptions(for: decision.card).contains(where: { $0.map(\.id).sorted() == wanted }) else {
            throw ScopaRuleError.illegalCapture
        }

        var steps: [ScopaStep] = []
        let wasLastPlay = isLastPlayOfRound
        hands[seat].remove(at: handIndex)
        currentSeat = (seat + 1) % playerCount   // set up front so every snapshot, and the table at rest, agree
        if decision.captures.isEmpty {
            tableCards.append(decision.card)
            emit(.trailed(seat: seat, card: decision.card), into: &steps)
        } else {
            let taken = Set(decision.captures.map(\.id))
            tableCards.removeAll { taken.contains($0.id) }
            captured[seat].append(decision.card)
            captured[seat].append(contentsOf: decision.captures)
            lastCapturer = seat
            let isScopa = tableCards.isEmpty && !wasLastPlay
            if isScopa { scope[seat] += 1 }
            emit(.captured(seat: seat, card: decision.card, taken: decision.captures, scopa: isScopa), into: &steps)
        }

        guard hands.allSatisfy(\.isEmpty) else { return steps }
        if !stock.isEmpty {
            for offset in 1...playerCount {
                let target = (dealer + offset) % playerCount
                for _ in 0..<3 { hands[target].append(stock.removeLast()) }
            }
            emit(.dealt, into: &steps)
            return steps
        }
        finishRound(into: &steps)
        return steps
    }

    /// Replays `decisions` (all by `seat`) from `start` and returns their steps, or nil if any is illegal or the
    /// result isn't `end`. This is how a receiver animates a turn it didn't play.
    static func replay(from start: ScopaTable, decisions: [ScopaDecision], by seat: Int, expecting end: ScopaTable) -> [ScopaStep]? {
        var table = start
        var steps: [ScopaStep] = []
        for decision in decisions {
            guard let more = try? table.apply(decision, by: seat) else { return nil }
            steps.append(contentsOf: more)
        }
        return table == end ? steps : nil
    }

    // MARK: - End of round

    /// The last capturer sweeps the table, the round is scored, and the game either ends or the next round is dealt.
    private mutating func finishRound(into steps: inout [ScopaStep]) {
        phase = .roundOver
        if !tableCards.isEmpty, let seat = lastCapturer {
            let swept = tableCards
            captured[seat].append(contentsOf: swept)
            tableCards = []
            emit(.sweptRemaining(seat: seat, cards: swept), into: &steps)
        }
        let result = scoreRound()
        lastRound = result
        for team in 0..<teamCount { scores[team] += result.teams[team].total }
        emit(.roundScored(result), into: &steps)

        if let top = scores.max(), top >= targetScore, scores.filter({ $0 == top }).count == 1,
           let winner = scores.firstIndex(of: top) {
            phase = .gameOver
            winningTeam = winner
            emit(.gameOver(winningTeam: winner), into: &steps)
            return
        }
        roundNumber += 1
        dealer = (dealer + 1) % playerCount
        dealRound()
        emit(.roundBegan(dealer: dealer, roundNumber: roundNumber), into: &steps)
    }

    /// Carte, denari, settebello, primiera and scope for every team, from the piles as they stand.
    private func scoreRound() -> ScopaRoundResult {
        let piles: [[Card]] = (0..<teamCount).map { team in
            (0..<playerCount).filter { self.team(of: $0) == team }.flatMap { captured[$0] }
        }
        var rows = piles.enumerated().map { team, pile -> ScopaTeamRound in
            let primiera: Int? = {
                var total = 0
                for suit in Suit.allCases {
                    guard let best = pile.filter({ $0.suit == suit }).map(scopaPrimieraValue).max() else { return nil }
                    total += best
                }
                return total
            }()
            return ScopaTeamRound(cards: pile.count, coins: pile.filter { $0.suit == .diamonds }.count,
                                  hasSettebello: pile.contains(Card(suit: .diamonds, rank: .seven)), primiera: primiera,
                                  scope: (0..<playerCount).filter { self.team(of: $0) == team }.reduce(0) { $0 + scope[$1] },
                                  carte: 0, denari: 0, settebello: 0, primieraPoint: 0, total: 0)
        }
        /// The index of the strictly highest value, or nil on a tie for the lead (or with no values at all).
        func soleLeader(_ values: [Int?]) -> Int? {
            guard let top = values.compactMap({ $0 }).max() else { return nil }
            let leaders = values.indices.filter { values[$0] == top }
            return leaders.count == 1 ? leaders[0] : nil
        }
        if let team = soleLeader(rows.map { $0.cards }) { rows[team].carte = 1 }
        if let team = soleLeader(rows.map { $0.coins }) { rows[team].denari = 1 }
        if let team = rows.firstIndex(where: { $0.hasSettebello }) { rows[team].settebello = 1 }
        if let team = soleLeader(rows.map { $0.primiera }) { rows[team].primieraPoint = 1 }
        for team in rows.indices {
            rows[team].total = rows[team].carte + rows[team].denari + rows[team].settebello + rows[team].primieraPoint + rows[team].scope
        }
        return ScopaRoundResult(teams: rows)
    }

    private func emit(_ event: ScopaEvent, into steps: inout [ScopaStep]) {
        steps.append(ScopaStep(event: event, after: self))
    }
}

/// Small, fast, well-mixed PRNG (Steele, Lea & Flood). Its output is fixed by the algorithm, unlike the stdlib's
/// generators. Distinctly named because other engines in this module declare their own copies, and Swift's
/// top-level redeclaration check isn't relaxed by `private`/`fileprivate` access.
private struct ScopaSplitMix64: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
