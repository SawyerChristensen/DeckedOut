import Foundation

// Named rule scenarios (SPEC §2.4).
func runScenarios() {
    newGameShape()
    deckAndValues()
    threeKingsRedeal()
    matchBeatsCombination()
    combinationWhenNothingMatches()
    equalValueChoice()
    faceCards()
    trailRules()
    scopaOnClear()
    noScopaOnLastPlay()
    sweepGoesToLastCapturer()
    dealBoundary()
    scoringCarte()
    scoringDenari()
    scoringSettebello()
    scoringPrimiera()
    scoringScope()
    fourPlayerTeams()
    gameEnding()
    targetScoreIsTheTables()
    roundsShuffleIndependently()
    illegalDecisions()
    print("scenarios done (\(failures) failures so far)")
}

/// Runs the round-end path on a hand-built piles: seat `last`'s only card trails onto an empty table (nobody
/// swept), so the piles are scored exactly as given.
private func scoreRound(piles: [String], scope: [Int]? = nil, scores: [Int]? = nil, players: Int? = nil, _ ctx: String)
    -> (steps: [ScopaStep], table: ScopaTable) {
    let n = players ?? piles.count
    var hands = Array(repeating: "", count: n)
    hands[0] = "2C"
    var t = scopaTable(hands: hands, captured: piles, scope: scope, current: 0, scores: scores)
    let steps = apply(&t, decision("2C"), by: 0, ctx)
    return (steps, t)
}

private func lastResult(_ steps: [ScopaStep], _ ctx: String) -> ScopaRoundResult {
    for step in steps { if case .roundScored(let result) = step.event { return result } }
    check(false, "\(ctx): no roundScored step in \(steps.map { describe($0.event) })")
    return ScopaRoundResult(teams: [])
}

/// A fresh deal for every table size: 3 each, 4 face-up, the rest in the stock, first actor left of the dealer.
private func newGameShape() {
    for (players, teams) in [(2, 2), (3, 3), (4, 2)] {
        let ctx = "new game \(players)p"
        let t = ScopaTable.newGame(playerCount: players, seed: 42)
        check(t.phase == .playing && t.roundNumber == 0 && t.dealer == 0 && t.winningTeam == nil && t.lastRound == nil, "\(ctx): phase/round/dealer")
        check(t.hands.allSatisfy { $0.count == 3 } && t.tableCards.count == 4, "\(ctx): hand/table sizes")
        check(t.stock.count == 40 - 4 - 3 * players, "\(ctx): stock \(t.stock.count)")
        check(t.actor == 1 % players && t.currentSeat == 1 % players, "\(ctx): first actor \(String(describing: t.actor))")
        check(t.teamCount == teams && t.scores == Array(repeating: 0, count: teams) && t.targetScore == scopaTargetScore, "\(ctx): teams/scores \(t.scores)")
        check(t.captured.allSatisfy(\.isEmpty) && t.scope.allSatisfy { $0 == 0 } && t.lastCapturer == nil, "\(ctx): captured/scope")
        checkInvariants(t, ctx, final: true)
    }
    let four = ScopaTable.newGame(playerCount: 4, seed: 1)
    check([0, 1, 2, 3].map { four.team(of: $0) } == [0, 1, 0, 1], "4p teams pair seat s with s + 2")
    let three = ScopaTable.newGame(playerCount: 3, seed: 1)
    check([0, 1, 2].map { three.team(of: $0) } == [0, 1, 2], "3p teams are single seats")
    check(ScopaTable.newGame(playerCount: 9, seed: 1).playerCount == 4 && ScopaTable.newGame(playerCount: 1, seed: 1).playerCount == 2, "new game: playerCount clamp")
    check(ScopaTable.newGame(playerCount: 3, seed: 7) == ScopaTable.newGame(playerCount: 3, seed: 7), "new game: same seed differs")
    check(ScopaTable.newGame(playerCount: 3, seed: 7) != ScopaTable.newGame(playerCount: 3, seed: 8), "new game: different seeds match")
}

/// 40 distinct cards, no 8/9/10, values A=1...7, J=8, Q=9, K=10; primiera values from the spec.
private func deckAndValues() {
    let deck = scopaDeck()
    check(deck.count == 40 && Set(deck.map(\.id)).count == 40, "deck: \(deck.count) cards")
    check(deck.allSatisfy { $0.rank != .eight && $0.rank != .nine && $0.rank != .ten }, "deck: contains an 8, 9 or 10")
    check(deck.reduce(0) { $0 + scopaValue($1) } == 220, "deck: values don't sum to 220")
    check(["AS", "2S", "7S", "JS", "QS", "KS"].map { scopaValue(c($0)) } == [1, 2, 7, 8, 9, 10], "values")
    check(["7S", "6S", "AS", "5S", "4S", "3S", "2S", "JS", "QS", "KS"].map { scopaPrimieraValue(c($0)) } == [21, 18, 16, 15, 14, 13, 12, 10, 10, 10], "primiera values")
    check(deck.first == c("AS") && deck.last == c("KD"), "deck canonical order")
}

/// A first deal with three or more kings face-up is reshuffled from the same stream, so it never survives.
private func threeKingsRedeal() {
    var redeals = 0
    for seed in UInt64(0)..<3000 {
        // The engine's first attempt, replayed here: the round's seed (the game seed through the mixer once), then
        // the same PRNG, the same Fisher-Yates, hands first then 4 table cards.
        var mixer = HarnessRNG(state: seed)
        var rng = HarnessRNG(state: mixer.next())
        var deck = scopaDeck()
        for i in stride(from: deck.count - 1, to: 0, by: -1) { deck.swapAt(i, Int(rng.next() % UInt64(i + 1))) }
        let players = 2 + Int(seed % 3)
        for _ in 0..<(3 * players) { deck.removeLast() }
        let firstTable = (0..<4).map { _ in deck.removeLast() }
        let t = ScopaTable.newGame(playerCount: players, seed: seed)
        check(t.tableCards.filter { $0.rank == .king }.count < 3, "redeal seed \(seed): \(names(t.tableCards)) has 3+ kings")
        if firstTable.filter({ $0.rank == .king }).count >= 3 {
            redeals += 1
            check(t.tableCards != firstTable, "redeal seed \(seed): first deal was kept")
            checkInvariants(t, "redeal seed \(seed)", final: true)
        } else {
            check(t.tableCards == firstTable, "redeal seed \(seed): a deal without 3 kings was changed")
        }
    }
    check(redeals > 0, "redeal: no seed in the range needed one")
}

/// A 5 with {5, 2, 3} on the table must take the 5; the 2+3 combination is illegal while a match exists.
private func matchBeatsCombination() {
    let ctx = "match beats combination"
    let t = scopaTable(hands: ["5H", "AH"], table: "5S 2S 3S", stock: "4C")
    check(sameOptions(t.captureOptions(for: c("5H")), ["5S"]), "\(ctx): options \(t.captureOptions(for: c("5H")).map(names))")
    expectThrow(t, decision("5H", takes: "2S 3S"), by: 0, .illegalCapture, "\(ctx): combination")
    expectThrow(t, decision("5H", takes: "5S 2S"), by: 0, .illegalCapture, "\(ctx): match plus extra")
    expectThrow(t, decision("5H"), by: 0, .illegalCapture, "\(ctx): trail")
    var play = t
    let steps = apply(&play, decision("5H", takes: "5S"), by: 0, ctx)
    expectEvents(steps, ["captured(0:5Hx5S)"], ctx)
    check(sameCards(play.tableCards, cs("2S 3S")) && sameCards(play.captured[0], cs("5H 5S")) && play.lastCapturer == 0, "\(ctx): result")
}

/// A 6 with {4, 2, 1}: only {4, 2} adds up to 6.
private func combinationWhenNothingMatches() {
    let ctx = "combination"
    let t = scopaTable(hands: ["6H", "AH"], table: "4S 2S AC", stock: "4C")
    check(sameOptions(t.captureOptions(for: c("6H")), ["4S 2S"]), "\(ctx): options \(t.captureOptions(for: c("6H")).map(names))")
    expectThrow(t, decision("6H", takes: "4S AC"), by: 0, .illegalCapture, "\(ctx): 4+1 = 5")
    expectThrow(t, decision("6H", takes: "4S 2S AC"), by: 0, .illegalCapture, "\(ctx): 4+2+1 = 7")
    expectThrow(t, decision("6H", takes: "2S"), by: 0, .illegalCapture, "\(ctx): a partial sum")
    var play = t
    let steps = apply(&play, decision("6H", takes: "2S 4S"), by: 0, ctx) // order of captures is irrelevant
    expectEvents(steps, ["captured(0:6Hx2S,4S)"], ctx)
    check(sameCards(play.tableCards, cs("AC")), "\(ctx): the ace is left")
    // More than one way to reach the sum: 7 with {5, 2, 4, 3, A}: {5,2}, {4,3}, {4,2,A}, {3,... } but no 7 on the table.
    let many = scopaTable(hands: ["7H", "AH"], table: "5S 2S 4C 3C AC", stock: "4C")
    check(sameOptions(many.captureOptions(for: c("7H")), ["5S 2S", "4C 3C", "4C 2S AC"]), "\(ctx): many sums \(many.captureOptions(for: c("7H")).map(names))")
}

/// Several table cards of the same value: the player picks which one (never two).
private func equalValueChoice() {
    let ctx = "equal values"
    let t = scopaTable(hands: ["5D", "AH"], table: "5H 5C 2S 3S", stock: "4C")
    check(sameOptions(t.captureOptions(for: c("5D")), ["5H", "5C"]), "\(ctx): options \(t.captureOptions(for: c("5D")).map(names))")
    expectThrow(t, decision("5D", takes: "5H 5C"), by: 0, .illegalCapture, "\(ctx): both matches")
    expectThrow(t, decision("5D", takes: "2S 3S"), by: 0, .illegalCapture, "\(ctx): the sum instead")
    for pick in ["5H", "5C"] {
        var play = t
        _ = apply(&play, decision("5D", takes: pick), by: 0, "\(ctx) \(pick)")
        check(play.tableCards.count == 3 && !play.tableCards.contains(c(pick)), "\(ctx): \(pick) wasn't taken")
    }
}

/// Face cards capture by 8/9/10 and by sums.
private func faceCards() {
    let ctx = "face cards"
    let t = scopaTable(hands: ["JH", "AH"], table: "3S 5S 2C", stock: "4C")
    check(sameOptions(t.captureOptions(for: c("JH")), ["3S 5S"]), "\(ctx): J = 8 takes 3+5: \(t.captureOptions(for: c("JH")).map(names))")
    let queen = scopaTable(hands: ["QH", "AH"], table: "4S 5S KC", stock: "4C")
    check(sameOptions(queen.captureOptions(for: c("QH")), ["4S 5S"]), "\(ctx): Q = 9 doesn't match the K (10): \(queen.captureOptions(for: c("QH")).map(names))")
    let king = scopaTable(hands: ["KH", "AH"], table: "7S 3S AC 2C", stock: "4C")
    check(sameOptions(king.captureOptions(for: c("KH")), ["7S 3S", "7S AC 2C"]), "\(ctx): K = 10: \(king.captureOptions(for: c("KH")).map(names))")
    let match = scopaTable(hands: ["JH", "AH"], table: "JS 3S 5S", stock: "4C")
    check(sameOptions(match.captureOptions(for: c("JH")), ["JS"]), "\(ctx): J matches J: \(match.captureOptions(for: c("JH")).map(names))")
    let mixed = scopaTable(hands: ["QH", "AH"], table: "QS JS", stock: "4C")
    check(sameOptions(mixed.captureOptions(for: c("QH")), ["QS"]), "\(ctx): Q matches Q, not J")
}

/// Trailing is illegal when a capture exists and mandatory (and legal only as the empty capture) when none does.
private func trailRules() {
    let ctx = "trail"
    let none = scopaTable(hands: ["3H", "AH"], table: "KS QS", stock: "4C")
    check(sameOptions(none.captureOptions(for: c("3H")), [""]), "\(ctx): a card with no capture has the single empty option")
    expectThrow(none, decision("3H", takes: "KS"), by: 0, .illegalCapture, "\(ctx): capturing a non-summing card")
    var play = none
    let steps = apply(&play, decision("3H"), by: 0, ctx)
    expectEvents(steps, ["trailed(0:3H)"], ctx)
    check(play.tableCards == cs("KS QS 3H") && play.lastCapturer == nil && play.currentSeat == 1, "\(ctx): result \(names(play.tableCards))")
    let capturable = scopaTable(hands: ["3H", "AH"], table: "3S", stock: "4C")
    expectThrow(capturable, decision("3H"), by: 0, .illegalCapture, "\(ctx): trailing when a match exists")
    // An empty table: nothing to take, so the card trails.
    let empty = scopaTable(hands: ["3H", "AH"], table: "", stock: "4C")
    check(sameOptions(empty.captureOptions(for: c("3H")), [""]), "\(ctx): empty table")
}

/// Clearing the table with a capture scores a scopa; the events flag it and the seat's tally goes up.
private func scopaOnClear() {
    let ctx = "scopa"
    var t = scopaTable(hands: ["5H", "AH"], table: "5S", stock: "4C 3C 2C 6C 7C AS")
    let steps = apply(&t, decision("5H", takes: "5S"), by: 0, ctx)
    expectEvents(steps, ["captured(0:5Hx5S SCOPA)"], ctx)
    check(t.scope == [1, 0] && t.tableCards.isEmpty && t.currentSeat == 1, "\(ctx): scope \(t.scope)")
    // Clearing by a sum also counts, and leaving a card behind doesn't.
    var sum = scopaTable(hands: ["6H", "AH"], table: "4S 2S", stock: "4C 3C 2C 6C 7C AS")
    _ = apply(&sum, decision("6H", takes: "4S 2S"), by: 0, "\(ctx) sum")
    check(sum.scope == [1, 0], "\(ctx): a table-clearing sum should score")
    var leftover = scopaTable(hands: ["5H", "AH"], table: "5S 2S", stock: "4C 3C 2C 6C 7C AS")
    _ = apply(&leftover, decision("5H", takes: "5S"), by: 0, "\(ctx) leftover")
    check(leftover.scope == [0, 0], "\(ctx): a capture that leaves a card scored")
    // A trail never scopas.
    var trail = scopaTable(hands: ["3H", "AH"], table: "", stock: "4C 3C 2C 6C 7C AS")
    _ = apply(&trail, decision("3H"), by: 0, "\(ctx) trail")
    check(trail.scope == [0, 0], "\(ctx): a trail scored")
}

/// The last play of the round never scores a scopa, even when it clears the table.
private func noScopaOnLastPlay() {
    let ctx = "no scopa on the last play"
    var t = scopaTable(hands: ["5H", ""], table: "5S", stock: "", captured: ["2S AS", "3C 4C"], current: 0, lastCapturer: 1)
    check(t.isLastPlayOfRound, "\(ctx): isLastPlayOfRound")
    let steps = apply(&t, decision("5H", takes: "5S"), by: 0, ctx)
    check(steps.first.map { describe($0.event) } == "captured(0:5Hx5S)", "\(ctx): first event \(steps.first.map { describe($0.event) } ?? "-")")
    check(t.scope == [0, 0], "\(ctx): scope \(t.scope)")
    check(!steps.contains { if case .sweptRemaining = $0.event { return true } else { return false } }, "\(ctx): swept an empty table")
    check(steps.contains { if case .roundScored = $0.event { return true } else { return false } }, "\(ctx): round not scored")
    // Not the last play while stock remains or another card is in a hand.
    check(!scopaTable(hands: ["5H", "AH"], table: "5S").isLastPlayOfRound, "\(ctx): a card left in another hand")
    check(!scopaTable(hands: ["5H", ""], table: "5S", stock: "4C").isLastPlayOfRound, "\(ctx): stock remains")
}

/// The seat that captured last takes what's left on the table when the round ends, and it isn't a scopa.
private func sweepGoesToLastCapturer() {
    let ctx = "end-of-round sweep"
    var t = scopaTable(hands: ["", "3H"], table: "KS QS", stock: "", captured: ["2S AS", "3C 4C"], scope: [0, 0], current: 1,
                       lastCapturer: 0)
    let steps = apply(&t, decision("3H"), by: 1, ctx)
    check(steps.map { kind($0.event) } == ["trailed", "swept", "roundScored", "roundBegan"], "\(ctx): events \(steps.map { describe($0.event) })")
    if steps.count == 4 {
        check(describe(steps[1].event) == "swept(0:KS,QS,3H)", "\(ctx): swept \(describe(steps[1].event))")
        check(steps[1].after.phase == .roundOver && steps[1].after.tableCards.isEmpty, "\(ctx): phase/table after the sweep")
        check(sameCards(steps[1].after.captured[0], cs("2S AS KS QS 3H")), "\(ctx): seat 0's pile \(names(steps[1].after.captured[0]))")
        check(steps[1].after.scope == [0, 0], "\(ctx): a sweep scored a scopa")
        check(steps[2].after.phase == .roundOver && steps[2].after.lastRound != nil, "\(ctx): roundScored snapshot")
        check(steps[3].after.phase == .playing && steps[3].after.roundNumber == 1 && steps[3].after.dealer == 1
              && steps[3].after.currentSeat == 0, "\(ctx): next round \(steps[3].after.roundNumber)/\(steps[3].after.dealer)/\(steps[3].after.currentSeat)")
        check(steps[3].after.hands.allSatisfy { $0.count == 3 } && steps[3].after.tableCards.count == 4
              && steps[3].after.captured.allSatisfy(\.isEmpty) && steps[3].after.scope == [0, 0] && steps[3].after.lastCapturer == nil,
              "\(ctx): the next round wasn't reset")
        checkInvariants(steps[3].after, "\(ctx) next round", final: true)
        check(t == steps[3].after, "\(ctx): last step's table != final table")
    }
    // Nobody captured all round: the cards stay put (no crash, nothing lost), the round still scores.
    var nobody = scopaTable(hands: ["3H", ""], table: "KS QS", captured: ["", ""], current: 0)
    let stepsNobody = apply(&nobody, decision("3H"), by: 0, "\(ctx) nobody")
    check(stepsNobody.map { kind($0.event) } == ["trailed", "roundScored", "roundBegan"], "\(ctx): nobody captured: \(stepsNobody.map { describe($0.event) })")
}

/// When every hand runs out with stock left, everyone gets 3 more and play carries on in seat order.
private func dealBoundary() {
    for (players, current) in [(2, 1), (3, 2), (4, 3)] {
        let ctx = "deal boundary \(players)p"
        var hands = Array(repeating: "", count: players)
        hands[current] = "3H"
        let stockCards = scopaDeck().filter { $0 != c("3H") && $0 != c("KS") }.prefix(3 * players)
        var t = scopaTable(hands: hands, table: "KS", stock: names(Array(stockCards)), current: current)
        let steps = apply(&t, decision("3H"), by: current, ctx)
        expectEvents(steps, ["trailed(\(current):3H)", "dealt"], ctx)
        check(t.hands.allSatisfy { $0.count == 3 } && t.stock.isEmpty, "\(ctx): hands \(t.hands.map(\.count)) stock \(t.stock.count)")
        check(t.currentSeat == (current + 1) % players && t.phase == .playing, "\(ctx): next actor \(t.currentSeat)")
        check(steps[0].after.hands.allSatisfy(\.isEmpty), "\(ctx): the trail step still shows empty hands")
    }
}

/// `n` cards from the canonical deck starting at `from`, as a pile string (for carte counts).
private func pile(_ range: Range<Int>) -> String { names(Array(scopaDeck()[range])) }

private func scoringCarte() {
    var ctx = "carte 21-19"
    var result = lastResult(scoreRound(piles: [pile(0..<21), pile(21..<40)], ctx).steps, ctx)
    check(result.teams.map(\.carte) == [1, 0] && result.teams.map(\.cards) == [21, 19], "\(ctx): \(result.teams.map(\.carte)) \(result.teams.map(\.cards))")
    ctx = "carte 20-20"
    result = lastResult(scoreRound(piles: [pile(0..<20), pile(20..<40)], ctx).steps, ctx)
    check(result.teams.map(\.carte) == [0, 0], "\(ctx): a tie awarded \(result.teams.map(\.carte))")
    ctx = "carte, three players"
    result = lastResult(scoreRound(piles: [pile(0..<14), pile(14..<27), pile(27..<40)], ctx).steps, ctx)
    check(result.teams.map(\.carte) == [1, 0, 0], "\(ctx): \(result.teams.map(\.carte))")
    ctx = "carte, two-way tie for most among three"
    result = lastResult(scoreRound(piles: [pile(0..<15), pile(15..<30), pile(30..<40)], ctx).steps, ctx)
    check(result.teams.map(\.carte) == [0, 0, 0], "\(ctx): \(result.teams.map(\.carte))")
}

private func scoringDenari() {
    let diamonds = "AD 2D 3D 4D 5D 6D 7D JD QD KD".split(separator: " ").map(String.init)
    var ctx = "denari 6-4"
    var result = lastResult(scoreRound(piles: [diamonds[0..<6].joined(separator: " "), diamonds[6..<10].joined(separator: " ")], ctx).steps, ctx)
    check(result.teams.map(\.coins) == [6, 4] && result.teams.map(\.denari) == [1, 0], "\(ctx): \(result.teams.map(\.coins)) \(result.teams.map(\.denari))")
    ctx = "denari 5-5"
    result = lastResult(scoreRound(piles: [diamonds[0..<5].joined(separator: " "), diamonds[5..<10].joined(separator: " ")], ctx).steps, ctx)
    check(result.teams.map(\.denari) == [0, 0], "\(ctx): a tie awarded \(result.teams.map(\.denari))")
    ctx = "denari counts only diamonds"
    result = lastResult(scoreRound(piles: ["AH 2H 3H", "AD"], ctx).steps, ctx)
    check(result.teams.map(\.coins) == [0, 1] && result.teams.map(\.denari) == [0, 1], "\(ctx): \(result.teams.map(\.coins))")
}

private func scoringSettebello() {
    var ctx = "settebello"
    var result = lastResult(scoreRound(piles: ["AS 7D", "AH"], ctx).steps, ctx)
    check(result.teams.map(\.settebello) == [1, 0] && result.teams.map(\.hasSettebello) == [true, false], "\(ctx): \(result.teams.map(\.settebello))")
    ctx = "settebello, other team"
    result = lastResult(scoreRound(piles: ["AS", "7D 7H"], ctx).steps, ctx)
    check(result.teams.map(\.settebello) == [0, 1], "\(ctx): \(result.teams.map(\.settebello))")
    ctx = "the seven of another suit is no settebello"
    result = lastResult(scoreRound(piles: ["7S 7H 7C", "AH"], ctx).steps, ctx)
    check(result.teams.map(\.settebello) == [0, 0], "\(ctx): \(result.teams.map(\.settebello))")
}

private func scoringPrimiera() {
    var ctx = "primiera, best of two"
    var result = lastResult(scoreRound(piles: ["7S 7H 7C 7D", "6S 6H 6C 6D"], ctx).steps, ctx)
    check(result.teams.map(\.primiera) == [84, 72] && result.teams.map(\.primieraPoint) == [1, 0], "\(ctx): \(result.teams.map { String(describing: $0.primiera) })")
    ctx = "primiera takes each suit's best card"
    // Team 0: 7S (21) + AH (16) + 5C (15) + KD (10) = 62 even though it holds low spades too.
    result = lastResult(scoreRound(piles: ["7S 2S AH 5C KD QD", "6S 6H 6C 6D"], ctx).steps, ctx)
    check(result.teams[0].primiera == 62 && result.teams[1].primiera == 72, "\(ctx): \(result.teams.map { String(describing: $0.primiera) })")
    check(result.teams.map(\.primieraPoint) == [0, 1], "\(ctx): points \(result.teams.map(\.primieraPoint))")
    ctx = "primiera missing a suit"
    result = lastResult(scoreRound(piles: ["7S 7H 7C", "6S 6H 6C 6D"], ctx).steps, ctx)
    check(result.teams[0].primiera == nil && result.teams[1].primiera == 72 && result.teams.map(\.primieraPoint) == [0, 1], "\(ctx): \(result.teams.map { String(describing: $0.primiera) })")
    ctx = "primiera, nobody has all four suits"
    result = lastResult(scoreRound(piles: ["7S 7H 7C", "6S 6H 6D"], ctx).steps, ctx)
    check(result.teams.map(\.primieraPoint) == [0, 0], "\(ctx): \(result.teams.map(\.primieraPoint))")
    ctx = "primiera tie"
    result = lastResult(scoreRound(piles: ["7S 7H 6C 6D", "6S 6H 7C 7D"], ctx).steps, ctx)
    check(result.teams.map(\.primiera) == [78, 78] && result.teams.map(\.primieraPoint) == [0, 0], "\(ctx): \(result.teams.map { String(describing: $0.primiera) })")
    ctx = "primiera, face cards are 10"
    result = lastResult(scoreRound(piles: ["KS QH JC KD", "4S 4H 4C 4D"], ctx).steps, ctx)
    check(result.teams.map(\.primiera) == [40, 56] && result.teams.map(\.primieraPoint) == [0, 1], "\(ctx): \(result.teams.map { String(describing: $0.primiera) })")
}

private func scoringScope() {
    let ctx = "scope"
    let result = lastResult(scoreRound(piles: ["AS", "AH"], scope: [2, 1], ctx).steps, ctx)
    check(result.teams.map(\.scope) == [2, 1], "\(ctx): \(result.teams.map(\.scope))")
    check(result.teams.map(\.total) == [2, 1], "\(ctx): totals \(result.teams.map(\.total)) (carte tie, no denari/settebello/primiera)")
    // Totals add every component.
    let all = lastResult(scoreRound(piles: ["7S 7H 7C 7D AD 2D 3D", "6S 6H 6C 6D"], scope: [1, 2], ctx + " all").steps, ctx)
    // Team 0: cards 7 vs 4 (carte), coins 4 vs 1 (denari), settebello, primiera 84 vs 72, 1 scopa = 5 points; team 1: 2 scope.
    check(all.teams.map(\.total) == [5, 2], "\(ctx): totals \(all.teams.map(\.total))")
}

/// At 4 players seats 0+2 and 1+3 pool their piles and their scopas.
private func fourPlayerTeams() {
    let ctx = "4p teams"
    let (steps, table) = scoreRound(piles: ["7D AS", "6H", "7S 7H", "6D 6C"], scope: [1, 0, 1, 2], scores: [0, 0], players: 4, ctx)
    let result = lastResult(steps, ctx)
    check(result.teams.count == 2, "\(ctx): \(result.teams.count) teams")
    if result.teams.count == 2 {
        check(result.teams.map(\.cards) == [4, 3] && result.teams.map(\.scope) == [2, 2], "\(ctx): cards \(result.teams.map(\.cards)) scope \(result.teams.map(\.scope))")
        check(result.teams.map(\.settebello) == [1, 0] && result.teams.map(\.carte) == [1, 0], "\(ctx): settebello/carte")
        check(table.scores == result.teams.map(\.total), "\(ctx): scores \(table.scores)")
    }
}

/// Game end: exactly 11 wins, a tie at or over 11 plays on, and the winner is the strict maximum.
private func gameEnding() {
    var ctx = "game ends at exactly 11"
    var (steps, table) = scoreRound(piles: ["", ""], scope: [1, 0], scores: [10, 3], ctx)
    check(steps.map { kind($0.event) } == ["trailed", "roundScored", "gameOver"], "\(ctx): events \(steps.map { describe($0.event) })")
    check(table.phase == .gameOver && table.winningTeam == 0 && table.scores == [11, 3] && table.actor == nil, "\(ctx): \(table.phase) \(String(describing: table.winningTeam)) \(table.scores)")
    ctx = "tied at 11 plays on"
    (steps, table) = scoreRound(piles: ["", ""], scope: [1, 1], scores: [10, 10], ctx)
    check(steps.map { kind($0.event) } == ["trailed", "roundScored", "roundBegan"], "\(ctx): events \(steps.map { describe($0.event) })")
    check(table.phase == .playing && table.scores == [11, 11] && table.winningTeam == nil && table.roundNumber == 1, "\(ctx): \(table.scores)")
    check(table.lastRound?.teams.map(\.total) == [1, 1], "\(ctx): lastRound")

    ctx = "over 11 with a strict maximum"
    (steps, table) = scoreRound(piles: ["", ""], scope: [2, 1], scores: [10, 10], ctx)
    check(table.phase == .gameOver && table.winningTeam == 0 && table.scores == [12, 11], "\(ctx): \(table.scores) \(String(describing: table.winningTeam))")

    ctx = "10 does not end the game"
    (steps, table) = scoreRound(piles: ["", ""], scope: [1, 0], scores: [9, 3], ctx)
    check(table.phase == .playing && table.scores == [10, 3], "\(ctx): \(table.scores)")

    ctx = "three players, third team wins"
    (steps, table) = scoreRound(piles: ["", "", ""], scope: [0, 0, 2], scores: [4, 4, 9], ctx)
    check(table.phase == .gameOver && table.winningTeam == 2 && table.scores == [4, 4, 11], "\(ctx): \(table.scores)")

    // The dealer moves on each round.
    var t = ScopaTable.newGame(playerCount: 3, seed: 5)
    t.hands = [[], cs("2C"), []]
    t.currentSeat = 1
    t.tableCards = []
    t.stock = []
    _ = apply(&t, decision("2C"), by: 1, "dealer rotation")
    check(t.dealer == 1 && t.roundNumber == 1 && t.currentSeat == 2, "dealer rotation: dealer \(t.dealer), round \(t.roundNumber), actor \(t.currentSeat)")
}

/// The score a game is played to belongs to its table: a shorter or longer game is the same engine.
private func targetScoreIsTheTables() {
    var ctx = "a game to 7 ends at 7"
    var hands = ["2C", ""]
    var t = scopaTable(hands: hands, scope: [1, 0], scores: [6, 3], target: 7)
    var steps = apply(&t, decision("2C"), by: 0, ctx)
    check(steps.map { kind($0.event) } == ["trailed", "roundScored", "gameOver"] && t.winningTeam == 0 && t.scores == [7, 3], "\(ctx): \(steps.map { describe($0.event) }) \(t.scores)")

    ctx = "a game to 21 plays on past 11"
    hands = ["2C", ""]
    t = scopaTable(hands: hands, scope: [2, 0], scores: [10, 3], target: 21)
    steps = apply(&t, decision("2C"), by: 0, ctx)
    check(t.phase == .playing && t.scores == [12, 3] && t.winningTeam == nil && t.targetScore == 21, "\(ctx): \(t.phase) \(t.scores)")

    check(ScopaTable.newGame(playerCount: 2, seed: 3, targetScore: 7).targetScore == 7, "newGame keeps the target it is given")
    check(ScopaTable.newGame(playerCount: 2, seed: 3, targetScore: 0).targetScore == 1, "newGame: a target below 1 isn't clamped")
    check(ScopaTable.newGame(playerCount: 2, seed: 3, targetScore: 7).hands == ScopaTable.newGame(playerCount: 2, seed: 3).hands, "the target changed the deal")
}

/// The order round `round` of a game is dealt in: the hands from the seat after the dealer round, then the table.
private func dealOrder(seed: UInt64, round: Int) -> [Card] {
    let players = 2
    guard round > 0 else {
        let t = ScopaTable.newGame(playerCount: players, seed: seed)
        return (1...players).flatMap { t.hands[(t.dealer + $0) % players] } + t.tableCards
    }
    // The last card of the round before: it trails, nobody scores, and the engine deals the round asked for.
    var hands = ["", ""]
    let last = (round - 1) % players
    hands[last] = "2C"
    var t = scopaTable(hands: hands, current: last, dealer: last, round: round - 1, seed: seed)
    _ = apply(&t, decision("2C"), by: last, "deal order seed \(seed) round \(round)")
    check(t.roundNumber == round && t.phase == .playing, "deal order: round \(t.roundNumber), expected \(round)")
    return (1...players).flatMap { t.hands[(t.dealer + $0) % players] } + t.tableCards
}

/// Each round's shuffle has nothing to do with any other's. (Seeding round n with the game seed plus n times the
/// generator's own increment made every round the one before shifted by a step: the first card dealt two rounds
/// later was the same colour-and-parity class as an earlier one 97% of the time, and the same card 9% of the time.)
private func roundsShuffleIndependently() {
    let seeds = 1500
    let window = 8
    var same = Array(repeating: 0, count: 4 * window * window)
    var sameDeal = 0
    for seed in UInt64(0)..<UInt64(seeds) {
        let deals = (0...4).map { dealOrder(seed: seed &* 7_919 &+ 13, round: $0) }
        for lag in 1...4 {
            if deals[lag] == deals[0] { sameDeal += 1 }
            for i in 0..<window {
                for j in 0..<window where deals[lag][i] == deals[0][j] { same[(lag - 1) * window * window + i * window + j] += 1 }
            }
        }
    }
    // Chance is 1 in 40 (2.5%) for any pair of positions; the old seeding reached 9%.
    let worst = same.max() ?? 0
    check(Double(worst) / Double(seeds) < 0.055, "round shuffles: a card dealt in one round is the same card in a later one \(worst) times in \(seeds)")
    check(sameDeal == 0, "round shuffles: \(sameDeal) rounds were dealt exactly like the first")
    check(dealOrder(seed: 9, round: 3) == dealOrder(seed: 9, round: 3) && dealOrder(seed: 9, round: 3) != dealOrder(seed: 10, round: 3), "round shuffles: not a function of the seed and the round")
}

private func illegalDecisions() {
    let ctx = "illegal decisions"
    let t = scopaTable(hands: ["5H 3C", "AH"], table: "5S 2S", stock: "4C")
    expectThrow(t, decision("5H", takes: "5S"), by: 1, .notYourTurn, "\(ctx): wrong seat")
    expectThrow(t, decision("AH", takes: ""), by: 0, .cardNotInHand, "\(ctx): a card from another hand")
    expectThrow(t, decision("KD"), by: 0, .cardNotInHand, "\(ctx): a card nobody holds")
    expectThrow(t, decision("5H", takes: "KS"), by: 0, .illegalCapture, "\(ctx): a card that isn't on the table")
    expectThrow(t, decision("5H", takes: "5S 5S"), by: 0, .illegalCapture, "\(ctx): a duplicated capture")
    expectThrow(t, decision("3C", takes: "2S"), by: 0, .illegalCapture, "\(ctx): a partial sum (3 needs 3 or 2+1)")
    expectThrow(t, decision("5H", takes: "2S"), by: 0, .illegalCapture, "\(ctx): a non-matching card")
    check(t.isLegal(decision("5H", takes: "5S"), by: 0) && !t.isLegal(decision("5H", takes: "2S"), by: 0)
          && !t.isLegal(decision("5H", takes: "5S"), by: 1) && !t.isLegal(decision("QD"), by: 0), "\(ctx): isLegal")
    var over = t
    over.phase = .gameOver
    expectThrow(over, decision("5H", takes: "5S"), by: 0, .wrongPhase, "\(ctx): after the game")
    var between = t
    between.phase = .roundOver
    expectThrow(between, decision("5H", takes: "5S"), by: 0, .wrongPhase, "\(ctx): between rounds")
    // A rejected decision by the wrong seat isn't a way to read the table: nothing changed (expectThrow checks it).
}
