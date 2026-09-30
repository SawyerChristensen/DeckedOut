//
//  YanivEngine.swift
//  DeckedOut
//

import Foundation

/// How the round ends if a call isn't made first: a call is legal once the caller's hand totals this or less.
let yanivCallThreshold = 5

/// Crossing this eliminates a seat (its score is frozen); landing exactly on 100/200 instead halves it (SPEC §0).
let yanivEliminationScore = 200

enum YanivDrawSource: Codable, Equatable { case stock, pickupFirst, pickupLast }

/// The only choice a player makes: discard a combo and draw, or call Yaniv. `.discardAndDraw` needs `discard.count
/// >= 1` and a `source`; `.callYaniv` ignores both (an empty discard, source nil).
struct YanivDecision: Codable, Equatable {
    let discard: [YanivCard]
    let source: YanivDrawSource?
    let isYanivCall: Bool

    static func discardAndDraw(discard: [YanivCard], source: YanivDrawSource) -> YanivDecision {
        YanivDecision(discard: discard, source: source, isYanivCall: false)
    }
    static let callYaniv = YanivDecision(discard: [], source: nil, isYanivCall: true)
}

enum YanivRuleError: Error, Equatable {
    case wrongPhase, notYourTurn, notActiveSeat, cardsNotInHand, invalidCombo, pickupUnavailable, notLowEnoughToCall
}

/// One round's outcome. Every seat still active *entering* the round gets a total/delta; an already-inactive seat
/// (from an earlier round) is nil in both arrays and doesn't appear in `scoresAfter`'s meaning for that index.
struct YanivRoundResult: Codable, Equatable {
    let callerSeat: Int
    let isAsaf: Bool
    let handTotals: [Int?]      // per seat, nil if inactive entering this round
    let deltas: [Int?]          // per seat, nil if inactive
    let scoresAfter: [Int]      // cumulative, per seat (frozen once eliminated)
    let newlyEliminated: [Int]  // seats crossing 200 this round, seat order
    let nextStarter: Int?       // nil only if the game just ended
}

/// One visible thing that happened, in order. Everything is already applied in the step's `after` table.
enum YanivEvent: Equatable {
    case roundBegan(roundNumber: Int, startingSeat: Int)   // hands + starting discard dealt; snapshot has them
    case discarded(seat: Int, cards: [YanivCard])
    case drew(seat: Int, source: YanivDrawSource, card: YanivCard)
    case stockReshuffled
    case roundScored(YanivRoundResult)
    case gameOver(winningSeat: Int?)
}

struct YanivStep: Equatable { let event: YanivEvent; let after: YanivTable }

/// The whole game as plain data: seat-indexed, deterministic, and free of UI.
///
/// Multi-round with a running score and mid-game elimination (docs/yaniv/SPEC.md §0), unlike every shedding game
/// built so far. Every shuffle comes from `seed` mixed with the round number, so any device can re-simulate a turn
/// from the table it started on plus the decisions that were made. 2 to 5 seats, everyone for themselves.
///
/// Any field added to this type later must be Optional so older payloads still decode.
struct YanivTable: Codable, Equatable {
    enum Phase: String, Codable { case playing, gameOver }

    let seed: UInt64
    let playerCount: Int          // 2...5
    var activeSeats: [Bool]       // size playerCount; false once eliminated
    var scores: [Int]             // cumulative per seat; frozen once eliminated
    var roundNumber: Int
    var phase: Phase
    var hands: [[YanivCard]]      // per seat; [] for an eliminated seat
    var stock: [YanivCard]
    var discardPile: [YanivCard]  // full chronological history; the tail is always the most recent play
    var lastPlayCount: Int        // how many trailing elements of discardPile are this round's most recent, still-pickable play
    var currentSeat: Int
    var winningSeat: Int?

    // MARK: - Setup

    static func newGame(playerCount: Int, seed: UInt64) -> YanivTable {
        let count = min(max(playerCount, 2), 5)
        var rng = YanivSplitMix64(state: roundSeed(seed, round: 0))
        var deck = shuffled(YanivCard.canonicalDeck, using: &rng)
        var hands: [[YanivCard]] = Array(repeating: [], count: count)
        for seat in 0..<count {
            for _ in 0..<5 { hands[seat].append(deck.removeLast()) }
        }
        let discard = [deck.removeLast()]
        var table = YanivTable(seed: seed, playerCount: count, activeSeats: Array(repeating: true, count: count),
                               scores: Array(repeating: 0, count: count), roundNumber: 0, phase: .playing,
                               hands: hands, stock: deck, discardPile: discard, lastPlayCount: 1,
                               currentSeat: 0, winningSeat: nil)
        table.currentSeat = table.next(after: 0)   // no independent dealer; round 0 starts at seat 1 (SPEC §0)
        return table
    }

    /// Reshuffles a fresh 54-card deck for the seats still active, keeping scores/eliminations from `table`.
    private static func newRound(from table: YanivTable, startingSeat: Int) -> YanivTable {
        var next = table
        var rng = YanivSplitMix64(state: roundSeed(table.seed, round: table.roundNumber))
        var deck = shuffled(YanivCard.canonicalDeck, using: &rng)
        var hands: [[YanivCard]] = Array(repeating: [], count: table.playerCount)
        for seat in 0..<table.playerCount where table.activeSeats[seat] {
            for _ in 0..<5 { hands[seat].append(deck.removeLast()) }
        }
        next.hands = hands
        next.discardPile = [deck.removeLast()]
        next.lastPlayCount = 1
        next.stock = deck
        next.currentSeat = startingSeat
        return next
    }

    /// The seed of round `n`'s shuffle. Round 0 uses the game seed itself.
    private static func roundSeed(_ seed: UInt64, round: Int) -> UInt64 {
        seed &+ UInt64(round) &* 0x9E37_79B9_7F4A_7C15
    }

    /// A deterministic reshuffle seed for the stock-exhaustion case: no persisted RNG stream survives between turns,
    /// so this mixes the game seed with the ids of the cards actually being reshuffled (same approach Whot's market
    /// reshuffle uses) — deterministic, replay-safe, and doesn't repeat across multiple reshuffles in one round.
    private static func reshuffleSeed(_ seed: UInt64, cards: [YanivCard]) -> UInt64 {
        cards.reduce(seed ^ 0x5DEE_CE66_D000_0001) { $0 &+ UInt64($1.id &+ 1) &* 0x9E37_79B9_7F4A_7C15 }
    }

    private static func shuffled(_ cards: [YanivCard], using rng: inout YanivSplitMix64) -> [YanivCard] {
        var deck = cards
        guard deck.count > 1 else { return deck }
        for i in stride(from: deck.count - 1, to: 0, by: -1) {
            let j = Int(rng.next() % UInt64(i + 1))
            deck.swapAt(i, j)
        }
        return deck
    }

    // MARK: - Derived

    /// The seat whose decision the game is waiting on, or nil once the game is over.
    var actor: Int? { phase == .playing ? currentSeat : nil }

    /// The most recent discard, still pickable from either end.
    var lastPlay: [YanivCard] { Array(discardPile.suffix(lastPlayCount)) }

    func handValue(forSeat seat: Int) -> Int { hands[seat].reduce(0) { $0 + $1.pointValue } }

    func canCallYaniv(forSeat seat: Int) -> Bool { handValue(forSeat: seat) <= yanivCallThreshold }

    /// The next active seat clockwise from `seat` (wraps modulo `playerCount`, skipping eliminated seats).
    func next(after seat: Int) -> Int {
        var candidate = seat
        for _ in 0..<playerCount {
            candidate = (candidate + 1) % playerCount
            if activeSeats[candidate] { return candidate }
        }
        return seat
    }

    /// A single card is always a valid discard (even a lone joker, worth 0); two or more need a valid set or run.
    static func isValidCombo(_ cards: [YanivCard]) -> Bool {
        guard !cards.isEmpty else { return false }
        if cards.count == 1 { return true }
        return isValidSet(cards) || (cards.count >= 3 && isValidRun(cards))
    }

    /// Every non-joker card shares one rank, and at least one non-joker card anchors it (SPEC §0).
    private static func isValidSet(_ cards: [YanivCard]) -> Bool {
        let nonJokers = cards.compactMap(\.card)
        guard let rank = nonJokers.first?.rank else { return false }
        return nonJokers.allSatisfy { $0.rank == rank }
    }

    /// Every non-joker card shares one suit with distinct ranks, and the jokers can fill/extend a `total`-card
    /// window covering every non-joker's rank without going past Ace (low) or King (high) — SPEC §0.
    private static func isValidRun(_ cards: [YanivCard]) -> Bool {
        let nonJokers = cards.compactMap(\.card)
        guard let suit = nonJokers.first?.suit, nonJokers.allSatisfy({ $0.suit == suit }) else { return false }
        let ranks = nonJokers.map { $0.rank.rawValue }
        guard Set(ranks).count == ranks.count, let rmin = ranks.min(), let rmax = ranks.max() else { return false }
        let span = rmax - rmin + 1
        let total = cards.count
        guard span <= total else { return false }
        let extra = total - span
        return extra <= rmin + (12 - rmax)
    }

    // MARK: - Decisions

    /// Applies `decision` for `seat`, then resolves everything automatic (scoring, elimination, the next round or
    /// the end of the game) up to the next decision. Returns every step in order. Throws, leaving the table
    /// unchanged, if the decision isn't legal.
    @discardableResult
    mutating func apply(_ decision: YanivDecision, by seat: Int) throws -> [YanivStep] {
        var next = self
        var steps: [YanivStep] = []
        guard next.phase == .playing else { throw YanivRuleError.wrongPhase }
        guard seat >= 0, seat < next.playerCount, next.activeSeats[seat] else { throw YanivRuleError.notActiveSeat }
        guard next.currentSeat == seat else { throw YanivRuleError.notYourTurn }

        if decision.isYanivCall {
            try next.applyYanivCall(by: seat, into: &steps)
        } else {
            try next.applyDiscardAndDraw(decision, by: seat, into: &steps)
        }
        // Who acts next is bookkeeping with no event of its own; fold it into the final snapshot.
        if !steps.isEmpty { steps[steps.count - 1] = YanivStep(event: steps[steps.count - 1].event, after: next) }
        self = next
        return steps
    }

    /// Re-simulates a turn. Returns nil if any decision is illegal or the result doesn't match `end`.
    static func replay(from start: YanivTable, decisions: [YanivDecision], by seat: Int, expecting end: YanivTable) -> [YanivStep]? {
        var table = start
        var steps: [YanivStep] = []
        for decision in decisions {
            guard let more = try? table.apply(decision, by: seat) else { return nil }
            steps.append(contentsOf: more)
        }
        return table == end ? steps : nil
    }

    private mutating func applyDiscardAndDraw(_ decision: YanivDecision, by seat: Int, into steps: inout [YanivStep]) throws {
        let discard = decision.discard
        guard let source = decision.source else { throw YanivRuleError.invalidCombo }

        var remainingIDs = hands[seat].map(\.id)
        for id in discard.map(\.id) {
            guard let idx = remainingIDs.firstIndex(of: id) else { throw YanivRuleError.cardsNotInHand }
            remainingIDs.remove(at: idx)
        }
        guard YanivTable.isValidCombo(discard) else { throw YanivRuleError.invalidCombo }

        let previousPlay = lastPlay
        let pickupTarget: YanivCard?
        switch source {
        case .stock:        pickupTarget = nil
        case .pickupFirst:  pickupTarget = previousPlay.first
        case .pickupLast:   pickupTarget = previousPlay.last
        }
        if source != .stock, pickupTarget == nil { throw YanivRuleError.pickupUnavailable }

        let discardIDs = Set(discard.map(\.id))
        hands[seat].removeAll { discardIDs.contains($0.id) }
        discardPile.append(contentsOf: discard)
        lastPlayCount = discard.count
        emit(.discarded(seat: seat, cards: discard), into: &steps)

        let drawnCard: YanivCard
        switch source {
        case .stock:
            if stock.isEmpty {
                let toReshuffle = Array(discardPile.prefix(discardPile.count - lastPlayCount))
                discardPile.removeFirst(toReshuffle.count)
                if !toReshuffle.isEmpty {
                    var rng = YanivSplitMix64(state: Self.reshuffleSeed(seed, cards: toReshuffle))
                    stock = Self.shuffled(toReshuffle, using: &rng)
                    emit(.stockReshuffled, into: &steps)
                }
            }
            guard let popped = stock.popLast() else {
                // Nothing left anywhere to draw (SPEC §2.3: "draw as many as exist" — zero here, so the turn still
                // passes with no `.drew` event). Not reachable in real play: the stock only empties after every
                // other card has cycled through the discard pile, which always leaves something to reshuffle.
                currentSeat = next(after: seat)
                return
            }
            drawnCard = popped
        case .pickupFirst, .pickupLast:
            guard let target = pickupTarget else { throw YanivRuleError.pickupUnavailable }
            let historyEnd = discardPile.count - lastPlayCount
            guard let idx = discardPile[0..<historyEnd].lastIndex(of: target) else { throw YanivRuleError.pickupUnavailable }
            drawnCard = discardPile.remove(at: idx)
        }
        hands[seat].append(drawnCard)
        emit(.drew(seat: seat, source: source, card: drawnCard), into: &steps)
        currentSeat = next(after: seat)
    }

    private mutating func applyYanivCall(by seat: Int, into steps: inout [YanivStep]) throws {
        guard canCallYaniv(forSeat: seat) else { throw YanivRuleError.notLowEnoughToCall }

        let activeIndices = (0..<playerCount).filter { activeSeats[$0] }
        var totals: [Int?] = Array(repeating: nil, count: playerCount)
        for i in activeIndices { totals[i] = handValue(forSeat: i) }
        let callerTotal = totals[seat]!
        let isAsaf = activeIndices.contains { $0 != seat && totals[$0]! <= callerTotal }

        var deltas: [Int?] = Array(repeating: nil, count: playerCount)
        for i in activeIndices {
            deltas[i] = (i == seat) ? (isAsaf ? callerTotal + 30 : 0) : totals[i]!
        }
        for i in activeIndices { scores[i] += deltas[i]! }

        var newlyEliminated: [Int] = []
        for i in activeIndices {
            if scores[i] == 100 { scores[i] = 50 }
            else if scores[i] == yanivEliminationScore { scores[i] = 100 }
            else if scores[i] > yanivEliminationScore { activeSeats[i] = false; newlyEliminated.append(i) }
        }

        let survivors = (0..<playerCount).filter { activeSeats[$0] }
        let nextStarter: Int? = survivors.count > 1 ? computeNextStarter(caller: seat, activeIndices: activeIndices, totals: totals) : nil

        let result = YanivRoundResult(callerSeat: seat, isAsaf: isAsaf, handTotals: totals, deltas: deltas,
                                      scoresAfter: scores, newlyEliminated: newlyEliminated, nextStarter: nextStarter)
        emit(.roundScored(result), into: &steps)

        if survivors.count <= 1 {
            phase = .gameOver
            winningSeat = survivors.first
            emit(.gameOver(winningSeat: winningSeat), into: &steps)
            return
        }

        roundNumber += 1
        self = Self.newRound(from: self, startingSeat: nextStarter!)
        emit(.roundBegan(roundNumber: roundNumber, startingSeat: nextStarter!), into: &steps)
    }

    /// The seat with the lowest hand total among those active entering the round; ties (and a would-be starter
    /// eliminated by this same round's scoring) resolve to the first still-active candidate clockwise from the
    /// caller's left (SPEC §0).
    private func computeNextStarter(caller: Int, activeIndices: [Int], totals: [Int?]) -> Int? {
        let minTotal = activeIndices.map { totals[$0]! }.min()!
        let candidates = Set(activeIndices.filter { totals[$0]! == minTotal })
        let clockwiseFromCaller = (1...playerCount).map { (caller + $0) % playerCount }
        guard let natural = clockwiseFromCaller.first(where: { candidates.contains($0) }) else { return nil }
        if activeSeats[natural] { return natural }
        return clockwiseFromCaller.first { activeSeats[$0] }
    }

    private func emit(_ event: YanivEvent, into steps: inout [YanivStep]) {
        steps.append(YanivStep(event: event, after: self))
    }
}

/// Small, fast, well-mixed PRNG (Steele, Lea & Flood). Its output is fixed by the algorithm, unlike the stdlib's
/// generators. Distinctly named because other engines in this module declare their own copies, and Swift's
/// top-level redeclaration check isn't relaxed by `private`/`fileprivate` access.
private struct YanivSplitMix64: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
