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

/// "9H", "10D", "JC", "AS" → Card. Suits: S H C D.
func c(_ text: String) -> Card {
    let suits: [Character: Suit] = ["S": .spades, "H": .hearts, "C": .clubs, "D": .diamonds]
    let ranks: [String: Rank] = ["A": .ace, "9": .nine, "10": .ten, "J": .jack, "Q": .queen, "K": .king]
    guard let suit = suits[text.last!], let rank = ranks[String(text.dropLast())] else { fatalError("bad card \(text)") }
    return Card(suit: suit, rank: rank)
}

/// "9H 10D JC" → [Card]; "" → [].
func cs(_ text: String) -> [Card] { text.isEmpty ? [] : text.split(separator: " ").map { c(String($0)) } }

func name(_ card: Card) -> String {
    let ranks = ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
    let suits = ["S", "H", "C", "D"]
    return ranks[card.rank.rawValue] + suits[card.suit.rawValue]
}

func suitLetter(_ suit: Suit) -> String { ["S", "H", "C", "D"][suit.rawValue] }

func sameCards(_ a: [Card], _ b: [Card]) -> Bool { a.map(\.id).sorted() == b.map(\.id).sorted() }

// MARK: - Events

func describe(_ event: EuchreEvent) -> String {
    switch event {
    case .passed(let seat):                          return "passed(\(seat))"
    case .called(let seat, let suit, let alone, let round):
        return "called(\(seat):\(suitLetter(suit)):\(alone ? "alone" : "team"):r\(round))"
    case .upCardTurnedDown:                          return "upCardTurnedDown"
    case .pickedUp(let seat, let card):              return "pickedUp(\(seat):\(name(card)))"
    case .discarded(let seat):                       return "discarded(\(seat))"
    case .thrownIn:                                  return "thrownIn"
    case .played(let seat, let card):                return "play(\(seat):\(name(card)))"
    case .trickWon(let seat, _):                     return "trickWon(\(seat))"
    case .handScored:                                return "handScored"
    case .newDeal(let dealer):                       return "newDeal(\(dealer))"
    case .gameWon(let team):                         return "gameWon(\(team))"
    }
}

/// The event's name without arguments, for coverage counting.
func kind(_ event: EuchreEvent) -> String {
    let text = describe(event)
    return String(text.prefix { $0 != "(" })
}

func expectEvents(_ steps: [EuchreStep], _ expected: [String], _ context: String) {
    let actual = steps.map { describe($0.event) }
    check(actual == expected, "\(context): events\n     got      \(actual)\n     expected \(expected)")
}

// MARK: - Tables

/// A table built directly from the memberwise init. Cards may repeat across seats; scenarios only check
/// events, phases and scores, not card conservation (that's the fuzz's job).
func euchreTable(seed: UInt64 = 1, targetScore: Int = EuchreTable.winningScore, handNumber: Int = 0, dealer: Int,
                 phase: EuchreTable.Phase = .playing, hands: [String] = ["", "", "", ""], upCard: String? = nil,
                 pickedUp: String? = nil, kitty: String = "9C 10C QC",
                 passesThisRound: Int = 0, trump: Suit? = nil, maker: Int? = nil, alone: Bool = false,
                 currentTrick: [Card?] = [nil, nil, nil, nil], trickLeader: Int, tricksWon: [Int] = [0, 0, 0, 0],
                 scores: [Int] = [0, 0], winningTeam: Int? = nil) -> EuchreTable {
    EuchreTable(seed: seed, targetScore: targetScore, handNumber: handNumber, dealer: dealer, phase: phase, hands: hands.map(cs),
                upCard: upCard.map(c), pickedUp: pickedUp.map(c), kitty: cs(kitty), passesThisRound: passesThisRound, trump: trump, maker: maker,
                alone: alone, currentTrick: currentTrick, trickLeader: trickLeader, tricksWon: tricksWon,
                scores: scores, winningTeam: winningTeam)
}

func apply(_ table: inout EuchreTable, _ decision: EuchreDecision, by seat: Int, _ context: String) -> [EuchreStep] {
    do { return try table.apply(decision, by: seat) } catch {
        check(false, "\(context): \(decision) by seat \(seat) threw \(error)")
        return []
    }
}

func play(_ table: inout EuchreTable, _ card: String, by seat: Int, _ context: String) -> [EuchreStep] {
    apply(&table, .play(c(card)), by: seat, context)
}

func pass(_ table: inout EuchreTable, by seat: Int, _ context: String) -> [EuchreStep] {
    apply(&table, .pass, by: seat, context)
}

func call(_ table: inout EuchreTable, _ suit: Suit, alone: Bool = false, by seat: Int, _ context: String) -> [EuchreStep] {
    apply(&table, .call(suit: suit, alone: alone), by: seat, context)
}

func expectThrow(_ context: String, _ expected: EuchreRuleError, _ body: () throws -> Void) {
    do {
        try body()
        check(false, "\(context): expected \(expected), nothing was thrown")
    } catch let error as EuchreRuleError {
        check(error == expected, "\(context): expected \(expected), got \(error)")
    } catch {
        check(false, "\(context): unexpected error \(error)")
    }
}

// MARK: - Independent rules (a second implementation for the fuzz to compare the engine against)

func isRed(_ suit: Suit) -> Bool { suit == .hearts || suit == .diamonds }

/// The suit a card follows, worked out from colour rather than the engine's `sameColorSuit`.
func referenceEffectiveSuit(_ card: Card, trump: Suit) -> Suit {
    card.rank == .jack && card.suit != trump && isRed(card.suit) == isRed(trump) ? trump : card.suit
}

/// The winner by walking the full trick-taking order, best card first.
func referenceWinner(trick: [Card?], trump: Suit, led: Suit) -> Int {
    let left = Suit.allCases.first { $0 != trump && isRed($0) == isRed(trump) }!
    var order: [Card] = [Card(suit: trump, rank: .jack), Card(suit: left, rank: .jack)]
    for rank: Rank in [.ace, .king, .queen, .ten, .nine] { order.append(Card(suit: trump, rank: rank)) }
    if led != trump {
        for rank: Rank in [.ace, .king, .queen, .jack, .ten, .nine] { order.append(Card(suit: led, rank: rank)) }
    }
    for card in order {
        if let seat = trick.firstIndex(where: { $0 == card }) { return seat }
    }
    fatalError("no card in the trick is trump or the led suit")
}

// MARK: - Invariants (SPEC §2.4)

func checkInvariants(_ t: EuchreTable, _ context: String, event: EuchreEvent? = nil) {
    let live = Array(t.hands.joined()) + [t.upCard].compactMap { $0 } + t.kitty + t.currentTrick.compactMap { $0 }
    let ids = live.map(\.id)
    check(Set(ids).count == ids.count, "\(context): a card appears twice")

    // Card conservation: the 24 cards are in hands/upCard/kitty/currentTrick or already won into a completed
    // trick (trickSize cards each, no longer tracked in state). A `trickWon` step that isn't last in its batch is
    // snapshotted before `currentTrick` is cleared, so that trick's cards count in both places for that one step.
    var pendingClear = false
    if case .trickWon? = event { pendingClear = t.currentTrick.compactMap { $0 }.count == t.trickSize }
    let completedTricks = t.trickNumber - (pendingClear ? 1 : 0)
    check(ids.count == 24 - t.trickSize * completedTricks,
          "\(context): live card count \(ids.count) doesn't match 24 - \(t.trickSize)*\(completedTricks) tricks")
    let deckIDs = Set(EuchreTable.shuffledDeck(seed: t.seed, hand: t.handNumber).map(\.id))
    check(deckIDs.count == 24 && Set(ids).isSubset(of: deckIDs), "\(context): live cards aren't from this hand's seeded shuffle")

    check(t.hands.count == 4 && t.currentTrick.count == 4 && t.tricksWon.count == 4 && t.scores.count == 2,
          "\(context): a per-seat/per-team array is mis-sized")
    check(t.trickNumber <= 5, "\(context): \(t.trickNumber) tricks completed this hand")
    let kittyOK = (t.phase == .biddingRound1 || t.phase == .biddingRound2 || t.phase == .dealerDiscard) ? t.kitty.count == 3 : (3...4).contains(t.kitty.count)
    check(kittyOK, "\(context): kitty is \(t.kitty.count) cards in \(t.phase)")
    // The 4th pass of a round is snapshotted before the counter resets (the round change follows as its own step).
    check((0...4).contains(t.passesThisRound), "\(context): passesThisRound \(t.passesThisRound)")

    switch t.phase {
    case .biddingRound1, .biddingRound2:
        if case .called? = event {} else {
            check(t.trump == nil && t.maker == nil && !t.alone, "\(context): trump named during bidding")
        }
        check(t.upCard != nil && t.pickedUp == nil, "\(context): no up-card while bidding, or one already picked up")
        check(t.hands.allSatisfy { $0.count == 5 }, "\(context): hand sizes \(t.hands.map(\.count))")
    case .dealerDiscard:
        check(t.hands[t.dealer].count == 6 && t.hands.indices.allSatisfy { $0 == t.dealer || t.hands[$0].count == 5 },
              "\(context): discard-phase hand sizes \(t.hands.map(\.count))")
        check(t.upCard == nil && t.trump != nil && t.maker != nil, "\(context): discard phase without a picked-up trump")
        check(t.pickedUp.map { t.hands[t.dealer].contains($0) && $0.suit == t.trump } ?? false, "\(context): the picked-up card isn't recorded")
    case .playing, .gameOver:
        check(t.trump != nil && t.maker != nil, "\(context): play without trump/maker")
        check(t.alone == (t.sitOut != nil), "\(context): sitOut/alone mismatch")
        if t.phase == .playing {
            for seat in 0..<4 {
                let expected = seat == t.sitOut ? 5 : 5 - completedTricks - (t.currentTrick[seat] == nil ? 0 : 1)
                check(t.hands[seat].count == expected, "\(context): seat \(seat) holds \(t.hands[seat].count), expected \(expected)")
            }
            if let out = t.sitOut { check(t.currentTrick[out] == nil, "\(context): the sitting-out seat played a card") }
        }
    }

    if t.phase == .gameOver {
        guard let winner = t.winningTeam else { check(false, "\(context): game over without a winner"); return }
        check(t.scores[winner] >= t.targetScore, "\(context): winning team under \(t.targetScore)")
        check(t.scores[1 - winner] < t.targetScore, "\(context): both teams reached \(t.targetScore)")
        check(t.actor == nil, "\(context): actor set after game over")
    } else {
        check(t.winningTeam == nil, "\(context): winningTeam set without game over")
        // The winning hand's score is snapshotted before the game is called.
        if case .handScored? = event {} else {
            check(t.scores.allSatisfy { $0 < t.targetScore }, "\(context): a team is at \(t.targetScore) and the game goes on")
        }
    }
    // The up-card the dealer took stays on record until the next deal, and only a round-1 call records one.
    if let taken = t.pickedUp {
        check(t.upCard == nil && taken.suit == t.trump, "\(context): picked-up card \(name(taken)) with an up-card still out or another trump")
    }

    // Whoever the game waits on can actually act.
    if let actor = t.actor {
        switch t.phase {
        case .biddingRound1, .biddingRound2: check(!t.legalCalls(forSeat: actor).isEmpty, "\(context): bidder \(actor) has no legal call")
        case .dealerDiscard: check(actor == t.dealer, "\(context): discard actor isn't the dealer")
        case .playing:
            check(actor != t.sitOut, "\(context): the sitting-out seat is the actor")
            check(!t.legalPlays(forSeat: actor).isEmpty, "\(context): play actor \(actor) has no legal card")
        case .gameOver: break
        }
    }
}

/// Small, fast, well-mixed PRNG (Steele, Lea & Flood), local to the harness — separate from `EuchreEngine.swift`'s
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
