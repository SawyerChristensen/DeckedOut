//
//  SpadesEngine.swift
//  DeckedOut
//

import Foundation

/// A choice a player makes. Everything else in Spades — trick resolution, hand scoring, the next deal — is automatic.
enum SpadesBid: Codable, Equatable {
    case nilBid              // "going nil": bids to take exactly 0 tricks
    case tricks(Int)         // 1...13
}

enum SpadesDecision: Codable, Equatable {
    case bid(SpadesBid)
    case play(Card)
}

enum SpadesRuleError: Error, Equatable {
    case wrongPhase, notYourTurn, illegalBid, illegalPlay
}

/// One visible thing that happened, in order. Points are already applied in the step's `after` table.
enum SpadesEvent: Equatable {
    case bid(seat: Int, bid: SpadesBid)
    case played(seat: Int, card: Card)
    case trickWon(seat: Int, cards: [Card?])        // 4 cards in seat order (index = seat); the trick just completed
    case handScored(teamResults: [SpadesHandResult]) // index 0 = team 0 (seats 0+2), index 1 = team 1 (seats 1+3)
    case newDeal(dealer: Int)
    case gameWon(team: Int)
}

/// What a hand did to one team. Codable only for a device's own note of a hand whose panel it still owes
/// (`SpadesScoredHand`): it never travels in a payload.
struct SpadesHandResult: Codable, Equatable {
    let teamBid: Int
    let teamTricks: Int
    let contractPoints: Int   // +10*bid, -10*bid, or 0 for a 0-bid team
    let bagPoints: Int        // 0 unless the contract was made with overtricks
    let nilPoints: Int        // sum of any nil bonuses/penalties this team earned this hand (can be 0, ±100, or ±200)
    let sandbagPenalty: Int   // -100 if this hand took the team's bags to 10 or more, otherwise 0
    let bagsAfter: Int        // this team's running bag counter after this hand (post sandbag-penalty deduction)

    /// What the hand did to the team's score.
    var total: Int { contractPoints + bagPoints + nilPoints + sandbagPenalty }
}

struct SpadesStep: Equatable {
    let event: SpadesEvent
    let after: SpadesTable
}

/// The whole game as plain data: seat-indexed, deterministic, and free of UI.
///
/// Every shuffle comes from `seed` and the hand number, so any device can re-simulate a turn from the
/// table it started on plus the decisions that were made. Exactly 4 seats, fixed partnerships (0+2 vs 1+3).
///
/// Any field added to this type later must be Optional so older payloads still decode.
struct SpadesTable: Codable, Equatable {
    enum Phase: String, Codable { case bidding, playing, gameOver }

    static let standardTargetScore = 500

    let seed: UInt64
    let targetScore: Int         // the score that wins; it travels with the game, so every device plays to the same one
    var handNumber: Int
    var dealer: Int
    var phase: Phase
    var hands: [[Card]]          // 4 seats, 13 cards at deal, shrinking during play
    var bids: [SpadesBid?]       // 4 seats; nil until that seat bids this hand
    var tricksWon: [Int]         // 4 seats; tricks won so far this hand
    var currentTrick: [Card?]    // 4 seats; nil until that seat plays to the current trick
    var trickLeader: Int         // seat that led the current (or most recently completed) trick
    var spadesBroken: Bool
    var scores: [Int]            // per team (index 0 = seats 0+2, index 1 = seats 1+3)
    var bags: [Int]              // per team, cumulative across hands
    var winningTeam: Int?

    // MARK: - Setup

    static func newGame(seed: UInt64, targetScore: Int = standardTargetScore) -> SpadesTable {
        var table = SpadesTable(
            seed: seed, targetScore: targetScore, handNumber: 0, dealer: 0, phase: .bidding,
            hands: [], bids: Array(repeating: nil, count: 4), tricksWon: Array(repeating: 0, count: 4),
            currentTrick: Array(repeating: nil, count: 4), trickLeader: 1, spadesBroken: false,
            scores: [0, 0], bags: [0, 0], winningTeam: nil)
        table.deal()
        table.trickLeader = (table.dealer + 1) % 4
        return table
    }

    /// A 52-card deck shuffled from `seed` and `hand` with our own Fisher-Yates, so every app version agrees.
    static func shuffledDeck(seed: UInt64, hand: Int) -> [Card] {
        var deck: [Card] = []
        for suit in Suit.allCases {
            for rank in Rank.allCases {
                deck.append(Card(suit: suit, rank: rank))
            }
        }
        var rng = SpadesSplitMix64(state: seed &+ UInt64(hand) &* 0x9E37_79B9_7F4A_7C15)
        for i in stride(from: deck.count - 1, to: 0, by: -1) {
            let j = Int(rng.next() % UInt64(i + 1))
            deck.swapAt(i, j)
        }
        return deck
    }

    /// Deals one card at a time starting left of the dealer, 13 rounds. Resets bidding/play state but not
    /// `trickLeader` (the caller sets that once the dealer for this hand is finalized) or `scores`/`bags`.
    private mutating func deal() {
        var deck = Self.shuffledDeck(seed: seed, hand: handNumber)
        hands = Array(repeating: [], count: 4)
        for _ in 0..<13 {
            for offset in 1...4 {
                hands[(dealer + offset) % 4].append(deck.removeLast())
            }
        }
        bids = Array(repeating: nil, count: 4)
        tricksWon = Array(repeating: 0, count: 4)
        currentTrick = Array(repeating: nil, count: 4)
        spadesBroken = false
        phase = .bidding
    }

    // MARK: - Derived

    func team(ofSeat seat: Int) -> Int { seat % 2 }

    /// Left of the dealer first, dealer last.
    var biddingOrder: [Int] { (0..<4).map { (dealer + 1 + $0) % 4 } }

    /// The seat whose decision the game is waiting on, or nil once the game is over (or, transiently inside
    /// `play`, once the last trick of a hand has been won but scoring hasn't run yet).
    var actor: Int? {
        switch phase {
        case .bidding: return biddingOrder.first { bids[$0] == nil }
        case .playing:
            guard !hands.allSatisfy({ $0.isEmpty }) else { return nil }
            return (0..<4).map { (trickLeader + $0) % 4 }.first { currentTrick[$0] == nil }
        case .gameOver: return nil
        }
    }

    var ledSuit: Suit? { currentTrick[trickLeader]?.suit }

    func legalPlays(forSeat seat: Int) -> [Card] {
        guard hands.indices.contains(seat) else { return [] }
        guard let ledSuit else {
            // Leading: spades are illegal until broken, unless the whole hand is spades.
            if spadesBroken || hands[seat].allSatisfy({ $0.suit == .spades }) { return hands[seat] }
            return hands[seat].filter { $0.suit != .spades }
        }
        let following = hands[seat].filter { $0.suit == ledSuit }
        return following.isEmpty ? hands[seat] : following
    }

    func canBid(_ seat: Int) -> Bool { phase == .bidding && actor == seat }

    /// Ace is high in Spades (unlike `Rank.rawValue`, which treats Ace as low for Cribbage). Never compare
    /// `Rank.rawValue` directly for trick strength.
    private static func spadesStrength(_ rank: Rank) -> Int { rank == .ace ? 14 : rank.rawValue + 1 }

    // MARK: - Decisions

    /// Applies `decision` for `seat`, then resolves everything automatic up to the next decision (or the end of
    /// the game). Returns every step in order. Throws, leaving the table unchanged, if the decision isn't legal.
    mutating func apply(_ decision: SpadesDecision, by seat: Int) throws -> [SpadesStep] {
        var next = self
        var steps: [SpadesStep] = []
        switch decision {
        case .bid(let bid):   try next.bid(bid, by: seat, into: &steps)
        case .play(let card): try next.play(card, by: seat, into: &steps)
        }
        // Who acts next is bookkeeping with no event of its own; fold it into the final snapshot.
        if !steps.isEmpty { steps[steps.count - 1] = SpadesStep(event: steps[steps.count - 1].event, after: next) }
        self = next
        return steps
    }

    /// Re-simulates a turn. Returns nil if any decision is illegal or the result doesn't match `end`
    /// (e.g. the sender ran a different app version) — callers then show `end` without animating.
    static func replay(from start: SpadesTable, decisions: [SpadesDecision], by seat: Int, expecting end: SpadesTable) -> [SpadesStep]? {
        var table = start
        var steps: [SpadesStep] = []
        for decision in decisions {
            guard let more = try? table.apply(decision, by: seat) else { return nil }
            steps.append(contentsOf: more)
        }
        return table == end ? steps : nil
    }

    private mutating func bid(_ bid: SpadesBid, by seat: Int, into steps: inout [SpadesStep]) throws {
        guard phase == .bidding else { throw SpadesRuleError.wrongPhase }
        guard actor == seat else { throw SpadesRuleError.notYourTurn }
        if case .tricks(let n) = bid, !(1...13).contains(n) { throw SpadesRuleError.illegalBid }

        bids[seat] = bid
        emit(.bid(seat: seat, bid: bid), into: &steps)
        guard actor == nil else { return } //someone else still has to bid
        phase = .playing
    }

    private mutating func play(_ card: Card, by seat: Int, into steps: inout [SpadesStep]) throws {
        guard phase == .playing else { throw SpadesRuleError.wrongPhase }
        guard actor == seat else { throw SpadesRuleError.notYourTurn }
        guard let index = hands[seat].firstIndex(of: card), legalPlays(forSeat: seat).contains(card) else {
            throw SpadesRuleError.illegalPlay
        }

        hands[seat].remove(at: index)
        currentTrick[seat] = card
        if card.suit == .spades { spadesBroken = true }
        emit(.played(seat: seat, card: card), into: &steps)
        guard !currentTrick.contains(where: { $0 == nil }) else { return } //trick isn't complete

        let winner = trickWinner()
        tricksWon[winner] += 1
        trickLeader = winner
        emit(.trickWon(seat: winner, cards: currentTrick), into: &steps)
        currentTrick = Array(repeating: nil, count: 4)

        if hands.allSatisfy({ $0.isEmpty }) { scoreHand(into: &steps) } //the next actor is derived from the new trickLeader otherwise
    }

    /// The seat with the highest-strength spade if any spade was played to the trick, otherwise the highest
    /// card of the led suit. Assumes every seat has played (`currentTrick` has no `nil`).
    private func trickWinner() -> Int {
        let cards = currentTrick.map { $0! }
        let aSpadeWasPlayed = cards.contains { $0.suit == .spades }
        let ledSuit = cards[trickLeader].suit
        func strength(_ seat: Int) -> Int {
            let card = cards[seat]
            if aSpadeWasPlayed { return card.suit == .spades ? Self.spadesStrength(card.rank) : -1 }
            return card.suit == ledSuit ? Self.spadesStrength(card.rank) : -1
        }
        return (0..<4).max { strength($0) < strength($1) }!
    }

    /// Called once every hand's 13 tricks are played. Computes both teams' results before mutating
    /// `scores`/`bags` (an ordering discipline, not a correctness requirement — the two teams' state is independent).
    private mutating func scoreHand(into steps: inout [SpadesStep]) {
        struct Computed { let teamBid: Int; let teamTricks: Int; let contractPoints: Int; let newBags: Int; let nilPoints: Int }

        let computed: [Computed] = (0..<2).map { team in
            let partners = (0..<4).filter { self.team(ofSeat: $0) == team }
            let teamBid = partners.reduce(0) { sum, seat in
                if case .tricks(let n) = bids[seat] { return sum + n }
                return sum
            }
            let teamTricks = partners.reduce(0) { $0 + tricksWon[$1] }
            let contractPoints = teamTricks >= teamBid ? 10 * teamBid : -10 * teamBid
            let newBags = teamTricks >= teamBid ? teamTricks - teamBid : 0
            let nilPoints = partners.reduce(0) { sum, seat in
                bids[seat] == .nilBid ? sum + (tricksWon[seat] == 0 ? 100 : -100) : sum
            }
            return Computed(teamBid: teamBid, teamTricks: teamTricks, contractPoints: contractPoints, newBags: newBags, nilPoints: nilPoints)
        }

        var results: [SpadesHandResult] = []
        for team in 0..<2 {
            let c = computed[team]
            bags[team] += c.newBags
            var sandbagPenalty = 0
            if bags[team] >= 10 {
                sandbagPenalty = -100
                bags[team] -= 10
            }
            let result = SpadesHandResult(teamBid: c.teamBid, teamTricks: c.teamTricks, contractPoints: c.contractPoints,
                                          bagPoints: c.newBags, nilPoints: c.nilPoints, sandbagPenalty: sandbagPenalty, bagsAfter: bags[team])
            scores[team] += result.total
            results.append(result)
        }
        emit(.handScored(teamResults: results), into: &steps)

        if scores[0] >= targetScore || scores[1] >= targetScore {
            winningTeam = scores[0] == scores[1] ? nil : (scores[0] > scores[1] ? 0 : 1)
            if let winningTeam {
                phase = .gameOver
                emit(.gameWon(team: winningTeam), into: &steps)
                return
            }
        }

        dealer = (dealer + 1) % 4
        handNumber += 1
        deal()
        trickLeader = (dealer + 1) % 4
        emit(.newDeal(dealer: dealer), into: &steps)
    }

    private func emit(_ event: SpadesEvent, into steps: inout [SpadesStep]) {
        steps.append(SpadesStep(event: event, after: self))
    }
}

/// Small, fast, well-mixed PRNG (Steele, Lea & Flood). Its output is fixed by the algorithm, unlike the stdlib's
/// generators. Distinctly named because `CribbageEngine.swift` already declares an internal `SplitMix64` in
/// this module, and Swift's top-level redeclaration check isn't relaxed by `private`/`fileprivate` access.
private struct SpadesSplitMix64: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
