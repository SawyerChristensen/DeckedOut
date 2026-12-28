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

/// "5H - JC" → [Card?] where "-" is an empty face-down slot.
func slots(_ text: String) -> [Card?] { text.isEmpty ? [] : text.split(separator: " ").map { $0 == "-" ? nil : c(String($0)) } }

func name(_ card: Card) -> String {
    let ranks = ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
    let suits = ["S", "H", "C", "D"]
    return ranks[card.rank.rawValue] + suits[card.suit.rawValue]
}

func sameCards(_ a: [Card], _ b: [Card]) -> Bool { a.map(\.id).sorted() == b.map(\.id).sorted() }

// MARK: - Events

func describe(_ event: IdiotEvent) -> String {
    switch event {
    case .swapped(let seat, let hand, let up):        return "swapped(\(seat):\(name(hand))<>\(name(up)))"
    case .ready(let seat):                            return "ready(\(seat))"
    case .playBegan(let seat):                        return "playBegan(\(seat))"
    case .played(let seat, let cards, let zone):      return "played(\(seat):\(cards.map(name).joined(separator: ","))/\(zone.rawValue))"
    case .blindFlipped(let seat, let i, let card, let legal): return "blind(\(seat):\(i):\(name(card)):\(legal ? "ok" : "bad"))"
    case .turnedUp(let seat, let i, let card):        return "turnedUp(\(seat):\(i):\(name(card)))"
    case .drew(let seat, let count):                  return "drew(\(seat):\(count))"
    case .reset(let seat):                            return "reset(\(seat))"
    case .burned(let seat, let reason):               return "burned(\(seat):\(reason.rawValue))"
    case .pickedUp(let seat, let count):              return "pickedUp(\(seat):\(count))"
    case .finished(let seat, let place):              return "finished(\(seat):\(place))"
    case .gameOver(let idiot):                        return "gameOver(\(idiot))"
    }
}

/// The event's name without arguments, for coverage counting.
func kind(_ event: IdiotEvent) -> String {
    String(describe(event).prefix { $0 != "(" })
}

func expectEvents(_ steps: [IdiotStep], _ expected: [String], _ context: String) {
    let actual = steps.map { describe($0.event) }
    check(actual == expected, "\(context): events\n     got      \(actual)\n     expected \(expected)")
}

// MARK: - Tables

/// A table built directly from the memberwise init. Zone strings are per seat ("" = empty); face-down uses "-"
/// for a taken slot. Scenarios only check events and rules, not card conservation (that's the fuzz's job).
/// `faceUpSlots` (Vändtia) is per seat too: "0 2" puts the seat's two face-up cards on slots 0 and 2.
func idiotTable(phase: IdiotTable.Phase = .playing, hands: [String], faceUp: [String]? = nil, faceDown: [String]? = nil,
                stock: String = "", pile: String = "", current: Int = 0, ready: [Bool]? = nil,
                finishOrder: [Int] = [], variant: IdiotVariant? = nil, faceUpSlots: [String]? = nil) -> IdiotTable {
    let n = hands.count
    return IdiotTable(seed: 1, playerCount: n, phase: phase, hands: hands.map(cs),
                      faceUp: (faceUp ?? Array(repeating: "", count: n)).map(cs),
                      faceDown: (faceDown ?? Array(repeating: "", count: n)).map(slots),
                      stock: cs(stock), pile: cs(pile), ready: ready ?? Array(repeating: phase != .swapping, count: n),
                      currentSeat: current, finishOrder: finishOrder, idiotSeat: nil, variant: variant,
                      faceUpSlots: faceUpSlots?.map { $0.split(separator: " ").map { Int($0)! } })
}

func apply(_ table: inout IdiotTable, _ decision: IdiotDecision, by seat: Int, _ context: String) -> [IdiotStep] {
    do { return try table.apply(decision, by: seat) } catch {
        check(false, "\(context): \(decision) by seat \(seat) threw \(error)")
        return []
    }
}

func play(_ table: inout IdiotTable, _ cards: String, by seat: Int, _ context: String) -> [IdiotStep] {
    apply(&table, .play(cs(cards)), by: seat, context)
}

/// Expects `decision` to throw `expected` and leave the table untouched.
func expectThrow(_ table: IdiotTable, _ decision: IdiotDecision, by seat: Int, _ expected: IdiotRuleError, _ context: String) {
    var copy = table
    do {
        _ = try copy.apply(decision, by: seat)
        check(false, "\(context): expected \(expected), nothing was thrown")
    } catch let error as IdiotRuleError {
        check(error == expected, "\(context): expected \(expected), got \(error)")
    } catch {
        check(false, "\(context): unexpected error \(error)")
    }
    check(copy == table, "\(context): a rejected decision changed the table")
}

// MARK: - Invariants (SPEC §2.4)

/// `burned` is every card that has left the game so far. `final` marks the last step of a decision, the only
/// snapshot where `currentSeat` is already settled (the mid-decision ones still name the seat that just acted).
func checkInvariants(_ t: IdiotTable, burned: [Card], _ context: String, final: Bool) {
    let n = t.playerCount
    check((2...5).contains(n) && t.hands.count == n && t.faceUp.count == n && t.faceDown.count == n && t.ready.count == n,
          "\(context): a per-seat array isn't sized \(n)")

    // Card conservation: every one of the 52 cards is in exactly one place.
    let live = Array(t.hands.joined()) + Array(t.faceUp.joined()) + t.faceDown.joined().compactMap { $0 } + t.stock + t.pile
    let ids = (live + burned).map(\.id)
    check(ids.count == 52 && Set(ids).count == 52, "\(context): \(ids.count) cards accounted for, \(Set(ids).count) distinct")
    check(Set(ids) == Set(IdiotTable.shuffledDeck(seed: t.seed).map(\.id)), "\(context): cards aren't the seeded deck")
    check(t.faceDown.allSatisfy { $0.count == 3 } && t.faceUp.allSatisfy { $0.count <= 3 }, "\(context): zone sizes")

    // At rest (the last step of a decision) the pile never holds a 10 or four of a kind on top; mid-decision
    // snapshots legitimately show the card that is about to burn it. A table at rest is also what a message
    // carries, so it must pass the payload's own check.
    if final {
        check(t.isWellFormed, "\(context): a table at rest isn't well formed")
        check(!t.pile.contains { $0.rank == .ten }, "\(context): a 10 rests on the pile")
        if t.pile.count >= 4, let top = t.pile.last?.rank {
            check(!t.pile.suffix(4).allSatisfy { $0.rank == top }, "\(context): four of a kind rests on the pile")
        }
    }
    // Vändtia: `faceUpSlots` runs parallel to `faceUp`, no two face-up cards share a slot, and at rest every face-down
    // card still in play has a face-up card on it (so nothing is ever played blind); mid-decision, a `.played` snapshot
    // legitimately shows the bare card its `.turnedUp` is about to turn. Idiot has no slots at all.
    if t.rules.turnsUpCoveredCards {
        if let slots = t.faceUpSlots, slots.count == n {
            for seat in 0..<n {
                check(slots[seat].count == t.faceUp[seat].count && Set(slots[seat]).count == slots[seat].count
                      && slots[seat].allSatisfy { (0...2).contains($0) }, "\(context): seat \(seat) faceUpSlots \(slots[seat]) vs \(t.faceUp[seat].count) face-up")
                guard final else { continue }
                for slot in 0..<3 where t.faceDown[seat][slot] != nil {
                    check(slots[seat].contains(slot), "\(context): seat \(seat) face-down slot \(slot) has nothing on it")
                }
                check(t.zoneInPlay(forSeat: seat) != .faceDown, "\(context): seat \(seat) would play blind in Vändtia")
            }
        } else {
            check(false, "\(context): Vändtia table without per-seat faceUpSlots")
        }
    } else {
        check(t.faceUpSlots == nil, "\(context): faceUpSlots on an Idiot table")
    }

    check(Set(t.finishOrder).count == t.finishOrder.count, "\(context): duplicate in finishOrder")
    for seat in t.finishOrder where t.phase != .gameOver || seat != t.idiotSeat {
        check(t.isOut(seat), "\(context): seat \(seat) is in finishOrder but still has cards")
    }

    switch t.phase {
    case .swapping:
        check(t.pile.isEmpty && t.finishOrder.isEmpty && burned.isEmpty, "\(context): pile/finishOrder/burned while swapping")
        check(t.stock.count == 52 - 9 * n, "\(context): stock \(t.stock.count) while swapping")
        check(t.hands.allSatisfy { $0.count == 3 } && t.faceUp.allSatisfy { $0.count == 3 }
              && t.faceDown.allSatisfy { $0.allSatisfy { $0 != nil } }, "\(context): zone sizes changed in the swap phase")
        check(t.actor == t.ready.firstIndex(of: false), "\(context): swap actor")
    case .playing:
        check(t.ready.allSatisfy { $0 }, "\(context): playing before everyone was ready")
        if final, let actor = t.actor {
            check(!t.isOut(actor), "\(context): actor \(actor) is out")
            check(t.zoneInPlay(forSeat: actor) != nil, "\(context): actor \(actor) has no zone")
            check(!t.legalCards(forSeat: actor).isEmpty || t.mustPickUp(forSeat: actor) || t.zoneInPlay(forSeat: actor) == .faceDown,
                  "\(context): actor \(actor) has no legal decision")
            check(t.idiotSeat == nil, "\(context): idiotSeat set while playing")
            check((0..<n).filter { !t.isOut($0) }.count >= 2, "\(context): playing with fewer than 2 seats left")
        }
    case .gameOver:
        let left = (0..<n).filter { !t.isOut($0) }
        check(left.count == 1 && t.idiotSeat == left.first, "\(context): idiot \(String(describing: t.idiotSeat)) vs seats with cards \(left)")
        check(t.finishOrder.count == n && t.finishOrder.last == t.idiotSeat, "\(context): finishOrder \(t.finishOrder)")
        check(t.actor == nil, "\(context): actor set after game over")
    }
}

/// Small, fast, well-mixed PRNG (Steele, Lea & Flood), local to the harness — separate from `IdiotEngine.swift`'s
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
