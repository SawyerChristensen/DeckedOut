//
//  WhotEngine.swift
//  DeckedOut
//

import Foundation

/// A choice a player makes. Everything else — the deal, special-card effects, turning the market over, going out,
/// the count when the market runs dry — is automatic, resolved inside `apply(_:by:)`.
enum WhotDecision: Codable, Equatable {
    case play(card: WhotCard, calledSuit: WhotSuit?)   // calledSuit is required for a Whot, unless it is the player's last card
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
    case skipped(seats: [Int])                              // an 8's victims, in order; never the seat that played it
    case generalMarketDrawn(seats: [Int])                   // 14's effect: the seats that each took a card, in order
    case drew(seat: Int, count: Int)                        // a no-legal-play draw or a pick-penalty payoff; count is at least 1
    case marketReshuffled                                   // the market ran out and the played cards were turned over; emitted just before the draw that needed it
    case marketRanOut                                       // a card was owed and the market had none left to give: the game ends on the count
    case gameOver(winningSeat: Int)
}

struct WhotStep: Equatable {
    let event: WhotEvent
    let after: WhotTable
}

/// The whole game as plain data: seat-indexed, deterministic, and free of UI.
///
/// The one shuffle comes from `seed`, so any device can re-simulate a turn from the table it started on plus the
/// decisions that were made. 2 to 5 seats, everyone for themselves. Single round, and it always ends: the instant a
/// player empties their hand, or, once the market has been turned over as often as the game allows, the moment it
/// can't supply a card somebody has to draw. Then the lowest hand total wins.
///
/// Any field added to this type later must be Optional so older payloads still decode.
struct WhotTable: Codable, Equatable {
    enum Phase: String, Codable { case playing, gameOver }

    /// How many times a game turns its played cards over into a new market. Without a limit a game need never
    /// end: every Pick Two, Pick Three and General Market hands the played cards straight back out.
    static let marketRefills = 1

    let seed: UInt64
    let playerCount: Int              // 2...5
    var phase: Phase
    var hands: [[WhotCard]]           // per seat, 6 at deal
    var stock: [WhotCard]             // the market; draw from the end
    var discard: [WhotCard]           // played-card history, last element is the top card; empty before the first play
    var calledSuit: WhotSuit?         // the shape the pile asks for; nil before the first play, and after a Whot played as a last card
    var pendingPenalty: WhotPenalty?
    var currentSeat: Int              // whose turn it is; once the game is over, the seat whose turn ended it
    var winningSeat: Int?
    var marketRefillsLeft: Int        // turn-overs of the played cards still allowed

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
                          calledSuit: nil, pendingPenalty: nil, currentSeat: 1 % count, winningSeat: nil,
                          marketRefillsLeft: marketRefills)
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

    /// How many seats an 8 passes over: one, or two for the Star 8, and never the seat that played it. So with two
    /// at the table every 8 comes back to its player, and with three the Star 8 does.
    func skipCount(for card: WhotCard) -> Int {
        min(card.suit == .star ? 2 : 1, playerCount - 1)
    }

    /// What a card counts for when the game ends on the count: its number, and 20 for a Whot.
    static func countValue(of card: WhotCard) -> Int { card.number }

    func handTotal(forSeat seat: Int) -> Int {
        guard hands.indices.contains(seat) else { return 0 }
        return hands[seat].reduce(0) { $0 + Self.countValue(of: $1) }
    }

    /// The game was settled by counting hands (the market ran dry), not by a player going out.
    var endedOnCount: Bool {
        guard phase == .gameOver, let winner = winningSeat, hands.indices.contains(winner) else { return false }
        return !hands[winner].isEmpty
    }

    /// Who wins a count: the lowest hand total, then the fewest cards, then whoever sits soonest after `seat`,
    /// the player whose turn ran the market dry (who comes last).
    func countWinner(turnOf seat: Int) -> Int {
        var best = next(seat)
        for offset in 2...playerCount {
            let candidate = next(seat, by: offset)
            if (handTotal(forSeat: candidate), hands[candidate].count) < (handTotal(forSeat: best), hands[best].count) {
                best = candidate
            }
        }
        return best
    }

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
        self = next
        return steps
    }

    /// Re-simulates a turn (or a run of turns by the same seat: a Hold On, an 8 that comes back round). Returns nil
    /// if any decision is illegal or the result doesn't match `end` (e.g. the sender ran a different app version).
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
        let isLastCard = hands[seat].count == 1
        if card.isWhot {
            // Nothing is played on a last card, so there is no shape to name for it.
            guard calledSuit != nil || isLastCard else { throw WhotRuleError.missingCalledSuit }
        } else {
            guard calledSuit == nil else { throw WhotRuleError.unexpectedCalledSuit }
        }

        hands[seat].removeAll { $0.id == card.id }
        discard.append(card)
        self.calledSuit = card.isWhot ? calledSuit : card.suit
        let played = WhotEvent.played(seat: seat, card: card, calledSuit: calledSuit)

        // The moment a play empties the actor's hand the game ends right there, before any special effect (SPEC §0).
        if isLastCard {
            pendingPenalty = nil
            emit(played, into: &steps)
            phase = .gameOver
            winningSeat = seat
            emit(.gameOver(winningSeat: seat), into: &steps)
            return
        }

        switch card.number {
        case 1: // Hold On: the same player takes another turn
            emit(played, into: &steps)
        case 2: // Pick Two: stacks with a previously pending Pick Two, else starts fresh at 2
            let amount = (pendingPenalty?.kind == .pickTwo ? pendingPenalty!.amount : 0) + 2
            pendingPenalty = WhotPenalty(kind: .pickTwo, amount: amount)
            currentSeat = next(seat)
            emit(played, into: &steps)
        case 5: // Pick Three: same shape as Pick Two
            let amount = (pendingPenalty?.kind == .pickThree ? pendingPenalty!.amount : 0) + 3
            pendingPenalty = WhotPenalty(kind: .pickThree, amount: amount)
            currentSeat = next(seat)
            emit(played, into: &steps)
        case 8: // Suspension: the next seat misses its turn, the next two for a Star 8
            emit(played, into: &steps)
            let skipped = skipCount(for: card)
            currentSeat = next(seat, by: skipped + 1)
            emit(.skipped(seats: (1...skipped).map { next(seat, by: $0) }), into: &steps)
        case 14: // General Market: everyone else draws 1, in seat order starting after the player
            emit(played, into: &steps)
            var drawnSeats: [Int] = []
            for offset in 1..<playerCount {
                if stock.isEmpty {
                    // The seats served so far are shown taking their cards before the market changes under them.
                    if !drawnSeats.isEmpty {
                        emit(.generalMarketDrawn(seats: drawnSeats), into: &steps)
                        drawnSeats = []
                    }
                    guard refillMarket(into: &steps) else {
                        endOnCount(turnOf: seat, into: &steps)
                        return
                    }
                }
                let drawingSeat = next(seat, by: offset)
                hands[drawingSeat].append(stock.removeLast())
                drawnSeats.append(drawingSeat)
            }
            currentSeat = next(seat)
            emit(.generalMarketDrawn(seats: drawnSeats), into: &steps)
        default: // a plain match clears a penalty only in theory — it was never legal to play one while a penalty was pending
            pendingPenalty = nil
            currentSeat = next(seat)
            emit(played, into: &steps)
        }
    }

    private mutating func draw(by seat: Int, into steps: inout [WhotStep]) throws {
        guard phase == .playing else { throw WhotRuleError.wrongPhase }
        guard actor == seat else { throw WhotRuleError.notYourTurn }
        guard mustDraw(forSeat: seat) else { throw WhotRuleError.illegalDraw }

        // Every card owed is drawn: what the market holds, and the rest once the played cards have been turned over.
        var owed = drawAmount
        pendingPenalty = nil
        while owed > 0 {
            if stock.isEmpty, !refillMarket(into: &steps) {
                endOnCount(turnOf: seat, into: &steps)
                return
            }
            let count = min(owed, stock.count)
            hands[seat].append(contentsOf: stock.suffix(count))
            stock.removeLast(count)
            owed -= count
            if owed == 0 { currentSeat = next(seat) }
            emit(.drew(seat: seat, count: count), into: &steps)
        }
    }

    /// Turns every played card except the current top card over into a new market (Fisher-Yates). False, changing
    /// nothing, when it can't: the game has used its turn-overs, or nothing lies under the top card.
    /// The shuffle's seed mixes in the cards themselves rather than reusing the deal's.
    private mutating func refillMarket(into steps: inout [WhotStep]) -> Bool {
        guard stock.isEmpty, marketRefillsLeft > 0, discard.count > 1 else { return false }
        marketRefillsLeft -= 1
        let top = discard.removeLast()
        var toShuffle = discard
        let mixSeed = seed ^ UInt64(bitPattern: Int64(toShuffle.reduce(0) { $0 &+ $1.id })) &+ UInt64(toShuffle.count) &* 0x9E37_79B9_7F4A_7C15
        var rng = WhotSplitMix64(state: mixSeed)
        for i in stride(from: toShuffle.count - 1, to: 0, by: -1) {
            let j = Int(rng.next() % UInt64(i + 1))
            toShuffle.swapAt(i, j)
        }
        stock = toShuffle
        discard = [top]
        emit(.marketReshuffled, into: &steps)
        return true
    }

    /// A card is owed and the market can't supply it: the game ends there, on the count. `seat` is whose turn it was.
    private mutating func endOnCount(turnOf seat: Int, into steps: inout [WhotStep]) {
        pendingPenalty = nil
        currentSeat = seat
        emit(.marketRanOut, into: &steps)
        phase = .gameOver
        let winner = countWinner(turnOf: seat)
        winningSeat = winner
        emit(.gameOver(winningSeat: winner), into: &steps)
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
