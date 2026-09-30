import Foundation

// Named rule scenarios (SPEC §2.5).
func runScenarios() {
    newGameShapes()
    plainSingleCardDiscard()
    sameRankSets()
    setsWithJokers()
    runs()
    runsWithJokers()
    illegalCombos()
    pickupEnds()
    stockExhaustionReshuffle()
    successfulYanivCall()
    asafOneBeater()
    asafThreeWayTie()
    nextStarterTieBreak()
    scoreThresholds()
    noWinnerEdgeCase()
    fullRoundEachPlayerCount()
    illegalDecisions()
    print("scenarios done (\(failures) failures so far)")
}

private func newGameShapes() {
    for players in 2...5 {
        let ctx = "new game \(players)p"
        let t = YanivTable.newGame(playerCount: players, seed: UInt64(players) * 7919 + 3)
        check(t.playerCount == players && t.hands.count == players, "\(ctx): playerCount")
        check(t.hands.allSatisfy { $0.count == 5 }, "\(ctx): hand sizes \(t.hands.map(\.count))")
        check(t.discardPile.count == 1 && t.lastPlayCount == 1, "\(ctx): starting discard")
        check(t.stock.count == 54 - 5 * players - 1, "\(ctx): stock count \(t.stock.count)")
        check(t.activeSeats == Array(repeating: true, count: players), "\(ctx): all active")
        check(t.scores == Array(repeating: 0, count: players), "\(ctx): scores start at 0")
        check(t.roundNumber == 0 && t.phase == .playing && t.winningSeat == nil, "\(ctx): phase/round")
        check(t.currentSeat == 1 % players, "\(ctx): first actor is seat 1, got \(t.currentSeat)")
        checkInvariants(t, ctx, final: true)
    }
    check(YanivTable.newGame(playerCount: 9, seed: 1).playerCount == 5, "new game: playerCount clamps high")
    check(YanivTable.newGame(playerCount: 1, seed: 1).playerCount == 2, "new game: playerCount clamps low")
    check(YanivTable.newGame(playerCount: 3, seed: 7) == YanivTable.newGame(playerCount: 3, seed: 7), "new game: same seed matches")
    check(YanivTable.newGame(playerCount: 3, seed: 7) != YanivTable.newGame(playerCount: 3, seed: 8), "new game: different seeds differ")
}

private func plainSingleCardDiscard() {
    let ctx = "plain single discard"
    var t = yanivTable(hands: ["5H 3C 7D 9S KH", "2C 4D 6S 8H 10C"], stock: "AS 2S 3S", discard: "QD", current: 0)
    let steps = apply(&t, discardAndDraw("5H", .stock), by: 0, ctx)
    expectEvents(steps, ["discarded(0:5H)", "drew(0:stock 3S)"], ctx)
    check(t.hands[0].count == 5 && !t.hands[0].contains(yc("5H")) && t.hands[0].contains(yc("3S")), "\(ctx): hand \(names(t.hands[0]))")
    check(t.discardPile.last == yc("5H") && t.lastPlayCount == 1, "\(ctx): discard pile \(names(t.discardPile))")
    check(t.currentSeat == 1, "\(ctx): next actor")
}

private func sameRankSets() {
    let ctx = "same-rank sets"
    var t = yanivTable(hands: ["7H 7C 2D 3S 4H", "AH 2H 3H 4H 5C"], stock: "9C", discard: "KD", current: 0)
    var steps = apply(&t, discardAndDraw("7H 7C", .stock), by: 0, ctx)
    expectEvents(steps, ["discarded(0:7H 7C)", "drew(0:stock 9C)"], ctx)
    check(t.lastPlayCount == 2, "\(ctx): 2-set lastPlayCount")

    t = yanivTable(hands: ["7H 7C 7D 3S 4H", "AH 2H 3H 4H 5C"], stock: "9C", discard: "KD", current: 0)
    steps = apply(&t, discardAndDraw("7H 7C 7D", .stock), by: 0, ctx)
    check(steps.first.map { kind($0.event) } == "discarded" && t.lastPlayCount == 3, "\(ctx): 3-set")

    t = yanivTable(hands: ["7H 7C 7D 7S 4H", "AH 2H 3H 4H 5C"], stock: "9C", discard: "KD", current: 0)
    steps = apply(&t, discardAndDraw("7H 7C 7D 7S", .stock), by: 0, ctx)
    check(t.lastPlayCount == 4, "\(ctx): 4-set lastPlayCount")

    check(YanivTable.isValidCombo(ycs("7H 7C")), "\(ctx): 2-set valid")
    check(YanivTable.isValidCombo(ycs("7H 7C 7D")), "\(ctx): 3-set valid")
    check(YanivTable.isValidCombo(ycs("7H 7C 7D 7S")), "\(ctx): 4-set valid")
    check(!YanivTable.isValidCombo(ycs("7H 8C")), "\(ctx): mismatched ranks aren't a set")
}

private func setsWithJokers() {
    let ctx = "sets with jokers"
    check(YanivTable.isValidCombo(ycs("7H") + [yc("X1")]), "\(ctx): 1 real + 1 joker")
    check(YanivTable.isValidCombo(ycs("7H 7C") + [yc("X1"), yc("X2")]), "\(ctx): 2 real + 2 jokers")
    check(YanivTable.isValidCombo(ycs("7H 7C 7D 7S") + [yc("X1"), yc("X2")]), "\(ctx): all 4 + 2 jokers")

    var t = yanivTable(hands: ["7H \(name(yc("X1"))) 2D 3S 4H", "AH 2H 3H 4H 5C"], stock: "9C", discard: "KD", current: 0)
    let steps = apply(&t, .discardAndDraw(discard: [yc("7H"), yc("X1")], source: .stock), by: 0, ctx)
    expectEvents(steps, ["discarded(0:7H X1)", "drew(0:stock 9C)"], ctx)
    check(t.lastPlayCount == 2, "\(ctx): set-with-joker lastPlayCount")
}

private func runs() {
    let ctx = "runs"
    check(YanivTable.isValidCombo(ycs("3H 4H 5H")), "\(ctx): 3-run")
    check(YanivTable.isValidCombo(ycs("3H 4H 5H 6H 7H")), "\(ctx): 5-run")
    check(!YanivTable.isValidCombo(ycs("3H 4H")), "\(ctx): a 2-card run isn't valid (min 3)")
    var t = yanivTable(hands: ["3H 4H 5H 2D 6C", "AH 2H 3S 4S 5C"], stock: "9C", discard: "KD", current: 0)
    let steps = apply(&t, discardAndDraw("3H 4H 5H", .stock), by: 0, ctx)
    expectEvents(steps, ["discarded(0:3H 4H 5H)", "drew(0:stock 9C)"], ctx)
    check(t.lastPlayCount == 3, "\(ctx): run lastPlayCount")
}

private func runsWithJokers() {
    let ctx = "runs with jokers"
    // Interior gap: 3H _ 5H, a joker filling 4H.
    check(YanivTable.isValidCombo([yc("3H"), yc("X1"), yc("5H")]), "\(ctx): joker fills interior gap")
    var t = yanivTable(hands: ["3H \(name(yc("X1"))) 5H 2D 6C", "AH 2H 3S 4S 5C"], stock: "9C", discard: "KD", current: 0)
    let steps = apply(&t, .discardAndDraw(discard: [yc("3H"), yc("X1"), yc("5H")], source: .stock), by: 0, ctx)
    check(steps.first.map { kind($0.event) } == "discarded" && t.lastPlayCount == 3, "\(ctx): interior gap applied")

    // Extension past one visible end, within range: 3H 4H + joker can mean 2-3-4 or 3-4-5, either is legal.
    check(YanivTable.isValidCombo([yc("3H"), yc("4H"), yc("X1")]), "\(ctx): joker extends one end")
    // Ace anchor: the jokers can only extend upward (A-2-3), never below Ace.
    check(YanivTable.isValidCombo([yc("AH"), yc("X1"), yc("X2")]), "\(ctx): Ace + 2 jokers runs upward only")
    // King anchor: the jokers can only extend downward (J-Q-K), never above King.
    check(YanivTable.isValidCombo([yc("KH"), yc("X1"), yc("X2")]), "\(ctx): King + 2 jokers runs downward only")
    // A span too wide for the card count, even with every joker used, is invalid.
    check(!YanivTable.isValidCombo(ycs("3H 8H")), "\(ctx): span 6 can't fit in a 2-card combo")
    check(!YanivTable.isValidCombo([yc("3H"), yc("8H"), yc("X1")]), "\(ctx): span 6 can't fit even with 1 joker (needs 6)")
}

private func illegalCombos() {
    let ctx = "illegal combos"
    check(!YanivTable.isValidCombo(ycs("3H 4C 5H")), "\(ctx): mixed suits claimed as a run")
    check(!YanivTable.isValidCombo(ycs("3H 4H")), "\(ctx): mismatched ranks claimed as a set (and too short for a run)")
    check(!YanivTable.isValidCombo([yc("X1"), yc("X2")]), "\(ctx): two jokers alone are never a combo")
    check(!YanivTable.isValidCombo([]), "\(ctx): an empty combo")
    check(YanivTable.isValidCombo([yc("X1")]), "\(ctx): a single joker alone is still a valid single-card discard")
}

private func pickupEnds() {
    let ctx = "pickup ends"
    // seat 1 (whoever played before) left a 3-card run on top; the acting seat may take only its first or last card.
    var t = yanivTable(hands: ["7C 8D 9S 10H JC", "AH 2C 3D 4S 5C"], stock: "2S", discard: "6D 3H 4H 5H", lastPlayCount: 3, current: 0)
    var steps = apply(&t, discardAndDraw("7C", .pickupFirst), by: 0, ctx)
    expectEvents(steps, ["discarded(0:7C)", "drew(0:pickupFirst 3H)"], ctx)
    check(t.hands[0].contains(yc("3H")) && !t.discardPile.contains(yc("3H")), "\(ctx): took the first")
    check(sameCards(t.discardPile, ycs("6D 4H 5H 7C")), "\(ctx): remaining history \(names(t.discardPile))")

    t = yanivTable(hands: ["7C 8D 9S 10H JC", "AH 2C 3D 4S 5C"], stock: "2S", discard: "6D 3H 4H 5H", lastPlayCount: 3, current: 0)
    steps = apply(&t, discardAndDraw("7C", .pickupLast), by: 0, ctx)
    expectEvents(steps, ["discarded(0:7C)", "drew(0:pickupLast 5H)"], ctx)
    check(t.hands[0].contains(yc("5H")) && !t.discardPile.contains(yc("5H")), "\(ctx): took the last")

    // Single-card previous play: first and last resolve to the same card.
    var single1 = yanivTable(hands: ["7C 8D 9S 10H JC", "AH 2C 3D 4S 5C"], stock: "2S", discard: "6D", lastPlayCount: 1, current: 0)
    let first = apply(&single1, discardAndDraw("7C", .pickupFirst), by: 0, "\(ctx) single first")
        .compactMap { if case .drew(_, _, let card) = $0.event { return card } else { return nil } }
    var single2 = yanivTable(hands: ["7C 8D 9S 10H JC", "AH 2C 3D 4S 5C"], stock: "2S", discard: "6D", lastPlayCount: 1, current: 0)
    let last = apply(&single2, discardAndDraw("7C", .pickupLast), by: 0, "\(ctx) single last")
        .compactMap { if case .drew(_, _, let card) = $0.event { return card } else { return nil } }
    check(first == [yc("6D")] && last == [yc("6D")], "\(ctx): single-card play, first == last")
}

private func stockExhaustionReshuffle() {
    let ctx = "stock exhaustion reshuffle"
    var t = yanivTable(hands: ["7C 8D 9S 10H JC", "AH 2C 3D 4S 5C"], stock: "", discard: "6D 3H 4H", lastPlayCount: 2, current: 0)
    let steps = apply(&t, discardAndDraw("7C", .stock), by: 0, ctx)
    check(steps.map { kind($0.event) } == ["discarded", "stockReshuffled", "drew"], "\(ctx): events \(steps.map { describe($0.event) })")
    // The just-made play (7C) is the current top-of-pile combo, excluded from the reshuffle; everything else goes back.
    check(t.discardPile == ycs("7C"), "\(ctx): surviving discard pile \(names(t.discardPile))")
    check(t.stock.count == 2, "\(ctx): stock count after reshuffle + draw, got \(t.stock.count)")
    check(t.hands[0].count == 5, "\(ctx): drew exactly one")
    let reshuffledPool = Set(ycs("6D 3H 4H").map(\.id))
    check(reshuffledPool.isSubset(of: Set(t.stock.map(\.id) + t.hands[0].map(\.id))), "\(ctx): reshuffled cards ended up in the stock or the drawing hand")
}

private func successfulYanivCall() {
    let ctx = "successful Yaniv call"
    var t = yanivTable(hands: ["AH 2C", "KH QD 5S", "7C 8D 9S"], discard: "6D", scores: [10, 20, 30], current: 0)
    check(t.canCallYaniv(forSeat: 0), "\(ctx): caller total \(t.handValue(forSeat: 0))")
    let steps = apply(&t, .callYaniv, by: 0, ctx)
    check(steps.map { kind($0.event) } == ["roundScored", "roundBegan"], "\(ctx): events \(steps.map { describe($0.event) })")
    guard case .roundScored(let result) = steps[0].event else { check(false, "\(ctx): no roundScored"); return }
    check(!result.isAsaf && result.callerSeat == 0, "\(ctx): asaf/caller \(result.isAsaf)")
    check(result.deltas[0] == 0, "\(ctx): caller scores 0")
    check(result.deltas[1] == 25 && result.deltas[2] == 24, "\(ctx): others score their own totals \(String(describing: result.deltas))")
    check(result.scoresAfter == [10, 45, 54], "\(ctx): scores after \(result.scoresAfter)")
    check(result.nextStarter == 0, "\(ctx): the caller kept the lowest total, so starts next, got \(String(describing: result.nextStarter))")
    guard case .roundBegan(let round, let seat) = steps[1].event else { check(false, "\(ctx): no roundBegan"); return }
    check(round == 1 && seat == 0, "\(ctx): roundBegan round \(round) seat \(seat)")
    checkInvariants(t, ctx, final: true)
}

private func asafOneBeater() {
    let ctx = "Asaf, one beater"
    var t = yanivTable(hands: ["3H 2C", "AH", "9S 9D"], discard: "6D", scores: [0, 0, 0], current: 0)
    check(t.canCallYaniv(forSeat: 0), "\(ctx): caller total \(t.handValue(forSeat: 0))")
    let steps = apply(&t, .callYaniv, by: 0, ctx)
    guard case .roundScored(let result) = steps[0].event else { check(false, "\(ctx): no roundScored"); return }
    check(result.isAsaf, "\(ctx): should be Asaf")
    check(result.deltas[0] == 5 + 30, "\(ctx): caller pays hand + 30, got \(String(describing: result.deltas[0]))")
    check(result.deltas[1] == 1 && result.deltas[2] == 18, "\(ctx): non-callers score their own totals, not 0, got \(String(describing: result.deltas))")
}

private func asafThreeWayTie() {
    let ctx = "Asaf, 3-way tie for lowest"
    var t = yanivTable(hands: ["4H", "4C", "4D"], discard: "6D", scores: [0, 0, 0], current: 0)
    let steps = apply(&t, .callYaniv, by: 0, ctx)
    guard case .roundScored(let result) = steps[0].event else { check(false, "\(ctx): no roundScored"); return }
    check(result.isAsaf, "\(ctx): a tie is Asaf, not success")
    check(result.deltas == [34, 4, 4], "\(ctx): deltas \(String(describing: result.deltas)) — nobody but the caller gets a special 0")
}

private func nextStarterTieBreak() {
    var ctx = "next-round starter, tie-break clockwise from caller's left"
    var t = yanivTable(hands: ["2H", "3H", "2C", "9S"], discard: "6D", scores: [0, 0, 0, 0], current: 1)
    var steps = apply(&t, .callYaniv, by: 1, ctx)
    guard case .roundScored(let tieResult) = steps[0].event else { check(false, "\(ctx): no roundScored"); return }
    check(tieResult.nextStarter == 2, "\(ctx): seat 0 and 2 tie at 2; clockwise from caller 1's left hits seat 2 first, got \(String(describing: tieResult.nextStarter))")

    ctx = "next-round starter, fallback when the natural pick is eliminated"
    t = yanivTable(hands: ["3H", "AH", "10D"], discard: "6D", scores: [0, 205, 0], current: 0)
    steps = apply(&t, .callYaniv, by: 0, ctx)
    guard case .roundScored(let fallbackResult) = steps[0].event else { check(false, "\(ctx): no roundScored"); return }
    check(fallbackResult.newlyEliminated == [1], "\(ctx): seat 1 (the natural pick, total 1) should be eliminated this round, got \(fallbackResult.newlyEliminated)")
    check(fallbackResult.nextStarter == 2, "\(ctx): falls back to the next active seat clockwise from the caller, got \(String(describing: fallbackResult.nextStarter))")
}

private func scoreThresholds() {
    let ctx = "score thresholds"
    func run(_ before: Int) -> (after: Int, eliminated: Bool) {
        var t = yanivTable(hands: ["5H", "AH"], discard: "6D", scores: [before, 0], current: 1)
        let steps = apply(&t, .callYaniv, by: 1, ctx)
        guard case .roundScored(let result) = steps[0].event else { check(false, "\(ctx): no roundScored"); return (before, false) }
        return (result.scoresAfter[0], result.newlyEliminated.contains(0))
    }
    let hundred = run(95)
    check(hundred == (50, false), "\(ctx): exactly 100 halves to 50, got \(hundred)")
    let twoHundred = run(195)
    check(twoHundred == (100, false), "\(ctx): exactly 200 halves to 100, got \(twoHundred)")
    let over = run(196)
    check(over == (201, true), "\(ctx): over 200 eliminates and freezes the score, got \(over)")
}

private func noWinnerEdgeCase() {
    let ctx = "no-winner edge case (both eliminated at once)"
    var t = yanivTable(hands: ["3H", "5H"], discard: "6D", scores: [198, 180], current: 1)
    let steps = apply(&t, .callYaniv, by: 1, ctx)
    check(steps.map { kind($0.event) } == ["roundScored", "gameOver"], "\(ctx): events \(steps.map { describe($0.event) })")
    check(t.phase == .gameOver && t.winningSeat == nil, "\(ctx): phase \(t.phase) winner \(String(describing: t.winningSeat))")
    check(t.activeSeats == [false, false], "\(ctx): both eliminated")
}

private func fullRoundEachPlayerCount() {
    for players in 2...5 {
        let ctx = "\(players)p full round"
        let pool = ["AH", "AC", "AD", "AS", "2H"]
        var t = yanivTable(hands: Array(pool.prefix(players)), discard: "KD", current: 0)
        check(t.canCallYaniv(forSeat: 0), "\(ctx): caller can call, total \(t.handValue(forSeat: 0))")
        let steps = apply(&t, .callYaniv, by: 0, ctx)
        check(steps.map { kind($0.event) } == ["roundScored", "roundBegan"], "\(ctx): events \(steps.map { describe($0.event) })")
        check(t.roundNumber == 1 && t.phase == .playing, "\(ctx): advanced to round 1")
        check(t.hands.allSatisfy { $0.count == 5 } && t.discardPile.count == 1 && t.lastPlayCount == 1, "\(ctx): fresh deal")
        checkInvariants(t, ctx, final: true)
    }
}

private func illegalDecisions() {
    let ctx = "illegal decisions"
    let t = yanivTable(hands: ["3H 4H 5H 7C 9S", "AH 2C 3D 4S 5C"], stock: "8H", discard: "6D 3S 4S 5S", lastPlayCount: 3, current: 0)
    expectThrow(t, discardAndDraw("AH", .stock), by: 1, .notYourTurn, "\(ctx): wrong seat can't act")
    expectThrow(t, discardAndDraw("AH", .stock), by: 0, .cardsNotInHand, "\(ctx): a card from another hand")
    expectThrow(t, discardAndDraw("3H 4H", .stock), by: 0, .invalidCombo, "\(ctx): mismatched ranks, too short for a run")
    expectThrow(t, .callYaniv, by: 0, .notLowEnoughToCall, "\(ctx): hand total too high to call")
    var over = t
    over.phase = .gameOver
    expectThrow(over, discardAndDraw("3H", .stock), by: 0, .wrongPhase, "\(ctx): after the game")
    var eliminated = t
    eliminated.activeSeats[0] = false
    eliminated.currentSeat = 1
    expectThrow(eliminated, discardAndDraw("AH", .stock), by: 0, .notActiveSeat, "\(ctx): eliminated seat can't act")
    // Defensive: pickupUnavailable when there's genuinely no previous play to pick up from.
    var malformed = t
    malformed.discardPile = []
    malformed.lastPlayCount = 1
    expectThrow(malformed, discardAndDraw("3H", .pickupFirst), by: 0, .pickupUnavailable, "\(ctx): no previous play to pick up from")
    check(YanivTable.isValidCombo(ycs("3H 4H 5H")) && t.hands[0].contains(where: { $0.id == yc("3H").id }), "\(ctx): sanity, the run is otherwise legal")
}
