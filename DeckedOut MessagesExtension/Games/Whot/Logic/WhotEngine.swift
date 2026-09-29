//
//  WhotEngine.swift
//  DeckedOut
//

import Foundation

/// A choice a player makes. Everything else — the deal, special-card effects, market reshuffles, going out — is
/// automatic, resolved inside `apply(_:by:)`.
enum WhotDecision: Codable, Equatable {
    case play(card: WhotCard, calledSuit: WhotSuit?)   // calledSuit required iff card.isWhot
    case draw
}

enum WhotRuleError: Error, Equatable {
    case wrongPhase, notYourTurn, cardNotInHand, illegalPlay, missingCalledSuit, unexpectedCalledSuit, illegalDraw
}

struct WhotPenalty: Codable, Equatable {
    enum Kind: Codable { case pickTwo, pickThree }
    let kind: Kind
    let amount: Int
}

/// One visible thing that happened, in order. Everything is already applied in the step's `after` table.
enum WhotEvent: Equatable {
    case dealt                                              // initial deal; snapshot has full hands + stock
    case played(seat: Int, card: WhotCard, calledSuit: WhotSuit?)
    case skipped(seats: [Int])                              // Suspension(8)/Star-8's victims, in order
    case generalMarketDrawn(seats: [Int])                   // 14's effect: who drew, in order
    case drew(seat: Int, count: Int)                        // a no-legal-play draw or a pick-penalty payoff
    case marketReshuffled                                   // stock ran out; emitted just before the step that needed it
    case gameOver(winningSeat: Int)
}

struct WhotStep: Equatable {
    let event: WhotEvent
    let after: WhotTable
}

/// The whole game as plain data: seat-indexed, deterministic, and free of UI.
///
/// The one shuffle comes from `seed`, so any device can re-simulate a turn from the table it started on plus the
/// decisions that were made. 2 to 5 seats, everyone for themselves. Single round: the game ends the instant a
/// player empties their hand (SPEC §0), so there's no finish order to track beyond the winner.
///
/// Any field added to this type later must be Optional so older payloads still decode.
struct WhotTable: Codable, Equatable {
    enum Phase: String, Codable { case playing, gameOver }

    let seed: UInt64
    let playerCount: Int              // 2...5
    var phase: Phase
    var hands: [[WhotCard]]           // per seat, 6 at deal
    var stock: [WhotCard]             // draw from the end
    var discard: [WhotCard]           // played-card history, last element is the top card; empty before the first play
    var calledSuit: WhotSuit?         // nil only before the first play
    var pendingPenalty: WhotPenalty?
    var currentSeat: Int
    var winningSeat: Int?

    // MARK: - Setup

    /// Dealer is always seat 0 (single round, no rotation). Deals 6 cards to each seat, one at a time, starting
    /// at seat 1 and proceeding in seat order (SPEC §0), matching Idiot's dealing pattern.
    static func newGame(playerCount: Int, seed: UInt64) -> WhotTable {
        let count = min(max(playerCount, 2), 5)
        var deck = WhotCard.canonicalDeck
        var rng = WhotSplitMix64(state: seed)
        for i in stride(from: deck.count - 1, to: 0, by: -1) {
            let j = Int(rng.next() % UInt64(i + 1))
            deck.swapAt(i, j)
        }
        var hands: [[WhotCard]] = Array(repeating: [], count: count)
        for _ in 0..<6 {
            for offset in 1...count {
                let seat = offset % count
                hands[seat].append(deck.removeLast())
            }
        }
        return WhotTable(seed: seed, playerCount: count, phase: .playing, hands: hands, stock: deck, discard: [],
                          calledSuit: nil, pendingPenalty: nil, currentSeat: 1 % count, winningSeat: nil)
    }

    // MARK: - Derived

    var topCard: WhotCard? { discard.last }
    var actor: Int? { phase == .playing ? currentSeat : nil }
    var drawAmount: Int { pendingPenalty?.amount ?? 1 }

    /// Legal plays for `seat`, per SPEC §0's matching rule. Restricted to the matching penalty number while one
    /// is pending — a Whot does not answer a pending pick penalty. Any card is legal before the first play.
    func legalPlays(forSeat seat: Int) -> [WhotCard] {
        guard hands.indices.contains(seat) else { return [] }
        let hand = hands[seat]
        if let penalty = pendingPenalty {
            let requiredNumber = penalty.kind == .pickTwo ? 2 : 5
            return hand.filter { $0.number == requiredNumber }
        }
        guard let topCard else { return hand }
        return hand.filter { $0.isWhot || $0.suit == calledSuit || $0.number == topCard.number }
    }

    func mustDraw(forSeat seat: Int) -> Bool { legalPlays(forSeat: seat).isEmpty }
    func isLegal(_ card: WhotCard, by seat: Int) -> Bool { legalPlays(forSeat: seat).contains(card) }

    private func next(_ seat: Int) -> Int { (seat + 1) % playerCount }
    private func next(_ seat: Int, by count: Int) -> Int { (seat + count) % playerCount }

    // MARK: - Decisions

    /// Applies `decision` for `seat`, then resolves everything automatic up to the next decision (or the end of
    /// the game). Returns every step in order. Throws, leaving the table unchanged, if the decision isn't legal.
    mutating func apply(_ decision: WhotDecision, by seat: Int) throws -> [WhotStep] {
        var next = self
        var steps: [WhotStep] = []
        switch decision {
        case .play(let card, let calledSuit): try next.play(card, calledSuit: calledSuit, by: seat, into: &steps)
        case .draw:                           try next.draw(by: seat, into: &steps)
        }
        // Bookkeeping folded in after the last emit (e.g. currentSeat's post-effect value) belongs in the final snapshot.
        if !steps.isEmpty { steps[steps.count - 1] = WhotStep(event: steps[steps.count - 1].event, after: next) }
        self = next
        return steps
    }

    /// Re-simulates a turn (or a chained-Hold-On run of turns by the same seat). Returns nil if any decision is
    /// illegal or the result doesn't match `end` (e.g. the sender ran a different app version).
    static func replay(from start: WhotTable, decisions: [WhotDecision], by seat: Int, expecting end: WhotTable) -> [WhotStep]? {
        var table = start
        var steps: [WhotStep] = []
        for decision in decisions {
            guard let more = try? table.apply(decision, by: seat) else { return nil }
            steps.append(contentsOf: more)
        }
        return table == end ? steps : nil
    }

    private mutating func play(_ card: WhotCard, calledSuit: WhotSuit?, by seat: Int, into steps: inout [WhotStep]) throws {
        guard phase == .playing else { throw WhotRuleError.wrongPhase }
        guard actor == seat else { throw WhotRuleError.notYourTurn }
        guard hands.indices.contains(seat), hands[seat].contains(card) else { throw WhotRuleError.cardNotInHand }
        guard legalPlays(forSeat: seat).contains(card) else { throw WhotRuleError.illegalPlay }
        if card.isWhot {
            guard calledSuit != nil else { throw WhotRuleError.missingCalledSuit }
        } else {
            guard calledSuit == nil else { throw WhotRuleError.unexpectedCalledSuit }
        }

        hands[seat].removeAll { $0.id == card.id }
        discard.append(card)
        self.calledSuit = card.isWhot ? calledSuit : card.suit
        emit(.played(seat: seat, card: card, calledSuit: calledSuit), into: &steps)

        // The moment a play empties the actor's hand the game ends right there, before any special effect (SPEC §0).
        if hands[seat].isEmpty {
            phase = .gameOver
            winningSeat = seat
            pendingPenalty = nil
            emit(.gameOver(winningSeat: seat), into: &steps)
            return
        }

        switch card.number {
        case 1: // Hold On: the same player takes another turn
            break
        case 2: // Pick Two: stacks with a previously pending Pick Two, else starts fresh at 2
            let amount = (pendingPenalty?.kind == .pickTwo ? pendingPenalty!.amount : 0) + 2
            pendingPenalty = WhotPenalty(kind: .pickTwo, amount: amount)
            currentSeat = next(seat)
        case 5: // Pick Three: same shape as Pick Two
            let amount = (pendingPenalty?.kind == .pickThree ? pendingPenalty!.amount : 0) + 3
            pendingPenalty = WhotPenalty(kind: .pickThree, amount: amount)
            currentSeat = next(seat)
        case 8: // Suspension: skips 1, or 2 for a Star-8
            let skipCount = card.suit == .star ? 2 : 1
            let victims = (1...skipCount).map { next(seat, by: $0) }
            currentSeat = next(seat, by: skipCount + 1)
            emit(.skipped(seats: victims), into: &steps)
        case 14: // General Market: everyone else draws 1, in seat order starting after the player
            var drawnSeats: [Int] = []
            var drawingSeat = next(seat)
            for _ in 0..<(playerCount - 1) {
                reshuffleStockIfNeeded(into: &steps)
                let count = min(1, stock.count)
                if count > 0 { hands[drawingSeat].append(contentsOf: stock.suffix(count)); stock.removeLast(count) }
                drawnSeats.append(drawingSeat)
                drawingSeat = next(drawingSeat)
            }
            currentSeat = next(seat)
            emit(.generalMarketDrawn(seats: drawnSeats), into: &steps)
        default: // a plain match clears a penalty only in theory — it was never legal to play one while a penalty was pending
            pendingPenalty = nil
            currentSeat = next(seat)
        }
    }

    private mutating func draw(by seat: Int, into steps: inout [WhotStep]) throws {
        guard phase == .playing else { throw WhotRuleError.wrongPhase }
        guard actor == seat else { throw WhotRuleError.notYourTurn }
        guard mustDraw(forSeat: seat) else { throw WhotRuleError.illegalDraw }

        let amount = drawAmount
        reshuffleStockIfNeeded(into: &steps)
        let count = min(amount, stock.count)
        if count > 0 { hands[seat].append(contentsOf: stock.suffix(count)); stock.removeLast(count) }
        pendingPenalty = nil
        currentSeat = next(seat)
        emit(.drew(seat: seat, count: count), into: &steps)
    }

    /// Reshuffles every played card except the current top card back into the stock (Fisher-Yates), leaving the
    /// stock empty (a defensive no-op, not a real-play scenario) if there's nothing beyond the top card to reshuffle.
    /// The per-reshuffle seed mixes in the reshuffled cards themselves (rather than reusing a persisted RNG state,
    /// which `WhotTable` has no field for) so two reshuffles in the same game don't repeat the same shuffle.
    private mutating func reshuffleStockIfNeeded(into steps: inout [WhotStep]) {
        guard stock.isEmpty, discard.count > 1 else { return }
        let top = discard.removeLast()
        var toShuffle = discard
        discard = []
        let mixSeed = seed ^ UInt64(bitPattern: Int64(toShuffle.reduce(0) { $0 &+ $1.id })) &+ UInt64(toShuffle.count) &* 0x9E37_79B9_7F4A_7C15
        var rng = WhotSplitMix64(state: mixSeed)
        for i in stride(from: toShuffle.count - 1, to: 0, by: -1) {
            let j = Int(rng.next() % UInt64(i + 1))
            toShuffle.swapAt(i, j)
        }
        stock = toShuffle
        discard = [top]
        emit(.marketReshuffled, into: &steps)
    }

    private func emit(_ event: WhotEvent, into steps: inout [WhotStep]) {
        steps.append(WhotStep(event: event, after: self))
    }
}

/// Small, fast, well-mixed PRNG (Steele, Lea & Flood). Its output is fixed by the algorithm, unlike the stdlib's
/// generators. Distinctly named because other engines in this module declare their own copies, and Swift's
/// top-level redeclaration check isn't relaxed by `private`/`fileprivate` access.
private struct WhotSplitMix64: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
