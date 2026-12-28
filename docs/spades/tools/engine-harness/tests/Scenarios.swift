import Foundation

// Named rule scenarios (SPEC §2.4 + §9).
func runScenarios() {
    newGameShape()
    contractMadeWithAndWithoutBags()
    contractBroken()
    nilMadeAndNilBroken()
    sandbagPenalty()
    gameEndingHand()
    bothTeamsReachTheTarget()
    tiedAtTheTarget()
    tableOwnTargetScore()
    spadesCannotLeadUntilBroken()
    allSpadesHandForcedLead()
    trumpBeatsLedSuit()
    illegalDecisions()
    print("scenarios done (\(failures) failures so far)")
}

/// A fresh deal: dealer 0, left of dealer bids and leads first, 13 cards each, zeroed scores/bags.
private func newGameShape() {
    let ctx = "new game"
    let t = SpadesTable.newGame(seed: 42)
    check(t.dealer == 0 && t.phase == .bidding, "\(ctx): dealer/phase")
    check(t.biddingOrder == [1, 2, 3, 0], "\(ctx): bidding order \(t.biddingOrder)")
    check(t.actor == 1, "\(ctx): first actor \(String(describing: t.actor))")
    check(t.trickLeader == 1, "\(ctx): initial trick leader \(t.trickLeader)")
    check(t.hands.allSatisfy { $0.count == 13 }, "\(ctx): hand sizes \(t.hands.map(\.count))")
    check(t.scores == [0, 0] && t.bags == [0, 0] && !t.spadesBroken, "\(ctx): initial scores/bags/broken")
}

/// The last trick of a hand: one team makes its bid exactly (0 bags), the other makes it with an overtrick (1 bag).
private func contractMadeWithAndWithoutBags() {
    let ctx = "contract made"
    var t = spadesTable(dealer: 3, hands: ["4H", "9H", "KH", "2H"],
                        bids: [.tricks(3), .tricks(4), .tricks(2), .tricks(3)], tricksWon: [2, 3, 2, 5], trickLeader: 0)
    expectEvents(play(&t, "4H", by: 0, ctx), ["play(0:4H)"], ctx)
    expectEvents(play(&t, "9H", by: 1, ctx), ["play(1:9H)"], ctx)
    expectEvents(play(&t, "KH", by: 2, ctx), ["play(2:KH)"], ctx)
    expectEvents(play(&t, "2H", by: 3, ctx), ["play(3:2H)", "trickWon(2)", "handScored", "newDeal(0)"], ctx)
    check(t.scores == [50, 71], "\(ctx): scores \(t.scores) (team0 made 5 for 5 exactly, team1 made 8 for 7 with 1 bag)")
    check(t.bags == [0, 1], "\(ctx): bags \(t.bags)")
    check(t.phase == .bidding && t.handNumber == 1 && t.dealer == 0 && t.trickLeader == 1, "\(ctx): next deal")
}

/// team0 is set (misses its bid); team1 makes its bid with several bags.
private func contractBroken() {
    let ctx = "contract broken"
    var t = spadesTable(dealer: 0, hands: ["3C", "AC", "5C", "2C"],
                        bids: [.tricks(2), .tricks(1), .tricks(3), .tricks(2)], tricksWon: [1, 5, 3, 3], trickLeader: 0)
    expectEvents(play(&t, "3C", by: 0, ctx), ["play(0:3C)"], ctx)
    expectEvents(play(&t, "AC", by: 1, ctx), ["play(1:AC)"], ctx)
    expectEvents(play(&t, "5C", by: 2, ctx), ["play(2:5C)"], ctx)
    expectEvents(play(&t, "2C", by: 3, ctx), ["play(3:2C)", "trickWon(1)", "handScored", "newDeal(1)"], ctx)
    check(t.scores == [-50, 36], "\(ctx): scores \(t.scores) (team0 took 4 of 5 bid, team1 took 9 of 3 bid)")
    check(t.bags == [0, 6], "\(ctx): bags \(t.bags)")
}

/// One nil bidder makes it (+100), the other's already broken before the final trick (-100); both teams also
/// make their numeric contract with bags.
private func nilMadeAndNilBroken() {
    let ctx = "nil made/broken"
    var t = spadesTable(dealer: 1, hands: ["3D", "5D", "9D", "KD"],
                        bids: [.nilBid, .nilBid, .tricks(5), .tricks(4)], tricksWon: [0, 1, 6, 5], trickLeader: 0)
    expectEvents(play(&t, "3D", by: 0, ctx), ["play(0:3D)"], ctx)
    expectEvents(play(&t, "5D", by: 1, ctx), ["play(1:5D)"], ctx)
    expectEvents(play(&t, "9D", by: 2, ctx), ["play(2:9D)"], ctx)
    expectEvents(play(&t, "KD", by: 3, ctx), ["play(3:KD)", "trickWon(3)", "handScored", "newDeal(2)"], ctx)
    check(t.scores == [151, -57], "\(ctx): scores \(t.scores) (team0: made 5 for 5 + 1 bag + nil +100; team1: made 7 for 4 + 3 bags + nil -100)")
    check(t.bags == [1, 3], "\(ctx): bags \(t.bags)")
}

/// team0 already has 8 running bags; this hand's 3 new bags push it to 11, eating the -100 sandbag penalty
/// and leaving 1 behind.
private func sandbagPenalty() {
    let ctx = "sandbag penalty"
    var t = spadesTable(dealer: 2, hands: ["KC", "7C", "3C", "5C"],
                        bids: [.tricks(1), .tricks(4), .tricks(1), .tricks(4)], tricksWon: [3, 4, 1, 4],
                        trickLeader: 2, bags: [8, 0])
    expectEvents(play(&t, "3C", by: 2, ctx), ["play(2:3C)"], ctx)
    expectEvents(play(&t, "5C", by: 3, ctx), ["play(3:5C)"], ctx)
    expectEvents(play(&t, "KC", by: 0, ctx), ["play(0:KC)"], ctx)
    let steps = play(&t, "7C", by: 1, ctx)
    expectEvents(steps, ["play(1:7C)", "trickWon(0)", "handScored", "newDeal(3)"], ctx)
    check(t.scores == [-77, 80], "\(ctx): scores \(t.scores) (team0: made 5 for 2, +3 bags = 11 -> -100 penalty; team1: made 8 for 8 exactly)")
    check(t.bags == [1, 0], "\(ctx): bags \(t.bags) (11 - 10 = 1)")
    // The result says so itself, so the hand's panel needn't work the penalty out from the bag counts.
    guard case .handScored(let results)? = steps.dropLast().last?.event else { return check(false, "\(ctx): no hand result") }
    check(results.map(\.sandbagPenalty) == [-100, 0], "\(ctx): penalties in the results \(results.map(\.sandbagPenalty))")
    check(results.map(\.total) == [-77, 80], "\(ctx): result totals \(results.map(\.total))")
    check(results.map(\.bagsAfter) == [1, 0], "\(ctx): bags in the results \(results.map(\.bagsAfter))")
}

/// A hand that ends with team0 landing exactly on 500 wins the game; no new deal follows.
private func gameEndingHand() {
    let ctx = "game-ending hand"
    var t = spadesTable(dealer: 3, hands: ["KH", "3H", "5H", "9H"],
                        bids: [.tricks(2), .tricks(5), .tricks(1), .tricks(5)], tricksWon: [1, 5, 1, 5],
                        trickLeader: 1, scores: [470, 200])
    expectEvents(play(&t, "3H", by: 1, ctx), ["play(1:3H)"], ctx)
    expectEvents(play(&t, "5H", by: 2, ctx), ["play(2:5H)"], ctx)
    expectEvents(play(&t, "9H", by: 3, ctx), ["play(3:9H)"], ctx)
    expectEvents(play(&t, "KH", by: 0, ctx), ["play(0:KH)", "trickWon(0)", "handScored", "gameWon(0)"], ctx)
    check(t.scores == [500, 300], "\(ctx): scores \(t.scores)")
    check(t.phase == .gameOver && t.winningTeam == 0 && t.actor == nil, "\(ctx): final state")
    expectThrow("\(ctx): play after game over", .wrongPhase) { var copy = t; _ = try copy.apply(.play(c("3H")), by: 1) }
}

/// Both teams pass 500 in the same hand: the higher score wins, whichever team got there by taking the last trick.
private func bothTeamsReachTheTarget() {
    let ctx = "both teams reach the target"
    var t = spadesTable(dealer: 3, hands: ["AH", "KH", "QH", "JH"],
                        bids: [.tricks(3), .tricks(3), .tricks(3), .tricks(3)], tricksWon: [3, 3, 3, 3],
                        trickLeader: 0, scores: [440, 445])
    expectEvents(play(&t, "AH", by: 0, ctx), ["play(0:AH)"], ctx)
    expectEvents(play(&t, "KH", by: 1, ctx), ["play(1:KH)"], ctx)
    expectEvents(play(&t, "QH", by: 2, ctx), ["play(2:QH)"], ctx)
    expectEvents(play(&t, "JH", by: 3, ctx), ["play(3:JH)", "trickWon(0)", "handScored", "gameWon(1)"], ctx)
    check(t.scores == [501, 505], "\(ctx): scores \(t.scores) (team0: made 6 with a bag, +61; team1: made 6 exactly, +60)")
    check(t.phase == .gameOver && t.winningTeam == 1 && t.actor == nil, "\(ctx): the higher score wins: phase \(t.phase), winner \(String(describing: t.winningTeam))")
}

/// Both teams pass 500 level: nobody has won, and another hand is dealt. The hand after it settles the game.
private func tiedAtTheTarget() {
    let ctx = "tied at the target"
    var t = spadesTable(handNumber: 3, dealer: 3, hands: ["AH", "KH", "QH", "JH"],
                        bids: [.tricks(3), .tricks(3), .tricks(3), .tricks(3)], tricksWon: [3, 3, 3, 3],
                        trickLeader: 0, scores: [440, 441])
    _ = play(&t, "AH", by: 0, ctx)
    _ = play(&t, "KH", by: 1, ctx)
    _ = play(&t, "QH", by: 2, ctx)
    expectEvents(play(&t, "JH", by: 3, ctx), ["play(3:JH)", "trickWon(0)", "handScored", "newDeal(0)"], ctx)
    check(t.scores == [501, 501], "\(ctx): scores \(t.scores)")
    check(t.phase == .bidding && t.winningTeam == nil, "\(ctx): no winner on a tie: phase \(t.phase), winner \(String(describing: t.winningTeam))")
    check(t.handNumber == 4 && t.dealer == 0 && t.actor == 1 && t.hands.allSatisfy { $0.count == 13 }, "\(ctx): another hand is dealt: hand \(t.handNumber), dealer \(t.dealer), actor \(String(describing: t.actor))")

    // The hand after the tie settles it only if someone is still at the target when it ends: both teams set, and
    // the game goes on; one team making its bid, and that team has won.
    let handsAfter: [(bids: [SpadesBid?], scores: [Int], last: String)] = [
        ([.tricks(5), .tricks(4), .tricks(5), .tricks(4)], [401, 421], "newDeal(1)"),
        ([.tricks(3), .tricks(4), .tricks(3), .tricks(4)], [562, 421], "gameWon(0)"),
    ]
    for after in handsAfter {
        var next = spadesTable(handNumber: 4, dealer: 0, hands: ["AH", "KH", "QH", "JH"], bids: after.bids,
                               tricksWon: [3, 3, 3, 3], trickLeader: 0, scores: [501, 501])
        _ = play(&next, "AH", by: 0, ctx)
        _ = play(&next, "KH", by: 1, ctx)
        _ = play(&next, "QH", by: 2, ctx)
        expectEvents(play(&next, "JH", by: 3, ctx), ["play(3:JH)", "trickWon(0)", "handScored", after.last], "\(ctx), the hand after")
        check(next.scores == after.scores, "\(ctx), the hand after: scores \(next.scores), expected \(after.scores)")
        check((next.phase == .gameOver) == (after.last == "gameWon(0)"), "\(ctx), the hand after: phase \(next.phase)")
    }
}

/// The score that wins belongs to the table: the same hand ends a game to 200 and not the standard one to 500,
/// and a new game is to 500 unless it says otherwise.
private func tableOwnTargetScore() {
    let ctx = "target score"
    check(SpadesTable.newGame(seed: 7).targetScore == 500, "\(ctx): a new game's target")
    check(SpadesTable.newGame(seed: 7, targetScore: 200).targetScore == 200, "\(ctx): a new game's chosen target")
    for (target, ends) in [(200, true), (500, false)] {
        var t = spadesTable(dealer: 3, hands: ["KH", "3H", "5H", "9H"],
                            bids: [.tricks(2), .tricks(5), .tricks(1), .tricks(5)], tricksWon: [1, 5, 1, 5],
                            trickLeader: 1, scores: [170, 50], targetScore: target)
        _ = play(&t, "3H", by: 1, ctx)
        _ = play(&t, "5H", by: 2, ctx)
        _ = play(&t, "9H", by: 3, ctx)
        let steps = play(&t, "KH", by: 0, ctx)
        expectEvents(steps, ["play(0:KH)", "trickWon(0)", "handScored", ends ? "gameWon(0)" : "newDeal(0)"], "\(ctx) \(target)")
        check(t.scores == [200, 150], "\(ctx) \(target): scores \(t.scores) (team0: made 3, +30; team1: made 10, +100)")
        check((t.phase == .gameOver) == ends && t.targetScore == target, "\(ctx) \(target): phase \(t.phase), target \(t.targetScore)")
    }
}

/// Spades can't be led while unbroken; the same seat may lead one once a spade's already been broken.
private func spadesCannotLeadUntilBroken() {
    var ctx = "unbroken"
    var t = spadesTable(dealer: 0, hands: ["AS 3H", "4D 5D", "6D 7D", "8D 9D"],
                        bids: [.tricks(1), .tricks(1), .tricks(1), .tricks(1)], trickLeader: 0)
    check(t.legalPlays(forSeat: 0) == cs("3H"), "\(ctx): legal plays \(t.legalPlays(forSeat: 0).map(name))")
    expectThrow("\(ctx): leading a spade before broken", .illegalPlay) { var copy = t; _ = try copy.apply(.play(c("AS")), by: 0) }
    expectEvents(play(&t, "3H", by: 0, ctx), ["play(0:3H)"], ctx)
    check(!t.spadesBroken, "\(ctx): a heart lead doesn't break spades")

    ctx = "already broken"
    t = spadesTable(dealer: 0, hands: ["AS 3H", "4D 5D", "6D 7D", "8D 9D"],
                    bids: [.tricks(1), .tricks(1), .tricks(1), .tricks(1)], trickLeader: 0, spadesBroken: true)
    check(t.legalPlays(forSeat: 0).map(\.id).sorted() == cs("AS 3H").map(\.id).sorted(), "\(ctx): legal plays \(t.legalPlays(forSeat: 0).map(name))")
    expectEvents(play(&t, "AS", by: 0, ctx), ["play(0:AS)"], ctx)
    check(t.spadesBroken, "\(ctx): stays broken")
}

/// A hand entirely of spades may lead one even before any spade's been broken.
private func allSpadesHandForcedLead() {
    let ctx = "all-spades hand"
    var t = spadesTable(dealer: 0, hands: ["2S 5S 9S", "AD", "AC", "AH"], trickLeader: 0)
    check(t.legalPlays(forSeat: 0).map(\.id).sorted() == cs("2S 5S 9S").map(\.id).sorted(), "\(ctx): legal plays \(t.legalPlays(forSeat: 0).map(name))")
    expectEvents(play(&t, "2S", by: 0, ctx), ["play(0:2S)"], ctx)
    check(t.spadesBroken, "\(ctx): playing the spade breaks it")
}

/// A low spade discard (void in the led suit) beats every card of the led suit, however high.
private func trumpBeatsLedSuit() {
    let ctx = "trump wins"
    // Each seat keeps an extra filler card so the trick doesn't complete the hand; the filler suits are
    // distinct from the led suit so no seat is forced to follow (this scenario only checks trick resolution).
    var t = spadesTable(dealer: 0, hands: ["5H 2D", "2S 3C", "KH 3D", "AH 4D"], trickLeader: 0)
    expectEvents(play(&t, "5H", by: 0, ctx), ["play(0:5H)"], ctx)
    expectEvents(play(&t, "2S", by: 1, ctx), ["play(1:2S)"], ctx)
    expectEvents(play(&t, "KH", by: 2, ctx), ["play(2:KH)"], ctx)
    expectEvents(play(&t, "AH", by: 3, ctx), ["play(3:AH)", "trickWon(1)"], ctx)
    check(t.trickLeader == 1 && t.spadesBroken, "\(ctx): the 2 of spades wins over the ace of hearts")
}

/// Illegal decisions throw the right error and leave the table untouched.
private func illegalDecisions() {
    var ctx = "illegal bids"
    var t = SpadesTable.newGame(seed: 5)
    let before = t
    expectThrow("\(ctx): play while bidding", .wrongPhase) { _ = try t.apply(.play(t.hands[1][0]), by: 1) }
    expectThrow("\(ctx): out of turn", .notYourTurn) { _ = try t.apply(.bid(.tricks(3)), by: 2) }
    expectThrow("\(ctx): bid 0", .illegalBid) { _ = try t.apply(.bid(.tricks(0)), by: 1) }
    expectThrow("\(ctx): bid 14", .illegalBid) { _ = try t.apply(.bid(.tricks(14)), by: 1) }
    check(t == before, "\(ctx): table changed by a rejected bid")

    ctx = "illegal plays"
    t = spadesTable(dealer: 0, hands: ["AS 3H", "4D 5D", "6D 7D", "8D 9D"],
                    bids: [.tricks(1), .tricks(1), .tricks(1), .tricks(1)], trickLeader: 0)
    let beforePlay = t
    expectThrow("\(ctx): leading a spade before broken", .illegalPlay) { _ = try t.apply(.play(c("AS")), by: 0) }
    expectThrow("\(ctx): not in hand", .illegalPlay) { _ = try t.apply(.play(c("2C")), by: 0) }
    expectThrow("\(ctx): out of turn", .notYourTurn) { _ = try t.apply(.play(c("4D")), by: 1) }
    expectThrow("\(ctx): bid while playing", .wrongPhase) { _ = try t.apply(.bid(.tricks(2)), by: 0) }
    check(t == beforePlay, "\(ctx): table changed by a rejected play")
}
