import Foundation

var failures = 0
var checks = 0

func check(_ condition: @autoclosure () -> Bool, _ message: @autoclosure () -> String) {
    checks += 1
    guard !condition() else { return }
    failures += 1
    if failures <= 60 { print("FAIL: \(message())") }
}

// MARK: - Cards

/// "5H", "10D", "JC", "AS" → Card. Suits: S H C D.
func c(_ text: String) -> Card {
    let suits: [Character: Suit] = ["S": .spades, "H": .hearts, "C": .clubs, "D": .diamonds]
    let ranks: [String: Rank] = ["A": .ace, "2": .two, "3": .three, "4": .four, "5": .five, "6": .six, "7": .seven,
                                 "8": .eight, "9": .nine, "10": .ten, "J": .jack, "Q": .queen, "K": .king]
    guard let suit = suits[text.last!], let rank = ranks[String(text.dropLast())] else { fatalError("bad card \(text)") }
    return Card(suit: suit, rank: rank)
}

/// "5H 10D JC" → [Card]; "" → [].
func cs(_ text: String) -> [Card] { text.isEmpty ? [] : text.split(separator: " ").map { c(String($0)) } }

func name(_ card: Card) -> String {
    let ranks = ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
    let suits = ["S", "H", "C", "D"]
    return ranks[card.rank.rawValue] + suits[card.suit.rawValue]
}

func sameCards(_ a: [Card], _ b: [Card]) -> Bool { a.map(\.id).sorted() == b.map(\.id).sorted() }

// MARK: - Events

func describe(_ event: HeartsEvent) -> String {
    switch event {
    case .passed(let seat):              return "passed(\(seat))"
    case .exchanged:                     return "exchanged"
    case .played(let seat, let card):    return "play(\(seat):\(name(card)))"
    case .trickWon(let seat, _, _):      return "trickWon(\(seat))"
    case .handScored:                    return "handScored"
    case .newDeal(let dealer):           return "newDeal(\(dealer))"
    case .gameWon(let seat):             return "gameWon(\(seat))"
    }
}

/// The event's name without arguments, for coverage counting.
func kind(_ event: HeartsEvent) -> String {
    let text = describe(event)
    return String(text.prefix { $0 != "(" })
}

func expectEvents(_ steps: [HeartsStep], _ expected: [String], _ context: String) {
    let actual = steps.map { describe($0.event) }
    check(actual == expected, "\(context): events\n     got      \(actual)\n     expected \(expected)")
}

// MARK: - Tables

/// A table built directly from the memberwise init. Cards may repeat across seats and hands may be short;
/// scenarios only check events and scores, not card conservation (that's the fuzz's job).
func heartsTable(seed: UInt64 = 1, handNumber: Int = 0, dealer: Int = 0, phase: HeartsTable.Phase = .playing,
                 hands: [String], passes: [[Card]?] = [nil, nil, nil, nil], receivedCards: [[Card]] = [[], [], [], []],
                 currentTrick: [Card?] = [nil, nil, nil, nil], trickLeader: Int, trickNumber: Int = 1,
                 heartsBroken: Bool = false, handPoints: [Int] = [0, 0, 0, 0], scores: [Int] = [0, 0, 0, 0],
                 winningSeat: Int? = nil) -> HeartsTable {
    HeartsTable(seed: seed, handNumber: handNumber, dealer: dealer, phase: phase, hands: hands.map(cs), passes: passes,
                receivedCards: receivedCards, currentTrick: currentTrick, trickLeader: trickLeader, trickNumber: trickNumber,
                heartsBroken: heartsBroken, handPoints: handPoints, scores: scores, winningSeat: winningSeat)
}

func apply(_ table: inout HeartsTable, _ decision: HeartsDecision, by seat: Int, _ context: String) -> [HeartsStep] {
    do { return try table.apply(decision, by: seat) } catch {
        check(false, "\(context): \(decision) by seat \(seat) threw \(error)")
        return []
    }
}

func play(_ table: inout HeartsTable, _ card: String, by seat: Int, _ context: String) -> [HeartsStep] {
    apply(&table, .play(c(card)), by: seat, context)
}

func pass(_ table: inout HeartsTable, _ cards: [Card], by seat: Int, _ context: String) -> [HeartsStep] {
    apply(&table, .pass(cards), by: seat, context)
}

func expectThrow(_ context: String, _ expected: HeartsRuleError, _ body: () throws -> Void) {
    do {
        try body()
        check(false, "\(context): expected \(expected), nothing was thrown")
    } catch let error as HeartsRuleError {
        check(error == expected, "\(context): expected \(expected), got \(error)")
    } catch {
        check(false, "\(context): unexpected error \(error)")
    }
}

// MARK: - Invariants (SPEC §2.4)

func checkInvariants(_ t: HeartsTable, _ context: String, event: HeartsEvent? = nil) {
    check(t.hands.count == 4 && t.passes.count == 4 && t.receivedCards.count == 4 && t.currentTrick.count == 4
          && t.handPoints.count == 4 && t.scores.count == 4, "\(context): a per-seat array isn't sized 4")

    // Card conservation. Passed cards stay in `hands` until the exchange (`passes` is a copy), so `hands` alone
    // holds all 52 while passing. In play, every card is in a hand, the current trick, or a completed trick
    // (4 cards each, no longer tracked in state). A `trickWon` that's followed by `handScored`/`newDeal` (the
    // hand's 13th trick) snapshots `after` before `currentTrick` is cleared, so detect that one case directly.
    let liveCards = Array(t.hands.joined()) + t.currentTrick.compactMap { $0 }
    let ids = liveCards.map(\.id)
    check(Set(ids).count == ids.count, "\(context): a card appears twice")
    var pendingClear = false
    if case .trickWon? = event { pendingClear = t.currentTrick.allSatisfy { $0 != nil } }
    let completedTricks = t.trickNumber - (pendingClear ? 1 : 0)
    check((0...13).contains(t.trickNumber), "\(context): trickNumber \(t.trickNumber)")
    check(ids.count == 52 - 4 * completedTricks, "\(context): live card count \(ids.count) doesn't match 52 - 4*\(completedTricks) tricks")
    let deckIDs = Set(HeartsTable.shuffledDeck(seed: t.seed, hand: t.handNumber).map(\.id))
    check(Set(ids).isSubset(of: deckIDs), "\(context): live cards aren't from this hand's seeded shuffle")

    // Points: everything not still live has been captured (a hand's 26 points, 0 after the deal).
    let livePoints = liveCards.reduce(0) { $0 + HeartsTable.pointValue(of: $1) }
    let pendingTrickPoints = pendingClear ? t.currentTrick.compactMap { $0 }.reduce(0) { $0 + HeartsTable.pointValue(of: $1) } : 0
    check(t.handPoints.reduce(0, +) == 26 - livePoints + pendingTrickPoints, "\(context): handPoints \(t.handPoints) don't match the captured cards")

    switch t.phase {
    case .passing:
        check(t.passDirection != .hold, "\(context): passing phase on a hold hand")
        check(t.hands.allSatisfy { $0.count == 13 }, "\(context): hand sizes \(t.hands.map(\.count)) while passing")
        check(t.receivedCards.allSatisfy { $0.isEmpty }, "\(context): receivedCards set before the exchange")
        check(t.trickNumber == 0 && t.currentTrick.allSatisfy { $0 == nil }, "\(context): trick state while passing")
        for seat in 0..<4 {
            if let cards = t.passes[seat] {
                check(cards.count == 3 && cards.allSatisfy({ t.hands[seat].contains($0) }), "\(context): seat \(seat)'s pass isn't 3 cards from its hand")
            }
        }
    case .playing:
        check(t.passes.allSatisfy { $0 == nil }, "\(context): passes left over during play")
        if t.passDirection == .hold { check(t.receivedCards.allSatisfy { $0.isEmpty }, "\(context): received cards on a hold hand") }
        else { check(t.receivedCards.allSatisfy { $0.count == 3 }, "\(context): receivedCards \(t.receivedCards.map(\.count)) after the exchange") }
    case .gameOver:
        guard let winner = t.winningSeat else { check(false, "\(context): game over without a winner"); return }
        check(t.scores.max()! >= HeartsTable.winningScore, "\(context): game over with nobody at 100")
        check(t.scores.filter { $0 == t.scores.min()! }.count == 1 && t.scores[winner] == t.scores.min()!, "\(context): winner isn't the unique lowest")
        check(t.actor == nil, "\(context): actor set after game over")
    }
    if t.phase != .gameOver { check(t.winningSeat == nil, "\(context): winningSeat set without game over") }

    // Whoever the game waits on can actually act.
    if let actor = t.actor, t.phase == .playing {
        check(!t.legalPlays(forSeat: actor).isEmpty, "\(context): play actor \(actor) has no legal card")
    }
}

/// Small, fast, well-mixed PRNG (Steele, Lea & Flood), local to the harness — separate from `HeartsEngine.swift`'s
/// file-private copy, which the harness (compiled as separate files) can't reach anyway.
struct HarnessRNG: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
