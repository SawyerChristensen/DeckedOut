//
//  CribbageEngine.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/11/26.
//

import Foundation

/// A choice a player makes. Everything else in cribbage — the cut, go, the show, the next deal — is automatic.
enum CribbageDecision: Codable, Equatable {
    case discard([Card]) // to the crib: 2 cards with 2 players, 1 card with 3 or 4
    case play(Card)      // onto the running count during the play
}

enum CribbageRuleError: Error, Equatable {
    case wrongPhase, notYourTurn, illegalDiscard, illegalPlay
}

/// One visible thing that happened, in order. Points are already applied in the step's `after` table.
enum CribbageEvent: Equatable {
    case discarded(seat: Int, cards: [Card])
    case starterCut(Card)
    case heels(dealer: Int)                                               // the starter is a Jack: dealer's team pegs 2
    case played(seat: Int, card: Card, count: Int, score: CribbageScore)  // count is AFTER the card; score may be .zero
    case go(seat: Int)                                                    // this seat can't play on the current count
    case goPoint(seat: Int, isLastCard: Bool)                             // 1 point for the last card of a count (or of the whole play)
    case countReset                                                       // the count goes back to 0
    case showHand(seat: Int, cards: [Card], score: CribbageScore)
    case showCrib(dealer: Int, cards: [Card], score: CribbageScore)
    case newDeal(dealer: Int)                                             // `after` holds the freshly dealt hands
    case gameWon(team: Int)
}

struct CribbageStep: Equatable {
    let event: CribbageEvent
    let after: CribbageTable
}

/// The whole game as plain data: seat-indexed, deterministic, and free of UI.
///
/// Every shuffle comes from `seed` and the hand number, so any device can re-simulate a turn from the
/// table it started on plus the decisions that were made. Seats run clockwise; 4 players play as two
/// partnerships sitting opposite each other (seats 0+2 vs 1+3). Scores are kept per team.
///
/// Any field added to this type later must be Optional so older payloads still decode.
struct CribbageTable: Codable, Equatable {
    enum Phase: String, Codable { case discarding, pegging, gameOver }

    static let winningScore = 121

    let playerCount: Int        // 2, 3 or 4
    let seed: UInt64
    var handNumber: Int         // 0-based; hand h is dealt from shuffledDeck(seed:hand:)
    var dealer: Int
    var phase: Phase
    var hands: [[Card]]         // cards each seat still holds (6/5 before discarding, 4 after, shrinking during the play)
    var keptHands: [[Card]]     // the 4 cards each seat kept for the show; [] until that seat discards
    var crib: [Card]            // a 3-player hand starts the crib with one card from the deck
    var cutCard: Card           // the top of the stock, turned up as the starter once every discard is in
    var starter: Card?
    var count: Int              // running count of the current sequence
    var countCards: [Card]      // cards since the count last reset, in play order
    var playedCards: [[Card]]   // per seat, every card played this hand, in order
    var nextToPlay: Int?        // seat to play during .pegging; always a seat with a legal card
    var lastPlayer: Int?        // seat that laid the most recent card this hand
    var saidGo: [Bool]          // per seat, reset with the count; only stops repeated "go" announcements
    var scores: [Int]           // per team: the front peg
    var previousScores: [Int]   // per team: the back peg
    var winningTeam: Int?

    // MARK: - Setup

    /// Deals the first hand. The first dealer is picked so the first player to act is always the last seat
    /// (the invite's receiver in 1v1, the last joiner in a group chat) — see `discardOrder`.
    static func newGame(playerCount: Int, seed: UInt64) -> CribbageTable {
        precondition((2...4).contains(playerCount), "Cribbage supports 2 to 4 players")
        let teams = playerCount == 4 ? 2 : playerCount
        var table = CribbageTable(
            playerCount: playerCount,
            seed: seed,
            handNumber: 0,
            dealer: (2 * playerCount - 3) % playerCount,
            phase: .discarding,
            hands: [], keptHands: [], crib: [],
            cutCard: Card(suit: .spades, rank: .ace), starter: nil,
            count: 0, countCards: [], playedCards: [],
            nextToPlay: nil, lastPlayer: nil, saidGo: [],
            scores: Array(repeating: 0, count: teams),
            previousScores: Array(repeating: 0, count: teams),
            winningTeam: nil)
        table.deal()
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
        var rng = SplitMix64(state: seed &+ UInt64(hand) &* 0x9E37_79B9_7F4A_7C15)
        for i in stride(from: deck.count - 1, to: 0, by: -1) {
            let j = Int(rng.next() % UInt64(i + 1))
            deck.swapAt(i, j)
        }
        return deck
    }

    private mutating func deal() {
        var deck = Self.shuffledDeck(seed: seed, hand: handNumber)
        hands = Array(repeating: [], count: playerCount)
        for _ in 0..<handSize { //one card at a time, starting left of the dealer
            for offset in 1...playerCount {
                hands[(dealer + offset) % playerCount].append(deck.removeLast())
            }
        }
        crib = playerCount == 3 ? [deck.removeLast()] : []
        cutCard = deck.removeLast()
        keptHands = Array(repeating: [], count: playerCount)
        playedCards = Array(repeating: [], count: playerCount)
        saidGo = Array(repeating: false, count: playerCount)
        starter = nil
        count = 0
        countCards = []
        nextToPlay = nil
        lastPlayer = nil
        phase = .discarding
    }

    // MARK: - Derived

    var teamCount: Int { playerCount == 4 ? 2 : playerCount }
    func team(ofSeat seat: Int) -> Int { playerCount == 4 ? seat % 2 : seat }
    var handSize: Int { playerCount == 2 ? 6 : 5 }
    var cardsToDiscard: Int { playerCount == 2 ? 2 : 1 }

    /// The pone (left of the dealer) discards last, so the cut and the opening lead happen in that same turn.
    var discardOrder: [Int] { (0..<playerCount).map { (dealer + 2 + $0) % playerCount } }

    /// The seat whose decision the game is waiting on, or nil once the game is over.
    var actor: Int? {
        switch phase {
        case .discarding: return discardOrder.first { keptHands[$0].isEmpty }
        case .pegging:    return nextToPlay
        case .gameOver:   return nil
        }
    }

    func legalPlays(forSeat seat: Int) -> [Card] {
        guard phase == .pegging, hands.indices.contains(seat) else { return [] }
        return hands[seat].filter { count + CribbageScorer.countingValue($0) <= 31 }
    }

    func canPlay(_ seat: Int) -> Bool { !legalPlays(forSeat: seat).isEmpty }

    /// The undealt stock (excluding the starter once it's turned), in canonical order.
    var deck: [Card] {
        var used = Set<Int>()
        for card in hands.joined() { used.insert(card.id) }
        for card in playedCards.joined() { used.insert(card.id) }
        for card in crib { used.insert(card.id) }
        if let starter { used.insert(starter.id) }
        return Suit.allCases.flatMap { suit in Rank.allCases.map { Card(suit: suit, rank: $0) } }
            .filter { !used.contains($0.id) }
    }

    // MARK: - Decisions

    /// Applies `decision` for `seat`, then resolves everything automatic up to the next decision (or the end of
    /// the game). Returns every step in order. Throws, leaving the table unchanged, if the decision isn't legal.
    mutating func apply(_ decision: CribbageDecision, by seat: Int) throws -> [CribbageStep] {
        var next = self
        var steps: [CribbageStep] = []
        switch decision {
        case .discard(let cards): try next.discard(cards, by: seat, into: &steps)
        case .play(let card):     try next.play(card, by: seat, into: &steps)
        }
        // Who plays next is bookkeeping with no event of its own; fold it into the final snapshot.
        if !steps.isEmpty { steps[steps.count - 1] = CribbageStep(event: steps[steps.count - 1].event, after: next) }
        self = next
        return steps
    }

    /// Re-simulates a turn. Returns nil if any decision is illegal or the result doesn't match `end`
    /// (e.g. the sender ran a different app version) — callers then show `end` without animating.
    static func replay(from start: CribbageTable, decisions: [CribbageDecision], by seat: Int, expecting end: CribbageTable) -> [CribbageStep]? {
        var table = start
        var steps: [CribbageStep] = []
        for decision in decisions {
            guard let more = try? table.apply(decision, by: seat) else { return nil }
            steps.append(contentsOf: more)
        }
        return table == end ? steps : nil
    }

    private mutating func discard(_ cards: [Card], by seat: Int, into steps: inout [CribbageStep]) throws {
        guard phase == .discarding else { throw CribbageRuleError.wrongPhase }
        guard actor == seat else { throw CribbageRuleError.notYourTurn }
        guard cards.count == cardsToDiscard,
              Set(cards.map(\.id)).count == cards.count,
              cards.allSatisfy({ hands[seat].contains($0) }) else { throw CribbageRuleError.illegalDiscard }

        hands[seat].removeAll { cards.contains($0) }
        crib.append(contentsOf: cards)
        keptHands[seat] = hands[seat]
        emit(.discarded(seat: seat, cards: cards), into: &steps)
        guard actor == nil else { return } //someone else still has to discard

        starter = cutCard
        phase = .pegging
        nextToPlay = (dealer + 1) % playerCount //every hand holds 4 cards, so the pone can always lead
        emit(.starterCut(cutCard), into: &steps)
        if cutCard.rank == .jack {
            let won = addPoints(2, toSeat: dealer)
            emit(.heels(dealer: dealer), into: &steps)
            if won { emit(.gameWon(team: team(ofSeat: dealer)), into: &steps) }
        }
    }

    private mutating func play(_ card: Card, by seat: Int, into steps: inout [CribbageStep]) throws {
        guard phase == .pegging else { throw CribbageRuleError.wrongPhase }
        guard nextToPlay == seat else { throw CribbageRuleError.notYourTurn }
        guard let index = hands[seat].firstIndex(of: card),
              count + CribbageScorer.countingValue(card) <= 31 else { throw CribbageRuleError.illegalPlay }

        hands[seat].remove(at: index)
        countCards.append(card)
        playedCards[seat].append(card)
        count += CribbageScorer.countingValue(card)
        lastPlayer = seat
        nextToPlay = nil

        let score = CribbageScorer.scorePlay(sequence: countCards)
        let won = addPoints(score.total, toSeat: seat)
        emit(.played(seat: seat, card: card, count: count, score: score), into: &steps)
        if won { emit(.gameWon(team: team(ofSeat: seat)), into: &steps); return }

        if count == 31 { resetCount(into: &steps) }
        advance(into: &steps)
    }

    /// Finds who plays next, awarding go and last-card points along the way, and runs the show once every card is out.
    private mutating func advance(into steps: inout [CribbageStep]) {
        guard let last = lastPlayer else { return }
        let n = playerCount

        if hands.allSatisfy({ $0.isEmpty }) {
            if count > 0 { //the final count stopped short of 31
                let won = addPoints(1, toSeat: last)
                emit(.goPoint(seat: last, isLastCard: true), into: &steps)
                if won { emit(.gameWon(team: team(ofSeat: last)), into: &steps); return }
                resetCount(into: &steps)
            }
            runShow(into: &steps)
            return
        }

        if count > 0 {
            for offset in 1...n {
                let seat = (last + offset) % n
                if canPlay(seat) { nextToPlay = seat; return }
                if seat != last && !hands[seat].isEmpty && !saidGo[seat] {
                    saidGo[seat] = true
                    emit(.go(seat: seat), into: &steps)
                }
            }
            //nobody, including the last player, can play on this count
            let won = addPoints(1, toSeat: last)
            emit(.goPoint(seat: last, isLastCard: false), into: &steps)
            if won { emit(.gameWon(team: team(ofSeat: last)), into: &steps); return }
            resetCount(into: &steps)
        }

        //a new count: led by the first seat left of the last player that still holds cards
        for offset in 1...n {
            let seat = (last + offset) % n
            if !hands[seat].isEmpty { nextToPlay = seat; return }
        }
    }

    private mutating func resetCount(into steps: inout [CribbageStep]) {
        count = 0
        countCards = []
        saidGo = Array(repeating: false, count: playerCount)
        emit(.countReset, into: &steps)
    }

    /// Hands are counted from the left of the dealer round to the dealer, then the crib. The game stops at the first 121.
    private mutating func runShow(into steps: inout [CribbageStep]) {
        guard let starter else { return }
        for offset in 1...playerCount {
            let seat = (dealer + offset) % playerCount
            let score = CribbageScorer.scoreHand(keptHands[seat], starter: starter)
            let won = addPoints(score.total, toSeat: seat)
            emit(.showHand(seat: seat, cards: keptHands[seat], score: score), into: &steps)
            if won { emit(.gameWon(team: team(ofSeat: seat)), into: &steps); return }
        }
        let cribScore = CribbageScorer.scoreHand(crib, starter: starter, isCrib: true)
        let won = addPoints(cribScore.total, toSeat: dealer)
        emit(.showCrib(dealer: dealer, cards: crib, score: cribScore), into: &steps)
        if won { emit(.gameWon(team: team(ofSeat: dealer)), into: &steps); return }

        dealer = (dealer + 1) % playerCount
        handNumber += 1
        deal()
        emit(.newDeal(dealer: dealer), into: &steps)
    }

    /// Pegs points for a seat's team. Returns true if that ends the game.
    private mutating func addPoints(_ points: Int, toSeat seat: Int) -> Bool {
        guard points > 0 else { return false }
        let team = team(ofSeat: seat)
        previousScores[team] = scores[team]
        scores[team] = min(scores[team] + points, Self.winningScore)
        guard scores[team] >= Self.winningScore else { return false }
        winningTeam = team
        phase = .gameOver
        nextToPlay = nil
        return true
    }

    private func emit(_ event: CribbageEvent, into steps: inout [CribbageStep]) {
        steps.append(CribbageStep(event: event, after: self))
    }
}

/// Small, fast, well-mixed PRNG (Steele, Lea & Flood). Its output is fixed by the algorithm, unlike the stdlib's generators.
struct SplitMix64: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
