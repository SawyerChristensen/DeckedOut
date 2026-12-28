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

/// The (first) canonical card with this suit + number. For a Whot card use `whot(_:)` instead, since all 5 read
/// the same suit/number and only differ by id.
func wc(_ suit: WhotSuit, _ number: Int) -> WhotCard {
    WhotCard.canonicalDeck.first { $0.suit == suit && $0.number == number }!
}

/// One of the 5 identical Whot(20) cards, by index 0...4 (canonical ids 49...53).
func whot(_ index: Int = 0) -> WhotCard { WhotCard.canonicalDeck[49 + index] }

private let suitLetters: [WhotSuit: String] = [.circle: "C", .triangle: "T", .cross: "X", .square: "Q", .star: "R"]

func name(_ card: WhotCard) -> String {
    guard let suit = card.suit else { return "W\(card.id - 49)" }
    return "\(suitLetters[suit]!)\(card.number)"
}

func names(_ cards: [WhotCard]) -> String { cards.map(name).joined(separator: " ") }

func sameCards(_ a: [WhotCard], _ b: [WhotCard]) -> Bool { a.map(\.id).sorted() == b.map(\.id).sorted() }

// MARK: - Decisions and events

func describe(_ decision: WhotDecision) -> String {
    switch decision {
    case .play(let card, let calledSuit): return "play(\(name(card))\(calledSuit.map { ", call \($0)" } ?? ""))"
    case .draw:                           return "draw"
    }
}

func describe(_ event: WhotEvent) -> String {
    switch event {
    case .dealt:                                     return "dealt"
    case .played(let seat, let card, let calledSuit): return "played(\(seat):\(name(card))\(calledSuit.map { "->\($0)" } ?? ""))"
    case .skipped(let seats):                         return "skipped(\(seats))"
    case .generalMarketDrawn(let seats):              return "generalMarketDrawn(\(seats))"
    case .drew(let seat, let count):                  return "drew(\(seat):\(count))"
    case .marketReshuffled:                           return "marketReshuffled"
    case .marketRanOut:                               return "marketRanOut"
    case .gameOver(let winningSeat):                  return "gameOver(\(winningSeat))"
    }
}

/// The event's name without arguments, for coverage counting.
func kind(_ event: WhotEvent) -> String {
    String(describe(event).prefix { $0 != "(" })
}

func expectEvents(_ steps: [WhotStep], _ expected: [String], _ context: String) {
    let actual = steps.map { describe($0.event) }
    check(actual == expected, "\(context): events\n     got      \(actual)\n     expected \(expected)")
}

// MARK: - Tables

/// A table built directly from the memberwise init, for scenarios that don't need a full deal.
func whotTable(hands: [[WhotCard]], stock: [WhotCard] = [], discard: [WhotCard] = [], calledSuit: WhotSuit? = nil,
               pendingPenalty: WhotPenalty? = nil, current: Int = 0, winningSeat: Int? = nil, seed: UInt64 = 1,
               refillsLeft: Int = WhotTable.marketRefills) -> WhotTable {
    WhotTable(seed: seed, playerCount: hands.count, phase: winningSeat == nil ? .playing : .gameOver, hands: hands,
              stock: stock, discard: discard, calledSuit: calledSuit, pendingPenalty: pendingPenalty,
              currentSeat: current, winningSeat: winningSeat, marketRefillsLeft: refillsLeft)
}

/// A table late in a game: every card not in `hands` or `stock` has been played, with `top` as the last of them.
func lateTable(hands: [[WhotCard]], stock: [WhotCard] = [], top: WhotCard, calledSuit: WhotSuit? = nil,
               pendingPenalty: WhotPenalty? = nil, current: Int = 0, refillsLeft: Int = WhotTable.marketRefills) -> WhotTable {
    let used = Set(hands.joined().map(\.id) + stock.map(\.id) + [top.id])
    let played = WhotCard.canonicalDeck.filter { !used.contains($0.id) } + [top]
    return whotTable(hands: hands, stock: stock, discard: played, calledSuit: calledSuit ?? top.suit, pendingPenalty: pendingPenalty,
                     current: current, refillsLeft: refillsLeft)
}

/// A table where every card not dealt into `hands` or already `discard`ed sits in stock — so scenarios that
/// don't care about the exact stock contents still conserve all 54 cards without hand-picking filler.
func table(hands: [[WhotCard]], discard: [WhotCard], calledSuit: WhotSuit? = nil, pendingPenalty: WhotPenalty? = nil,
           current: Int = 0, winningSeat: Int? = nil, seed: UInt64 = 1) -> WhotTable {
    let used = Set(hands.joined().map(\.id) + discard.map(\.id))
    let stock = WhotCard.canonicalDeck.filter { !used.contains($0.id) }
    return whotTable(hands: hands, stock: stock, discard: discard, calledSuit: calledSuit, pendingPenalty: pendingPenalty,
                      current: current, winningSeat: winningSeat, seed: seed)
}

func apply(_ table: inout WhotTable, _ decision: WhotDecision, by seat: Int, _ context: String) -> [WhotStep] {
    do { return try table.apply(decision, by: seat) } catch {
        check(false, "\(context): \(describe(decision)) by seat \(seat) threw \(error)")
        return []
    }
}

/// Expects `decision` to throw `expected` and leave the table untouched.
func expectThrow(_ table: WhotTable, _ decision: WhotDecision, by seat: Int, _ expected: WhotRuleError, _ context: String) {
    var copy = table
    do {
        _ = try copy.apply(decision, by: seat)
        check(false, "\(context): expected \(expected), nothing was thrown")
    } catch let error as WhotRuleError {
        check(error == expected, "\(context): expected \(expected), got \(error)")
    } catch {
        check(false, "\(context): unexpected error \(error)")
    }
    check(copy == table, "\(context): a rejected decision changed the table")
}

// MARK: - Invariants (SPEC §2.5)

/// `final` marks the last step of a decision; mid-decision snapshots (e.g. between a Suspension's card and its
/// skip, or a last card and the game ending on it) aren't held to the "actor has a decision" check or to the
/// payload's own `isWellFormed`, which every resting table must pass.
func checkInvariants(_ t: WhotTable, _ context: String, final: Bool) {
    if final { check(t.isWellFormed, "\(context): a resting table isn't well formed") }
    check((0...WhotTable.marketRefills).contains(t.marketRefillsLeft), "\(context): \(t.marketRefillsLeft) market refills left")
    check((2...5).contains(t.playerCount) && t.hands.count == t.playerCount, "\(context): playerCount/hands mismatch")

    let all = Array(t.hands.joined()) + t.stock + t.discard
    check(all.count == 54, "\(context): \(all.count) cards accounted for, expected 54")
    check(Set(all.map(\.id)).count == 54, "\(context): duplicate card ids")
    check(Set(all.map(\.id)) == Set(0..<54), "\(context): ids aren't exactly 0...53")

    if let penalty = t.pendingPenalty {
        let unit = penalty.kind == .pickTwo ? 2 : 3
        check(penalty.amount > 0 && penalty.amount % unit == 0, "\(context): pending penalty \(penalty) isn't a positive multiple of \(unit)")
    }

    switch t.phase {
    case .playing:
        check(t.winningSeat == nil, "\(context): winningSeat set while still playing")
        if final, let actor = t.actor {
            check(!t.legalPlays(forSeat: actor).isEmpty || t.mustDraw(forSeat: actor),
                  "\(context): actor \(actor) has neither a legal play nor must-draw")
        }
    case .gameOver:
        check(t.actor == nil, "\(context): actor set after game over")
        check(t.pendingPenalty == nil, "\(context): pending penalty still set after game over")
        if let winner = t.winningSeat {
            if t.endedOnCount {
                // Nobody went out: the market had nothing left to give, and nobody beats the winner's count.
                check(t.stock.isEmpty, "\(context): ended on the count with \(t.stock.count) cards in the market")
                check(t.hands.allSatisfy { !$0.isEmpty }, "\(context): ended on the count with an empty hand at the table")
                let best = (t.handTotal(forSeat: winner), t.hands[winner].count)
                check((0..<t.playerCount).allSatisfy { best <= (t.handTotal(forSeat: $0), t.hands[$0].count) },
                      "\(context): seat \(winner) won the count without the lowest hand")
            } else {
                check(t.hands[winner].isEmpty, "\(context): winningSeat \(winner) doesn't have an empty hand")
            }
        } else {
            check(false, "\(context): game over with no winningSeat")
        }
    }
}

/// Small, fast, well-mixed PRNG (Steele, Lea & Flood), local to the harness — separate from `WhotEngine.swift`'s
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
