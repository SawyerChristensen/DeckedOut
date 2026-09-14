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
func cs(_ text: String) -> [Card] { text.split(separator: " ").map { c(String($0)) } }

func name(_ card: Card) -> String {
    let ranks = ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
    let suits = ["S", "H", "C", "D"]
    return ranks[card.rank.rawValue] + suits[card.suit.rawValue]
}

// MARK: - Events

func describe(_ event: CribbageEvent) -> String {
    switch event {
    case .discarded(let seat, let cards):         return "discard(\(seat):\(cards.map(name).joined(separator: ",")))"
    case .starterCut(let card):                   return "cut(\(name(card)))"
    case .heels(let dealer):                      return "heels(\(dealer))"
    case .played(let seat, let card, let count, let score): return "play(\(seat):\(name(card))=\(count)+\(score.total))"
    case .go(let seat):                           return "go(\(seat))"
    case .goPoint(let seat, let isLastCard):      return isLastCard ? "last(\(seat))" : "goPoint(\(seat))"
    case .countReset:                             return "reset"
    case .showHand(let seat, _, let score):       return "hand(\(seat)+\(score.total))"
    case .showCrib(let dealer, _, let score):     return "crib(\(dealer)+\(score.total))"
    case .newDeal(let dealer):                    return "deal(\(dealer))"
    case .gameWon(let team):                      return "won(\(team))"
    }
}

/// The event's name without arguments, for coverage counting.
func kind(_ event: CribbageEvent) -> String {
    let text = describe(event)
    return String(text.prefix { $0 != "(" })
}

func expectEvents(_ steps: [CribbageStep], _ expected: [String], _ context: String) {
    let actual = steps.map { describe($0.event) }
    check(actual == expected, "\(context): events\n     got      \(actual)\n     expected \(expected)")
}

// MARK: - Tables

func handScore(_ hand: String, _ starter: String, crib: Bool = false) -> Int {
    CribbageScorer.scoreHand(cs(hand), starter: c(starter), isCrib: crib).total
}

/// A mid-play table built by overriding a fresh game's fields (SPEC A23). Cards may repeat across fields; scenarios only check events and scores.
func peggingTable(players: Int, dealer: Int, hands: [String], kept: [String], crib: String, starter: String,
                  countCards: String = "", lastPlayer: Int?, next: Int, scores: [Int]) -> CribbageTable {
    var table = CribbageTable.newGame(playerCount: players, seed: 1)
    table.dealer = dealer
    table.phase = .pegging
    table.hands = hands.map(cs)
    table.keptHands = kept.map(cs)
    table.playedCards = Array(repeating: [], count: players)
    table.crib = cs(crib)
    table.cutCard = c(starter)
    table.starter = c(starter)
    table.countCards = cs(countCards)
    table.count = table.countCards.reduce(0) { $0 + CribbageScorer.countingValue($1) }
    table.lastPlayer = lastPlayer
    table.nextToPlay = next
    table.saidGo = Array(repeating: false, count: players)
    table.scores = scores
    table.previousScores = scores
    return table
}

func apply(_ table: inout CribbageTable, _ decision: CribbageDecision, by seat: Int, _ context: String) -> [CribbageStep] {
    do { return try table.apply(decision, by: seat) } catch {
        check(false, "\(context): \(decision) by seat \(seat) threw \(error)")
        return []
    }
}

func play(_ table: inout CribbageTable, _ card: String, by seat: Int, _ context: String) -> [CribbageStep] {
    apply(&table, .play(c(card)), by: seat, context)
}

func expectThrow(_ context: String, _ expected: CribbageRuleError, _ body: () throws -> Void) {
    do {
        try body()
        check(false, "\(context): expected \(expected), nothing was thrown")
    } catch let error as CribbageRuleError {
        check(error == expected, "\(context): expected \(expected), got \(error)")
    } catch {
        check(false, "\(context): unexpected error \(error)")
    }
}

// MARK: - Invariants (SPEC §2.4)

func sortedIDs(_ cards: [Card]) -> [Int] { cards.map(\.id).sorted() }

func checkInvariants(_ t: CribbageTable, _ context: String) {
    let n = t.playerCount
    var visible = Array(t.hands.joined()) + Array(t.playedCards.joined()) + t.crib
    if let starter = t.starter { visible.append(starter) }
    let visibleIDs = visible.map(\.id)
    check(Set(visibleIDs).count == visibleIDs.count, "\(context): a card appears twice")

    // Card conservation: the stock plus everything visible is exactly one deck.
    let deckIDs = t.deck.map(\.id)
    check(deckIDs.count + visibleIDs.count == 52 && Set(deckIDs + visibleIDs).count == 52, "\(context): cards not conserved")

    // Every dealt card, and the cut card, came off the end of this hand's seeded shuffle.
    let dealtCount = n * t.handSize + (n == 3 ? 1 : 0)
    let fromShuffle = Set(CribbageTable.shuffledDeck(seed: t.seed, hand: t.handNumber).suffix(dealtCount + 1).map(\.id))
    let dealt = Set((Array(t.hands.joined()) + Array(t.playedCards.joined()) + t.crib + [t.cutCard]).map(\.id))
    check(fromShuffle == dealt, "\(context): dealt cards don't match the seeded shuffle")

    if let starter = t.starter {
        check(starter == t.cutCard, "\(context): starter isn't the stored cut card")
        check(t.phase != .discarding, "\(context): starter turned during discarding")
        for seat in 0..<n {
            check(t.keptHands[seat].count == 4, "\(context): seat \(seat) kept \(t.keptHands[seat].count) cards")
            check(sortedIDs(t.keptHands[seat]) == sortedIDs(t.playedCards[seat] + t.hands[seat]), "\(context): kept hand ≠ played ∪ held for seat \(seat)")
        }
        check(t.crib.count == 4, "\(context): crib has \(t.crib.count) cards")
    } else {
        check(t.phase == .discarding, "\(context): no starter outside discarding")
        check(!visibleIDs.contains(t.cutCard.id), "\(context): cut card visible before the cut")
        var discarded = 0
        for seat in 0..<n {
            if t.keptHands[seat].isEmpty {
                check(t.hands[seat].count == t.handSize, "\(context): seat \(seat) holds \(t.hands[seat].count) before discarding")
            } else {
                discarded += 1
                check(t.hands[seat] == t.keptHands[seat] && t.hands[seat].count == 4, "\(context): seat \(seat) kept hand mismatch")
            }
            check(t.playedCards[seat].isEmpty, "\(context): cards played during discarding")
        }
        check(t.crib.count == (n == 3 ? 1 : 0) + discarded * t.cardsToDiscard, "\(context): crib size \(t.crib.count) with \(discarded) discards")
        check(t.count == 0 && t.countCards.isEmpty && t.nextToPlay == nil, "\(context): play state during discarding")
    }

    // The count.
    check(t.count <= 31, "\(context): count \(t.count) over 31")
    check(t.count == t.countCards.reduce(0) { $0 + CribbageScorer.countingValue($1) }, "\(context): count ≠ Σ count cards")
    let playedIDs = Set(t.playedCards.joined().map(\.id))
    check(t.countCards.allSatisfy { playedIDs.contains($0.id) }, "\(context): count card that wasn't played")

    // Scores.
    check(t.scores.count == t.teamCount && t.previousScores.count == t.teamCount, "\(context): score arrays sized wrong")
    for team in 0..<t.teamCount {
        check(t.scores[team] <= CribbageTable.winningScore, "\(context): score over 121")
        check(t.previousScores[team] <= t.scores[team], "\(context): back peg ahead of front peg")
    }
    if t.phase == .gameOver {
        guard let winner = t.winningTeam else { check(false, "\(context): game over without a winner"); return }
        check(t.scores[winner] == CribbageTable.winningScore, "\(context): winner not at 121")
        check(t.scores.enumerated().allSatisfy { $0.offset == winner || $0.element < CribbageTable.winningScore }, "\(context): two teams at 121")
        check(t.actor == nil, "\(context): actor after game over")
    } else {
        check(t.winningTeam == nil && t.scores.allSatisfy { $0 < CribbageTable.winningScore }, "\(context): 121 reached without game over")
    }

    // Whoever the game waits on can actually act.
    if let actor = t.actor {
        switch t.phase {
        case .discarding: check(t.keptHands[actor].isEmpty && t.hands[actor].count >= t.cardsToDiscard, "\(context): discard actor can't discard")
        case .pegging:    check(!t.legalPlays(forSeat: actor).isEmpty, "\(context): play actor \(actor) has no legal card")
        case .gameOver:   break
        }
    }
}
