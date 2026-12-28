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

/// "5H", "10D", "JC", "AS" → YanivCard. Suits: S H C D. "X1"/"X2" → the two jokers (ids 52/53).
func yc(_ text: String) -> YanivCard {
    if text == "X1" { return YanivCard(id: 52) }
    if text == "X2" { return YanivCard(id: 53) }
    let suits: [Character: Suit] = ["S": .spades, "H": .hearts, "C": .clubs, "D": .diamonds]
    let ranks: [String: Rank] = ["A": .ace, "2": .two, "3": .three, "4": .four, "5": .five, "6": .six, "7": .seven,
                                 "8": .eight, "9": .nine, "10": .ten, "J": .jack, "Q": .queen, "K": .king]
    guard let suit = suits[text.last!], let rank = ranks[String(text.dropLast())] else { fatalError("bad card \(text)") }
    return YanivCard(id: suit.rawValue * 13 + rank.rawValue)
}

/// "5H 10D JC" → [YanivCard]; "" → [].
func ycs(_ text: String) -> [YanivCard] { text.isEmpty ? [] : text.split(separator: " ").map { yc(String($0)) } }

func name(_ card: YanivCard) -> String {
    if card.isJoker { return card.id == 52 ? "X1" : "X2" }
    let ranks = ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
    let suits = ["S", "H", "C", "D"]
    let real = card.card!
    return ranks[real.rank.rawValue] + suits[real.suit.rawValue]
}

func names(_ cards: [YanivCard]) -> String { cards.map(name).joined(separator: " ") }

func sameCards(_ a: [YanivCard], _ b: [YanivCard]) -> Bool { a.map(\.id).sorted() == b.map(\.id).sorted() }

// MARK: - Events

func describe(_ event: YanivEvent) -> String {
    switch event {
    case .roundBegan(let round, let seat):          return "roundBegan(round \(round), seat \(seat))"
    case .discarded(let seat, let cards):           return "discarded(\(seat):\(names(cards)))"
    case .drew(let seat, let source, let card):     return "drew(\(seat):\(source) \(name(card)))"
    case .stockReshuffled:                          return "stockReshuffled"
    case .roundScored(let result):                  return "roundScored(caller \(result.callerSeat)\(result.isAsaf ? " ASAF" : ""))"
    case .gameOver(let winner):                     return "gameOver(\(String(describing: winner)))"
    }
}

/// The event's name without arguments, for coverage counting.
func kind(_ event: YanivEvent) -> String {
    String(describe(event).prefix { $0 != "(" })
}

func expectEvents(_ steps: [YanivStep], _ expected: [String], _ context: String) {
    let actual = steps.map { describe($0.event) }
    check(actual == expected, "\(context): events\n     got      \(actual)\n     expected \(expected)")
}

// MARK: - Tables

/// A table built directly from the memberwise init. Hand strings are per seat ("" = empty/eliminated). Scenarios
/// only check events and rules, not card conservation across the full 54-card deck (that's the fuzz's job).
func yanivTable(hands: [String], active: [Bool]? = nil, stock: String = "", discard: String, lastPlayCount: Int = 1,
                scores: [Int]? = nil, current: Int = 0, round: Int = 0, seed: UInt64 = 1, rules: YanivRules = .standard) -> YanivTable {
    let n = hands.count
    return YanivTable(seed: seed, rules: rules, playerCount: n, activeSeats: active ?? Array(repeating: true, count: n),
                      scores: scores ?? Array(repeating: 0, count: n), roundNumber: round, phase: .playing,
                      hands: hands.map(ycs), stock: ycs(stock), discardPile: ycs(discard), lastPlayCount: lastPlayCount,
                      currentSeat: current, winningSeat: nil)
}

func discardAndDraw(_ discard: String, _ source: YanivDrawSource) -> YanivDecision {
    .discardAndDraw(discard: ycs(discard), source: source)
}

func apply(_ table: inout YanivTable, _ decision: YanivDecision, by seat: Int, _ context: String) -> [YanivStep] {
    do { return try table.apply(decision, by: seat) } catch {
        check(false, "\(context): decision by seat \(seat) threw \(error)")
        return []
    }
}

func describe(_ decision: YanivDecision) -> String {
    decision.isYanivCall ? "Yaniv!" : "discard [\(names(decision.discard))] draw \(String(describing: decision.source))"
}

/// Expects `decision` to throw `expected` and leave the table untouched.
func expectThrow(_ table: YanivTable, _ decision: YanivDecision, by seat: Int, _ expected: YanivRuleError, _ context: String) {
    var copy = table
    do {
        _ = try copy.apply(decision, by: seat)
        check(false, "\(context): expected \(expected), nothing was thrown")
    } catch let error as YanivRuleError {
        check(error == expected, "\(context): expected \(expected), got \(error)")
    } catch {
        check(false, "\(context): unexpected error \(error)")
    }
    check(copy == table, "\(context): a rejected decision changed the table")
}

// MARK: - Invariants (SPEC §2.5)

/// `final` marks the last step of a decision; mid-decision snapshots may momentarily disagree with a fully-settled table.
func checkInvariants(_ t: YanivTable, _ context: String, final: Bool) {
    let n = t.playerCount
    check((2...5).contains(n) && t.hands.count == n && t.activeSeats.count == n && t.scores.count == n,
          "\(context): a per-seat array isn't sized \(n)")

    // Card conservation: every one of the 54 cards is in exactly one place.
    let all = Array(t.hands.joined()) + t.stock + t.discardPile
    check(all.count == 54 && Set(all.map(\.id)).count == 54, "\(context): \(all.count) cards accounted for, \(Set(all.map(\.id)).count) distinct")
    check(Set(all.map(\.id)) == Set(0..<54), "\(context): cards aren't the 54-card deck")

    check(t.lastPlayCount >= 1 && t.lastPlayCount <= t.discardPile.count, "\(context): lastPlayCount \(t.lastPlayCount) vs \(t.discardPile.count)")

    switch t.phase {
    case .playing:
        check(t.winningSeat == nil, "\(context): winningSeat set while playing")
        check(t.actor == t.currentSeat, "\(context): actor/currentSeat mismatch")
        // A `.roundScored` snapshot can momentarily leave currentSeat pointing at a caller just eliminated by
        // their own Asaf penalty — newRound() hasn't run yet to pick the next round's starter. Only the fully-
        // settled (`final`) snapshot must have an active actor.
        if final {
            // The stock never rests empty while cards lie buried under the current play.
            check(!t.stock.isEmpty || t.discardPile.count == t.lastPlayCount, "\(context): the stock rests empty with \(t.discardPile.count - t.lastPlayCount) buried cards")
            check(t.activeSeats[t.currentSeat], "\(context): currentSeat \(t.currentSeat) isn't active")
            if let actor = t.actor, let lowest = t.hands[actor].min(by: { $0.pointValue < $1.pointValue }) {
                check(!t.hands[actor].isEmpty, "\(context): actor \(actor) has no cards")
                check(YanivTable.isValidCombo([lowest]), "\(context): actor's lowest card isn't a legal discard")
            }
        }
    case .gameOver:
        check(t.actor == nil, "\(context): actor set after game over")
        let survivors = (0..<n).filter { t.activeSeats[$0] }
        check(survivors.count <= 1, "\(context): game over with \(survivors.count) active seats")
        check(t.winningSeat == survivors.first, "\(context): winningSeat \(String(describing: t.winningSeat)) vs survivors \(survivors)")
    }
    // A table at rest is one the payload's own check accepts: one that isn't could never be sent on.
    if final { check(t.isWellFormed, "\(context): a resting table isn't well formed") }
}

/// Small, fast, well-mixed PRNG (Steele, Lea & Flood), local to the harness — separate from `YanivEngine.swift`'s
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
