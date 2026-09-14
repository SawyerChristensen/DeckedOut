import Foundation

// Named rule scenarios (SPEC §2.4 + A23). Rules reference: docs/cribbage/maps/rules-and-scorer.md §1.
func runScenarios() {
    goThenPlayOn()
    lastCard()
    thirtyOneOnTheLastCard()
    thirtyOneSkipsEmptyNeighbour()
    threeHandGoes()
    threeHandDeal()
    fourHandPartnershipsAndShowOrder()
    heelsWinsAtTheCut()
    peggingWinStopsImmediately()
    poneWinsInTheShow()
    cribWinsTheGame()
    discardOrderAndFirstActor()
    illegalDecisions()
    print("scenarios done (\(failures) failures so far)")
}

/// 2p: the opponent is go, the player lays two more cards, then takes the go point; the go player leads next.
private func goThenPlayOn() {
    let ctx = "2p go"
    let kept = ["KH 4D 3C 6S", "QS 9D 7H 8C"], crib = "2C 2D 5S 9C", starter = "AH"
    var t = peggingTable(players: 2, dealer: 1, hands: ["KH 4D 3C", "QS 9D"], kept: kept, crib: crib, starter: starter,
                         lastPlayer: nil, next: 0, scores: [0, 0])
    expectEvents(play(&t, "KH", by: 0, ctx), ["play(0:KH=10+0)"], ctx)
    check(t.actor == 1, "\(ctx): turn passes to the opponent")
    expectEvents(play(&t, "QS", by: 1, ctx), ["play(1:QS=20+0)"], ctx)
    expectEvents(play(&t, "4D", by: 0, ctx), ["play(0:4D=24+0)", "go(1)"], ctx)
    check(t.actor == 0, "\(ctx): the player keeps playing while the opponent is go")
    expectEvents(play(&t, "3C", by: 0, ctx), ["play(0:3C=27+0)", "goPoint(0)", "reset"], ctx)
    check(t.scores == [1, 0], "\(ctx): go point scores 1, got \(t.scores)")
    check(t.actor == 1 && t.count == 0, "\(ctx): the go player leads the next count")

    let h0 = handScore(kept[0], starter), h1 = handScore(kept[1], starter), cr = handScore(crib, starter, crib: true)
    let steps = play(&t, "9D", by: 1, ctx)
    expectEvents(steps, ["play(1:9D=9+0)", "last(1)", "reset", "hand(0+\(h0))", "hand(1+\(h1))", "crib(1+\(cr))", "deal(0)"], ctx)
    check(steps.count > 1 && steps[1].after.scores == [1, 1], "\(ctx): last card pegs before the show")
    check(t.scores == [1 + h0, 1 + h1 + cr], "\(ctx): show totals, got \(t.scores)")
    check(t.phase == .discarding && t.dealer == 0 && t.handNumber == 1 && t.actor == 0, "\(ctx): next deal passes the crib")
}

/// 2p: the final card of the play scores 1 for last card.
private func lastCard() {
    let ctx = "2p last card"
    var t = peggingTable(players: 2, dealer: 1, hands: ["5H", "7C"], kept: ["5H 2S 4S 6S", "7C 8C 9H 10H"], crib: "2C 2D 5S 9C",
                         starter: "KD", lastPlayer: nil, next: 0, scores: [0, 0])
    expectEvents(play(&t, "5H", by: 0, ctx), ["play(0:5H=5+0)"], ctx)
    let steps = play(&t, "7C", by: 1, ctx)
    check(steps.map { describe($0.event) }.prefix(3) == ["play(1:7C=12+0)", "last(1)", "reset"], "\(ctx): \(steps.map { describe($0.event) })")
    check(steps.count > 1 && steps[1].after.scores == [0, 1], "\(ctx): last card is worth 1")
}

/// 2p: a 31 on the last card scores 2 and no extra last-card point.
private func thirtyOneOnTheLastCard() {
    let ctx = "2p 31 on last card"
    let kept = ["QH KS 2S 3S", "AS 10D 9H 8H"], crib = "2C 2D 5S 9C", starter = "4D"
    var t = peggingTable(players: 2, dealer: 1, hands: ["", "10D"], kept: kept, crib: crib, starter: starter,
                         countCards: "QH AS KS", lastPlayer: 0, next: 1, scores: [0, 0])
    let h0 = handScore(kept[0], starter), h1 = handScore(kept[1], starter), cr = handScore(crib, starter, crib: true)
    expectEvents(play(&t, "10D", by: 1, ctx), ["play(1:10D=31+2)", "reset", "hand(0+\(h0))", "hand(1+\(h1))", "crib(1+\(cr))", "deal(0)"], ctx)
    check(t.scores == [h0, 2 + h1 + cr], "\(ctx): scores \(t.scores)")
}

/// 2p: 31 made by a player whose left neighbour has no cards; that player leads again.
private func thirtyOneSkipsEmptyNeighbour() {
    let ctx = "2p 31, neighbour empty"
    var t = peggingTable(players: 2, dealer: 0, hands: ["", "KC 5H"], kept: ["QH AS 10S 2C", "KC 5H 3D 4D"], crib: "2S 2D 5S 9C",
                         starter: "7D", countCards: "QH AS 10S", lastPlayer: 0, next: 1, scores: [0, 0])
    expectEvents(play(&t, "KC", by: 1, ctx), ["play(1:KC=31+2)", "reset"], ctx)
    check(t.actor == 1 && t.count == 0 && t.scores == [0, 2], "\(ctx): actor \(String(describing: t.actor)) scores \(t.scores)")
}

/// 3p: two seats say go, the third plays out (run on the way), takes the go point; left of them leads.
private func threeHandGoes() {
    let ctx = "3p two go"
    var t = peggingTable(players: 3, dealer: 0, hands: ["3H AC 2D", "9H KD", "QS 10C"],
                         kept: ["3H AC 2D KH", "9H KD 5S 6S", "QS 10C 7C 8C"], crib: "2C 4D 5D 9C", starter: "JH",
                         countCards: "KH 5S 7C", lastPlayer: 2, next: 0, scores: [0, 0, 0])
    expectEvents(play(&t, "3H", by: 0, ctx), ["play(0:3H=25+0)", "go(1)", "go(2)"], ctx)
    check(t.actor == 0, "\(ctx): seat 0 plays on")
    expectEvents(play(&t, "AC", by: 0, ctx), ["play(0:AC=26+0)"], ctx)
    expectEvents(play(&t, "2D", by: 0, ctx), ["play(0:2D=28+3)", "goPoint(0)", "reset"], ctx)
    check(t.scores == [4, 0, 0], "\(ctx): run of 3 + go, got \(t.scores)")
    check(t.actor == 1, "\(ctx): left of the go player leads, got \(String(describing: t.actor))")
}

/// 3p: one card from the deck starts the crib; three discards make it 4.
private func threeHandDeal() {
    let ctx = "3p deal"
    var t = CribbageTable.newGame(playerCount: 3, seed: 7)
    check(t.crib.count == 1 && t.hands.allSatisfy { $0.count == 5 }, "\(ctx): deal sizes")
    check(t.actor == 2, "\(ctx): first actor")
    for expectedSeat in [2, 0] {
        let seat = t.actor ?? -1
        check(seat == expectedSeat, "\(ctx): discard order, expected \(expectedSeat) got \(seat)")
        let card = t.hands[seat][0]
        expectEvents(apply(&t, .discard([card]), by: seat, ctx), ["discard(\(seat):\(name(card)))"], ctx)
    }
    check(t.actor == 1, "\(ctx): the pone discards last")
    let card = t.hands[1][0]
    let steps = apply(&t, .discard([card]), by: 1, ctx)
    var expected = ["discard(1:\(name(card)))", "cut(\(name(t.cutCard)))"]
    if t.cutCard.rank == .jack { expected.append("heels(0)") }
    expectEvents(steps, expected, ctx)
    check(t.crib.count == 4 && t.keptHands.allSatisfy { $0.count == 4 }, "\(ctx): crib \(t.crib.count)")
    check(t.phase == .pegging && t.actor == 1, "\(ctx): the pone leads")
}

/// 4p: points go to team seat % 2; the show runs left, partner, right, dealer, crib.
private func fourHandPartnershipsAndShowOrder() {
    var ctx = "4p team pegging"
    var t = peggingTable(players: 4, dealer: 1, hands: ["2C", "", "5D", ""], kept: ["2C 3H 4H 9D", "KH QH JS 5H", "5D 6D 7H 8S", "AD AC 10H 3C"],
                         crib: "3D 4D 9S JD", starter: "6H", countCards: "KH", lastPlayer: 1, next: 2, scores: [0, 0])
    expectEvents(play(&t, "5D", by: 2, ctx), ["play(2:5D=15+2)"], ctx)
    check(t.scores == [2, 0] && t.actor == 0, "\(ctx): seat 2's fifteen goes to team 0, got \(t.scores)")

    ctx = "4p show order"
    let kept = ["2S 3S 4H 9D", "KH QH JS 5H", "6C 6D 7H 8S", "5C AD AC 10H"], crib = "3D 4D 9S JD", starter = "5D"
    t = peggingTable(players: 4, dealer: 1, hands: ["", "", "", "5C"], kept: kept, crib: crib, starter: starter,
                     lastPlayer: 2, next: 3, scores: [0, 0])
    let h = kept.map { handScore($0, starter) }, cr = handScore(crib, starter, crib: true)
    expectEvents(play(&t, "5C", by: 3, ctx),
                 ["play(3:5C=5+0)", "last(3)", "reset", "hand(2+\(h[2]))", "hand(3+\(h[3]))", "hand(0+\(h[0]))", "hand(1+\(h[1]))", "crib(1+\(cr))", "deal(2)"], ctx)
    check(t.scores == [h[0] + h[2], 1 + h[1] + h[3] + cr], "\(ctx): partnership totals, got \(t.scores)")
}

/// Heels wins at the cut: game over, nothing is played.
private func heelsWinsAtTheCut() {
    let ctx = "heels win"
    var t = CribbageTable.newGame(playerCount: 2, seed: 11)
    check(t.dealer == 1 && t.actor == 1, "\(ctx): 2p dealer/first actor")
    t.scores = [0, 119]
    t.previousScores = [0, 100]
    let visible = Set((Array(t.hands.joined()) + t.crib).map(\.id))
    guard let jack = Suit.allCases.map({ Card(suit: $0, rank: .jack) }).first(where: { !visible.contains($0.id) }) else { return }
    t.cutCard = jack
    let first = Array(t.hands[1].prefix(2))
    expectEvents(apply(&t, .discard(first), by: 1, ctx), ["discard(1:\(first.map(name).joined(separator: ",")))"], ctx)
    let second = Array(t.hands[0].prefix(2))
    expectEvents(apply(&t, .discard(second), by: 0, ctx),
                 ["discard(0:\(second.map(name).joined(separator: ",")))", "cut(\(name(jack)))", "heels(1)", "won(1)"], ctx)
    check(t.phase == .gameOver && t.actor == nil && t.winningTeam == 1 && t.scores == [0, 121], "\(ctx): final state")
    check(t.previousScores[1] == 119 && t.playedCards.joined().isEmpty, "\(ctx): back peg / no pegging")
    expectThrow("\(ctx): play after game over", .wrongPhase) { var copy = t; _ = try copy.apply(.play(copy.hands[0][0]), by: 0) }
}

/// A pegging win mid-count stops everything: no reset, no advance.
private func peggingWinStopsImmediately() {
    let ctx = "pegging win"
    var t = peggingTable(players: 2, dealer: 1, hands: ["5H 2C", "9S 3D"], kept: ["5H 2C 7S 8S", "9S 3D KH 4C"], crib: "2S 2D 5S 9C",
                         starter: "AD", countCards: "KH", lastPlayer: 1, next: 0, scores: [119, 50])
    expectEvents(play(&t, "5H", by: 0, ctx), ["play(0:5H=15+2)", "won(0)"], ctx)
    check(t.phase == .gameOver && t.count == 15 && t.hands[0] == cs("2C") && t.scores == [121, 50] && t.previousScores[0] == 119,
          "\(ctx): final state \(t.scores) count \(t.count)")
}

/// The pone counts first and can win before the dealer counts at all.
private func poneWinsInTheShow() {
    let ctx = "pone wins show"
    let kept = ["5H 5D 10C JS", "2H 4C 6D 8S"], starter = "5S"
    var t = peggingTable(players: 2, dealer: 1, hands: ["8D", ""], kept: kept, crib: "3C 3H 9C 9H", starter: starter,
                         countCards: "KH QS", lastPlayer: 1, next: 0, scores: [110, 120])
    let h0 = handScore(kept[0], starter)
    expectEvents(play(&t, "8D", by: 0, ctx), ["play(0:8D=28+0)", "last(0)", "reset", "hand(0+\(h0))", "won(0)"], ctx)
    check(t.scores == [121, 120] && t.winningTeam == 0, "\(ctx): dealer never counts, got \(t.scores)")
}

/// The crib can win the game.
private func cribWinsTheGame() {
    let ctx = "crib wins"
    let kept = ["2S 4H 6C 8D", "2H 4C 6D 8S"], crib = "5H 5D 10C JD", starter = "KS"
    check(handScore(kept[0], starter) == 0 && handScore(kept[1], starter) == 0, "\(ctx): precondition, both hands score 0")
    var t = peggingTable(players: 2, dealer: 1, hands: ["8D", ""], kept: kept, crib: crib, starter: starter,
                         countCards: "KH QS", lastPlayer: 1, next: 0, scores: [0, 120])
    let cr = handScore(crib, starter, crib: true)
    expectEvents(play(&t, "8D", by: 0, ctx), ["play(0:8D=28+0)", "last(0)", "reset", "hand(0+0)", "hand(1+0)", "crib(1+\(cr))", "won(1)"], ctx)
    check(t.winningTeam == 1 && t.scores == [1, 121], "\(ctx): got \(t.scores)")
}

/// The first actor is always the last seat, and the pone discards last.
private func discardOrderAndFirstActor() {
    for n in 2...4 {
        let t = CribbageTable.newGame(playerCount: n, seed: UInt64(n))
        check(t.actor == n - 1, "discard order n=\(n): first actor \(String(describing: t.actor))")
        check(t.discardOrder.first == n - 1 && t.discardOrder.last == (t.dealer + 1) % n, "discard order n=\(n): \(t.discardOrder), dealer \(t.dealer)")
        check(Set(t.discardOrder) == Set(0..<n), "discard order n=\(n) covers every seat")
    }
}

/// Illegal decisions throw the right error and leave the table untouched.
private func illegalDecisions() {
    var ctx = "illegal discards"
    var t = CribbageTable.newGame(playerCount: 2, seed: 3)
    let before = t
    let h1 = t.hands[1], h0 = t.hands[0]
    expectThrow("\(ctx): play while discarding", .wrongPhase) { _ = try t.apply(.play(h1[0]), by: 1) }
    expectThrow("\(ctx): out of turn", .notYourTurn) { _ = try t.apply(.discard(Array(h0.prefix(2))), by: 0) }
    expectThrow("\(ctx): one card", .illegalDiscard) { _ = try t.apply(.discard([h1[0]]), by: 1) }
    expectThrow("\(ctx): duplicate", .illegalDiscard) { _ = try t.apply(.discard([h1[0], h1[0]]), by: 1) }
    expectThrow("\(ctx): not in hand", .illegalDiscard) { _ = try t.apply(.discard(Array(h0.prefix(2))), by: 1) }
    check(t == before, "\(ctx): table changed by a rejected discard")

    ctx = "illegal plays"
    t = peggingTable(players: 2, dealer: 1, hands: ["KC 4H", "9S 3D"], kept: ["KC 4H 7S 8S", "9S 3D KH 4C"], crib: "2S 2D 5S 9C",
                     starter: "AD", countCards: "KH QD 5S", lastPlayer: 1, next: 0, scores: [0, 0])
    let pegging = t
    expectThrow("\(ctx): over 31", .illegalPlay) { _ = try t.apply(.play(c("KC")), by: 0) }
    expectThrow("\(ctx): not in hand", .illegalPlay) { _ = try t.apply(.play(c("9S")), by: 0) }
    expectThrow("\(ctx): out of turn", .notYourTurn) { _ = try t.apply(.play(c("3D")), by: 1) }
    expectThrow("\(ctx): discard while pegging", .wrongPhase) { _ = try t.apply(.discard(cs("KC 4H")), by: 0) }
    check(t == pegging, "\(ctx): table changed by a rejected play")
}
