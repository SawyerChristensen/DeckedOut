//
//  YanivEngine.swift
//  DeckedOut
//

import Foundation

/// The numbers a game is played to. They travel in the table, so a game in progress keeps the ones it began with
/// and every device scores it alike; a new game takes `standard`.
struct YanivRules: Codable, Equatable {
    /// A call is legal once the caller's hand totals this or less.
    var callLimit: Int
    /// Going over this eliminates a seat (its score is frozen). Landing exactly on it, or on half of it, halves the
    /// score instead (SPEC §0).
    var eliminationScore: Int
    /// What happens when one call puts every seat still in the game over the limit. True: the lowest of those
    /// scores wins, so every game has a winner. False: the game ends with no winner.
    var lowestBustWins: Bool

    static let standard = YanivRules(callLimit: 5, eliminationScore: 200, lowestBustWins: true)

    /// The two totals that are halved when a round's points land a seat exactly on them.
    var halvingScores: [Int] { [eliminationScore / 2, eliminationScore] }
}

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
    let halved: [Int]           // seats whose new total landed exactly on a halving score and was cut in half, seat order
    let newlyEliminated: [Int]  // seats going over the limit this round, seat order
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
    let rules: YanivRules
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
    var lastPlaySeat: Int? = nil  // who laid the play on top of the pile; nil while it is still the card the round was dealt

    // MARK: - Setup

    static func newGame(playerCount: Int, seed: UInt64, rules: YanivRules = .standard) -> YanivTable {
        let count = min(max(playerCount, 2), 5)
        var deck = shuffledDeck(seed: seed, round: 0)
        var hands: [[YanivCard]] = Array(repeating: [], count: count)
        for seat in 0..<count {
            for _ in 0..<5 { hands[seat].append(deck.removeLast()) }
        }
        let discard = [deck.removeLast()]
        var table = YanivTable(seed: seed, rules: rules, playerCount: count, activeSeats: Array(repeating: true, count: count),
                               scores: Array(repeating: 0, count: count), roundNumber: 0, phase: .playing,
                               hands: hands, stock: deck, discardPile: discard, lastPlayCount: 1,
                               currentSeat: 0, winningSeat: nil)
        table.currentSeat = table.next(after: 0)   // no independent dealer; round 0 starts at seat 1 (SPEC §0)
        return table
    }

    /// Reshuffles a fresh 54-card deck for the seats still active, keeping scores/eliminations from `table`.
    private static func newRound(from table: YanivTable, startingSeat: Int) -> YanivTable {
        var next = table
        var deck = shuffledDeck(seed: table.seed, round: table.roundNumber)
        var hands: [[YanivCard]] = Array(repeating: [], count: table.playerCount)
        for seat in 0..<table.playerCount where table.activeSeats[seat] {
            for _ in 0..<5 { hands[seat].append(deck.removeLast()) }
        }
        next.hands = hands
        next.discardPile = [deck.removeLast()]
        next.lastPlayCount = 1
        next.lastPlaySeat = nil
        next.stock = deck
        next.currentSeat = startingSeat
        return next
    }

    /// The whole deck in the order round `round` deals it from (the last card first).
    static func shuffledDeck(seed: UInt64, round: Int) -> [YanivCard] {
        var rng = YanivSplitMix64(state: roundSeed(seed, round: round))
        return shuffled(YanivCard.canonicalDeck, using: &rng)
    }

    /// The seed of round `n`'s shuffle: the game seed and the round put through a mixer. (Stepping the seed along
    /// the generator's own stride instead would make each round's shuffle the one before it, one draw late.)
    private static func roundSeed(_ seed: UInt64, round: Int) -> UInt64 {
        var z = seed ^ ((UInt64(truncatingIfNeeded: round) &+ 1) &* 0xD6E8_FEB8_6659_FD93)
        z = (z ^ (z >> 32)) &* 0xD6E8_FEB8_6659_FD93
        z = (z ^ (z >> 32)) &* 0xD6E8_FEB8_6659_FD93
        return z ^ (z >> 32)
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
    var lastPlay: [YanivCard] { Array(discardPile.suffix(max(lastPlayCount, 0))) }

    func handValue(forSeat seat: Int) -> Int { hands[seat].reduce(0) { $0 + $1.pointValue } }

    func canCallYaniv(forSeat seat: Int) -> Bool { handValue(forSeat: seat) <= rules.callLimit }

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

    /// Whether a multi-card combo is a set (two or more of a rank). One that isn't is a run.
    static func isSet(_ cards: [YanivCard]) -> Bool { cards.count >= 2 && isValidSet(cards) }

    /// The order a discard lies in on the pile, which decides the two cards the next player may take (its first
    /// and its last). A set lies as its player picked it. A run lies in rank order however it was picked: jokers
    /// fill its gaps, and any left over go above its highest card, or below its lowest once it has reached the King.
    static func laidOrder(of cards: [YanivCard]) -> [YanivCard] {
        guard cards.count >= 3, !isValidSet(cards), isValidRun(cards) else { return cards }
        let real = cards.filter { $0.card != nil }.sorted { ($0.card?.rank.rawValue ?? 0) < ($1.card?.rank.rawValue ?? 0) }
        var jokers = cards.filter { $0.card == nil }.sorted { $0.id < $1.id }
        var laid: [YanivCard] = []
        var previousRank: Int? = nil
        for card in real {
            let rank = card.card?.rank.rawValue ?? 0
            if let previousRank {
                for _ in 0..<min(max(rank - previousRank - 1, 0), jokers.count) { laid.append(jokers.removeFirst()) }
            }
            laid.append(card)
            previousRank = rank
        }
        let above = min(jokers.count, 12 - (previousRank ?? 12))
        return Array(jokers.dropFirst(above)) + laid + Array(jokers.prefix(above))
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
        guard let source = decision.source else { throw YanivRuleError.invalidCombo }

        var remainingIDs = hands[seat].map(\.id)
        for id in decision.discard.map(\.id) {
            guard let idx = remainingIDs.firstIndex(of: id) else { throw YanivRuleError.cardsNotInHand }
            remainingIDs.remove(at: idx)
        }
        guard YanivTable.isValidCombo(decision.discard) else { throw YanivRuleError.invalidCombo }
        // A run lies in rank order whatever order the decision lists it in, so no client can choose which of its
        // cards the next player may take.
        let discard = YanivTable.laidOrder(of: decision.discard)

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
        lastPlaySeat = seat
        emit(.discarded(seat: seat, cards: discard), into: &steps)

        let drawnCard: YanivCard
        switch source {
        case .stock:
            // Only a table that began the turn with an empty stock gets here with one (see the end of the turn).
            if stock.isEmpty { reshuffleBuriedCards(into: &steps) }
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
            guard historyEnd >= 0, let idx = discardPile[0..<historyEnd].lastIndex(of: target) else { throw YanivRuleError.pickupUnavailable }
            drawnCard = discardPile.remove(at: idx)
        }
        hands[seat].append(drawnCard)
        emit(.drew(seat: seat, source: source, card: drawnCard), into: &steps)
        // The stock never sits empty between turns: the cards under the play just made go back into it as soon as
        // its last card is drawn, so the next player always has a deck to draw from in front of them.
        if stock.isEmpty { reshuffleBuriedCards(into: &steps) }
        currentSeat = next(after: seat)
    }

    /// Shuffles every discarded card under the current play back into the stock. Does nothing if there are none.
    private mutating func reshuffleBuriedCards(into steps: inout [YanivStep]) {
        let buried = Array(discardPile.prefix(max(discardPile.count - lastPlayCount, 0)))
        guard !buried.isEmpty else { return }
        discardPile.removeFirst(buried.count)
        var rng = YanivSplitMix64(state: Self.reshuffleSeed(seed, cards: buried))
        stock = Self.shuffled(buried, using: &rng)
        emit(.stockReshuffled, into: &steps)
    }

    private mutating func applyYanivCall(by seat: Int, into steps: inout [YanivStep]) throws {
        guard canCallYaniv(forSeat: seat) else { throw YanivRuleError.notLowEnoughToCall }

        let activeIndices = (0..<playerCount).filter { activeSeats[$0] }
        let handTotals = (0..<playerCount).map { handValue(forSeat: $0) }
        let callerTotal = handTotals[seat]
        let isAsaf = activeIndices.contains { $0 != seat && handTotals[$0] <= callerTotal }

        var totals: [Int?] = Array(repeating: nil, count: playerCount)
        var deltas: [Int?] = Array(repeating: nil, count: playerCount)
        var halved: [Int] = []
        var newlyEliminated: [Int] = []
        for i in activeIndices {
            let delta = (i == seat) ? (isAsaf ? callerTotal + 30 : 0) : handTotals[i]
            totals[i] = handTotals[i]
            deltas[i] = delta
            scores[i] += delta
            // Only points taken this round can land a seat on a halving score: one resting there since an earlier
            // round (200 became 100) isn't halved again by a round that added nothing.
            if delta > 0, rules.halvingScores.contains(scores[i]) {
                scores[i] /= 2
                halved.append(i)
            } else if scores[i] > rules.eliminationScore {
                activeSeats[i] = false
                newlyEliminated.append(i)
            }
        }

        // Everyone left went over on the same call: the lowest of them wins, unless the table's rules say nobody does.
        if rules.lowestBustWins, !activeSeats.contains(true),
           let winner = lowestBust(among: newlyEliminated, caller: seat, handTotals: handTotals) {
            activeSeats[winner] = true
            newlyEliminated.removeAll { $0 == winner }
        }

        let survivors = (0..<playerCount).filter { activeSeats[$0] }
        let nextStarter: Int? = survivors.count > 1 ? computeNextStarter(caller: seat, activeIndices: activeIndices, handTotals: handTotals) : nil

        let result = YanivRoundResult(callerSeat: seat, isAsaf: isAsaf, handTotals: totals, deltas: deltas, scoresAfter: scores,
                                      halved: halved, newlyEliminated: newlyEliminated, nextStarter: nextStarter)
        emit(.roundScored(result), into: &steps)

        guard let nextStarter else {
            phase = .gameOver
            winningSeat = survivors.first
            emit(.gameOver(winningSeat: winningSeat), into: &steps)
            return
        }

        roundNumber += 1
        self = Self.newRound(from: self, startingSeat: nextStarter)
        emit(.roundBegan(roundNumber: roundNumber, startingSeat: nextStarter), into: &steps)
    }

    /// The seat with the lowest hand total among those active entering the round; ties (and a would-be starter
    /// eliminated by this same round's scoring) resolve to the first still-active candidate clockwise from the
    /// caller's left (SPEC §0).
    private func computeNextStarter(caller: Int, activeIndices: [Int], handTotals: [Int]) -> Int? {
        let clockwiseFromCaller = (1...playerCount).map { (caller + $0) % playerCount }
        guard let minTotal = activeIndices.map({ handTotals[$0] }).min() else { return nil }
        let candidates = Set(activeIndices.filter { handTotals[$0] == minTotal })
        if let natural = clockwiseFromCaller.first(where: { candidates.contains($0) }), activeSeats[natural] { return natural }
        return clockwiseFromCaller.first { activeSeats[$0] }
    }

    /// Of the seats one call put over the limit together, the one that went over by least: the lowest score,
    /// then the lower hand, then the first clockwise from the caller's left.
    private func lowestBust(among seats: [Int], caller: Int, handTotals: [Int]) -> Int? {
        func distance(_ seat: Int) -> Int { (seat - caller - 1 + 2 * playerCount) % playerCount }
        return seats.min { (scores[$0], handTotals[$0], distance($0)) < (scores[$1], handTotals[$1], distance($1)) }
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
