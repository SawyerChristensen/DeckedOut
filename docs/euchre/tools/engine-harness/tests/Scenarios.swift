import Foundation

// Named rule scenarios (SPEC §2.4).
func runScenarios() {
    newGameShape()
    joinOrderMakesTeams()
    roundOneCallDealerPicksUp()
    partnerOrdersUpAlone()
    dealerOrdersUpAlone()
    roundTwoAfterTurnDown()
    throwIn()
    bowersBeatAces()
    leftBowerLeadsTrump()
    leftBowerFollowRules()
    lastTrickScoring()
    gameEndingHands()
    illegalDecisions()
    print("scenarios done (\(failures) failures so far)")
}

/// A fresh deal: dealer 0, left of the dealer bids first, 5 cards each, a public up-card and a 3-card kitty.
private func newGameShape() {
    let ctx = "new game"
    let t = EuchreTable.newGame(seed: 42)
    check(t.dealer == 0 && t.phase == .biddingRound1 && t.handNumber == 0, "\(ctx): dealer/phase")
    check(t.actor == 1, "\(ctx): first actor \(String(describing: t.actor))")
    check(t.hands.allSatisfy { $0.count == 5 } && t.kitty.count == 3 && t.upCard != nil, "\(ctx): deal shape")
    check(t.scores == [0, 0] && t.trump == nil && t.maker == nil && !t.alone, "\(ctx): scores/trump")
    checkInvariants(t, ctx)
    check(EuchreTable.newGame(seed: 42) == t && EuchreTable.newGame(seed: 43) != t, "\(ctx): seed determinism")
    let rounds = (0..<4).map { EuchreTable.shuffledDeck(seed: 42, hand: $0) }
    check(rounds.allSatisfy { $0.count == 24 && Set($0.map(\.id)).count == 24 }, "\(ctx): deck isn't 24 distinct cards")
    check(rounds.allSatisfy { deck in deck.allSatisfy { EuchreTable.euchreStrength($0.rank) >= 9 } }, "\(ctx): deck has a low card")
    check(rounds[0] != rounds[1], "\(ctx): hands share a shuffle")
}

/// The rules page, the invite and the join screen all say "1st and 3rd to join against 2nd and 4th": that holds
/// only while the lobby hands seats out so that every other person to join lands on the same team, and the
/// last one in is the first to bid.
private func joinOrderMakesTeams() {
    let ctx = "join order"
    for seed in [UInt64(1), 42, 9_999] {
        let t = EuchreTable.newGame(seed: seed)
        let order = SeatedLobby.claimOrder(seatCount: t.seatCount, firstActor: t.actor ?? 0)
        check(order.count == 4 && Set(order).count == 4, "\(ctx): \(order) isn't the four seats")
        guard order.count == 4 else { continue }
        check(t.team(of: order[0]) == t.team(of: order[2]), "\(ctx): 1st and 3rd to join aren't partners (\(order))")
        check(t.team(of: order[1]) == t.team(of: order[3]), "\(ctx): 2nd and 4th to join aren't partners (\(order))")
        check(t.team(of: order[0]) != t.team(of: order[1]), "\(ctx): 1st and 2nd to join share a team (\(order))")
        check(order[3] == t.actor, "\(ctx): the last to join doesn't bid first (\(order))")
    }
}

/// Seat 1 passes, seat 2 orders up spades; the dealer (3) picks up the 9♠, discards, and play starts left of the dealer.
private func roundOneCallDealerPicksUp() {
    let ctx = "round 1 call"
    var t = euchreTable(dealer: 3, phase: .biddingRound1, hands: ["9C 10C JD QD KD", "9H 10H JH QH KH", "AS KS QS 10S 9D", "AC KC QC 9S 10D"],
                        upCard: "JS", trickLeader: 0)
    check(t.actor == 0, "\(ctx): first actor is left of the dealer")
    expectEvents(pass(&t, by: 0, ctx), ["passed(0)"], ctx)
    expectEvents(pass(&t, by: 1, ctx), ["passed(1)"], ctx)
    expectEvents(call(&t, .spades, by: 2, ctx), ["called(2:S:team:r1)", "pickedUp(3:JS)"], ctx)
    check(t.phase == .dealerDiscard && t.actor == 3 && t.hands[3].count == 6 && t.upCard == nil, "\(ctx): dealer's pickup state")
    check(t.trump == .spades && t.maker == 2 && !t.alone, "\(ctx): trump/maker")
    expectEvents(apply(&t, .discard(c("10D")), by: 3, ctx), ["discarded(3)"], ctx)
    check(t.phase == .playing && t.hands[3].count == 5 && t.kitty.count == 4 && t.kitty.contains(c("10D")), "\(ctx): discard state")
    check(t.actor == 0 && t.trickLeader == 0, "\(ctx): play starts left of the dealer")
    // The dealer may discard the very card they picked up.
    var u = t
    u.phase = .dealerDiscard; u.hands[3].append(c("JS")); u.kitty.removeLast()
    expectEvents(apply(&u, .discard(c("JS")), by: 3, ctx), ["discarded(3)"], ctx)
}

/// The dealer's partner (seat 1 for dealer 3) orders up alone: the dealer sits out, nothing is picked up, the up-card is dead.
private func partnerOrdersUpAlone() {
    let ctx = "partner alone"
    var t = euchreTable(dealer: 3, phase: .biddingRound1, hands: ["9C 10C JD QD KD", "9H 10H JH QH KH", "AS KS QS 10S 9D", "AC KC QC 9S 10D"],
                        upCard: "JS", trickLeader: 0)
    expectEvents(pass(&t, by: 0, ctx), ["passed(0)"], ctx)
    expectEvents(call(&t, .spades, alone: true, by: 1, ctx), ["called(1:S:alone:r1)"], ctx)
    check(t.phase == .playing && t.sitOut == 3 && t.upCard != nil && t.hands[3].count == 5, "\(ctx): no pickup, dealer sits out")
    check(t.actor == 0 && t.trickSize == 3, "\(ctx): seat 0 leads a 3-card trick")
    check(t.legalPlays(forSeat: 3).isEmpty, "\(ctx): the sitting-out seat has no legal plays")
    expectThrow("\(ctx): sitting-out seat can't play", .notYourTurn) { _ = try t.apply(.play(c("AC")), by: 3) }
    _ = play(&t, "9C", by: 0, ctx)
    _ = play(&t, "9H", by: 1, ctx)
    check(t.actor == 2, "\(ctx): seat 2 plays before the sat-out dealer would")
    let steps = play(&t, "AS", by: 2, ctx)
    expectEvents(steps, ["play(2:AS)", "trickWon(2)"], ctx)
    check(t.actor == 2 && t.trickLeader == 2, "\(ctx): the winner leads on; seat 3 is skipped")
}

/// The dealer orders up alone: they still pick up and discard, and their partner sits out (seat 1 for dealer 3).
private func dealerOrdersUpAlone() {
    let ctx = "dealer alone"
    var t = euchreTable(dealer: 3, phase: .biddingRound1, hands: ["9C 10C JD QD KD", "9H 10H JH QH KH", "AS KS QS 10S 9D", "AC KC QC 9S 10D"],
                        upCard: "JS", trickLeader: 0)
    _ = pass(&t, by: 0, ctx); _ = pass(&t, by: 1, ctx); _ = pass(&t, by: 2, ctx)
    expectEvents(call(&t, .spades, alone: true, by: 3, ctx), ["called(3:S:alone:r1)", "pickedUp(3:JS)"], ctx)
    check(t.sitOut == 1 && t.phase == .dealerDiscard, "\(ctx): partner sits out, dealer discards")
    _ = apply(&t, .discard(c("10D")), by: 3, ctx)
    check(t.actor == 0 && t.trickLeader == 0, "\(ctx): seat 0 leads")
    _ = play(&t, "9C", by: 0, ctx)
    check(t.actor == 2, "\(ctx): seat 1 sits out, so seat 2 is next")

    // The sitting-out seat is skipped as the opening leader too: dealer 0 → seat 1 would lead, but seat 1 sits out.
    var u = euchreTable(dealer: 0, phase: .biddingRound1, hands: ["9C 10C JD QD KD", "9H 10H JH QH KH", "AS KS QS 10S 9D", "AC KC QC 9S 10D"],
                        upCard: "JS", trickLeader: 1)
    _ = pass(&u, by: 1, ctx); _ = pass(&u, by: 2, ctx); _ = pass(&u, by: 3, ctx)
    _ = call(&u, .spades, alone: true, by: 0, ctx) // dealer calls alone; partner is seat 2
    _ = apply(&u, .discard(c("10C")), by: 0, ctx)
    check(u.sitOut == 2 && u.trickLeader == 1 && u.actor == 1, "\(ctx): seat 1 leads when seat 2 sits out")
    var v = euchreTable(dealer: 3, phase: .biddingRound1, hands: ["9C 10C JD QD KD", "9H 10H JH QH KH", "AS KS QS 10S 9D", "AC KC QC 9S 10D"],
                        upCard: "JS", trickLeader: 0)
    _ = pass(&v, by: 0, ctx)
    _ = pass(&v, by: 1, ctx)
    _ = call(&v, .spades, alone: true, by: 2, ctx) // seat 2 alone: seat 0 (partner) sits out, and would have led
    _ = apply(&v, .discard(c("10D")), by: 3, ctx)
    check(v.sitOut == 0 && v.trickLeader == 1 && v.actor == 1, "\(ctx): the opening lead skips a sitting-out seat 0")
}

/// Everyone passes round 1 (up-card turned down, dealer stays), round 2 rejects the turned-down suit.
private func roundTwoAfterTurnDown() {
    let ctx = "round 2"
    var t = euchreTable(dealer: 0, phase: .biddingRound1, hands: ["9C 10C JD QD KD", "9H 10H JH QH KH", "AS KS QS 10S 9D", "AC KC QC 9S 10D"],
                        upCard: "JS", trickLeader: 1)
    expectThrow("\(ctx): round 1 can't name another suit", .illegalCall) { _ = try t.apply(.call(suit: .hearts, alone: false), by: 1) }
    for seat in [1, 2, 3] { expectEvents(pass(&t, by: seat, ctx), ["passed(\(seat))"], ctx) }
    expectEvents(pass(&t, by: 0, ctx), ["passed(0)", "upCardTurnedDown"], ctx)
    check(t.phase == .biddingRound2 && t.passesThisRound == 0 && t.actor == 1 && t.upCard == c("JS"), "\(ctx): round 2 state")
    check(Set(t.legalCalls(forSeat: 1)) == [.hearts, .clubs, .diamonds], "\(ctx): legal calls \(t.legalCalls(forSeat: 1))")
    expectThrow("\(ctx): turned-down suit rejected", .illegalCall) { _ = try t.apply(.call(suit: .spades, alone: false), by: 1) }
    _ = pass(&t, by: 1, ctx)
    expectEvents(call(&t, .clubs, by: 2, ctx), ["called(2:C:team:r2)"], ctx)
    check(t.phase == .playing && t.trump == .clubs && t.maker == 2 && t.hands.allSatisfy { $0.count == 5 }, "\(ctx): no pickup in round 2")
    check(t.actor == 1 && t.kitty.count == 3, "\(ctx): seat 1 leads, kitty untouched")
    // The dealer isn't forced: the 4th round-2 pass is the throw-in, covered next.
}

/// Everyone passes twice: nothing is scored, the dealer rotates and a fresh hand is dealt.
private func throwIn() {
    let ctx = "throw-in"
    var t = euchreTable(seed: 7, dealer: 2, phase: .biddingRound1, hands: ["9C 10C JD QD KD", "9H 10H JH QH KH", "AS KS QS 10S 9D", "AC KC QC 9S 10D"],
                        upCard: "JS", trickLeader: 3, scores: [4, 6])
    for seat in [3, 0, 1] { _ = pass(&t, by: seat, ctx) }
    _ = pass(&t, by: 2, ctx)
    for seat in [3, 0, 1] { _ = pass(&t, by: seat, ctx) }
    expectEvents(pass(&t, by: 2, ctx), ["passed(2)", "thrownIn", "newDeal(3)"], ctx)
    check(t.scores == [4, 6] && t.dealer == 3 && t.handNumber == 1 && t.phase == .biddingRound1, "\(ctx): scores unchanged, dealer rotated")
    check(t.actor == 0 && t.passesThisRound == 0 && t.trump == nil && t.hands.allSatisfy { $0.count == 5 }, "\(ctx): fresh deal")
    checkInvariants(t, ctx) // also proves the hands come from hand 1's shuffle
}

/// Trump hearts: right bower (J♥) > left bower (J♦) > ace of trump > a low trump > the led ace.
private func bowersBeatAces() {
    let ctx = "bowers"
    func trick(_ cards: [String], led: Suit = .spades) -> Int {
        let t = euchreTable(dealer: 3, trump: .hearts, maker: 0, currentTrick: cards.map { $0.isEmpty ? nil : c($0) }, trickLeader: 0)
        return referenceWinner(trick: t.currentTrick, trump: .hearts, led: led)
    }
    check(trick(["AS", "9H", "JD", "JH"]) == 3, "\(ctx): reference: right bower wins")
    // The engine, through full plays. Seat 0 leads the ace of spades; nobody holds a spade.
    var t = euchreTable(dealer: 3, hands: ["AS 9S", "9H 10C", "JD 10C", "JH 10C"], trump: .hearts, maker: 0, trickLeader: 0)
    _ = play(&t, "AS", by: 0, ctx); _ = play(&t, "9H", by: 1, ctx); _ = play(&t, "JD", by: 2, ctx)
    expectEvents(play(&t, "JH", by: 3, ctx), ["play(3:JH)", "trickWon(3)"], ctx)
    check(t.actor == 3 && t.tricksWon == [0, 0, 0, 1], "\(ctx): right bower took it")

    var u = euchreTable(dealer: 3, hands: ["AS 9S", "9H 10C", "JD 10C", "AH 10C"], trump: .hearts, maker: 0, trickLeader: 0)
    _ = play(&u, "AS", by: 0, ctx); _ = play(&u, "9H", by: 1, ctx); _ = play(&u, "JD", by: 2, ctx)
    expectEvents(play(&u, "AH", by: 3, ctx), ["play(3:AH)", "trickWon(2)"], ctx)
    check(u.actor == 2, "\(ctx): left bower beats the ace of trump")

    var v = euchreTable(dealer: 3, hands: ["AS 9S", "9H 10C", "KC 10C", "QC 10C"], trump: .hearts, maker: 0, trickLeader: 0)
    _ = play(&v, "AS", by: 0, ctx); _ = play(&v, "9H", by: 1, ctx); _ = play(&v, "KC", by: 2, ctx)
    expectEvents(play(&v, "QC", by: 3, ctx), ["play(3:QC)", "trickWon(1)"], ctx)
    check(v.actor == 1, "\(ctx): a low trump beats the led ace")

    var w = euchreTable(dealer: 3, hands: ["AS 9S", "KS 10C", "JS 10C", "10S 10C"], trump: .hearts, maker: 0, trickLeader: 0)
    _ = play(&w, "AS", by: 0, ctx); _ = play(&w, "KS", by: 1, ctx); _ = play(&w, "JS", by: 2, ctx)
    expectEvents(play(&w, "10S", by: 3, ctx), ["play(3:10S)", "trickWon(0)"], ctx)
    check(w.actor == 0, "\(ctx): with no trump the led ace wins; the off-suit jack of a non-trump colour is a plain jack")

    // Off-colour jack in the trump colour's neighbour: trump clubs makes J♠ the left bower.
    var x = euchreTable(dealer: 3, hands: ["AD 9D", "JS 10H", "KD 10H", "QD 10H"], trump: .clubs, maker: 0, trickLeader: 0)
    _ = play(&x, "AD", by: 0, ctx)
    check(x.legalPlays(forSeat: 1) == cs("JS 10H"), "\(ctx): a void follower may play the left bower")
    _ = play(&x, "JS", by: 1, ctx); _ = play(&x, "KD", by: 2, ctx)
    expectEvents(play(&x, "QD", by: 3, ctx), ["play(3:QD)", "trickWon(1)"], ctx)
}

/// A led left bower is a trump lead.
private func leftBowerLeadsTrump() {
    let ctx = "left bower led"
    var t = euchreTable(dealer: 3, hands: ["JD 9C", "9H 10D", "KD QH", "AC KC"], trump: .hearts, maker: 0, trickLeader: 0)
    _ = play(&t, "JD", by: 0, ctx)
    check(t.ledSuit == .hearts, "\(ctx): J♦ led is a heart lead")
    check(t.legalPlays(forSeat: 1) == cs("9H"), "\(ctx): seat 1 must follow with the heart, not the diamond: \(t.legalPlays(forSeat: 1).map(name))")
    _ = play(&t, "9H", by: 1, ctx)
    check(t.legalPlays(forSeat: 2) == cs("QH"), "\(ctx): seat 2 must follow with the heart, not K♦")
    expectThrow("\(ctx): K♦ isn't a heart", .illegalPlay) { _ = try t.apply(.play(c("KD")), by: 2) }
    _ = play(&t, "QH", by: 2, ctx)
    check(t.legalPlays(forSeat: 3).sorted { $0.id < $1.id } == cs("AC KC").sorted { $0.id < $1.id }, "\(ctx): void seat may play anything")
    let steps = play(&t, "AC", by: 3, ctx)
    expectEvents(steps, ["play(3:AC)", "trickWon(0)"], ctx) // the left bower outranks the 9♥ and Q♥
}

/// Following rules around the left bower: it is a trump, never its printed suit.
private func leftBowerFollowRules() {
    let ctx = "left bower following"
    // Trump hearts. A diamond is led: J♦ is *not* a diamond, so the holder of J♦ + 10♦ must play the 10♦.
    var t = euchreTable(dealer: 3, hands: ["9D 9C", "JD 10D", "JD KC", "AS KS"], trump: .hearts, maker: 0, trickLeader: 0)
    _ = play(&t, "9D", by: 0, ctx)
    check(t.legalPlays(forSeat: 1) == cs("10D"), "\(ctx): must follow with the real diamond only")
    expectThrow("\(ctx): can't follow a diamond with the left bower", .illegalPlay) { _ = try t.apply(.play(c("JD")), by: 1) }
    // Holding J♦ and no other diamond, the diamond lead lets seat 2 play anything.
    _ = play(&t, "10D", by: 1, ctx)
    check(Set(t.legalPlays(forSeat: 2).map(\.id)) == Set(cs("JD KC").map(\.id)), "\(ctx): J♦ doesn't count as a diamond")
    // A heart lead is followed by J♦ when it is the only trump held.
    var u = euchreTable(dealer: 3, hands: ["9H 9C", "JD 10D", "KC QC", "AS KS"], trump: .hearts, maker: 0, trickLeader: 0)
    _ = play(&u, "9H", by: 0, ctx)
    check(u.legalPlays(forSeat: 1) == cs("JD"), "\(ctx): J♦ must follow a trump lead")
    // Before trump is named a jack is an ordinary jack.
    let pre = euchreTable(dealer: 3, phase: .biddingRound1, hands: ["JD", "", "", ""], upCard: "9H", trickLeader: 1)
    check(pre.effectiveSuit(of: c("JD")) == .diamonds, "\(ctx): no bowers before trump")
}

/// One trick decides everything: 4 cards (or 3 alone) led by seat 0 in clubs where seat 2's ace wins, unless `winner` is set.
private func finalTrick(trump: Suit = .spades, maker: Int, alone: Bool = false, before: [Int], scores: [Int] = [0, 0],
                        cards: [String], leader: Int = 0, ctx: String, dealer: Int = 3) -> (EuchreTable, [EuchreStep]) {
    var hands = ["", "", "", ""]
    for (seat, card) in cards.enumerated() { hands[seat] = card }
    var t = euchreTable(dealer: dealer, hands: hands, trump: trump, maker: maker, alone: alone, trickLeader: leader,
                        tricksWon: before, scores: scores)
    var steps: [EuchreStep] = []
    let order = (0..<4).map { (leader + $0) % 4 }.filter { $0 != t.sitOut }
    for seat in order { steps += play(&t, cards[seat], by: seat, ctx) }
    return (t, steps)
}

/// Made with 3 (1), march (2), lone march (4), lone with 3 (1), euchre (defenders +2).
private func lastTrickScoring() {
    var ctx = "made with 3"
    // Clubs led, spades trump not played: the ace of clubs (seat 2) wins the last trick.
    var (t, steps) = finalTrick(maker: 0, before: [1, 1, 1, 1], cards: ["9C", "10C", "AC", "KC"], ctx: ctx)
    expectEvents(steps, ["play(0:9C)", "play(1:10C)", "play(2:AC)", "play(3:KC)", "trickWon(2)", "handScored", "newDeal(0)"], ctx)
    check(t.scores == [1, 0] && t.dealer == 0 && t.handNumber == 1 && t.phase == .biddingRound1, "\(ctx): scores \(t.scores)")
    if case .handScored(let r) = steps[5].event {
        check(r.makerTricks == 3 && r.defenderTricks == 2 && r.points == 1 && !r.euchred && r.scoringTeam == 0 && r.scoresAfter == [1, 0],
              "\(ctx): result \(r)")
    }

    ctx = "march"
    (t, steps) = finalTrick(maker: 0, before: [2, 0, 2, 0], cards: ["9C", "10C", "AC", "KC"], ctx: ctx)
    check(t.scores == [2, 0], "\(ctx): scores \(t.scores)")
    if case .handScored(let r) = steps[5].event { check(r.makerTricks == 5 && r.points == 2 && !r.alone, "\(ctx): result \(r)") }

    ctx = "lone march"
    // Seat 1 alone (seat 3 sits out) takes all 5: 4 points.
    (t, steps) = finalTrick(maker: 1, alone: true, before: [0, 4, 0, 0], cards: ["9C", "AC", "10C", ""], ctx: ctx)
    expectEvents(steps, ["play(0:9C)", "play(1:AC)", "play(2:10C)", "trickWon(1)", "handScored", "newDeal(0)"], ctx)
    check(t.scores == [0, 4], "\(ctx): scores \(t.scores)")
    if case .handScored(let r) = steps[4].event { check(r.makerTricks == 5 && r.points == 4 && r.alone, "\(ctx): result \(r)") }

    ctx = "lone with 3 tricks"
    (t, steps) = finalTrick(maker: 1, alone: true, before: [1, 2, 1, 0], cards: ["9C", "AC", "10C", ""], ctx: ctx)
    check(t.scores == [0, 1], "\(ctx): scores \(t.scores) (going alone for 3 is still 1)")

    ctx = "euchre"
    // Maker seat 0's team ends with only 2 tricks: the defenders score 2.
    (t, steps) = finalTrick(maker: 0, before: [1, 1, 1, 1], cards: ["9C", "AC", "10C", "KC"], ctx: ctx)
    expectEvents(steps, ["play(0:9C)", "play(1:AC)", "play(2:10C)", "play(3:KC)", "trickWon(1)", "handScored", "newDeal(0)"], ctx)
    check(t.scores == [0, 2], "\(ctx): scores \(t.scores)")
    if case .handScored(let r) = steps[5].event {
        check(r.euchred && r.makerTricks == 2 && r.defenderTricks == 3 && r.scoringTeam == 1 && r.points == 2, "\(ctx): result \(r)")
    }

    ctx = "euchred lone maker"
    (t, steps) = finalTrick(maker: 1, alone: true, before: [2, 1, 1, 0], cards: ["AC", "9C", "10C", ""], ctx: ctx)
    check(t.scores == [2, 0], "\(ctx): scores \(t.scores) (an alone maker who is euchred still just gives 2)")

    ctx = "trump wins the last trick"
    (t, steps) = finalTrick(maker: 0, before: [2, 1, 0, 1], cards: ["AC", "KC", "QC", "9S"], ctx: ctx)
    check(t.scores == [0, 2], "\(ctx): scores \(t.scores)")
    if case .handScored(let r) = steps[5].event { check(r.scoringTeam == 1 && r.euchred, "\(ctx): seat 3's trump took the trick: \(r)") }
}

/// A hand that brings a team to 10 ends the game instead of dealing.
private func gameEndingHands() {
    var ctx = "makers reach 10"
    var (t, steps) = finalTrick(maker: 0, before: [1, 1, 1, 1], scores: [9, 3], cards: ["9C", "10C", "AC", "KC"], ctx: ctx)
    expectEvents(steps, ["play(0:9C)", "play(1:10C)", "play(2:AC)", "play(3:KC)", "trickWon(2)", "handScored", "gameWon(0)"], ctx)
    check(t.phase == .gameOver && t.winningTeam == 0 && t.scores == [10, 3] && t.actor == nil, "\(ctx): end state")

    ctx = "euchre reaches 10"
    (t, steps) = finalTrick(maker: 0, before: [1, 1, 1, 1], scores: [2, 8], cards: ["9C", "AC", "10C", "KC"], ctx: ctx)
    expectEvents(steps.suffix(2).map { $0 }, ["handScored", "gameWon(1)"], ctx)
    check(t.winningTeam == 1 && t.scores == [2, 10], "\(ctx): defenders win by euchring")

    ctx = "lone march overshoot"
    (t, steps) = finalTrick(maker: 0, alone: true, before: [4, 0, 0, 0], scores: [8, 8], cards: ["AC", "9C", "", "10C"], ctx: ctx)
    check(t.winningTeam == 0 && t.scores == [12, 8], "\(ctx): scores \(t.scores)")
    expectThrow("\(ctx): no play after game over", .wrongPhase) { _ = try t.apply(.play(c("9C")), by: 0) }
    expectThrow("\(ctx): no pass after game over", .wrongPhase) { _ = try t.apply(.pass, by: 0) }
}

private func illegalDecisions() {
    let ctx = "illegal"
    let hands = ["9C 10C JD QD KD", "9H 10H JH QH KH", "AS KS QS 10S 9D", "AC KC QC 9S 10D"]
    let bidding = euchreTable(dealer: 3, phase: .biddingRound1, hands: hands, upCard: "JS", trickLeader: 0)
    expectThrow("\(ctx): play while bidding", .wrongPhase) { var t = bidding; _ = try t.apply(.play(c("9C")), by: 0) }
    expectThrow("\(ctx): discard while bidding", .wrongPhase) { var t = bidding; _ = try t.apply(.discard(c("9C")), by: 3) }
    expectThrow("\(ctx): bidding out of turn", .notYourTurn) { var t = bidding; _ = try t.apply(.pass, by: 2) }
    expectThrow("\(ctx): calling out of turn", .notYourTurn) { var t = bidding; _ = try t.apply(.call(suit: .spades, alone: false), by: 1) }

    var afterCall = bidding
    _ = call(&afterCall, .spades, by: 0, ctx)
    expectThrow("\(ctx): pass during discard", .wrongPhase) { var t = afterCall; _ = try t.apply(.pass, by: 3) }
    expectThrow("\(ctx): call during discard", .wrongPhase) { var t = afterCall; _ = try t.apply(.call(suit: .spades, alone: false), by: 3) }
    expectThrow("\(ctx): play during discard", .wrongPhase) { var t = afterCall; _ = try t.apply(.play(c("9C")), by: 3) }
    expectThrow("\(ctx): only the dealer discards", .notYourTurn) { var t = afterCall; _ = try t.apply(.discard(c("9C")), by: 0) }
    expectThrow("\(ctx): discarding a card not held", .illegalDiscard) { var t = afterCall; _ = try t.apply(.discard(c("9H")), by: 3) }
    let before = afterCall
    _ = try? afterCall.apply(.discard(c("9H")), by: 3)
    check(afterCall == before, "\(ctx): a rejected decision left the table unchanged")

    var pt = euchreTable(dealer: 3, hands: ["9S 10C", "9H 10H", "AS 10D", "AC KC"], trump: .spades, maker: 0, trickLeader: 0)
    expectThrow("\(ctx): pass while playing", .wrongPhase) { var t = pt; _ = try t.apply(.pass, by: 0) }
    expectThrow("\(ctx): playing out of turn", .notYourTurn) { var t = pt; _ = try t.apply(.play(c("9H")), by: 1) }
    expectThrow("\(ctx): playing a card not held", .illegalPlay) { var t = pt; _ = try t.apply(.play(c("AS")), by: 0) }
    _ = try? pt.apply(.play(c("9S")), by: 0)
    _ = try? pt.apply(.play(c("9H")), by: 1)
    expectThrow("\(ctx): failing to follow", .illegalPlay) { var t = pt; _ = try t.apply(.play(c("10D")), by: 2) }
    expectThrow("\(ctx): seat 9 isn't at the table", .notYourTurn) { var t = pt; _ = try t.apply(.play(c("AS")), by: 9) }
}
