import Foundation

// Named rule scenarios (SPEC §2.5).
func runScenarios() {
    newGameShapes()
    plainSingleCardDiscard()
    sameRankSets()
    setsWithJokers()
    runs()
    runsWithJokers()
    runsLieInRankOrder()
    setsLieAsPicked()
    illegalCombos()
    pickupEnds()
    stockExhaustionReshuffle()
    stockNeverRestsEmpty()
    successfulYanivCall()
    asafOneBeater()
    asafThreeWayTie()
    nextStarterTieBreak()
    scoreThresholds()
    halvingNeedsPointsThisRound()
    noWinnerEdgeCase()
    lowestBustWinsVariant()
    rulesTravelInTheTable()
    roundsShuffleIndependently()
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
    var t = yanivTable(hands: ["7H 7C 2D 3S 4H", "AH 2H 3H 4H 5C"], stock: "8S 9C", discard: "KD", current: 0)
    var steps = apply(&t, discardAndDraw("7H 7C", .stock), by: 0, ctx)
    expectEvents(steps, ["discarded(0:7H 7C)", "drew(0:stock 9C)"], ctx)
    check(t.lastPlayCount == 2, "\(ctx): 2-set lastPlayCount")

    t = yanivTable(hands: ["7H 7C 7D 3S 4H", "AH 2H 3H 4H 5C"], stock: "8S 9C", discard: "KD", current: 0)
    steps = apply(&t, discardAndDraw("7H 7C 7D", .stock), by: 0, ctx)
    check(steps.first.map { kind($0.event) } == "discarded" && t.lastPlayCount == 3, "\(ctx): 3-set")

    t = yanivTable(hands: ["7H 7C 7D 7S 4H", "AH 2H 3H 4H 5C"], stock: "8S 9C", discard: "KD", current: 0)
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

    var t = yanivTable(hands: ["7H \(name(yc("X1"))) 2D 3S 4H", "AH 2H 3H 4H 5C"], stock: "8S 9C", discard: "KD", current: 0)
    let steps = apply(&t, .discardAndDraw(discard: [yc("7H"), yc("X1")], source: .stock), by: 0, ctx)
    expectEvents(steps, ["discarded(0:7H X1)", "drew(0:stock 9C)"], ctx)
    check(t.lastPlayCount == 2, "\(ctx): set-with-joker lastPlayCount")
}

private func runs() {
    let ctx = "runs"
    check(YanivTable.isValidCombo(ycs("3H 4H 5H")), "\(ctx): 3-run")
    check(YanivTable.isValidCombo(ycs("3H 4H 5H 6H 7H")), "\(ctx): 5-run")
    check(!YanivTable.isValidCombo(ycs("3H 4H")), "\(ctx): a 2-card run isn't valid (min 3)")
    var t = yanivTable(hands: ["3H 4H 5H 2D 6C", "AH 2H 3S 4S 5C"], stock: "8S 9C", discard: "KD", current: 0)
    let steps = apply(&t, discardAndDraw("3H 4H 5H", .stock), by: 0, ctx)
    expectEvents(steps, ["discarded(0:3H 4H 5H)", "drew(0:stock 9C)"], ctx)
    check(t.lastPlayCount == 3, "\(ctx): run lastPlayCount")
}

private func runsWithJokers() {
    let ctx = "runs with jokers"
    // Interior gap: 3H _ 5H, a joker filling 4H.
    check(YanivTable.isValidCombo([yc("3H"), yc("X1"), yc("5H")]), "\(ctx): joker fills interior gap")
    var t = yanivTable(hands: ["3H \(name(yc("X1"))) 5H 2D 6C", "AH 2H 3S 4S 5C"], stock: "8S 9C", discard: "KD", current: 0)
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

/// A run is laid in rank order whatever order its cards were picked in, with jokers where they stand in the run:
/// the next player may take its lowest or its highest card and nothing between.
private func runsLieInRankOrder() {
    let ctx = "runs lie in rank order"
    func laid(_ text: String) -> String { names(YanivTable.laidOrder(of: ycs(text))) }
    check(laid("2H AH 3H") == "AH 2H 3H", "\(ctx): picked 2, A, 3 → \(laid("2H AH 3H"))")
    check(laid("7H 5H 6H") == "5H 6H 7H", "\(ctx): picked 7, 5, 6 → \(laid("7H 5H 6H"))")
    check(laid("5H 7H X1") == "5H X1 7H", "\(ctx): a joker fills the gap → \(laid("5H 7H X1"))")
    check(laid("X1 4H 3H") == "3H 4H X1", "\(ctx): a spare joker goes above the highest card → \(laid("X1 4H 3H"))")
    check(laid("KH X1 QH") == "X1 QH KH", "\(ctx): nothing lies above a King → \(laid("KH X1 QH"))")
    check(laid("X2 QH X1 JH") == "X2 JH QH X1", "\(ctx): one joker above the Queen, the other below the Jack → \(laid("X2 QH X1 JH"))")
    check(laid("8H X2 5H X1") == "5H X1 X2 8H", "\(ctx): two jokers fill a gap of two → \(laid("8H X2 5H X1"))")
    check(laid("X2 3H X1 AH") == "AH X1 3H X2", "\(ctx): a gap, then a spare → \(laid("X2 3H X1 AH"))")
    check(laid("9H 7H 8H 6H 5H") == "5H 6H 7H 8H 9H", "\(ctx): five cards → \(laid("9H 7H 8H 6H 5H"))")
    check(laid("4H") == "4H" && laid("4H 3H") == "4H 3H", "\(ctx): one card, and two that are no combo, are left alone")

    // The pile, the event and the next player's pickups all follow the laid order.
    var t = yanivTable(hands: ["2H AH 3H 9D KC", "7C 8D 9S 10H JC"], stock: "2S 4S", discard: "QD", current: 0)
    var steps = apply(&t, discardAndDraw("2H AH 3H", .stock), by: 0, ctx)
    expectEvents(steps, ["discarded(0:AH 2H 3H)", "drew(0:stock 4S)"], ctx)
    check(names(t.lastPlay) == "AH 2H 3H", "\(ctx): the pile holds \(names(t.lastPlay))")
    var first = t, last = t
    steps = apply(&first, discardAndDraw("7C", .pickupFirst), by: 1, ctx)
    expectEvents(steps, ["discarded(1:7C)", "drew(1:pickupFirst AH)"], "\(ctx), first")
    steps = apply(&last, discardAndDraw("7C", .pickupLast), by: 1, ctx)
    expectEvents(steps, ["discarded(1:7C)", "drew(1:pickupLast 3H)"], "\(ctx), last")

    // A joker picked last (where the sorted hand shows it) still lies in the gap it fills: it can't be taken.
    t = yanivTable(hands: ["5H 7H X1 9D KC", "7C 8D 9S 10H JC"], stock: "2S 4S", discard: "QD", current: 0)
    _ = apply(&t, discardAndDraw("5H 7H X1", .stock), by: 0, ctx)
    check(names(t.lastPlay) == "5H X1 7H", "\(ctx): joker run on the pile \(names(t.lastPlay))")
    steps = apply(&t, discardAndDraw("7C", .pickupLast), by: 1, ctx)
    expectEvents(steps, ["discarded(1:7C)", "drew(1:pickupLast 7H)"], "\(ctx), joker run")
}

/// A set has no order of its own: it lies as its player picked it, and that decides its two ends.
private func setsLieAsPicked() {
    let ctx = "sets lie as picked"
    func laid(_ text: String) -> String { names(YanivTable.laidOrder(of: ycs(text))) }
    check(laid("7C 7H 7D") == "7C 7H 7D" && laid("7D 7C 7H") == "7D 7C 7H", "\(ctx): three of a rank")
    check(laid("X1 7H X2") == "X1 7H X2", "\(ctx): one card and two jokers is a set, not a run → \(laid("X1 7H X2"))")
    check(laid("7H X1 7C") == "7H X1 7C", "\(ctx): a joker in a set stays where it was put")
    check(YanivTable.isSet(ycs("7C 7H")) && YanivTable.isSet(ycs("7H X1")) && !YanivTable.isSet(ycs("5H 6H 7H")) && !YanivTable.isSet(ycs("7H")),
          "\(ctx): isSet")

    var t = yanivTable(hands: ["7D 7C 7H 9D KC", "AC 8D 9S 10H JC"], stock: "2S 4S", discard: "QD", current: 0)
    _ = apply(&t, discardAndDraw("7D 7C 7H", .stock), by: 0, ctx)
    check(names(t.lastPlay) == "7D 7C 7H", "\(ctx): the pile holds \(names(t.lastPlay))")
    let steps = apply(&t, discardAndDraw("AC", .pickupFirst), by: 1, ctx)
    expectEvents(steps, ["discarded(1:AC)", "drew(1:pickupFirst 7D)"], ctx)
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

/// The buried cards go back into the stock as soon as its last card is drawn, not when the next player finds it empty.
private func stockNeverRestsEmpty() {
    let ctx = "stock never rests empty"
    var t = yanivTable(hands: ["7C 8D 9S 10H JC", "AH 2C 3D 4S 5C"], stock: "KS", discard: "6D 3H 4H", lastPlayCount: 2, current: 0)
    var steps = apply(&t, discardAndDraw("7C", .stock), by: 0, ctx)
    check(steps.map { kind($0.event) } == ["discarded", "drew", "stockReshuffled"], "\(ctx): events \(steps.map { describe($0.event) })")
    check(t.hands[0].contains(yc("KS")), "\(ctx): drew the last stock card")
    check(t.discardPile == ycs("7C") && sameCards(t.stock, ycs("6D 3H 4H")), "\(ctx): pile \(names(t.discardPile)), stock \(names(t.stock))")
    check(steps.last?.after == t && t.currentSeat == 1, "\(ctx): the last step carries the final table")

    // Taking a card from the pile leaves the stock as it was: nothing to reshuffle.
    t = yanivTable(hands: ["7C 8D 9S 10H JC", "AH 2C 3D 4S 5C"], stock: "KS", discard: "6D 3H 4H", lastPlayCount: 2, current: 0)
    steps = apply(&t, discardAndDraw("7C", .pickupLast), by: 0, ctx)
    check(steps.map { kind($0.event) } == ["discarded", "drew"] && t.stock == ycs("KS"), "\(ctx): a pickup: \(steps.map { describe($0.event) })")

    // With nothing buried there is nothing to shuffle, and the turn still ends.
    t = yanivTable(hands: ["7C 8D 9S 10H JC", "AH 2C 3D 4S 5C"], stock: "KS", discard: "6D", lastPlayCount: 1, current: 0)
    steps = apply(&t, discardAndDraw("7C", .pickupFirst), by: 0, ctx)
    check(steps.map { kind($0.event) } == ["discarded", "drew"], "\(ctx): nothing buried: \(steps.map { describe($0.event) })")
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

/// A score is halved by the points that land it there, never again while it rests there (200 became 100, then a round won).
private func halvingNeedsPointsThisRound() {
    let ctx = "halving needs points this round"
    var t = yanivTable(hands: ["AH 2C", "KH QD 5S", "7C 8D 9S"], discard: "6D", scores: [100, 40, 78], current: 0)
    var steps = apply(&t, .callYaniv, by: 0, ctx)
    guard case .roundScored(let resting) = steps[0].event else { check(false, "\(ctx): no roundScored"); return }
    check(resting.deltas[0] == 0 && resting.scoresAfter == [100, 65, 102] && resting.halved.isEmpty,
          "\(ctx): a caller resting on 100 stays there, got \(resting.scoresAfter) halved \(resting.halved)")

    // A hand of jokers adds nothing either.
    t = yanivTable(hands: ["AH", "X1 X2", "7C 8D 9S"], discard: "6D", scores: [10, 100, 76], current: 0)
    steps = apply(&t, .callYaniv, by: 0, ctx)
    guard case .roundScored(let jokers) = steps[0].event else { check(false, "\(ctx): no roundScored"); return }
    check(jokers.isAsaf && jokers.deltas[1] == 0 && jokers.scoresAfter[1] == 100 && jokers.scoresAfter[2] == 50 && jokers.halved == [2],
          "\(ctx): an all-joker hand on 100 stays there, got \(jokers.scoresAfter) halved \(jokers.halved)")

    // Landing there with points is halved, and says so.
    t = yanivTable(hands: ["AH", "5H", "10C"], discard: "6D", scores: [0, 95, 190], current: 0)
    steps = apply(&t, .callYaniv, by: 0, ctx)
    guard case .roundScored(let landing) = steps[0].event else { check(false, "\(ctx): no roundScored"); return }
    check(landing.scoresAfter == [0, 50, 100] && landing.halved == [1, 2] && landing.newlyEliminated.isEmpty,
          "\(ctx): 95 + 5 and 190 + 10 are halved, got \(landing.scoresAfter) halved \(landing.halved)")
}

/// Rules without `lowestBustWins`: a call that takes everyone left over the limit ends the game with no winner.
private func noWinnerEdgeCase() {
    let ctx = "no-winner edge case (both eliminated at once)"
    let rules = YanivRules(callLimit: 5, eliminationScore: 200, lowestBustWins: false)
    var t = yanivTable(hands: ["3H", "5H"], discard: "6D", scores: [198, 180], current: 1, rules: rules)
    let steps = apply(&t, .callYaniv, by: 1, ctx)
    check(steps.map { kind($0.event) } == ["roundScored", "gameOver"], "\(ctx): events \(steps.map { describe($0.event) })")
    check(t.phase == .gameOver && t.winningSeat == nil, "\(ctx): phase \(t.phase) winner \(String(describing: t.winningSeat))")
    check(t.activeSeats == [false, false], "\(ctx): both eliminated")
}

/// The same ending under the standard rules: the seat that went over by least wins.
private func lowestBustWinsVariant() {
    let ctx = "lowest bust wins"
    let rules = YanivRules.standard
    var t = yanivTable(hands: ["3H", "5H"], discard: "6D", scores: [198, 180], current: 1, rules: rules)
    var steps = apply(&t, .callYaniv, by: 1, ctx)
    check(steps.map { kind($0.event) } == ["roundScored", "gameOver"], "\(ctx): events \(steps.map { describe($0.event) })")
    guard case .roundScored(let two) = steps[0].event else { check(false, "\(ctx): no roundScored"); return }
    check(two.scoresAfter == [201, 215] && two.newlyEliminated == [1], "\(ctx): scores \(two.scoresAfter), out \(two.newlyEliminated)")
    check(t.phase == .gameOver && t.winningSeat == 0 && t.activeSeats == [true, false], "\(ctx): winner \(String(describing: t.winningSeat))")

    // Three seats going over together, two of them level: the lower hand takes it.
    t = yanivTable(hands: ["4H", "2H", "4C"], discard: "6D", scores: [199, 201 - 2, 197], current: 0, rules: rules)
    steps = apply(&t, .callYaniv, by: 0, ctx)
    guard case .roundScored(let three) = steps[0].event else { check(false, "\(ctx): no roundScored"); return }
    check(three.isAsaf && three.scoresAfter == [233, 201, 201], "\(ctx): three seats \(three.scoresAfter)")
    check(t.winningSeat == 1 && three.newlyEliminated == [0, 2], "\(ctx): level on 201, the lower hand wins, got \(String(describing: t.winningSeat))")

    // Level on score and on hand: the first of them clockwise from the caller's left.
    t = yanivTable(hands: ["4H", "4D", "4C"], discard: "6D", scores: [199, 197, 197], current: 0, rules: rules)
    steps = apply(&t, .callYaniv, by: 0, ctx)
    check(t.winningSeat == 1, "\(ctx): level on everything, first from the caller's left, got \(String(describing: t.winningSeat))")
    t = yanivTable(hands: ["4H", "4D", "4C"], discard: "6D", scores: [197, 197, 199], current: 2, rules: rules)
    steps = apply(&t, .callYaniv, by: 2, ctx)
    check(t.winningSeat == 0, "\(ctx): caller 2, first from its left is seat 0, got \(String(describing: t.winningSeat))")

    // One seat left standing is an ordinary win under either rule.
    t = yanivTable(hands: ["3H", "KH"], discard: "6D", scores: [10, 195], current: 0, rules: rules)
    steps = apply(&t, .callYaniv, by: 0, ctx)
    check(t.winningSeat == 0 && t.activeSeats == [true, false], "\(ctx): an ordinary win")
}

/// The call limit and the elimination score are the table's own, so a game keeps the ones it began with.
private func rulesTravelInTheTable() {
    let ctx = "rules travel in the table"
    let standard = YanivTable.newGame(playerCount: 3, seed: 5)
    check(standard.rules == .standard && standard.rules.callLimit == 5 && standard.rules.eliminationScore == 200 && standard.rules.lowestBustWins,
          "\(ctx): a new game takes the standard rules")
    check(standard.rules.halvingScores == [100, 200], "\(ctx): halving scores \(standard.rules.halvingScores)")

    let short = YanivRules(callLimit: 7, eliminationScore: 100, lowestBustWins: false)
    check(YanivTable.newGame(playerCount: 3, seed: 5, rules: short).rules == short, "\(ctx): a new game keeps the rules it is given")
    var t = yanivTable(hands: ["4H 3C", "KH", "10C", "KD QD"], discard: "6D", scores: [0, 40, 90, 85], current: 0, rules: short)
    check(t.canCallYaniv(forSeat: 0), "\(ctx): 7 may call at a limit of 7")
    check(!yanivTable(hands: ["4H 3C", "KH"], discard: "6D", current: 0).canCallYaniv(forSeat: 0), "\(ctx): and not at 5")
    let steps = apply(&t, .callYaniv, by: 0, ctx)
    guard case .roundScored(let result) = steps[0].event else { check(false, "\(ctx): no roundScored"); return }
    check(result.scoresAfter == [0, 25, 50, 105] && result.halved == [1, 2] && result.newlyEliminated == [3],
          "\(ctx): to 100: 50 and 100 are halved, 105 is out, got \(result.scoresAfter) halved \(result.halved) out \(result.newlyEliminated)")
    if let data = try? JSONEncoder().encode(t), let decoded = try? JSONDecoder().decode(YanivTable.self, from: data) {
        check(decoded.rules == short && decoded == t, "\(ctx): the rules survive a round trip")
    } else {
        check(false, "\(ctx): round trip failed")
    }
}

/// One round's shuffle says nothing about a later one's. (Stepping the seed along the generator's own stride made
/// each round's deck the one before it drawn one number late: a card turned up in the same hand rounds apart
/// three to eight times as often as chance.)
private func roundsShuffleIndependently() {
    let ctx = "rounds shuffle independently"
    let seeds = 20_000, window = 10
    var worst = 0.0, worstCase = ""
    for lag in 1...10 {
        var hits = Array(repeating: 0, count: window * window)
        for seed in 0..<seeds {
            let early = YanivTable.shuffledDeck(seed: UInt64(seed) &* 7_919 &+ 11, round: 2)
            let late = YanivTable.shuffledDeck(seed: UInt64(seed) &* 7_919 &+ 11, round: 2 + lag)
            for i in 0..<window {
                for j in 0..<window where early[53 - i].id == late[53 - j].id { hits[i * window + j] += 1 }
            }
        }
        for (index, count) in hits.enumerated() {
            let rate = Double(count) / Double(seeds)
            if rate > worst { worst = rate; worstCase = "lag \(lag), card \(index / window) against card \(index % window)" }
        }
    }
    // Chance is 1 in 54 (1.85%); over a thousand pairs of positions the largest sits a little above it.
    check(worst < 0.026, "\(ctx): a dealt card repeats \(String(format: "%.2f", worst * 100))% of the time (\(worstCase)); chance is 1.85%")
    check(YanivTable.shuffledDeck(seed: 9, round: 0) != YanivTable.shuffledDeck(seed: 9, round: 1), "\(ctx): two rounds, two decks")
    check(Set(YanivTable.shuffledDeck(seed: 9, round: 3).map(\.id)) == Set(0..<54), "\(ctx): a whole deck")
    print(String(format: "shuffle: the most a dealt card repeats in a later round is %.2f%% (chance 1.85%%)", worst * 100))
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
