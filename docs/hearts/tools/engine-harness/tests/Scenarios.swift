import Foundation

// Named rule scenarios (SPEC §2.4).
func runScenarios() {
    newGameShape()
    passDirections()
    holdHand()
    twoOfClubsHolderChanges()
    firstTrickVoidMixedHand()
    firstTrickVoidAllPointCards()
    heartsCannotLeadUntilBroken()
    allHeartsHandMayLead()
    queenOfSpadesDoesNotBreakHearts()
    trickWinnerAndPoints()
    moonShot()
    queenTrickScoring()
    tieForLowestKeepsDealing()
    gameEndingHand()
    targetScoreIsTheTables()
    wonTrickLeavesTheTable()
    refusalReasons()
    shufflesAreIndependent()
    illegalDecisions()
    print("scenarios done (\(failures) failures so far)")
}

/// A fresh deal: dealer 0, hand 0 passes left, left of dealer passes first, 13 cards each, zeroed scores.
private func newGameShape() {
    let ctx = "new game"
    let t = HeartsTable.newGame(seed: 42)
    check(t.dealer == 0 && t.phase == .passing && t.handNumber == 0, "\(ctx): dealer/phase/hand")
    check(t.passDirection == .left, "\(ctx): direction \(t.passDirection)")
    check(t.passOrder == [1, 2, 3, 0], "\(ctx): pass order \(t.passOrder)")
    check(t.actor == 1, "\(ctx): first actor \(String(describing: t.actor))")
    check(t.hands.allSatisfy { $0.count == 13 }, "\(ctx): hand sizes \(t.hands.map(\.count))")
    check(t.scores == [0, 0, 0, 0] && !t.heartsBroken && t.trickNumber == 0, "\(ctx): initial scores/broken/trick")
    check(t.canPass(1) && !t.canPass(0), "\(ctx): canPass")
    check(HeartsTable.pointValue(of: c("5H")) == 1 && HeartsTable.pointValue(of: c("QS")) == 13
          && HeartsTable.pointValue(of: c("KS")) == 0 && HeartsTable.pointValue(of: c("QH")) == 1, "\(ctx): point values")
}

/// Each direction sends each seat's 3 cards to the right neighbor, and only those cards move.
private func passDirections() {
    let expected: [(HeartsPassDirection, [Int])] = [(.left, [1, 2, 3, 0]), (.right, [3, 0, 1, 2]), (.across, [2, 3, 0, 1])]
    for (number, (direction, targets)) in expected.enumerated() {
        let ctx = "pass \(direction)"
        var t = HeartsTable.newGame(seed: 7)
        t.handNumber = number // the deal is unchanged; only the direction (handNumber % 4) differs
        check(t.passDirection == direction, "\(ctx): direction \(t.passDirection)")
        check((0..<4).map { t.passTarget(fromSeat: $0)! } == targets, "\(ctx): targets")
        let before = t.hands
        var outgoing: [[Card]] = Array(repeating: [], count: 4)
        var lastSteps: [HeartsStep] = []
        for seat in t.passOrder {
            outgoing[seat] = Array(before[seat].prefix(3))
            lastSteps = pass(&t, outgoing[seat], by: seat, ctx)
        }
        expectEvents(lastSteps, ["passed(0)", "exchanged"], ctx)
        check(t.phase == .playing && t.passes.allSatisfy { $0 == nil }, "\(ctx): phase/passes after the exchange")
        for seat in 0..<4 {
            let from = targets.firstIndex(of: seat)!
            let expectedHand = before[seat].filter { !outgoing[seat].contains($0) } + outgoing[from]
            check(sameCards(t.hands[seat], expectedHand), "\(ctx): seat \(seat) hand isn't its own remainder plus seat \(from)'s pass")
            check(t.receivedCards[seat] == outgoing[from], "\(ctx): seat \(seat) receivedCards")
            check(t.hands[seat].count == 13, "\(ctx): seat \(seat) hand size")
        }
    }
    // Pass events by intermediate seats carry nothing but the seat.
    var t = HeartsTable.newGame(seed: 7)
    expectEvents(pass(&t, Array(t.hands[1].prefix(3)), by: 1, "first pass"), ["passed(1)"], "first pass")
    check(t.actor == 2 && t.passes[1] != nil && t.phase == .passing, "first pass: next actor")
}

/// Hand 3 holds: no pass phase, the 2♣ holder leads immediately.
private func holdHand() {
    let ctx = "hold hand"
    var rng = HarnessRNG(state: 99)
    var t = HeartsTable.newGame(seed: 3)
    while t.handNumber < 3, let actor = t.actor {
        if t.phase == .passing { _ = try! t.apply(.pass(Array(t.hands[actor].shuffled(using: &rng).prefix(3))), by: actor) }
        else { _ = try! t.apply(.play(t.legalPlays(forSeat: actor).randomElement(using: &rng)!), by: actor) }
    }
    check(t.handNumber == 3 && t.passDirection == .hold, "\(ctx): reached hand \(t.handNumber)")
    check(t.phase == .playing && t.passes.allSatisfy { $0 == nil }, "\(ctx): phase \(t.phase)")
    check(t.passTarget(fromSeat: 0) == nil, "\(ctx): a target exists")
    check(t.hands[t.trickLeader].contains(c("2C")) && t.actor == t.trickLeader, "\(ctx): the 2♣ holder doesn't lead")
    check(t.legalPlays(forSeat: t.trickLeader) == [c("2C")], "\(ctx): the leader isn't forced to play the 2♣")
    check(t.receivedCards.allSatisfy { $0.isEmpty }, "\(ctx): receivedCards")
    var again = t
    expectThrow("\(ctx): pass on a hold hand", .wrongPhase) { _ = try again.apply(.pass(Array(t.hands[0].prefix(3))), by: 0) }
}

/// Passing the 2♣ hands the opening lead to whoever receives it.
private func twoOfClubsHolderChanges() {
    let ctx = "2♣ holder changes"
    var t = HeartsTable.newGame(seed: 11)
    let holder = t.hands.firstIndex { $0.contains(c("2C")) }!
    for seat in t.passOrder {
        var cards = Array(t.hands[seat].filter { $0 != c("2C") }.prefix(3))
        if seat == holder { cards = [c("2C")] + Array(cards.prefix(2)) }
        _ = pass(&t, cards, by: seat, ctx)
    }
    let receiver = (holder + 1) % 4
    check(t.trickLeader == receiver && t.trickLeader != holder, "\(ctx): leader \(t.trickLeader), holder \(holder), receiver \(receiver)")
    check(t.hands[receiver].contains(c("2C")) && t.actor == receiver, "\(ctx): receiver holds the 2♣ and acts")
    check(t.legalPlays(forSeat: receiver) == [c("2C")], "\(ctx): forced to open with the 2♣")
}

/// On the first trick a player void in clubs with a mixed hand may not play a heart or the Q♠.
private func firstTrickVoidMixedHand() {
    let ctx = "first trick, void, mixed hand"
    var t = heartsTable(hands: ["2C 9C", "5H QS 7D 3S", "4C", "6C"], currentTrick: [c("2C"), nil, nil, nil],
                        trickLeader: 0, trickNumber: 0)
    check(sameCards(t.legalPlays(forSeat: 1), cs("7D 3S")), "\(ctx): legal \(t.legalPlays(forSeat: 1).map(name))")
    expectThrow("\(ctx): heart", .illegalPlay) { var copy = t; _ = try copy.apply(.play(c("5H")), by: 1) }
    expectThrow("\(ctx): Q♠", .illegalPlay) { var copy = t; _ = try copy.apply(.play(c("QS")), by: 1) }
    expectEvents(play(&t, "7D", by: 1, ctx), ["play(1:7D)"], ctx)
    check(!t.heartsBroken, "\(ctx): hearts stay unbroken")

    // A seat that still holds clubs must follow with them.
    let follow = heartsTable(hands: ["2C", "5H 9C", "4C", "6C"], currentTrick: [c("2C"), nil, nil, nil], trickLeader: 0, trickNumber: 0)
    check(follow.legalPlays(forSeat: 1) == [c("9C")], "\(ctx): must follow clubs")
}

/// A void player whose whole hand is point cards may play any of them on the first trick.
private func firstTrickVoidAllPointCards() {
    let ctx = "first trick, void, all point cards"
    var t = heartsTable(hands: ["2C", "5H QS 9H", "4C", "6C"], currentTrick: [c("2C"), nil, nil, nil], trickLeader: 0, trickNumber: 0)
    check(sameCards(t.legalPlays(forSeat: 1), cs("5H QS 9H")), "\(ctx): legal \(t.legalPlays(forSeat: 1).map(name))")
    expectEvents(play(&t, "QS", by: 1, ctx), ["play(1:QS)"], ctx)
    check(!t.heartsBroken, "\(ctx): the Q♠ doesn't break hearts")
    let hearts = heartsTable(hands: ["2C", "5H 9H", "4C", "6C"], currentTrick: [c("2C"), nil, nil, nil], trickLeader: 0, trickNumber: 0)
    check(sameCards(hearts.legalPlays(forSeat: 1), cs("5H 9H")), "\(ctx): all-heart hand")
}

/// Hearts can't be led before they're broken (with another suit in hand); once broken they can.
private func heartsCannotLeadUntilBroken() {
    var ctx = "unbroken"
    var t = heartsTable(hands: ["5H 7D", "4D 5D", "6D 7D", "8D 9D"], trickLeader: 0, trickNumber: 3)
    check(t.legalPlays(forSeat: 0) == cs("7D"), "\(ctx): legal \(t.legalPlays(forSeat: 0).map(name))")
    expectThrow("\(ctx): leading a heart", .illegalPlay) { var copy = t; _ = try copy.apply(.play(c("5H")), by: 0) }
    expectEvents(play(&t, "7D", by: 0, ctx), ["play(0:7D)"], ctx)
    check(!t.heartsBroken, "\(ctx): a diamond lead doesn't break hearts")

    // A heart discarded on another suit breaks them, and the next leader may lead one.
    ctx = "broken by a discard"
    t = heartsTable(hands: ["7D", "5H 4C", "6D", "8D"], currentTrick: [c("9D"), nil, nil, nil], trickLeader: 0, trickNumber: 3)
    expectEvents(play(&t, "5H", by: 1, ctx), ["play(1:5H)"], ctx)
    check(t.heartsBroken, "\(ctx): a heart was played")

    ctx = "already broken"
    t = heartsTable(hands: ["5H 7D", "4D 5D", "6D 7D", "8D 9D"], trickLeader: 0, trickNumber: 3, heartsBroken: true)
    check(sameCards(t.legalPlays(forSeat: 0), cs("5H 7D")), "\(ctx): legal \(t.legalPlays(forSeat: 0).map(name))")
    expectEvents(play(&t, "5H", by: 0, ctx), ["play(0:5H)"], ctx)
}

/// A hand of only hearts may lead one even before hearts are broken.
private func allHeartsHandMayLead() {
    let ctx = "all-hearts hand"
    var t = heartsTable(hands: ["2H 5H 9H", "AD", "AC", "AS"], trickLeader: 0, trickNumber: 5)
    check(sameCards(t.legalPlays(forSeat: 0), cs("2H 5H 9H")), "\(ctx): legal \(t.legalPlays(forSeat: 0).map(name))")
    expectEvents(play(&t, "2H", by: 0, ctx), ["play(0:2H)"], ctx)
    check(t.heartsBroken, "\(ctx): playing the heart breaks them")
}

/// Leading the Q♠ is legal any time and doesn't break hearts; hearts still can't be led afterward.
private func queenOfSpadesDoesNotBreakHearts() {
    let ctx = "Q♠"
    var t = heartsTable(hands: ["QS 5H 7D", "3S 4C", "6S 4D", "8S 9D"], trickLeader: 0, trickNumber: 4)
    check(sameCards(t.legalPlays(forSeat: 0), cs("QS 7D")), "\(ctx): legal \(t.legalPlays(forSeat: 0).map(name))")
    expectEvents(play(&t, "QS", by: 0, ctx), ["play(0:QS)"], ctx)
    check(!t.heartsBroken, "\(ctx): the Q♠ doesn't break hearts")
}

/// Off-suit cards never win, even an ace of hearts; the winner collects the trick's points and leads.
private func trickWinnerAndPoints() {
    let ctx = "trick winner"
    var t = heartsTable(hands: ["5D 2S", "AH 3S", "6D 4S", "2D 5S"], trickLeader: 0, trickNumber: 4)
    _ = play(&t, "5D", by: 0, ctx)
    _ = play(&t, "AH", by: 1, ctx)
    _ = play(&t, "6D", by: 2, ctx)
    var steps = play(&t, "2D", by: 3, ctx)
    expectEvents(steps, ["play(3:2D)", "trickWon(2)"], ctx)
    if case .trickWon(let seat, let cards, let points) = steps.last!.event {
        check(seat == 2 && points == 1 && cards.map { $0.map(name) ?? "-" } == ["5D", "AH", "6D", "2D"], "\(ctx): trickWon payload")
    }
    check(t.trickLeader == 2 && t.trickNumber == 5 && t.handPoints == [0, 0, 1, 0] && t.heartsBroken, "\(ctx): state \(t.handPoints) leader \(t.trickLeader)")
    check(t.currentTrick.allSatisfy { $0 == nil } && t.actor == 2, "\(ctx): next trick")

    // Ace of the led suit is high.
    t = heartsTable(hands: ["KC 2S", "AC 3S", "2C 4S", "QC 5S"], trickLeader: 0, trickNumber: 4)
    _ = play(&t, "KC", by: 0, ctx); _ = play(&t, "AC", by: 1, ctx); _ = play(&t, "2C", by: 2, ctx)
    steps = play(&t, "QC", by: 3, ctx)
    expectEvents(steps, ["play(3:QC)", "trickWon(1)"], "\(ctx): ace high")
}

/// One seat captures all 26: it scores 0 and everyone else +26.
private func moonShot() {
    let ctx = "moon"
    // Seat 0 already holds 22 points; the last trick adds 4 hearts (AH 2H 3H 4H = 4) and it wins.
    var t = heartsTable(dealer: 2, hands: ["AH", "2H", "3H", "4H"], trickLeader: 0, trickNumber: 12, heartsBroken: true,
                        handPoints: [22, 0, 0, 0], scores: [10, 20, 30, 40])
    _ = play(&t, "AH", by: 0, ctx); _ = play(&t, "2H", by: 1, ctx); _ = play(&t, "3H", by: 2, ctx)
    let steps = play(&t, "4H", by: 3, ctx)
    expectEvents(steps, ["play(3:4H)", "trickWon(0)", "handScored", "newDeal(3)"], ctx)
    if case .handScored(let result) = steps[2].event {
        check(result.points == [26, 0, 0, 0] && result.moonShooter == 0, "\(ctx): points \(result.points) shooter \(String(describing: result.moonShooter))")
        check(result.scoreDelta == [0, 26, 26, 26] && result.totalsAfter == [10, 46, 56, 66], "\(ctx): delta \(result.scoreDelta) totals \(result.totalsAfter)")
    } else { check(false, "\(ctx): no handScored") }
    check(t.scores == [10, 46, 56, 66] && t.handNumber == 1 && t.dealer == 3 && t.phase == .passing, "\(ctx): next deal")
    check(t.passDirection == .right && t.handPoints == [0, 0, 0, 0] && !t.heartsBroken && t.trickNumber == 0, "\(ctx): reset")
}

/// The Q♠ is worth 13 to whoever takes it; no moon, so points are added as captured.
private func queenTrickScoring() {
    let ctx = "Q♠ trick"
    var t = heartsTable(dealer: 0, hands: ["2S", "QS", "3S", "4S"], trickLeader: 0, trickNumber: 12,
                        handPoints: [4, 3, 6, 0], scores: [1, 2, 3, 4])
    _ = play(&t, "2S", by: 0, ctx); _ = play(&t, "QS", by: 1, ctx); _ = play(&t, "3S", by: 2, ctx)
    let steps = play(&t, "4S", by: 3, ctx)
    expectEvents(steps, ["play(3:4S)", "trickWon(1)", "handScored", "newDeal(1)"], ctx)
    if case .trickWon(_, _, let points) = steps[1].event { check(points == 13, "\(ctx): trick points \(points)") }
    if case .handScored(let result) = steps[2].event {
        check(result.points == [4, 16, 6, 0] && result.moonShooter == nil && result.scoreDelta == [4, 16, 6, 0], "\(ctx): result \(result)")
    } else { check(false, "\(ctx): no handScored") }
    check(t.scores == [5, 18, 9, 4], "\(ctx): scores \(t.scores)")
}

/// At 100+ with the lowest score shared, nobody wins and dealing continues.
private func tieForLowestKeepsDealing() {
    let ctx = "tie for lowest"
    var t = heartsTable(dealer: 1, hands: ["2D", "3D", "4D", "5D"], trickLeader: 0, trickNumber: 12,
                        handPoints: [0, 0, 0, 0], scores: [100, 50, 50, 90])
    _ = play(&t, "2D", by: 0, ctx); _ = play(&t, "3D", by: 1, ctx); _ = play(&t, "4D", by: 2, ctx)
    let steps = play(&t, "5D", by: 3, ctx)
    expectEvents(steps, ["play(3:5D)", "trickWon(3)", "handScored", "newDeal(2)"], ctx)
    if case .handScored(let result) = steps[2].event { check(result.isTieBreak, "\(ctx): the result doesn't say it's a tie-break") }
    check(t.winningSeat == nil && t.phase == .passing && t.handNumber == 1 && t.dealer == 2, "\(ctx): state")
    check(t.scores == [100, 50, 50, 90] && t.actor == 3, "\(ctx): scores \(t.scores) actor \(String(describing: t.actor))")
}

/// A hand that puts someone at 100+ ends the game; the unique lowest seat wins.
private func gameEndingHand() {
    let ctx = "game-ending hand"
    var t = heartsTable(dealer: 2, hands: ["2D", "3D", "4D", "5D"], trickLeader: 0, trickNumber: 12,
                        handPoints: [5, 10, 8, 3], scores: [95, 80, 60, 70])
    _ = play(&t, "2D", by: 0, ctx); _ = play(&t, "3D", by: 1, ctx); _ = play(&t, "4D", by: 2, ctx)
    let steps = play(&t, "5D", by: 3, ctx)
    expectEvents(steps, ["play(3:5D)", "trickWon(3)", "handScored", "gameWon(2)"], ctx)
    if case .handScored(let result) = steps[2].event { check(!result.isTieBreak, "\(ctx): a decided game called a tie-break") }
    check(t.scores == [100, 90, 68, 73], "\(ctx): scores \(t.scores)")
    check(t.phase == .gameOver && t.winningSeat == 2 && t.actor == nil, "\(ctx): final state")
    expectThrow("\(ctx): play after game over", .wrongPhase) { var copy = t; _ = try copy.apply(.play(c("2D")), by: 0) }
    expectThrow("\(ctx): pass after game over", .wrongPhase) { var copy = t; _ = try copy.apply(.pass(cs("2D 3D 4D")), by: 0) }
}

/// The target is the table's own, set when the game is made: a game to 50 ends at 50, and the standard one doesn't.
private func targetScoreIsTheTables() {
    let ctx = "target score"
    check(HeartsTable.newGame(seed: 1).targetScore == 100 && HeartsTable.newGame(seed: 1, targetScore: 50).targetScore == 50, "\(ctx): newGame")
    for (target, ends) in [(50, true), (100, false)] {
        var t = heartsTable(targetScore: target, dealer: 2, hands: ["2D", "3D", "4D", "5D"], trickLeader: 0, trickNumber: 12,
                            handPoints: [5, 10, 8, 3], scores: [45, 30, 20, 26])
        _ = play(&t, "2D", by: 0, ctx); _ = play(&t, "3D", by: 1, ctx); _ = play(&t, "4D", by: 2, ctx)
        let steps = play(&t, "5D", by: 3, ctx)
        expectEvents(steps, ["play(3:5D)", "trickWon(3)", "handScored", ends ? "gameWon(2)" : "newDeal(3)"], "\(ctx) \(target)")
        check(t.scores == [50, 40, 28, 29] && (t.phase == .gameOver) == ends && t.targetScore == target, "\(ctx) \(target): \(t.scores) \(t.phase)")
    }
    // The target survives the message.
    let short = HeartsTable.newGame(seed: 9, targetScore: 50)
    let decoded = (try? JSONEncoder().encode(short)).flatMap { try? JSONDecoder().decode(HeartsTable.self, from: $0) }
    check(decoded == short && decoded?.targetScore == 50, "\(ctx): JSON round trip")
}

/// A won trick is gone from the table in its own step, on the hand's last trick as on any other, so nothing
/// can show the four cards again after they've been swept.
private func wonTrickLeavesTheTable() {
    for trickNumber in [4, 12] {
        let ctx = "won trick \(trickNumber + 1)"
        var t = heartsTable(hands: trickNumber == 12 ? ["2D", "3D", "4D", "5D"] : ["2D 2S", "3D 3S", "4D 4S", "5D 5S"],
                            trickLeader: 0, trickNumber: trickNumber, handPoints: trickNumber == 12 ? [26, 0, 0, 0] : [0, 0, 0, 0])
        _ = play(&t, "2D", by: 0, ctx); _ = play(&t, "3D", by: 1, ctx); _ = play(&t, "4D", by: 2, ctx)
        let steps = play(&t, "5D", by: 3, ctx)
        guard steps.count >= 2, case .trickWon(let seat, let cards, _) = steps[1].event else { check(false, "\(ctx): no trickWon"); continue }
        check(seat == 3 && cards.map { $0.map(name) ?? "-" } == ["2D", "3D", "4D", "5D"], "\(ctx): the event doesn't carry the trick")
        check(steps[0].after.currentTrick.allSatisfy { $0 != nil }, "\(ctx): the fourth card never lay on the table")
        check(steps[1].after.currentTrick.allSatisfy { $0 == nil }, "\(ctx): the trick is still on the table after it was won")
        check(steps.dropFirst(2).allSatisfy { $0.after.currentTrick.allSatisfy { $0 == nil } }, "\(ctx): the trick came back")
    }
}

/// Why a card is refused, for the hint a refused tap gets. A legal card, or one that isn't the seat's to play, has no reason.
private func refusalReasons() {
    let ctx = "refusal"
    let opening = heartsTable(hands: ["2C 9C 5D", "3C", "4C", "5C"], trickLeader: 0, trickNumber: 0)
    check(opening.refusal(of: c("9C"), forSeat: 0) == .mustLeadTwoOfClubs, "\(ctx): opening with another club")
    check(opening.refusal(of: c("2C"), forSeat: 0) == nil, "\(ctx): the 2♣ itself")
    check(opening.refusal(of: c("3C"), forSeat: 1) == nil, "\(ctx): not that seat's turn")

    let follow = heartsTable(hands: ["2C", "5H 9C", "4C", "6C"], currentTrick: [c("2C"), nil, nil, nil], trickLeader: 0, trickNumber: 0)
    check(follow.refusal(of: c("5H"), forSeat: 1) == .mustFollow(.clubs), "\(ctx): a heart with a club in hand")

    let void = heartsTable(hands: ["2C 9C", "5H QS 7D 3S", "4C", "6C"], currentTrick: [c("2C"), nil, nil, nil], trickLeader: 0, trickNumber: 0)
    check(void.refusal(of: c("QS"), forSeat: 1) == .noPointsOnFirstTrick && void.refusal(of: c("5H"), forSeat: 1) == .noPointsOnFirstTrick,
          "\(ctx): points on the first trick")
    check(void.refusal(of: c("7D"), forSeat: 1) == nil && void.refusal(of: c("AS"), forSeat: 1) == nil, "\(ctx): a legal card, a card not in hand")

    let unbroken = heartsTable(hands: ["5H 7D", "4D 5D", "6D 7D", "8D 9D"], trickLeader: 0, trickNumber: 3)
    check(unbroken.refusal(of: c("5H"), forSeat: 0) == .heartsNotBroken, "\(ctx): leading a heart early")

    let later = heartsTable(hands: ["7D", "5H 4S 9D", "6D", "8D"], currentTrick: [c("9S"), nil, nil, nil], trickLeader: 0, trickNumber: 3)
    check(later.refusal(of: c("5H"), forSeat: 1) == .mustFollow(.spades), "\(ctx): off suit with the suit in hand")
    // Every refused card of a real game has a reason, and every legal one has none.
    var rng = HarnessRNG(state: 77)
    var t = HeartsTable.newGame(seed: 31)
    var refused = 0
    while let actor = t.actor, t.handNumber < 3 {
        if t.phase == .passing { _ = try! t.apply(.pass(Array(t.hands[actor].shuffled(using: &rng).prefix(3))), by: actor); continue }
        let legal = t.legalPlays(forSeat: actor)
        for card in t.hands[actor] {
            check((t.refusal(of: card, forSeat: actor) == nil) == legal.contains(card), "\(ctx): \(name(card)) legal \(legal.contains(card)) but refusal \(String(describing: t.refusal(of: card, forSeat: actor)))")
            if !legal.contains(card) { refused += 1 }
        }
        _ = try! t.apply(.play(legal.randomElement(using: &rng)!), by: actor)
    }
    check(refused > 100, "\(ctx): only \(refused) refused cards seen")
}

/// Each hand has a shuffle of its own. Seeding hand h+1 one generator step after hand h gave it hand h's draws
/// shifted by one, and a seat then shared more cards with its own earlier hands than chance allows (3.31-3.37
/// against 13 * 13 / 52 = 3.25). The shuffle can never change once a version has shipped, so this is pinned here.
private func shufflesAreIndependent() {
    let ctx = "shuffle"
    let increment: UInt64 = 0x9E37_79B9_7F4A_7C15
    for seed: UInt64 in [0, 5, 123_456_789] {
        check(HeartsTable.shuffledDeck(seed: seed &+ increment, hand: 0) != HeartsTable.shuffledDeck(seed: seed, hand: 1),
              "\(ctx): hand 1 of seed \(seed) is hand 0 of the next seed")
        let deck = HeartsTable.shuffledDeck(seed: seed, hand: 2)
        check(Set(deck.map(\.id)).count == 52 && deck == HeartsTable.shuffledDeck(seed: seed, hand: 2), "\(ctx): not a deterministic 52-card deck")
    }
    /// The four hands of a deal, as `deal()` hands them out: one card at a time from the end of the deck, left of the dealer first.
    func hands(seed: UInt64, hand: Int) -> [Set<Int>] {
        var deck = HeartsTable.shuffledDeck(seed: seed, hand: hand)
        var dealt = Array(repeating: Set<Int>(), count: 4)
        for _ in 0..<13 { for offset in 1...4 { dealt[(hand + offset) % 4].insert(deck.removeLast().id) } }
        return dealt
    }
    check(hands(seed: 42, hand: 0) == HeartsTable.newGame(seed: 42).hands.map { Set($0.map(\.id)) }, "\(ctx): the test deals differently from the engine")
    for gap in 1...8 {
        var shared = 0, samples = 0
        for game in 0..<6000 {
            let seed = UInt64(game) &* 2_654_435_761 &+ 1
            let earlier = hands(seed: seed, hand: 0), later = hands(seed: seed, hand: gap)
            for seat in 0..<4 { shared += earlier[seat].intersection(later[seat]).count; samples += 1 }
        }
        let mean = Double(shared) / Double(samples) // sd of the mean over 24,000 samples is about 0.009
        check(abs(mean - 3.25) < 0.04, "\(ctx): a seat shares \(mean) cards with its hand \(gap) deals earlier (3.25 by chance)")
    }
}

/// Illegal decisions throw the right error and leave the table untouched.
private func illegalDecisions() {
    var ctx = "illegal passes"
    var t = HeartsTable.newGame(seed: 5)
    let before = t
    let mine = t.hands[1]
    let foreign = t.hands[2][0]
    expectThrow("\(ctx): play while passing", .wrongPhase) { _ = try t.apply(.play(mine[0]), by: 1) }
    expectThrow("\(ctx): out of turn", .notYourTurn) { _ = try t.apply(.pass(Array(t.hands[2].prefix(3))), by: 2) }
    expectThrow("\(ctx): two cards", .illegalPass) { _ = try t.apply(.pass(Array(mine.prefix(2))), by: 1) }
    expectThrow("\(ctx): four cards", .illegalPass) { _ = try t.apply(.pass(Array(mine.prefix(4))), by: 1) }
    expectThrow("\(ctx): duplicate", .illegalPass) { _ = try t.apply(.pass([mine[0], mine[0], mine[1]]), by: 1) }
    expectThrow("\(ctx): not in hand", .illegalPass) { _ = try t.apply(.pass([mine[0], mine[1], foreign]), by: 1) }
    check(t == before, "\(ctx): table changed by a rejected pass")

    ctx = "illegal plays"
    t = heartsTable(hands: ["5H 7D", "4D 5D", "6D 7D", "8D 9D"], trickLeader: 0, trickNumber: 3)
    let beforePlay = t
    expectThrow("\(ctx): leading an unbroken heart", .illegalPlay) { _ = try t.apply(.play(c("5H")), by: 0) }
    expectThrow("\(ctx): not in hand", .illegalPlay) { _ = try t.apply(.play(c("2C")), by: 0) }
    expectThrow("\(ctx): out of turn", .notYourTurn) { _ = try t.apply(.play(c("4D")), by: 1) }
    expectThrow("\(ctx): pass while playing", .wrongPhase) { _ = try t.apply(.pass(cs("5H 7D 4D")), by: 0) }
    check(t == beforePlay, "\(ctx): table changed by a rejected play")

    ctx = "first lead"
    let opening = heartsTable(hands: ["2C 9C 5D", "3C", "4C", "5C"], trickLeader: 0, trickNumber: 0)
    check(opening.legalPlays(forSeat: 0) == [c("2C")], "\(ctx): only the 2♣ opens")
    expectThrow("\(ctx): leading another club", .illegalPlay) { var copy = opening; _ = try copy.apply(.play(c("9C")), by: 0) }
}
