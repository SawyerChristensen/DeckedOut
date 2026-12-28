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
    scenarioStarEightNeverSkipsItsPlayer()
    scenarioGeneralMarket()
    scenarioGeneralMarketAcrossAReshuffle()
    scenarioGeneralMarketRunsTheMarketOut()
    scenarioMarketReshuffleMidDraw()
    scenarioMarketReshufflePickTwoPayoff()
    scenarioPenaltyPaidInFullAcrossAReshuffle()
    scenarioMarketIsTurnedOverOnlyOnce()
    scenarioMarketRunsOutMidPenalty()
    scenarioCountWinner()
    scenarioWinningEmptiesHandBeforeEffect()
    scenarioLastCardWhotNeedsNoShape()
    scenarioNoLegalPlayForcesSingleDraw()
    scenarioNothingLeftToTurnOver()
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

/// A Star-8 skips exactly 2 seats (the genuine Pagat quirk), not 1, at 4 and at 5 players.
func scenarioStarEightSkipsTwo() {
    let fillers = [wc(.circle, 1), wc(.triangle, 1), wc(.square, 1), wc(.cross, 3)]
    for count in [4, 5] {
        let hands: [[WhotCard]] = (0..<count).map { $0 == 0 ? [wc(.star, 8), wc(.cross, 1)] : [fillers[$0 - 1]] }
        var t = table(hands: hands, discard: [wc(.star, 3)], calledSuit: .star)
        let steps = apply(&t, .play(card: wc(.star, 8), calledSuit: nil), by: 0, "star eight at \(count)")
        expectEvents(steps, ["played(0:R8)", "skipped([1, 2])"], "star-8 at \(count)")
        check(t.currentSeat == 3, "star-8 at \(count): turn lands on seat 3")
        checkInvariants(t, "after star-8 at \(count)", final: true)
    }
}

/// A skip never lands on the seat that played the 8: with two at the table a Star-8 skips the one opponent (as any
/// 8 does) and comes back, and with three it skips both opponents and comes back.
func scenarioStarEightNeverSkipsItsPlayer() {
    var two = table(hands: [[wc(.star, 8), wc(.cross, 1)], [wc(.circle, 1)]], discard: [wc(.star, 3)], calledSuit: .star)
    check(two.skipCount(for: wc(.star, 8)) == 1 && two.skipCount(for: wc(.circle, 8)) == 1, "star-8 at 2: every 8 skips the one opponent")
    let twoSteps = apply(&two, .play(card: wc(.star, 8), calledSuit: nil), by: 0, "star eight at 2")
    expectEvents(twoSteps, ["played(0:R8)", "skipped([1])"], "star-8 at 2")
    check(two.currentSeat == 0, "star-8 at 2: the player who played it goes again")
    checkInvariants(two, "after star-8 at 2", final: true)

    // The same from the other seat, so the wrap-around is covered both ways.
    var twoB = table(hands: [[wc(.circle, 1)], [wc(.star, 8), wc(.cross, 1)]], discard: [wc(.star, 3)], calledSuit: .star, current: 1)
    let twoBSteps = apply(&twoB, .play(card: wc(.star, 8), calledSuit: nil), by: 1, "star eight at 2, seat 1")
    expectEvents(twoBSteps, ["played(1:R8)", "skipped([0])"], "star-8 at 2, seat 1")
    check(twoB.currentSeat == 1, "star-8 at 2, seat 1: the player who played it goes again")

    var three = table(hands: [[wc(.circle, 1)], [wc(.star, 8), wc(.cross, 1)], [wc(.triangle, 1)]], discard: [wc(.star, 3)],
                      calledSuit: .star, current: 1)
    check(three.skipCount(for: wc(.star, 8)) == 2 && three.skipCount(for: wc(.circle, 8)) == 1, "star-8 at 3: skips two, a plain 8 one")
    let threeSteps = apply(&three, .play(card: wc(.star, 8), calledSuit: nil), by: 1, "star eight at 3")
    expectEvents(threeSteps, ["played(1:R8)", "skipped([2, 0])"], "star-8 at 3")
    check(three.currentSeat == 1, "star-8 at 3: both opponents are skipped and the player goes again")
    checkInvariants(three, "after star-8 at 3", final: true)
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

/// General Market with one card left in the market: the first seat takes it, the played cards are turned over, and
/// the rest take theirs from the new market. Each step names only the seats that really took a card in it.
func scenarioGeneralMarketAcrossAReshuffle() {
    let hands: [[WhotCard]] = [[wc(.circle, 14), wc(.circle, 1)], [wc(.star, 1)], [wc(.star, 2)], [wc(.star, 3)]]
    var t = lateTable(hands: hands, stock: [wc(.triangle, 4)], top: wc(.circle, 3))
    let steps = apply(&t, .play(card: wc(.circle, 14), calledSuit: nil), by: 0, "general market across a reshuffle")
    expectEvents(steps, ["played(0:C14)", "generalMarketDrawn([1])", "marketReshuffled", "generalMarketDrawn([2, 3])"], "general market across a reshuffle")
    check(steps[1].after.hands[1].count == 2 && steps[1].after.hands[2].count == 1 && steps[1].after.stock.isEmpty,
          "general market across a reshuffle: the first step shows only seat 1's card taken")
    check(t.hands[1] == [wc(.star, 1), wc(.triangle, 4)], "general market across a reshuffle: seat 1 got the market's last card")
    check((1...3).allSatisfy { t.hands[$0].count == 2 }, "general market across a reshuffle: everyone else drew exactly one")
    check(t.discard == [wc(.circle, 14)] && t.marketRefillsLeft == 0, "general market across a reshuffle: only the 14 stays on the pile")
    check(t.currentSeat == 1, "general market across a reshuffle: turn passes to the next seat")
    checkInvariants(t, "after general market across a reshuffle", final: true)

    // An empty market is turned over before anyone draws.
    var empty = lateTable(hands: hands, top: wc(.circle, 3))
    let emptySteps = apply(&empty, .play(card: wc(.circle, 14), calledSuit: nil), by: 0, "general market on an empty market")
    expectEvents(emptySteps, ["played(0:C14)", "marketReshuffled", "generalMarketDrawn([1, 2, 3])"], "general market on an empty market")
    checkInvariants(empty, "after general market on an empty market", final: true)
}

/// General Market when the market can't serve everyone and can't be turned over again: whoever could be served
/// takes a card, and the game ends on the count.
func scenarioGeneralMarketRunsTheMarketOut() {
    let hands: [[WhotCard]] = [[wc(.circle, 14), wc(.circle, 13)], [wc(.star, 1)], [wc(.star, 2)], [wc(.star, 3)]]
    var t = lateTable(hands: hands, stock: [wc(.triangle, 4)], top: wc(.circle, 3), refillsLeft: 0)
    let steps = apply(&t, .play(card: wc(.circle, 14), calledSuit: nil), by: 0, "general market runs out")
    expectEvents(steps, ["played(0:C14)", "generalMarketDrawn([1])", "marketRanOut", "gameOver(2)"], "general market runs out")
    check(t.phase == .gameOver && t.winningSeat == 2 && t.endedOnCount, "general market runs out: seat 2's Star 2 is the lowest hand")
    check(t.hands.map(\.count) == [1, 2, 1, 1], "general market runs out: only seat 1 was served")
    check(t.currentSeat == 0 && t.actor == nil, "general market runs out: the turn that ran it dry is on record")
    checkInvariants(t, "after general market runs out", final: true)
}

/// The stock runs out on an ordinary no-legal-play draw: reshuffle the discard (minus the top card) first.
func scenarioMarketReshuffleMidDraw() {
    var t = lateTable(hands: [[wc(.circle, 1)], [wc(.triangle, 2)]], top: wc(.cross, 7))
    check(t.stock.isEmpty, "reshuffle mid-draw: stock starts empty")
    check(t.mustDraw(forSeat: 0), "reshuffle mid-draw: circle 1 doesn't match cross 7")
    let steps = apply(&t, .draw, by: 0, "reshuffle mid-draw")
    expectEvents(steps, ["marketReshuffled", "drew(0:1)"], "reshuffle mid-draw")
    check(steps[0].after.stock.count == 51 && steps[0].after.hands[0].count == 1, "reshuffle mid-draw: the reshuffle step shows the new market before the draw")
    check(t.topCard == wc(.cross, 7), "reshuffle mid-draw: the top card stays on the discard pile")
    check(t.discard.count == 1, "reshuffle mid-draw: discard now holds only the top card")
    check(t.hands[0].count == 2 && t.stock.count == 50, "reshuffle mid-draw: seat 0's hand grew by 1")
    check(t.marketRefillsLeft == WhotTable.marketRefills - 1, "reshuffle mid-draw: one turn-over is used up")
    check(t.currentSeat == 1, "reshuffle mid-draw: turn passes")
    checkInvariants(t, "after reshuffle mid-draw", final: true)
}

/// The stock runs out while paying off a pending Pick Two: reshuffle first, then draw the full penalty.
func scenarioMarketReshufflePickTwoPayoff() {
    var t = lateTable(hands: [[wc(.star, 1)], [wc(.circle, 3)]], top: wc(.cross, 2), pendingPenalty: WhotPenalty(kind: .pickTwo, amount: 2))
    check(t.isWellFormed, "reshuffle pick-two payoff: the table is one a game can reach")
    check(t.mustDraw(forSeat: 0), "reshuffle pick-two payoff: no 2 to answer with, must draw")
    let steps = apply(&t, .draw, by: 0, "reshuffle pick-two payoff")
    expectEvents(steps, ["marketReshuffled", "drew(0:2)"], "reshuffle pick-two payoff")
    check(t.pendingPenalty == nil, "reshuffle pick-two payoff: penalty cleared")
    checkInvariants(t, "after reshuffle pick-two payoff", final: true)
}

/// A penalty bigger than what the market holds is still paid in full: the market's last cards first, then the
/// rest from the played cards once they are turned over.
func scenarioPenaltyPaidInFullAcrossAReshuffle() {
    // Two 5s in a row: six cards owed, two in the market.
    let hands: [[WhotCard]] = [[wc(.star, 1), wc(.star, 3)], [wc(.circle, 3)], [wc(.circle, 4)]]
    let used = Set(hands.joined().map(\.id) + [wc(.triangle, 4), wc(.triangle, 7), wc(.circle, 5), wc(.cross, 5)].map(\.id))
    let played = WhotCard.canonicalDeck.filter { !used.contains($0.id) } + [wc(.circle, 5), wc(.cross, 5)]
    var t = whotTable(hands: hands, stock: [wc(.triangle, 4), wc(.triangle, 7)], discard: played, calledSuit: .cross,
                      pendingPenalty: WhotPenalty(kind: .pickThree, amount: 6))
    check(t.isWellFormed, "penalty across a reshuffle: the table is one a game can reach")
    let steps = apply(&t, .draw, by: 0, "penalty across a reshuffle")
    expectEvents(steps, ["drew(0:2)", "marketReshuffled", "drew(0:4)"], "penalty across a reshuffle")
    check(steps[0].after.hands[0].count == 4 && steps[0].after.currentSeat == 0, "penalty across a reshuffle: the turn hasn't passed while cards are still owed")
    check(t.hands[0].count == 8, "penalty across a reshuffle: all six cards were drawn")
    check(t.pendingPenalty == nil && t.currentSeat == 1, "penalty across a reshuffle: paid, and the turn passes")
    check(t.discard == [wc(.cross, 5)], "penalty across a reshuffle: the top card stays")
    checkInvariants(t, "after penalty across a reshuffle", final: true)
}

/// A game turns its played cards over `marketRefills` times and no more: the next time the market is empty and a
/// card is owed, the game ends.
func scenarioMarketIsTurnedOverOnlyOnce() {
    var t = lateTable(hands: [[wc(.circle, 13)], [wc(.triangle, 2)]], top: wc(.cross, 7))
    _ = apply(&t, .draw, by: 0, "first turn-over")
    check(t.marketRefillsLeft == 0 && t.phase == .playing, "turned over once: the first empty market is refilled")

    var dry = lateTable(hands: [[wc(.circle, 13)], [wc(.triangle, 2)]], top: wc(.cross, 7), refillsLeft: 0)
    let steps = apply(&dry, .draw, by: 0, "second empty market")
    expectEvents(steps, ["marketRanOut", "gameOver(1)"], "turned over once: the second empty market ends the game")
    check(dry.phase == .gameOver && dry.winningSeat == 1 && dry.endedOnCount, "turned over once: the Triangle 2 beats the Circle 13")
    check(dry.hands.map(\.count) == [1, 1] && dry.discard.count == 52, "turned over once: nothing moved")
    checkInvariants(dry, "after the second empty market", final: true)
    expectThrow(dry, .draw, by: 0, .wrongPhase, "turned over once: nothing more can be decided")
}

/// The market runs dry part-way through a penalty: the cards it had are still taken, then the game ends on the count.
func scenarioMarketRunsOutMidPenalty() {
    let hands: [[WhotCard]] = [[wc(.star, 1)], [wc(.circle, 3)]]
    var t = lateTable(hands: hands, stock: [wc(.triangle, 4)], top: wc(.cross, 2), pendingPenalty: WhotPenalty(kind: .pickTwo, amount: 2), refillsLeft: 0)
    let steps = apply(&t, .draw, by: 0, "market runs out mid-penalty")
    expectEvents(steps, ["drew(0:1)", "marketRanOut", "gameOver(1)"], "market runs out mid-penalty")
    check(t.hands[0] == [wc(.star, 1), wc(.triangle, 4)], "market runs out mid-penalty: the one card there was is drawn")
    check(t.pendingPenalty == nil && t.winningSeat == 1, "market runs out mid-penalty: 3 beats 1 + 4")
    checkInvariants(t, "after market runs out mid-penalty", final: true)
}

/// Who wins the count: the lowest total (a Whot is 20), then the fewest cards, then turn order starting after
/// the seat whose turn ran the market dry.
func scenarioCountWinner() {
    func ending(_ hands: [[WhotCard]], current: Int, _ context: String) -> WhotTable {
        var t = lateTable(hands: hands, top: wc(.cross, 7), current: current, refillsLeft: 0)
        check(t.mustDraw(forSeat: current), "\(context): seat \(current) has nothing to play")
        _ = apply(&t, .draw, by: current, context)
        checkInvariants(t, context, final: true)
        return t
    }
    check(WhotTable.countValue(of: whot(0)) == 20 && WhotTable.countValue(of: wc(.star, 8)) == 8, "count: a Whot is 20 and a star its number")

    let lowest = ending([[wc(.circle, 13)], [wc(.star, 1), wc(.star, 2)], [wc(.triangle, 4)]], current: 0, "count: lowest total")
    check(lowest.winningSeat == 1 && lowest.handTotal(forSeat: 1) == 3, "count: 3 in two cards beats 4 in one")

    let fewer = ending([[wc(.circle, 13)], [wc(.star, 1), wc(.star, 3)], [wc(.triangle, 4)]], current: 0, "count: fewer cards")
    check(fewer.winningSeat == 2, "count: on equal totals the smaller hand wins")

    let whotHeavy = ending([[wc(.circle, 13)], [whot(0)], [wc(.circle, 14), wc(.star, 5)]], current: 0, "count: a Whot is heavy")
    check(whotHeavy.winningSeat == 0, "count: 13 beats a lone Whot (20) and 19")

    // All level: the first seat after the one that ran the market dry wins, wherever the turn was.
    let level: [[WhotCard]] = [[wc(.circle, 4)], [wc(.triangle, 4)], [wc(.star, 4)]]
    for current in 0..<3 {
        let tied = ending(level, current: current, "count: all level, seat \(current) to draw")
        check(tied.winningSeat == (current + 1) % 3, "count: all level with seat \(current) drawing, the next seat wins (got \(tied.winningSeat ?? -1))")
    }
    // Two level, and the seat whose turn it was is one of them: it comes last.
    let drawerLevel = ending([[wc(.circle, 4)], [wc(.triangle, 13)], [wc(.star, 4)]], current: 0, "count: the drawer is level")
    check(drawerLevel.winningSeat == 2, "count: the seat that ran the market dry loses a tie")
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

    var t5 = table(hands: [[wc(.star, 8)], [wc(.star, 3)]], discard: [wc(.star, 5)], calledSuit: .star)
    let steps5 = apply(&t5, .play(card: wc(.star, 8), calledSuit: nil), by: 0, "win on star-8")
    expectEvents(steps5, ["played(0:R8)", "gameOver(0)"], "win on star-8: nobody is skipped")

    // Going out on a 2 that answers a Pick Two: the penalty dies with the game.
    var t6 = table(hands: [[wc(.circle, 2)], [wc(.star, 3)]], discard: [wc(.cross, 2)], calledSuit: .cross,
                   pendingPenalty: WhotPenalty(kind: .pickTwo, amount: 2))
    _ = apply(&t6, .play(card: wc(.circle, 2), calledSuit: nil), by: 0, "win answering a pick two")
    check(t6.phase == .gameOver && t6.winningSeat == 0 && t6.pendingPenalty == nil, "win answering a pick two: no penalty outlives the game")
    for (index, over) in [t1, t2, t3, t4, t5, t6].enumerated() {
        checkInvariants(over, "win before effect \(index + 1)", final: true)
        check(!over.endedOnCount, "win before effect \(index + 1): going out isn't a count")
    }
}

/// A Whot played as a last card names no shape: nothing will ever be played on it. One that isn't still must.
func scenarioLastCardWhotNeedsNoShape() {
    var t = table(hands: [[whot(0)], [wc(.star, 3)]], discard: [wc(.circle, 5)], calledSuit: .circle)
    let steps = apply(&t, .play(card: whot(0), calledSuit: nil), by: 0, "last-card whot")
    expectEvents(steps, ["played(0:W0)", "gameOver(0)"], "last-card whot")
    check(t.phase == .gameOver && t.winningSeat == 0 && t.calledSuit == nil, "last-card whot: the game is over with no shape named")
    checkInvariants(t, "after last-card whot", final: true)

    let twoLeft = table(hands: [[whot(0), wc(.star, 1)], [wc(.star, 3)]], discard: [wc(.circle, 5)], calledSuit: .circle)
    expectThrow(twoLeft, .play(card: whot(0), calledSuit: nil), by: 0, .missingCalledSuit, "a Whot that isn't the last card names a shape")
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

/// An empty market with nothing under the top card to turn over: a turn-over is still allowed, but there is no
/// card to give, so the game ends on the count instead of handing the turn on with nothing drawn.
func scenarioNothingLeftToTurnOver() {
    var t = whotTable(hands: [[wc(.circle, 13)], [wc(.star, 3)]], stock: [], discard: [wc(.cross, 7)], calledSuit: .cross, current: 0)
    check(t.mustDraw(forSeat: 0), "nothing to turn over: circle 13 doesn't match cross 7")
    let steps = apply(&t, .draw, by: 0, "nothing to turn over")
    expectEvents(steps, ["marketRanOut", "gameOver(1)"], "nothing to turn over")
    check(t.stock.isEmpty && t.discard.count == 1 && t.hands[0].count == 1, "nothing to turn over: no card moved")
    check(t.marketRefillsLeft == WhotTable.marketRefills, "nothing to turn over: the turn-over isn't spent on nothing")
    check(t.phase == .gameOver && t.winningSeat == 1, "nothing to turn over: the game ends on the count")
}

/// Every illegal decision throws the right error and leaves the table untouched.
func scenarioIllegalDecisionsThrow() {
    let t = table(hands: [[wc(.circle, 3), wc(.cross, 1)], [wc(.triangle, 4)]], discard: [wc(.cross, 7)], calledSuit: .cross, current: 0)
    expectThrow(t, .play(card: wc(.circle, 3), calledSuit: nil), by: 1, .notYourTurn, "not your turn")
    expectThrow(t, .play(card: wc(.triangle, 4), calledSuit: nil), by: 0, .cardNotInHand, "card not in hand")
    expectThrow(t, .play(card: wc(.circle, 3), calledSuit: nil), by: 0, .illegalPlay, "doesn't match suit or number")
    expectThrow(t, .play(card: wc(.cross, 1), calledSuit: .circle), by: 0, .unexpectedCalledSuit, "calledSuit on a non-Whot card")
    expectThrow(t, .draw, by: 0, .illegalDraw, "a legal play exists (cross 1), can't draw")

    let whotHand = table(hands: [[whot(0), wc(.circle, 3)], [wc(.triangle, 4)]], discard: [wc(.cross, 7)], calledSuit: .cross, current: 0)
    expectThrow(whotHand, .play(card: whot(0), calledSuit: nil), by: 0, .missingCalledSuit, "a Whot needs a called suit")
    expectThrow(whotHand, .play(card: whot(1), calledSuit: .star), by: 0, .cardNotInHand, "another Whot than the one held")

    let owing = table(hands: [[wc(.cross, 1), wc(.circle, 2)], [wc(.triangle, 4)]], discard: [wc(.cross, 2)], calledSuit: .cross,
                      pendingPenalty: WhotPenalty(kind: .pickTwo, amount: 2), current: 0)
    expectThrow(owing, .play(card: wc(.cross, 1), calledSuit: nil), by: 0, .illegalPlay, "a matching shape doesn't answer a Pick Two")
    expectThrow(owing, .draw, by: 0, .illegalDraw, "holding a 2, the Pick Two has to be passed on")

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
