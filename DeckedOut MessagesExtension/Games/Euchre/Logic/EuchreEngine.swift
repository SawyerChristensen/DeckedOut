//
//  EuchreEngine.swift
//  DeckedOut
//

import Foundation

/// A choice a player makes. Everything else in Euchre — the dealer's pickup, trick resolution, hand scoring,
/// the next deal, a thrown-in hand — is automatic.
enum EuchreDecision: Codable, Equatable {
    case pass
    case call(suit: Suit, alone: Bool)   // round 1: must be the up-card's suit; round 2: must be a different suit
    case discard(Card)                   // the dealer's discard after picking up the up-card
    case play(Card)
}

enum EuchreRuleError: Error, Equatable {
    case wrongPhase, notYourTurn, illegalCall, illegalDiscard, illegalPlay
}

/// One visible thing that happened, in order. Points are already applied in the step's `after` table.
enum EuchreEvent: Equatable {
    case passed(seat: Int)
    case called(seat: Int, suit: Suit, alone: Bool, round: Int)   // round 1 or 2
    case upCardTurnedDown                                          // the 4th pass of round 1
    case pickedUp(seat: Int, card: Card)                           // the dealer takes the up-card (public)
    case discarded(seat: Int)                                      // the card stays hidden
    case thrownIn                                                  // the 4th pass of round 2
    case played(seat: Int, card: Card)
    case trickWon(seat: Int, cards: [Card?])                       // 4 slots in seat order (the sitting-out seat's is nil)
    case handScored(result: EuchreHandResult)
    case newDeal(dealer: Int)
    case gameWon(team: Int)
}

struct EuchreHandResult: Codable, Equatable {
    let maker: Int
    let alone: Bool
    let trump: Suit
    let makerTricks: Int        // tricks won by the maker's team
    let defenderTricks: Int
    let scoringTeam: Int        // the one team that got points
    let points: Int             // 1, 2 or 4
    let euchred: Bool           // makerTricks < 3
    let scoresAfter: [Int]      // per team
}

struct EuchreStep: Equatable {
    let event: EuchreEvent
    let after: EuchreTable
}

/// The whole game as plain data: seat-indexed, deterministic, and free of UI.
///
/// Every shuffle comes from `seed` and the hand number, so any device can re-simulate a turn from the
/// table it started on plus the decisions that were made. Exactly 4 seats in 2 partnerships (seat % 2).
///
/// Any field added to this type later must be Optional so older payloads still decode.
struct EuchreTable: Codable, Equatable {
    enum Phase: String, Codable { case biddingRound1, biddingRound2, dealerDiscard, playing, gameOver }

    /// The standard game: first team to 10.
    static let winningScore = 10
    /// Hands are numbered for the shuffle alone, and the count starts over here: far past any game people play, and
    /// well inside what the arithmetic holds. A payload's hand number is refused from here up (`isWellFormed`), so
    /// every table the engine deals is one a message may carry.
    static let handLimit = 100_000

    let seed: UInt64
    let targetScore: Int          // the score that wins this game; travels with the table, so a shorter game is only a different number here
    var handNumber: Int
    var dealer: Int
    var phase: Phase
    var hands: [[Card]]           // 4 seats, 5 at deal (the dealer has 6 in .dealerDiscard; a sitting-out seat keeps its 5)
    var upCard: Card?             // public; nil once the dealer has picked it up, stays set while turned down
    var pickedUp: Card?           // the up-card the dealer took this hand: public for the rest of the hand, whether or not it was the discard
    var kitty: [Card]             // 3 dead cards at deal; the dealer's discard is appended
    var passesThisRound: Int      // 0...3 within the current bidding round
    var trump: Suit?
    var maker: Int?
    var alone: Bool
    var currentTrick: [Card?]     // 4 seats; nil until that seat plays to the current trick
    var trickLeader: Int          // seat that led the current (or most recently completed) trick
    var tricksWon: [Int]          // per seat, this hand
    var scores: [Int]             // per team (index = seat % 2)
    var winningTeam: Int?

    // MARK: - Setup

    static func newGame(seed: UInt64, targetScore: Int = winningScore) -> EuchreTable {
        var table = EuchreTable(
            seed: seed, targetScore: targetScore, handNumber: 0, dealer: 0, phase: .biddingRound1,
            hands: [], upCard: nil, pickedUp: nil, kitty: [], passesThisRound: 0, trump: nil, maker: nil, alone: false,
            currentTrick: Array(repeating: nil, count: 4), trickLeader: 1, tricksWon: Array(repeating: 0, count: 4),
            scores: [0, 0], winningTeam: nil)
        table.deal()
        return table
    }

    /// The 24 cards 9 through ace, shuffled from `seed` and `hand` with our own Fisher-Yates, so every app version agrees.
    static func shuffledDeck(seed: UInt64, hand: Int) -> [Card] {
        var deck: [Card] = []
        for suit in Suit.allCases {
            for rank in Rank.allCases where euchreStrength(rank) >= 9 {
                deck.append(Card(suit: suit, rank: rank))
            }
        }
        // Each hand's generator starts from a hash of the seed and the hand number. Starting it at seed + hand * the
        // generator's own increment would hand each deal the previous deal's stream moved along by one value.
        var mix = EuchreSplitMix64(state: seed ^ (UInt64(hand) &* 0xD1B5_4A32_D192_ED03))
        var rng = EuchreSplitMix64(state: mix.next())
        for i in stride(from: deck.count - 1, to: 0, by: -1) {
            let j = Int(rng.next() % UInt64(i + 1))
            deck.swapAt(i, j)
        }
        return deck
    }

    /// Deals 5 cards each one at a time starting left of the dealer, then the up-card and 3 kitty cards.
    /// Resets bidding and play state but not `scores`.
    private mutating func deal() {
        var deck = Self.shuffledDeck(seed: seed, hand: handNumber)
        hands = Array(repeating: [], count: 4)
        for _ in 0..<5 {
            for offset in 1...4 {
                hands[(dealer + offset) % 4].append(deck.removeLast())
            }
        }
        upCard = deck.removeLast()
        pickedUp = nil
        kitty = [deck.removeLast(), deck.removeLast(), deck.removeLast()]
        passesThisRound = 0
        trump = nil
        maker = nil
        alone = false
        currentTrick = Array(repeating: nil, count: 4)
        trickLeader = (dealer + 1) % 4
        tricksWon = Array(repeating: 0, count: 4)
        phase = .biddingRound1
    }

    /// The deal passes to the left for the next hand.
    private mutating func dealNextHand() {
        dealer = (dealer + 1) % 4
        handNumber = (handNumber + 1) % Self.handLimit
        deal()
    }

    // MARK: - Derived

    func team(of seat: Int) -> Int { seat % 2 }
    func partner(of seat: Int) -> Int { (seat + 2) % 4 }

    /// The maker's partner when the maker went alone; that seat neither acts nor plays a card this hand.
    var sitOut: Int? {
        guard alone, let maker else { return nil }
        return partner(of: maker)
    }

    var trickSize: Int { alone ? 3 : 4 }

    /// Tricks completed this hand.
    var trickNumber: Int { tricksWon.reduce(0, +) }

    /// The seat whose decision the game is waiting on, or nil once the game is over (or, in a snapshot taken
    /// inside `apply` right after a trick completes or the hand's last trick is won, when nobody has to act).
    var actor: Int? {
        switch phase {
        case .biddingRound1, .biddingRound2: return (dealer + 1 + passesThisRound) % 4
        case .dealerDiscard: return dealer
        case .playing:
            guard trickNumber < 5 else { return nil }
            return (0..<4).map { (trickLeader + $0) % 4 }.first { $0 != sitOut && currentTrick[$0] == nil }
        case .gameOver: return nil
        }
    }

    /// The suit a card follows: trump for the left bower, its printed suit otherwise. Needs `trump`; before
    /// trump is named there are no bowers.
    func effectiveSuit(of card: Card) -> Suit {
        if let trump, Self.isLeftBower(card, trump: trump) { return trump }
        return card.suit
    }

    var ledSuit: Suit? { currentTrick[trickLeader].map { effectiveSuit(of: $0) } }

    func legalPlays(forSeat seat: Int) -> [Card] {
        guard hands.indices.contains(seat), seat != sitOut else { return [] }
        let hand = hands[seat]
        guard let ledSuit else { return hand }
        let following = hand.filter { effectiveSuit(of: $0) == ledSuit }
        return following.isEmpty ? hand : following
    }

    /// Round 1 names the up-card's suit; round 2 any other suit (the up-card is still stored while turned down).
    func legalCalls(forSeat seat: Int) -> [Suit] {
        guard let upCard else { return [] }
        switch phase {
        case .biddingRound1: return [upCard.suit]
        case .biddingRound2: return Suit.allCases.filter { $0 != upCard.suit }
        default: return []
        }
    }

    /// Ace is high in Euchre (unlike `Rank.rawValue`, which treats Ace as low for Cribbage). Never compare
    /// `Rank.rawValue` directly for trick strength.
    static func euchreStrength(_ rank: Rank) -> Int { rank == .ace ? 14 : rank.rawValue + 1 }

    /// The jack of the other suit of the same colour.
    static func sameColorSuit(_ suit: Suit) -> Suit {
        switch suit {
        case .spades: return .clubs
        case .clubs: return .spades
        case .hearts: return .diamonds
        case .diamonds: return .hearts
        }
    }

    static func isRightBower(_ card: Card, trump: Suit) -> Bool { card.rank == .jack && card.suit == trump }
    static func isLeftBower(_ card: Card, trump: Suit) -> Bool { card.rank == .jack && card.suit == sameColorSuit(trump) }

    /// Right bower 100, left bower 99, other trump 64...59, a led-suit card 14...9, anything else 0.
    func trickStrength(_ card: Card, led: Suit) -> Int {
        guard let trump else { return 0 }
        if Self.isRightBower(card, trump: trump) { return 100 }
        if Self.isLeftBower(card, trump: trump) { return 99 }
        if card.suit == trump { return Self.euchreStrength(card.rank) + 50 }
        return card.suit == led ? Self.euchreStrength(card.rank) : 0
    }

    // MARK: - Decisions

    /// Applies `decision` for `seat`, then resolves everything automatic up to the next decision (or the end of
    /// the game). Returns every step in order. Throws, leaving the table unchanged, if the decision isn't legal.
    mutating func apply(_ decision: EuchreDecision, by seat: Int) throws -> [EuchreStep] {
        var next = self
        var steps: [EuchreStep] = []
        switch decision {
        case .pass:                      try next.pass(by: seat, into: &steps)
        case .call(let suit, let alone): try next.call(suit, alone: alone, by: seat, into: &steps)
        case .discard(let card):         try next.discard(card, by: seat, into: &steps)
        case .play(let card):            try next.play(card, by: seat, into: &steps)
        }
        // Who acts next is bookkeeping with no event of its own; fold it into the final snapshot.
        if !steps.isEmpty { steps[steps.count - 1] = EuchreStep(event: steps[steps.count - 1].event, after: next) }
        self = next
        return steps
    }

    /// Re-simulates a turn. Returns nil if any decision is illegal or the result doesn't match `end`
    /// (e.g. the sender ran a different app version) — callers then show `end` without animating.
    static func replay(from start: EuchreTable, decisions: [EuchreDecision], by seat: Int, expecting end: EuchreTable) -> [EuchreStep]? {
        var table = start
        var steps: [EuchreStep] = []
        for decision in decisions {
            guard let more = try? table.apply(decision, by: seat) else { return nil }
            steps.append(contentsOf: more)
        }
        return table == end ? steps : nil
    }

    private var isBidding: Bool { phase == .biddingRound1 || phase == .biddingRound2 }

    private mutating func pass(by seat: Int, into steps: inout [EuchreStep]) throws {
        guard isBidding else { throw EuchreRuleError.wrongPhase }
        guard actor == seat else { throw EuchreRuleError.notYourTurn }

        passesThisRound += 1
        emit(.passed(seat: seat), into: &steps)
        guard passesThisRound == 4 else { return }

        passesThisRound = 0
        if phase == .biddingRound1 {
            phase = .biddingRound2
            emit(.upCardTurnedDown, into: &steps)
        } else {
            emit(.thrownIn, into: &steps)
            dealNextHand()
            emit(.newDeal(dealer: dealer), into: &steps)
        }
    }

    private mutating func call(_ suit: Suit, alone: Bool, by seat: Int, into steps: inout [EuchreStep]) throws {
        guard isBidding else { throw EuchreRuleError.wrongPhase }
        guard actor == seat else { throw EuchreRuleError.notYourTurn }
        guard legalCalls(forSeat: seat).contains(suit) else { throw EuchreRuleError.illegalCall }

        let round = phase == .biddingRound1 ? 1 : 2
        trump = suit
        maker = seat
        self.alone = alone
        emit(.called(seat: seat, suit: suit, alone: alone, round: round), into: &steps)

        // Round 1 hands the up-card to the dealer, unless the dealer's partner is playing alone (dead up-card).
        if round == 1, sitOut != dealer, let card = upCard {
            hands[dealer].append(card)
            upCard = nil
            pickedUp = card
            phase = .dealerDiscard
            emit(.pickedUp(seat: dealer, card: card), into: &steps)
        } else {
            beginPlay()
        }
    }

    private mutating func discard(_ card: Card, by seat: Int, into steps: inout [EuchreStep]) throws {
        guard phase == .dealerDiscard else { throw EuchreRuleError.wrongPhase }
        guard actor == seat else { throw EuchreRuleError.notYourTurn }
        guard let index = hands[seat].firstIndex(of: card) else { throw EuchreRuleError.illegalDiscard }

        hands[seat].remove(at: index)
        kitty.append(card)
        emit(.discarded(seat: seat), into: &steps)
        beginPlay()
    }

    /// Left of the dealer leads, skipping a sitting-out seat.
    private mutating func beginPlay() {
        phase = .playing
        currentTrick = Array(repeating: nil, count: 4)
        trickLeader = (dealer + 1) % 4
        if trickLeader == sitOut { trickLeader = (trickLeader + 1) % 4 }
    }

    private mutating func play(_ card: Card, by seat: Int, into steps: inout [EuchreStep]) throws {
        guard phase == .playing else { throw EuchreRuleError.wrongPhase }
        guard actor == seat else { throw EuchreRuleError.notYourTurn }
        guard let index = hands[seat].firstIndex(of: card), legalPlays(forSeat: seat).contains(card) else {
            throw EuchreRuleError.illegalPlay
        }

        hands[seat].remove(at: index)
        currentTrick[seat] = card
        emit(.played(seat: seat, card: card), into: &steps)
        guard currentTrick.compactMap({ $0 }).count == trickSize else { return } //trick isn't complete

        let winner = trickWinner()
        trickLeader = winner
        tricksWon[winner] += 1
        emit(.trickWon(seat: winner, cards: currentTrick), into: &steps)
        currentTrick = Array(repeating: nil, count: 4)

        if trickNumber == 5 { scoreHand(into: &steps) } //the next actor is derived from the new trickLeader otherwise
    }

    /// The highest trump if any was played, else the highest card of the led suit. Assumes the trick is complete.
    private func trickWinner() -> Int {
        let led = ledSuit!
        let seats = (0..<4).filter { currentTrick[$0] != nil }
        return seats.max { trickStrength(currentTrick[$0]!, led: led) < trickStrength(currentTrick[$1]!, led: led) }!
    }

    /// Called once all 5 tricks are played. Only one team scores per hand.
    private mutating func scoreHand(into steps: inout [EuchreStep]) {
        let maker = maker!
        let makerTricks = tricksWon[maker] + tricksWon[partner(of: maker)]
        let euchred = makerTricks < 3
        let scoringTeam = euchred ? 1 - team(of: maker) : team(of: maker)
        let points = euchred ? 2 : (makerTricks == 5 ? (alone ? 4 : 2) : 1)
        scores[scoringTeam] += points
        let result = EuchreHandResult(maker: maker, alone: alone, trump: trump!, makerTricks: makerTricks,
                                      defenderTricks: 5 - makerTricks, scoringTeam: scoringTeam, points: points,
                                      euchred: euchred, scoresAfter: scores)
        emit(.handScored(result: result), into: &steps)

        if scores[scoringTeam] >= targetScore {
            winningTeam = scoringTeam
            phase = .gameOver
            emit(.gameWon(team: scoringTeam), into: &steps)
            return
        }

        dealNextHand()
        emit(.newDeal(dealer: dealer), into: &steps)
    }

    private func emit(_ event: EuchreEvent, into steps: inout [EuchreStep]) {
        steps.append(EuchreStep(event: event, after: self))
    }
}

/// Small, fast, well-mixed PRNG (Steele, Lea & Flood). Its output is fixed by the algorithm, unlike the stdlib's
/// generators. Distinctly named because other engines in this module declare their own copies, and Swift's
/// top-level redeclaration check isn't relaxed by `private`/`fileprivate` access.
private struct EuchreSplitMix64: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
