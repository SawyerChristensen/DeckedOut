//
//  HeartsEngine.swift
//  DeckedOut
//

import Foundation

/// A choice a player makes. Everything else in Hearts — the exchange, trick resolution, hand scoring, the next deal — is automatic.
enum HeartsDecision: Codable, Equatable {
    case pass([Card])   // exactly 3 distinct cards from that seat's hand
    case play(Card)
}

enum HeartsRuleError: Error, Equatable {
    case wrongPhase, notYourTurn, illegalPass, illegalPlay
}

/// Raw value == `handNumber % 4`.
enum HeartsPassDirection: Int, Codable { case left, right, across, hold }

/// Why a card can't be played right now, for the hint a refused tap gets.
enum HeartsPlayRefusal: Equatable {
    case mustLeadTwoOfClubs       // the hand opens with the 2♣
    case mustFollow(Suit)         // a card of the led suit is in hand
    case heartsNotBroken          // no leading a heart before one has been played
    case noPointsOnFirstTrick     // void on the first trick, with a card that isn't a heart or the Q♠ in hand
}

/// One visible thing that happened, in order. Points are already applied in the step's `after` table.
enum HeartsEvent: Equatable {
    case passed(seat: Int)                                  // the seat locked in its pass (cards hidden until the exchange)
    case exchanged(received: [[Card]])                      // index = seat: the 3 cards each seat now holds from its neighbor
    case played(seat: Int, card: Card)
    case trickWon(seat: Int, cards: [Card?], points: Int)   // 4 cards in seat order (index = seat); points = value of this trick
    case handScored(result: HeartsHandResult)
    case newDeal(dealer: Int)
    case gameWon(seat: Int)
}

struct HeartsHandResult: Equatable, Codable {
    let points: [Int]        // per seat, hand points captured before the moon adjustment (sum is always 26)
    let moonShooter: Int?    // seat that took all 26, else nil
    let scoreDelta: [Int]    // per seat, what was actually added to the running score (moon applied)
    let totalsAfter: [Int]   // per seat, running score after this hand
    let isTieBreak: Bool     // the target was reached but the lowest score is shared, so another hand is dealt
}

struct HeartsStep: Equatable {
    let event: HeartsEvent
    let after: HeartsTable
}

/// The whole game as plain data: seat-indexed, deterministic, and free of UI.
///
/// Every shuffle comes from `seed` and the hand number, so any device can re-simulate a turn from the
/// table it started on plus the decisions that were made. Exactly 4 seats, everyone for themselves.
///
/// Any field added to this type later must be Optional so older payloads still decode.
struct HeartsTable: Codable, Equatable {
    enum Phase: String, Codable { case passing, playing, gameOver }

    static let standardTargetScore = 100

    let seed: UInt64
    let targetScore: Int          // the game ends after a hand that leaves any seat at or above this; fixed when the game is made
    var handNumber: Int
    var dealer: Int
    var phase: Phase
    var hands: [[Card]]           // 4 seats, 13 cards at deal, shrinking during play
    var passes: [[Card]?]         // 4 seats; nil until that seat passes this hand (only meaningful while passing)
    var receivedCards: [[Card]]   // 4 seats; the 3 cards a seat got in this hand's exchange ([] before it / on hold hands)
    var currentTrick: [Card?]     // 4 seats; nil until that seat plays to the current trick
    var trickLeader: Int          // seat that led the current (or most recently completed) trick
    var trickNumber: Int          // 0...12, index of the current/next trick
    var heartsBroken: Bool
    var handPoints: [Int]         // 4 seats; points captured so far this hand
    var scores: [Int]             // 4 seats; running totals across hands
    var winningSeat: Int?

    // MARK: - Setup

    static func newGame(seed: UInt64, targetScore: Int = standardTargetScore) -> HeartsTable {
        var table = HeartsTable(
            seed: seed, targetScore: targetScore, handNumber: 0, dealer: 0, phase: .passing,
            hands: [], passes: Array(repeating: nil, count: 4), receivedCards: Array(repeating: [], count: 4),
            currentTrick: Array(repeating: nil, count: 4), trickLeader: 1, trickNumber: 0, heartsBroken: false,
            handPoints: Array(repeating: 0, count: 4), scores: Array(repeating: 0, count: 4), winningSeat: nil)
        table.deal()
        return table
    }

    /// A 52-card deck shuffled from `seed` and `hand` with our own Fisher-Yates, so every app version agrees.
    /// Each hand's generator starts from a mix of the seed and the hand number. (Offsetting the seed by the hand
    /// number times the generator's own increment would give every hand the previous hand's stream, one draw later.)
    static func shuffledDeck(seed: UInt64, hand: Int) -> [Card] {
        var deck: [Card] = []
        for suit in Suit.allCases {
            for rank in Rank.allCases {
                deck.append(Card(suit: suit, rank: rank))
            }
        }
        var mixer = HeartsSplitMix64(state: seed ^ (UInt64(truncatingIfNeeded: hand) &* 0xD6E8_FEB8_6659_FD93))
        var rng = HeartsSplitMix64(state: mixer.next())
        for i in stride(from: deck.count - 1, to: 0, by: -1) {
            let j = Int(rng.next() % UInt64(i + 1))
            deck.swapAt(i, j)
        }
        return deck
    }

    /// Deals one card at a time starting left of the dealer, 13 rounds. Resets pass/play state but not `scores`.
    /// A hold hand goes straight to play with the 2♣ holder leading; otherwise `trickLeader` is set by the exchange.
    private mutating func deal() {
        var deck = Self.shuffledDeck(seed: seed, hand: handNumber)
        hands = Array(repeating: [], count: 4)
        for _ in 0..<13 {
            for offset in 1...4 {
                hands[(dealer + offset) % 4].append(deck.removeLast())
            }
        }
        passes = Array(repeating: nil, count: 4)
        receivedCards = Array(repeating: [], count: 4)
        currentTrick = Array(repeating: nil, count: 4)
        trickNumber = 0
        heartsBroken = false
        handPoints = Array(repeating: 0, count: 4)
        if passDirection == .hold {
            phase = .playing
            trickLeader = twoOfClubsHolder
        } else {
            phase = .passing
            trickLeader = (dealer + 1) % 4
        }
    }

    // MARK: - Derived

    var passDirection: HeartsPassDirection { HeartsPassDirection(rawValue: ((handNumber % 4) + 4) % 4) ?? .hold }

    /// Left of the dealer first, dealer last. Like `passDirection` it is read before a payload has been checked,
    /// so it holds for any dealer a message could carry.
    var passOrder: [Int] {
        let dealerSeat = ((dealer % 4) + 4) % 4
        return (0..<4).map { (dealerSeat + 1 + $0) % 4 }
    }

    func passTarget(fromSeat seat: Int) -> Int? {
        switch passDirection {
        case .left:   return (seat + 1) % 4
        case .right:  return (seat + 3) % 4
        case .across: return (seat + 2) % 4
        case .hold:   return nil
        }
    }

    private static let twoOfClubs = Card(suit: .clubs, rank: .two)

    private var twoOfClubsHolder: Int { hands.firstIndex { $0.contains(Self.twoOfClubs) } ?? 0 }

    /// The seat whose decision the game is waiting on, or nil once the game is over (or, transiently inside
    /// `play`, once the last trick of a hand has been won but scoring hasn't run yet).
    var actor: Int? {
        switch phase {
        case .passing: return passOrder.first { passes[$0] == nil }
        case .playing:
            guard !hands.allSatisfy({ $0.isEmpty }) else { return nil }
            return (0..<4).map { (trickLeader + $0) % 4 }.first { currentTrick[$0] == nil }
        case .gameOver: return nil
        }
    }

    var ledSuit: Suit? { currentTrick[trickLeader]?.suit }

    var isFirstTrick: Bool { trickNumber == 0 }

    static func pointValue(of card: Card) -> Int {
        if card.suit == .hearts { return 1 }
        return card == Card(suit: .spades, rank: .queen) ? 13 : 0
    }

    func legalPlays(forSeat seat: Int) -> [Card] {
        guard hands.indices.contains(seat) else { return [] }
        let hand = hands[seat]
        guard let ledSuit else {
            if isFirstTrick { return hand.contains(Self.twoOfClubs) ? [Self.twoOfClubs] : [] }
            // Leading: hearts are illegal until broken, unless the whole hand is hearts.
            if heartsBroken || hand.allSatisfy({ $0.suit == .hearts }) { return hand }
            return hand.filter { $0.suit != .hearts }
        }
        let following = hand.filter { $0.suit == ledSuit }
        guard following.isEmpty else { return following }
        guard isFirstTrick else { return hand }
        // First trick, void in the led suit: no point cards unless the hand is nothing else.
        let safe = hand.filter { Self.pointValue(of: $0) == 0 }
        return safe.isEmpty ? hand : safe
    }

    /// Why `card` isn't among `legalPlays(forSeat:)`; nil if it is, or if it isn't that seat's to play at all.
    func refusal(of card: Card, forSeat seat: Int) -> HeartsPlayRefusal? {
        guard phase == .playing, actor == seat, hands[seat].contains(card), !legalPlays(forSeat: seat).contains(card) else { return nil }
        guard let ledSuit else { return isFirstTrick ? .mustLeadTwoOfClubs : .heartsNotBroken }
        return hands[seat].contains { $0.suit == ledSuit } ? .mustFollow(ledSuit) : .noPointsOnFirstTrick
    }

    func canPass(_ seat: Int) -> Bool { phase == .passing && actor == seat }

    /// Ace is high in Hearts (unlike `Rank.rawValue`, which treats Ace as low for Cribbage). Never compare
    /// `Rank.rawValue` directly for trick strength.
    private static func heartsStrength(_ rank: Rank) -> Int { rank == .ace ? 14 : rank.rawValue + 1 }

    // MARK: - Decisions

    /// Applies `decision` for `seat`, then resolves everything automatic up to the next decision (or the end of
    /// the game). Returns every step in order. Throws, leaving the table unchanged, if the decision isn't legal.
    mutating func apply(_ decision: HeartsDecision, by seat: Int) throws -> [HeartsStep] {
        var next = self
        var steps: [HeartsStep] = []
        switch decision {
        case .pass(let cards): try next.pass(cards, by: seat, into: &steps)
        case .play(let card):  try next.play(card, by: seat, into: &steps)
        }
        // Who acts next is bookkeeping with no event of its own; fold it into the final snapshot.
        if !steps.isEmpty { steps[steps.count - 1] = HeartsStep(event: steps[steps.count - 1].event, after: next) }
        self = next
        return steps
    }

    /// Re-simulates a turn. Returns nil if any decision is illegal or the result doesn't match `end`
    /// (e.g. the sender ran a different app version) — callers then show `end` without animating.
    static func replay(from start: HeartsTable, decisions: [HeartsDecision], by seat: Int, expecting end: HeartsTable) -> [HeartsStep]? {
        var table = start
        var steps: [HeartsStep] = []
        for decision in decisions {
            guard let more = try? table.apply(decision, by: seat) else { return nil }
            steps.append(contentsOf: more)
        }
        return table == end ? steps : nil
    }

    private mutating func pass(_ cards: [Card], by seat: Int, into steps: inout [HeartsStep]) throws {
        guard phase == .passing else { throw HeartsRuleError.wrongPhase }
        guard actor == seat else { throw HeartsRuleError.notYourTurn }
        guard cards.count == 3, Set(cards.map(\.id)).count == 3, cards.allSatisfy({ hands[seat].contains($0) }) else {
            throw HeartsRuleError.illegalPass
        }

        passes[seat] = cards
        emit(.passed(seat: seat), into: &steps)
        guard actor == nil else { return } //someone else still has to pass

        // Every removal happens before any addition, so a seat never receives before it has given.
        let outgoing = passes.map { $0! }
        for s in 0..<4 { hands[s].removeAll { outgoing[s].contains($0) } }
        for s in 0..<4 {
            let target = passTarget(fromSeat: s)!
            hands[target].append(contentsOf: outgoing[s])
            receivedCards[target] = outgoing[s]
        }
        passes = Array(repeating: nil, count: 4)
        phase = .playing
        trickLeader = twoOfClubsHolder
        emit(.exchanged(received: receivedCards), into: &steps)
    }

    private mutating func play(_ card: Card, by seat: Int, into steps: inout [HeartsStep]) throws {
        guard phase == .playing else { throw HeartsRuleError.wrongPhase }
        guard actor == seat else { throw HeartsRuleError.notYourTurn }
        guard let index = hands[seat].firstIndex(of: card), legalPlays(forSeat: seat).contains(card) else {
            throw HeartsRuleError.illegalPlay
        }

        hands[seat].remove(at: index)
        currentTrick[seat] = card
        if card.suit == .hearts { heartsBroken = true }
        emit(.played(seat: seat, card: card), into: &steps)
        guard !currentTrick.contains(where: { $0 == nil }) else { return } //trick isn't complete

        let cards = currentTrick.map { $0! }
        let winner = trickWinner()
        let points = cards.reduce(0) { $0 + Self.pointValue(of: $1) }
        handPoints[winner] += points
        trickLeader = winner
        trickNumber += 1
        // The trick is off the table in this step's own snapshot (the event carries its cards), the hand's last
        // trick included: nothing may show it again after it has been swept.
        let swept = currentTrick
        currentTrick = Array(repeating: nil, count: 4)
        emit(.trickWon(seat: winner, cards: swept, points: points), into: &steps)

        if trickNumber == 13 { scoreHand(into: &steps) } //the next actor is derived from the new trickLeader otherwise
    }

    /// The seat with the highest card of the led suit. There is no trump. Assumes every seat has played.
    private func trickWinner() -> Int {
        let cards = currentTrick.map { $0! }
        let ledSuit = cards[trickLeader].suit
        func strength(_ seat: Int) -> Int { cards[seat].suit == ledSuit ? Self.heartsStrength(cards[seat].rank) : -1 }
        return (0..<4).max { strength($0) < strength($1) }!
    }

    /// Called once all 13 tricks are played. A seat that took all 26 points scores 0 and everyone else +26.
    private mutating func scoreHand(into steps: inout [HeartsStep]) {
        let moon = handPoints.firstIndex(of: 26)
        let delta = (0..<4).map { seat in moon == nil ? handPoints[seat] : (seat == moon ? 0 : 26) }
        for seat in 0..<4 { scores[seat] += delta[seat] }
        let lowest = scores.min() ?? 0
        let lowSeats = (0..<4).filter { scores[$0] == lowest }
        let targetReached = (scores.max() ?? 0) >= targetScore
        let isTieBreak = targetReached && lowSeats.count > 1 //a tie for the lowest keeps dealing
        emit(.handScored(result: HeartsHandResult(points: handPoints, moonShooter: moon, scoreDelta: delta, totalsAfter: scores, isTieBreak: isTieBreak)), into: &steps)

        if targetReached, !isTieBreak {
            winningSeat = lowSeats[0]
            phase = .gameOver
            emit(.gameWon(seat: lowSeats[0]), into: &steps)
            return
        }

        dealer = (dealer + 1) % 4
        handNumber += 1
        deal()
        emit(.newDeal(dealer: dealer), into: &steps)
    }

    private func emit(_ event: HeartsEvent, into steps: inout [HeartsStep]) {
        steps.append(HeartsStep(event: event, after: self))
    }
}

/// Small, fast, well-mixed PRNG (Steele, Lea & Flood). Its output is fixed by the algorithm, unlike the stdlib's
/// generators. Distinctly named because other engines in this module declare their own copies, and Swift's
/// top-level redeclaration check isn't relaxed by `private`/`fileprivate` access.
private struct HeartsSplitMix64: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
