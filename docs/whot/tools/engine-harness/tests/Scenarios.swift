import Foundation

func runScenarios() {
    scenarioOrdinaryMatches()
    scenarioWhotNamesEverySuit()
    scenarioFirstPlayUnconstrained()
    scenarioHoldOnChainedTwice()
    scenarioPickTwoStackedTwiceThenBroken()
    scenarioPickThreeStackedOnceThenBroken()
    scenarioNoCrossStacking()
    scenarioWhotDoesNotAnswerPickTwo()
    scenarioSuspensionSkipsOne()
    scenarioStarEightSkipsTwo()
    scenarioGeneralMarket()
    scenarioMarketReshuffleMidDraw()
    scenarioMarketReshufflePickTwoPayoff()
    scenarioWinningEmptiesHandBeforeEffect()
    scenarioNoLegalPlayForcesSingleDraw()
    scenarioReshuffleComesUpShort()
    scenarioIllegalDecisionsThrow()
    scenarioReplayMatchesRealPlay()
}

/// An ordinary suit match, and an ordinary number match across two different suits sharing a number.
func scenarioOrdinaryMatches() {
    var t = table(hands: [[wc(.circle, 7)], [wc(.triangle, 1)]], discard: [wc(.circle, 3)], calledSuit: .circle)
    check(t.isLegal(wc(.circle, 7), by: 0), "suit match: Circle 7 legal on a Circle top")
    _ = apply(&t, .play(card: wc(.circle, 7), calledSuit: nil), by: 0, "suit match")
    check(t.topCard == wc(.circle, 7), "suit match: top card updated")
    checkInvariants(t, "suit match after play", final: true)

    var t2 = table(hands: [[wc(.star, 7)], [wc(.triangle, 1)]], discard: [wc(.circle, 7)], calledSuit: .circle)
    check(t2.isLegal(wc(.star, 7), by: 0), "number match: Star 7 legal on a Circle 7 top")
    _ = apply(&t2, .play(card: wc(.star, 7), calledSuit: nil), by: 0, "number match")
    check(t2.calledSuit == .star, "number match: calledSuit follows the played card's own suit")
    checkInvariants(t2, "number match after play", final: true)
}

/// A Whot played on anything, naming each of the five suits in turn.
func scenarioWhotNamesEverySuit() {
    for (index, suit) in WhotSuit.allCases.enumerated() {
        var t = table(hands: [[whot(index)], [wc(.circle, 1)]], discard: [wc(.triangle, 5)], calledSuit: .triangle)
        check(t.isLegal(whot(index), by: 0), "whot always legal, naming \(suit)")
        let steps = apply(&t, .play(card: whot(index), calledSuit: suit), by: 0, "whot names \(suit)")
        check(t.calledSuit == suit, "whot: calledSuit becomes \(suit)")
        check(steps.first?.event == .played(seat: 0, card: whot(index), calledSuit: suit), "whot: played event carries the named suit")
        checkInvariants(t, "after whot names \(suit)", final: true)
    }
}

/// The very first play of the game is unconstrained — including a Whot as the opener.
func scenarioFirstPlayUnconstrained() {
    var t = table(hands: [[wc(.cross, 11)], [wc(.star, 2)]], discard: [])
    check(t.calledSuit == nil && t.topCard == nil, "first play: no top card yet")
    check(t.isLegal(wc(.cross, 11), by: 0), "first play: an unrelated card is legal")
    _ = apply(&t, .play(card: wc(.cross, 11), calledSuit: nil), by: 0, "first play")
    check(t.calledSuit == .cross, "first play: calledSuit set from the opener")

    var t2 = table(hands: [[whot(0)], [wc(.star, 2)]], discard: [])
    check(t2.isLegal(whot(0), by: 0), "first play: a Whot can open the game")
    _ = apply(&t2, .play(card: whot(0), calledSuit: .star), by: 0, "first play whot opener")
    check(t2.calledSuit == .star, "first play whot opener: calledSuit set")
}

/// Hold On chained twice by the same seat: the turn never leaves them.
func scenarioHoldOnChainedTwice() {
    var t = table(hands: [[wc(.circle, 1), wc(.triangle, 1)], [wc(.star, 3)]], discard: [wc(.circle, 5)], calledSuit: .circle)
    _ = apply(&t, .play(card: wc(.circle, 1), calledSuit: nil), by: 0, "hold on 1")
    check(t.currentSeat == 0, "hold on: seat unchanged after the first Hold On")
    _ = apply(&t, .play(card: wc(.triangle, 1), calledSuit: nil), by: 0, "hold on 2")
    check(t.currentSeat == 0, "hold on: seat unchanged after the second Hold On")
    checkInvariants(t, "after chained hold ons", final: true)
}

/// A Pick Two started, stacked twice more (2 -> 4 -> 6), then broken by a draw of 6.
func scenarioPickTwoStackedTwiceThenBroken() {
    var t = table(hands: [[wc(.circle, 2), wc(.cross, 1)], [wc(.triangle, 2), wc(.cross, 3)],
                          [wc(.square, 2), wc(.cross, 10)], [wc(.star, 3)]],
                  discard: [wc(.circle, 7)], calledSuit: .circle)
    _ = apply(&t, .play(card: wc(.circle, 2), calledSuit: nil), by: 0, "pick two start")
    check(t.pendingPenalty == WhotPenalty(kind: .pickTwo, amount: 2), "pick two: starts at 2")
    _ = apply(&t, .play(card: wc(.triangle, 2), calledSuit: nil), by: 1, "pick two stack 1")
    check(t.pendingPenalty == WhotPenalty(kind: .pickTwo, amount: 4), "pick two: stacks to 4")
    _ = apply(&t, .play(card: wc(.square, 2), calledSuit: nil), by: 2, "pick two stack 2")
    check(t.pendingPenalty == WhotPenalty(kind: .pickTwo, amount: 6), "pick two: stacks to 6")
    check(t.currentSeat == 3, "pick two: turn reaches seat 3")
    check(t.mustDraw(forSeat: 3), "pick two: seat 3 has no 2 to answer with")
    let steps = apply(&t, .draw, by: 3, "pick two broken")
    check(steps.last?.event == .drew(seat: 3, count: 6), "pick two broken: seat 3 draws 6")
    check(t.pendingPenalty == nil, "pick two: penalty cleared after payoff")
    check(t.hands[3].count == 7, "pick two: seat 3's hand grew by 6")
    checkInvariants(t, "after pick two broken", final: true)
}

/// A Pick Three started, stacked once more (3 -> 6), then broken by a draw of 6.
func scenarioPickThreeStackedOnceThenBroken() {
    var t = table(hands: [[wc(.circle, 5), wc(.cross, 1)], [wc(.triangle, 5), wc(.cross, 3)], [wc(.star, 1)]],
                  discard: [wc(.circle, 1)], calledSuit: .circle)
    _ = apply(&t, .play(card: wc(.circle, 5), calledSuit: nil), by: 0, "pick three start")
    check(t.pendingPenalty == WhotPenalty(kind: .pickThree, amount: 3), "pick three: starts at 3")
    _ = apply(&t, .play(card: wc(.triangle, 5), calledSuit: nil), by: 1, "pick three stack")
    check(t.pendingPenalty == WhotPenalty(kind: .pickThree, amount: 6), "pick three: stacks to 6")
    check(t.currentSeat == 2, "pick three: turn reaches seat 2")
    let steps = apply(&t, .draw, by: 2, "pick three broken")
    check(steps.last?.event == .drew(seat: 2, count: 6), "pick three broken: seat 2 draws 6")
    check(t.pendingPenalty == nil, "pick three: penalty cleared after payoff")
    checkInvariants(t, "after pick three broken", final: true)
}

/// Pick Two and Pick Three never cross-stack: a plain 2 doesn't answer a pending Pick Three and vice versa.
func scenarioNoCrossStacking() {
    let t = table(hands: [[wc(.circle, 2)], [wc(.star, 1)]], discard: [wc(.cross, 5)], calledSuit: .cross,
                  pendingPenalty: WhotPenalty(kind: .pickThree, amount: 3), current: 0)
    check(!t.isLegal(wc(.circle, 2), by: 0), "no cross-stacking: a plain 2 doesn't answer a pending Pick Three")
    expectThrow(t, .play(card: wc(.circle, 2), calledSuit: nil), by: 0, .illegalPlay, "plain 2 vs pending pick three")

    let t2 = table(hands: [[wc(.circle, 5)], [wc(.star, 1)]], discard: [wc(.cross, 2)], calledSuit: .cross,
                   pendingPenalty: WhotPenalty(kind: .pickTwo, amount: 2), current: 0)
    check(!t2.isLegal(wc(.circle, 5), by: 0), "no cross-stacking: a plain 5 doesn't answer a pending Pick Two")
    expectThrow(t2, .play(card: wc(.circle, 5), calledSuit: nil), by: 0, .illegalPlay, "plain 5 vs pending pick two")
}

/// A Whot is illegal as an answer to a pending Pick Two (it does not cancel a pick penalty).
func scenarioWhotDoesNotAnswerPickTwo() {
    let t = table(hands: [[whot(0)], [wc(.star, 1)]], discard: [wc(.cross, 2)], calledSuit: .cross,
                  pendingPenalty: WhotPenalty(kind: .pickTwo, amount: 2), current: 0)
    check(!t.isLegal(whot(0), by: 0), "whot doesn't answer a pending Pick Two")
    expectThrow(t, .play(card: whot(0), calledSuit: .circle), by: 0, .illegalPlay, "whot vs pending pick two")
}

/// Suspension skips exactly 1 seat at 2, 3 and 5 players, including wrapping back around at 2.
func scenarioSuspensionSkipsOne() {
    let fillerNumbers = [1, 2, 3, 4]
    for count in [2, 3, 5] {
        let hands: [[WhotCard]] = (0..<count).map { $0 == 0 ? [wc(.circle, 8), wc(.cross, 1)] : [wc(.star, fillerNumbers[$0 - 1])] }
        var t = table(hands: hands, discard: [wc(.circle, 3)], calledSuit: .circle, current: 0)
        let victim = 1 % count
        let nextActor = 2 % count
        let steps = apply(&t, .play(card: wc(.circle, 8), calledSuit: nil), by: 0, "suspension at \(count)")
        check(steps.contains { $0.event == .skipped(seats: [victim]) }, "suspension at \(count): skips seat \(victim)")
        check(t.currentSeat == nextActor, "suspension at \(count): turn lands on seat \(nextActor)")
        checkInvariants(t, "after suspension at \(count)", final: true)
    }
}

/// A Star-8 skips exactly 2 seats (the genuine Pagat quirk), not 1.
func scenarioStarEightSkipsTwo() {
    var t = table(hands: [[wc(.star, 8), wc(.cross, 1)], [wc(.circle, 1)], [wc(.triangle, 1)], [wc(.square, 1)]],
                  discard: [wc(.star, 3)], calledSuit: .star)
    let steps = apply(&t, .play(card: wc(.star, 8), calledSuit: nil), by: 0, "star eight")
    check(steps.contains { $0.event == .skipped(seats: [1, 2]) }, "star-8: skips seats 1 and 2")
    check(t.currentSeat == 3, "star-8: turn lands on seat 3")
    checkInvariants(t, "after star-8", final: true)
}

/// General Market at 2, 3 and 5 players: every other seat draws exactly one, never the player who played it.
func scenarioGeneralMarket() {
    let fillerNumbers = [1, 2, 3, 4]
    for count in [2, 3, 5] {
        let hands: [[WhotCard]] = (0..<count).map { $0 == 0 ? [wc(.circle, 14), wc(.circle, 1)] : [wc(.star, fillerNumbers[$0 - 1])] }
        var t = table(hands: hands, discard: [wc(.circle, 3)], calledSuit: .circle, current: 0)
        let before = t.stock.count
        let expectedDrawers = Array(1..<count)
        let steps = apply(&t, .play(card: wc(.circle, 14), calledSuit: nil), by: 0, "general market at \(count)")
        check(steps.contains { $0.event == .generalMarketDrawn(seats: expectedDrawers) }, "general market at \(count): draws \(expectedDrawers)")
        for seat in expectedDrawers {
            check(t.hands[seat].count == 2, "general market at \(count): seat \(seat) drew exactly one card")
        }
        check(t.hands[0].count == 1, "general market at \(count): the player who played it doesn't draw")
        check(t.stock.count == before - (count - 1), "general market at \(count): stock shrank by \(count - 1)")
        check(t.currentSeat == 1, "general market at \(count): turn passes to the next seat")
        checkInvariants(t, "after general market at \(count)", final: true)
    }
}

/// The stock runs out on an ordinary no-legal-play draw: reshuffle the discard (minus the top card) first.
func scenarioMarketReshuffleMidDraw() {
    let hands: [[WhotCard]] = [[wc(.circle, 1)], [wc(.triangle, 2)]]
    let usedIds = Set(hands.joined().map(\.id))
    let discard = WhotCard.canonicalDeck.filter { !usedIds.contains($0.id) } // "already played"; last stays the top card
    var t = whotTable(hands: hands, stock: [], discard: discard, calledSuit: .cross, current: 0)
    check(t.stock.isEmpty, "reshuffle mid-draw: stock starts empty")
    check(t.mustDraw(forSeat: 0), "reshuffle mid-draw: circle 1 doesn't match the called suit or the whot top")
    let topBefore = t.topCard
    let steps = apply(&t, .draw, by: 0, "reshuffle mid-draw")
    check(steps.first?.event == .marketReshuffled, "reshuffle mid-draw: reshuffle step comes first")
    check(steps.last?.event == .drew(seat: 0, count: 1), "reshuffle mid-draw: then the draw")
    check(t.topCard == topBefore, "reshuffle mid-draw: the top card stays on the discard pile")
    check(t.discard.count == 1, "reshuffle mid-draw: discard now holds only the top card")
    check(t.hands[0].count == 2, "reshuffle mid-draw: seat 0's hand grew by 1")
    checkInvariants(t, "after reshuffle mid-draw", final: true)
}

/// The stock runs out while paying off a pending Pick Two: reshuffle first, then draw the full penalty.
func scenarioMarketReshufflePickTwoPayoff() {
    let hands: [[WhotCard]] = [[wc(.star, 1)], [wc(.circle, 3)]]
    let usedIds = Set(hands.joined().map(\.id))
    let discard = WhotCard.canonicalDeck.filter { !usedIds.contains($0.id) }
    var t = whotTable(hands: hands, stock: [], discard: discard, calledSuit: .cross,
                       pendingPenalty: WhotPenalty(kind: .pickTwo, amount: 2), current: 0)
    check(t.mustDraw(forSeat: 0), "reshuffle pick-two payoff: no 2 to answer with, must draw")
    let steps = apply(&t, .draw, by: 0, "reshuffle pick-two payoff")
    check(steps.first?.event == .marketReshuffled, "reshuffle pick-two payoff: reshuffles first")
    check(steps.last?.event == .drew(seat: 0, count: 2), "reshuffle pick-two payoff: draws the full penalty")
    check(t.pendingPenalty == nil, "reshuffle pick-two payoff: penalty cleared")
    checkInvariants(t, "after reshuffle pick-two payoff", final: true)
}

/// Winning by emptying the hand on a Hold On / Pick Two / General Market / Whot: the special effect never resolves.
func scenarioWinningEmptiesHandBeforeEffect() {
    var t1 = table(hands: [[wc(.circle, 1)], [wc(.star, 3)]], discard: [wc(.circle, 5)], calledSuit: .circle)
    let steps1 = apply(&t1, .play(card: wc(.circle, 1), calledSuit: nil), by: 0, "win on hold on")
    check(steps1.map { $0.event } == [.played(seat: 0, card: wc(.circle, 1), calledSuit: nil), .gameOver(winningSeat: 0)],
          "win on hold on: only played then gameOver, no extra-turn bookkeeping")
    check(t1.phase == .gameOver && t1.winningSeat == 0, "win on hold on: game over, seat 0 wins")

    var t2 = table(hands: [[wc(.circle, 2)], [wc(.star, 3)]], discard: [wc(.circle, 5)], calledSuit: .circle)
    let stockBefore2 = t2.stock.count
    _ = apply(&t2, .play(card: wc(.circle, 2), calledSuit: nil), by: 0, "win on pick two")
    check(t2.pendingPenalty == nil, "win on pick two: no pending penalty is left behind")
    check(t2.stock.count == stockBefore2, "win on pick two: nobody drew")
    check(t2.phase == .gameOver && t2.winningSeat == 0, "win on pick two: game over")

    var t3 = table(hands: [[wc(.circle, 14)], [wc(.star, 3)], [wc(.triangle, 4)]], discard: [wc(.circle, 5)], calledSuit: .circle)
    let stockBefore3 = t3.stock.count
    _ = apply(&t3, .play(card: wc(.circle, 14), calledSuit: nil), by: 0, "win on general market")
    check(t3.stock.count == stockBefore3, "win on general market: nobody drew")
    check(t3.hands[1].count == 1 && t3.hands[2].count == 1, "win on general market: other hands untouched")
    check(t3.phase == .gameOver && t3.winningSeat == 0, "win on general market")

    var t4 = table(hands: [[whot(0)], [wc(.star, 3)]], discard: [wc(.circle, 5)], calledSuit: .circle)
    _ = apply(&t4, .play(card: whot(0), calledSuit: .star), by: 0, "win on whot")
    check(t4.phase == .gameOver && t4.winningSeat == 0, "win on whot: no suit call resolves, game's already over")
}

/// No legal play forces exactly a single-card draw when no pick penalty is pending.
func scenarioNoLegalPlayForcesSingleDraw() {
    var t = table(hands: [[wc(.circle, 3)], [wc(.star, 1)]], discard: [wc(.cross, 7)], calledSuit: .cross)
    check(t.mustDraw(forSeat: 0), "no legal play: circle 3 doesn't match cross 7's suit or number")
    let steps = apply(&t, .draw, by: 0, "no legal play draw")
    check(steps.last?.event == .drew(seat: 0, count: 1), "no legal play: draws exactly 1")
    check(t.currentSeat == 1, "no legal play: turn passes")
    checkInvariants(t, "after no legal play draw", final: true)
}

/// The defensive reshuffle-comes-up-short path: only the top card exists, so a draw yields zero cards, not a crash.
func scenarioReshuffleComesUpShort() {
    var t = whotTable(hands: [[wc(.circle, 1)], [wc(.star, 3)]], stock: [], discard: [wc(.cross, 7)], calledSuit: .cross, current: 0)
    check(t.mustDraw(forSeat: 0), "reshuffle short: circle 1 doesn't match cross 7")
    let steps = apply(&t, .draw, by: 0, "reshuffle short")
    check(t.stock.isEmpty, "reshuffle short: nothing to reshuffle, stock stays empty")
    check(steps.last?.event == .drew(seat: 0, count: 0), "reshuffle short: draws zero without crashing")
    check(t.hands[0].count == 1, "reshuffle short: hand size unchanged")
    check(t.discard.count == 1, "reshuffle short: the lone top card stays put")
    check(t.currentSeat == 1, "reshuffle short: turn still passes even on an empty draw")
}

/// Every illegal decision throws the right error and leaves the table untouched.
func scenarioIllegalDecisionsThrow() {
    let t = table(hands: [[wc(.circle, 3), wc(.cross, 1)], [wc(.triangle, 4)]], discard: [wc(.cross, 7)], calledSuit: .cross, current: 0)
    expectThrow(t, .play(card: wc(.circle, 3), calledSuit: nil), by: 1, .notYourTurn, "not your turn")
    expectThrow(t, .play(card: wc(.triangle, 4), calledSuit: nil), by: 0, .cardNotInHand, "card not in hand")
    expectThrow(t, .play(card: wc(.circle, 3), calledSuit: nil), by: 0, .illegalPlay, "doesn't match suit or number")
    expectThrow(t, .play(card: wc(.cross, 1), calledSuit: .circle), by: 0, .unexpectedCalledSuit, "calledSuit on a non-Whot card")
    expectThrow(t, .draw, by: 0, .illegalDraw, "a legal play exists (cross 1), can't draw")

    let whotHand = table(hands: [[whot(0)], [wc(.triangle, 4)]], discard: [wc(.cross, 7)], calledSuit: .cross, current: 0)
    expectThrow(whotHand, .play(card: whot(0), calledSuit: nil), by: 0, .missingCalledSuit, "a Whot needs a called suit")

    let over = table(hands: [[wc(.circle, 3)]], discard: [wc(.cross, 7)], calledSuit: .cross, current: 0, winningSeat: 0)
    expectThrow(over, .play(card: wc(.circle, 3), calledSuit: nil), by: 0, .wrongPhase, "already game over")
}

/// `WhotTable.replay` reproduces a real turn's steps exactly, and rejects a decision sequence that doesn't land on
/// the expected end state.
func scenarioReplayMatchesRealPlay() {
    let start = table(hands: [[wc(.circle, 1), wc(.triangle, 1), wc(.star, 3)], [wc(.cross, 5)]], discard: [wc(.circle, 7)], calledSuit: .circle)
    var real = start
    let realSteps = apply(&real, .play(card: wc(.circle, 1), calledSuit: nil), by: 0, "replay setup 1")
        + apply(&real, .play(card: wc(.triangle, 1), calledSuit: nil), by: 0, "replay setup 2")

    let decisions: [WhotDecision] = [.play(card: wc(.circle, 1), calledSuit: nil), .play(card: wc(.triangle, 1), calledSuit: nil)]
    guard let replayed = WhotTable.replay(from: start, decisions: decisions, by: 0, expecting: real) else {
        check(false, "replay: expected a successful replay matching real play")
        return
    }
    check(replayed.map { $0.event } == realSteps.map { $0.event }, "replay: events match real play")

    check(WhotTable.replay(from: start, decisions: [.draw], by: 0, expecting: real) == nil,
          "replay: a decision sequence not ending at `end` returns nil")
}
