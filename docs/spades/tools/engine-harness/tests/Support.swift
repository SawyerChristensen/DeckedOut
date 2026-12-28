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

func name(_ bid: SpadesBid) -> String {
    switch bid {
    case .nilBid: return "nil"
    case .tricks(let n): return "\(n)"
    }
}

// MARK: - Events

func describe(_ event: SpadesEvent) -> String {
    switch event {
    case .bid(let seat, let bid):        return "bid(\(seat):\(name(bid)))"
    case .played(let seat, let card):    return "play(\(seat):\(name(card)))"
    case .trickWon(let seat, _):         return "trickWon(\(seat))"
    case .handScored:                    return "handScored"
    case .newDeal(let dealer):           return "newDeal(\(dealer))"
    case .gameWon(let team):             return "gameWon(\(team))"
    }
}

/// The event's name without arguments, for coverage counting.
func kind(_ event: SpadesEvent) -> String {
    let text = describe(event)
    return String(text.prefix { $0 != "(" })
}

func expectEvents(_ steps: [SpadesStep], _ expected: [String], _ context: String) {
    let actual = steps.map { describe($0.event) }
    check(actual == expected, "\(context): events\n     got      \(actual)\n     expected \(expected)")
}

// MARK: - Tables

/// A table built directly from the memberwise init (SPEC §2.4's peggingTable-equivalent). Cards may repeat
/// across seats; scenarios only check events and scores, not card conservation (that's the fuzz's job).
func spadesTable(seed: UInt64 = 1, handNumber: Int = 0, dealer: Int, phase: SpadesTable.Phase = .playing,
                 hands: [String], bids: [SpadesBid?] = [nil, nil, nil, nil], tricksWon: [Int] = [0, 0, 0, 0],
                 currentTrick: [Card?] = [nil, nil, nil, nil], trickLeader: Int, spadesBroken: Bool = false,
                 scores: [Int] = [0, 0], bags: [Int] = [0, 0], winningTeam: Int? = nil,
                 targetScore: Int = SpadesTable.standardTargetScore) -> SpadesTable {
    SpadesTable(seed: seed, targetScore: targetScore, handNumber: handNumber, dealer: dealer, phase: phase, hands: hands.map(cs), bids: bids,
                tricksWon: tricksWon, currentTrick: currentTrick, trickLeader: trickLeader, spadesBroken: spadesBroken,
                scores: scores, bags: bags, winningTeam: winningTeam)
}

func apply(_ table: inout SpadesTable, _ decision: SpadesDecision, by seat: Int, _ context: String) -> [SpadesStep] {
    do { return try table.apply(decision, by: seat) } catch {
        check(false, "\(context): \(decision) by seat \(seat) threw \(error)")
        return []
    }
}

func play(_ table: inout SpadesTable, _ card: String, by seat: Int, _ context: String) -> [SpadesStep] {
    apply(&table, .play(c(card)), by: seat, context)
}

func bid(_ table: inout SpadesTable, _ bid: SpadesBid, by seat: Int, _ context: String) -> [SpadesStep] {
    apply(&table, .bid(bid), by: seat, context)
}

func expectThrow(_ context: String, _ expected: SpadesRuleError, _ body: () throws -> Void) {
    do {
        try body()
        check(false, "\(context): expected \(expected), nothing was thrown")
    } catch let error as SpadesRuleError {
        check(error == expected, "\(context): expected \(expected), got \(error)")
    } catch {
        check(false, "\(context): unexpected error \(error)")
    }
}

// MARK: - Invariants (SPEC §2.4)

func checkInvariants(_ t: SpadesTable, _ context: String, event: SpadesEvent? = nil) {
    let liveCards = Array(t.hands.joined()) + t.currentTrick.compactMap { $0 }
    let ids = liveCards.map(\.id)
    check(Set(ids).count == ids.count, "\(context): a card appears twice")

    // Card conservation: every card dealt this hand is in exactly one of hands/currentTrick, or was
    // already won into a completed trick (4 cards per completed trick, no longer tracked in state).
    // `apply`'s bookkeeping overwrites every step's `after` with the fully-resolved final state *except*
    // when the step isn't last in its batch — the one case that happens is a `trickWon` on the hand's 13th
    // trick, immediately followed by `handScored`/`newDeal`: its `after` is genuinely as emitted, mid-`play`,
    // before `currentTrick` is cleared (SPEC §2.3), so the just-finished trick's 4 cards are counted in both
    // `tricksWon` and `currentTrick` for that one snapshot. Detect it directly rather than guess from shape.
    var pendingClear = false
    if case .trickWon? = event { pendingClear = t.currentTrick.allSatisfy { $0 != nil } }
    let completedTricks = t.tricksWon.reduce(0, +) - (pendingClear ? 1 : 0)
    check(ids.count == 52 - 4 * completedTricks,
          "\(context): live card count \(ids.count) doesn't match 52 - 4*\(completedTricks) tricks")
    let deckIDs = Set(SpadesTable.shuffledDeck(seed: t.seed, hand: t.handNumber).map(\.id))
    check(Set(ids).isSubset(of: deckIDs), "\(context): live cards aren't from this hand's seeded shuffle")

    check(t.hands.count == 4 && t.bids.count == 4 && t.tricksWon.count == 4 && t.currentTrick.count == 4,
          "\(context): a per-seat array isn't sized 4")
    check(completedTricks <= 13, "\(context): \(completedTricks) tricks completed this hand")
    for b in t.bids {
        if case .tricks(let n)? = b { check((1...13).contains(n), "\(context): bid \(n) out of range") }
    }
    check(t.scores.count == 2 && t.bags.count == 2, "\(context): score/bag arrays aren't sized 2")
    // The sandbag check fires at most once per hand (SPEC §2.2), so a huge single-hand overtrick count can
    // leave the remainder >= 10 until the next hand's check catches it — no fixed upper bound here.
    check(t.bags.allSatisfy { $0 >= 0 }, "\(context): bags \(t.bags) went negative")

    if t.phase == .gameOver {
        guard let winner = t.winningTeam else { check(false, "\(context): game over without a winner"); return }
        check(t.scores[winner] >= t.targetScore, "\(context): winning team under its target of \(t.targetScore)")
        check(t.scores[winner] > t.scores[1 - winner], "\(context): the winning team doesn't have the higher score")
        check(t.actor == nil, "\(context): actor set after game over")
    } else {
        check(t.winningTeam == nil, "\(context): winningTeam set without game over")
    }

    // Whoever the game waits on can actually act.
    if let actor = t.actor {
        switch t.phase {
        case .bidding: check(t.bids[actor] == nil, "\(context): bidding actor \(actor) already bid")
        case .playing: check(!t.legalPlays(forSeat: actor).isEmpty, "\(context): play actor \(actor) has no legal card")
        case .gameOver: break
        }
    }
}

/// Small, fast, well-mixed PRNG (Steele, Lea & Flood), local to the harness — separate from `SpadesEngine.swift`'s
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
