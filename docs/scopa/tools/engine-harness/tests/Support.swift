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

func names(_ cards: [Card]) -> String { cards.map(name).joined(separator: " ") }

func sameCards(_ a: [Card], _ b: [Card]) -> Bool { a.map(\.id).sorted() == b.map(\.id).sorted() }

/// Whether `options` (capture sets) is exactly `expected` (strings), ignoring order within and between sets.
func sameOptions(_ options: [[Card]], _ expected: [String]) -> Bool {
    let a = options.map { $0.map(\.id).sorted() }.sorted { $0.lexicographicallyPrecedes($1) }
    let b = expected.map { cs($0).map(\.id).sorted() }.sorted { $0.lexicographicallyPrecedes($1) }
    return a == b
}

// MARK: - Events

func describe(_ event: ScopaEvent) -> String {
    switch event {
    case .roundBegan(let dealer, let round):          return "roundBegan(dealer \(dealer), round \(round))"
    case .trailed(let seat, let card):                return "trailed(\(seat):\(name(card)))"
    case .captured(let seat, let card, let taken, let scopa):
        return "captured(\(seat):\(name(card))x\(taken.map(name).joined(separator: ","))\(scopa ? " SCOPA" : ""))"
    case .dealt:                                      return "dealt"
    case .sweptRemaining(let seat, let cards):        return "swept(\(seat):\(cards.map(name).joined(separator: ",")))"
    case .roundScored(let result):                    return "roundScored(\(result.teams.map { String($0.total) }.joined(separator: "-")))"
    case .gameOver(let team):                         return "gameOver(\(team))"
    }
}

/// The event's name without arguments, for coverage counting.
func kind(_ event: ScopaEvent) -> String {
    String(describe(event).prefix { $0 != "(" && $0 != " " })
}

func expectEvents(_ steps: [ScopaStep], _ expected: [String], _ context: String) {
    let actual = steps.map { describe($0.event) }
    check(actual == expected, "\(context): events\n     got      \(actual)\n     expected \(expected)")
}

// MARK: - Tables

/// A table built directly from the memberwise init. Zone strings are per seat ("" = empty). Scenarios only check
/// events and rules, not card conservation (that's the fuzz's job).
func scopaTable(hands: [String], table: String = "", stock: String = "", captured: [String]? = nil, scope: [Int]? = nil,
                current: Int = 0, dealer: Int = 0, scores: [Int]? = nil, lastCapturer: Int? = nil,
                round: Int = 0, seed: UInt64 = 1, target: Int = scopaTargetScore) -> ScopaTable {
    let n = hands.count
    let teams = n == 4 ? 2 : n
    return ScopaTable(seed: seed, playerCount: n, phase: .playing, roundNumber: round, dealer: dealer, hands: hands.map(cs),
                      tableCards: cs(table), stock: cs(stock),
                      captured: (captured ?? Array(repeating: "", count: n)).map(cs),
                      scope: scope ?? Array(repeating: 0, count: n), lastCapturer: lastCapturer, currentSeat: current,
                      scores: scores ?? Array(repeating: 0, count: teams), targetScore: target, lastRound: nil, winningTeam: nil)
}

func decision(_ card: String, takes captures: String = "") -> ScopaDecision {
    ScopaDecision(card: c(card), captures: cs(captures))
}

func apply(_ table: inout ScopaTable, _ decision: ScopaDecision, by seat: Int, _ context: String) -> [ScopaStep] {
    do { return try table.apply(decision, by: seat) } catch {
        check(false, "\(context): \(describe(decision)) by seat \(seat) threw \(error)")
        return []
    }
}

func describe(_ decision: ScopaDecision) -> String {
    "\(name(decision.card)) takes [\(names(decision.captures))]"
}

/// Expects `decision` to throw `expected` and leave the table untouched.
func expectThrow(_ table: ScopaTable, _ decision: ScopaDecision, by seat: Int, _ expected: ScopaRuleError, _ context: String) {
    var copy = table
    do {
        _ = try copy.apply(decision, by: seat)
        check(false, "\(context): expected \(expected), nothing was thrown")
    } catch let error as ScopaRuleError {
        check(error == expected, "\(context): expected \(expected), got \(error)")
    } catch {
        check(false, "\(context): unexpected error \(error)")
    }
    check(copy == table, "\(context): a rejected decision changed the table")
}

// MARK: - Invariants (SPEC §2.4)

/// `final` marks the last step of a decision; mid-decision snapshots may have a momentarily empty hand before the next deal.
func checkInvariants(_ t: ScopaTable, _ context: String, final: Bool) {
    let n = t.playerCount
    check((2...4).contains(n) && t.hands.count == n && t.captured.count == n && t.scope.count == n
          && t.scores.count == t.teamCount, "\(context): a per-seat array isn't sized \(n)")

    // Card conservation: every one of the 40 cards is in exactly one place, and none is an 8, 9 or 10.
    let all = Array(t.hands.joined()) + t.tableCards + t.stock + Array(t.captured.joined())
    check(all.count == 40 && Set(all.map(\.id)).count == 40, "\(context): \(all.count) cards accounted for, \(Set(all.map(\.id)).count) distinct")
    check(Set(all.map(\.id)) == Set(scopaDeck().map(\.id)), "\(context): cards aren't the 40-card deck")
    check(all.reduce(0) { $0 + scopaValue($1) } == 220, "\(context): values sum to \(all.reduce(0) { $0 + scopaValue($1) })")
    check(t.scope.allSatisfy { $0 >= 0 } && t.scores.allSatisfy { $0 >= 0 }, "\(context): negative score")

    switch t.phase {
    case .playing:
        check(t.winningTeam == nil && t.actor == t.currentSeat, "\(context): winningTeam/actor while playing")
        if final, let actor = t.actor {
            check(!t.hands[actor].isEmpty, "\(context): actor \(actor) has no cards")
            check(t.hands[actor].allSatisfy { !t.captureOptions(for: $0).isEmpty }, "\(context): a card with no legal decision")
        }
    case .roundOver:
        check(t.actor == nil && t.winningTeam == nil, "\(context): actor/winningTeam between rounds")
        check(t.stock.isEmpty && t.hands.allSatisfy(\.isEmpty), "\(context): cards left in hands/stock at the end of a round")
    case .gameOver:
        check(t.actor == nil, "\(context): actor set after game over")
        check(t.winningTeam.map { w in t.scores[w] >= t.targetScore && t.scores.filter { $0 == t.scores[w] }.count == 1 } ?? false,
              "\(context): winner \(String(describing: t.winningTeam)) with scores \(t.scores)")
    }
}

/// Small, fast, well-mixed PRNG (Steele, Lea & Flood), local to the harness — separate from `ScopaEngine.swift`'s
/// private copy, which the harness (compiled as separate files) can't reach anyway.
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
