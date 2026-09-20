import Foundation

// Named rule scenarios (SPEC §2.4).
func runScenarios() {
    newGameShape()
    swapExchange()
    firstPlayerSelection()
    playLegality()
    resetPlay()
    tenBurns()
    fourOfAKindBurns()
    multiCardPlays()
    handRefill()
    zonesAreLocked()
    blindPlays()
    mustPickUp()
    goingOut()
    gameOverPlacing()
    illegalDecisions()
    print("scenarios done (\(failures) failures so far)")
}

/// A fresh deal for every table size: 3+3+3 each, the right stock, dealing from seat 1, round robin in three passes.
private func newGameShape() {
    for (players, stockSize) in [(2, 34), (3, 25), (4, 16), (5, 7)] {
        let ctx = "new game \(players)p"
        let t = IdiotTable.newGame(playerCount: players, seed: 42)
        check(t.phase == .swapping && t.pile.isEmpty && t.finishOrder.isEmpty && t.idiotSeat == nil, "\(ctx): phase/pile/finishOrder")
        check(t.hands.allSatisfy { $0.count == 3 } && t.faceUp.allSatisfy { $0.count == 3 }
              && t.faceDown.allSatisfy { $0.count == 3 && $0.allSatisfy { $0 != nil } }, "\(ctx): zone sizes")
        check(t.stock.count == stockSize, "\(ctx): stock \(t.stock.count), expected \(stockSize)")
        check(t.actor == 0 && t.ready.allSatisfy { !$0 }, "\(ctx): first actor \(String(describing: t.actor))")
        let all = Array(t.hands.joined()) + Array(t.faceUp.joined()) + t.faceDown.joined().compactMap { $0 } + t.stock
        check(Set(all.map(\.id)).count == 52 && all.count == 52, "\(ctx): the deal isn't all 52 cards once")
        // The first card off the deck is seat 1's first face-down card, the next is seat 2's (or seat 0's in a 2-seat game).
        let deck = IdiotTable.shuffledDeck(seed: 42)
        check(t.faceDown[1][0] == deck.last && t.faceDown[players > 2 ? 2 : 0][0] == deck[deck.count - 2], "\(ctx): dealing order")
    }
    check(IdiotTable.newGame(playerCount: 9, seed: 1).playerCount == 5 && IdiotTable.newGame(playerCount: 1, seed: 1).playerCount == 2, "new game: playerCount clamp")
    check(IdiotTable.newGame(playerCount: 4, seed: 7) == IdiotTable.newGame(playerCount: 4, seed: 7), "new game: same seed differs")
    check(IdiotTable.newGame(playerCount: 4, seed: 7) != IdiotTable.newGame(playerCount: 4, seed: 8), "new game: different seeds match")
}

/// A swap trades exactly the two cards in place; only the actor may swap and only cards it holds.
private func swapExchange() {
    let ctx = "swap"
    var t = idiotTable(phase: .swapping, hands: ["4C 5C 6C", "7C 8C 9C"], faceUp: ["KC QC JC", "3D 4D 5D"], faceDown: ["2C 2D 2H", "2S 3S 4S"], stock: "")
    let steps = apply(&t, .swap(hand: c("5C"), up: c("KC")), by: 0, ctx)
    expectEvents(steps, ["swapped(0:5C<>KC)"], ctx)
    check(t.hands[0] == cs("4C KC 6C") && t.faceUp[0] == cs("5C QC JC"), "\(ctx): cards traded in place: \(t.hands[0]) \(t.faceUp[0])")
    check(t.hands[1] == cs("7C 8C 9C") && t.actor == 0, "\(ctx): other seat untouched, seat 0 still acting")
    _ = apply(&t, .swap(hand: c("4C"), up: c("QC")), by: 0, ctx) // several swaps in one turn
    check(t.hands[0].count == 3 && t.faceUp[0].count == 3, "\(ctx): zone sizes")
    expectThrow(t, .swap(hand: c("7C"), up: c("KC")), by: 0, .illegalSwap, "\(ctx): a hand card seat 0 doesn't hold")
    expectThrow(t, .swap(hand: c("6C"), up: c("3D")), by: 0, .illegalSwap, "\(ctx): another seat's face-up card")
    expectThrow(t, .swap(hand: c("6C"), up: c("6C")), by: 0, .illegalSwap, "\(ctx): a hand card as the face-up card")
    expectThrow(t, .swap(hand: c("7C"), up: c("3D")), by: 1, .notYourTurn, "\(ctx): seat 1 before seat 0 is ready")
    expectThrow(t, .play(cs("6C")), by: 0, .wrongPhase, "\(ctx): a play while swapping")
    expectThrow(t, .pickUp, by: 0, .wrongPhase, "\(ctx): a pick-up while swapping")

    let ready0 = apply(&t, .ready, by: 0, ctx)
    expectEvents(ready0, ["ready(0)"], ctx + " ready")
    check(t.actor == 1 && t.phase == .swapping, "\(ctx): seat 1 acts after seat 0 is ready")
    expectThrow(t, .swap(hand: c("6C"), up: c("5C")), by: 0, .notYourTurn, "\(ctx): a swap after ready")
}

/// The lowest plain card (3-9, J-A) starts; ties go to the lower suit; 2s and 10s never count; all-special hands → seat 0.
private func firstPlayerSelection() {
    func start(_ hands: [String]) -> (Int, [IdiotStep]) {
        var t = idiotTable(phase: .swapping, hands: hands, faceUp: hands.map { _ in "" }, faceDown: hands.map { _ in "" }, ready: hands.map { _ in false })
        var last: [IdiotStep] = []
        for seat in 0..<hands.count { last = apply(&t, .ready, by: seat, "first player") }
        check(t.phase == .playing, "first player: not playing after everyone is ready")
        return (t.currentSeat, last)
    }
    let (a, steps) = start(["6C 9C KC", "4D 7D QD", "5S 8S AS"])
    check(a == 1, "first player: 4D is the lowest, got seat \(a)")
    expectEvents(steps, ["ready(2)", "playBegan(1)"], "first player events")
    check(start(["4C 9C KC", "4D 7D QD"]).0 == 0, "first player: 4C beats 4D on the suit tie")
    check(start(["3S 9C KC", "4C 7D QD"]).0 == 0, "first player: 3S beats 4C")
    check(start(["4S 9C KC", "4H 7D QD", "4D 5D 5C"]).0 == 2, "first player: 4D beats 4H beats 4S")
    check(start(["4C 9C KC", "4H 7D QD", "3S 5D 5C"]).0 == 2, "first player: a lower rank in the last seat")
    check(start(["2C 5C KC", "2D 10D 3D", "10S 8S AS"]).0 == 1, "first player: 3D is the lowest plain card, 2s and 10s ignored")
    check(start(["2C 2D 10H", "2S 10C 10D"]).0 == 0, "first player: all-special hands fall back to seat 0")
    check(start(["2C 2D 10H", "2S 10C 5D"]).0 == 1, "first player: the only plain card wins")
    check(start(["AC AD AH", "JC JD JH"]).0 == 1, "first player: jack under ace")
}

/// Equal-or-higher plays, with 2 and 10 always playable and the ace high.
private func playLegality() {
    let ctx = "play legality"
    let base = idiotTable(hands: ["3C 9D 9H KS", "4C 5C 6C"], pile: "9C")
    expectThrow(idiotTable(hands: ["3C 9D KS", "4C"], pile: "9C"), .play(cs("3C")), by: 0, .illegalPlay, "\(ctx): 3 on a 9")
    var t = idiotTable(hands: ["3C 9D KS", "4C 5C 6C"], pile: "3H")
    _ = play(&t, "9D", by: 0, "\(ctx): 9 on a 3")
    check(t.pile == cs("3H 9D") && t.currentSeat == 1, "\(ctx): 9 on a 3 lands and passes the turn")
    t = idiotTable(hands: ["9D KS", "4C 5C 6C"], pile: "9C")
    _ = play(&t, "9D", by: 0, "\(ctx): 9 on a 9 (equal is legal)")
    check(t.pile == cs("9C 9D"), "\(ctx): equal rank stays")
    check(base.legalCards(forSeat: 0) == cs("9D 9H KS"), "\(ctx): legal cards over a 9: \(base.legalCards(forSeat: 0))")
    let low = idiotTable(hands: ["3C 2D 10H AS", "4C"], pile: "KC")
    check(low.legalCards(forSeat: 0) == cs("2D 10H AS"), "\(ctx): over a K only 2, 10 and A play: \(low.legalCards(forSeat: 0))")
    check(low.requirement == 13 && idiotTable(hands: ["3C"], pile: "AC").requirement == 14, "\(ctx): requirement K=13, A=14")
    check(idiotTable(hands: ["3C"], pile: "").requirement == nil && idiotTable(hands: ["3C"], pile: "5C").requirement == 5, "\(ctx): requirement empty pile / 5")
    check(idiotStrength(.jack) == 11 && idiotStrength(.queen) == 12 && idiotStrength(.ace) == 14 && idiotStrength(.three) == 3, "\(ctx): strengths")
    check(base.legalPlayRanks(forSeat: 0) == [.nine, .king], "\(ctx): legal ranks \(base.legalPlayRanks(forSeat: 0))")
}

/// A 2 goes on anything and leaves the next seat free to play any card.
private func resetPlay() {
    let ctx = "reset"
    var t = idiotTable(hands: ["2D 5C 6C", "3C 4C 5D"], pile: "KS")
    let steps = play(&t, "2D", by: 0, ctx)
    expectEvents(steps, ["played(0:2D/hand)", "reset(0)"], ctx)
    check(t.pile == cs("KS 2D") && t.requirement == nil && t.currentSeat == 1, "\(ctx): pile, requirement, next seat")
    check(t.legalCards(forSeat: 1) == cs("3C 4C 5D"), "\(ctx): anything plays on a 2")
    _ = play(&t, "3C", by: 1, ctx)
    check(t.requirement == 3, "\(ctx): the requirement returns after a plain card")
    // A 2 on an empty pile is legal too.
    var empty = idiotTable(hands: ["2D 5C 6C", "3C 4C 5D"])
    expectEvents(play(&empty, "2D", by: 0, ctx), ["played(0:2D/hand)", "reset(0)"], ctx + " on an empty pile")
}

/// A 10 empties the pile and the same seat plays again, even with the 10 under other cards.
private func tenBurns() {
    let ctx = "ten"
    var t = idiotTable(hands: ["10D 5C 6C", "3C 4C 5D"], pile: "KS")
    let steps = play(&t, "10D", by: 0, ctx)
    expectEvents(steps, ["played(0:10D/hand)", "burned(0:ten)"], ctx)
    check(t.pile.isEmpty && t.actor == 0, "\(ctx): pile empty, seat 0 again")
    check(t.hands[0] == cs("5C 6C"), "\(ctx): hand after")
    var pair = idiotTable(hands: ["10D 10H 6C", "3C 4C 5D"], pile: "AC")
    expectEvents(play(&pair, "10D 10H", by: 0, ctx + " pair"), ["played(0:10D,10H/hand)", "burned(0:ten)"], ctx + " pair")
    check(pair.pile.isEmpty && pair.actor == 0, "\(ctx): two 10s burn once")
    var draw = idiotTable(hands: ["10D 5C 6C", "3C 4C 5D"], stock: "8C 9C AC", pile: "KS")
    expectEvents(play(&draw, "10D", by: 0, ctx + " draw"), ["played(0:10D/hand)", "drew(0:1)", "burned(0:ten)"], ctx + " draw")
    check(draw.hands[0].count == 3 && draw.actor == 0, "\(ctx): the replay happens after the draw")
}

/// Four equal ranks on top of the pile burn it: across plays, in one play, and with 2s.
private func fourOfAKindBurns() {
    let ctx = "four of a kind"
    var across = idiotTable(hands: ["5H 5S 9C", "3C 4C 5D"], pile: "KC 5C 5D")
    expectEvents(play(&across, "5H 5S", by: 0, ctx + " across"), ["played(0:5H,5S/hand)", "burned(0:fourOfAKind)"], ctx + " across")
    check(across.pile.isEmpty && across.actor == 0, "\(ctx): burned, same seat again")
    var one = idiotTable(hands: ["5H 9C KC", "3C 4C 5D"], pile: "5C 5D 5S")
    expectEvents(play(&one, "5H", by: 0, ctx + " single"), ["played(0:5H/hand)", "burned(0:fourOfAKind)"], ctx + " single")
    var all = idiotTable(hands: ["5H 5S 5D 5C 9C", "3C"], pile: "4C")
    expectEvents(play(&all, "5H 5S 5D 5C", by: 0, ctx + " all four"), ["played(0:5H,5S,5D,5C/hand)", "burned(0:fourOfAKind)"], ctx + " all four")
    var twos = idiotTable(hands: ["2S 9C KC", "3C 4C 5D"], pile: "2C 2D 2H")
    expectEvents(play(&twos, "2S", by: 0, ctx + " twos"), ["played(0:2S/hand)", "reset(0)", "burned(0:fourOfAKind)"], ctx + " twos")
    // Three of a kind only is not enough, and interrupted ranks don't count.
    var three = idiotTable(hands: ["5H 9C KC", "3C 4C 5D"], pile: "5C 6D 5D 5S")
    expectEvents(play(&three, "5H", by: 0, ctx + " interrupted"), ["played(0:5H/hand)"], ctx + " interrupted")
    var short = idiotTable(hands: ["5H 9C KC", "3C 4C 5D"], pile: "5C 5D")
    expectEvents(play(&short, "5H", by: 0, ctx + " three"), ["played(0:5H/hand)"], ctx + " three")
    check(short.pile.count == 3 && short.actor == 1, "\(ctx): no burn, turn passes")
}

/// Several cards of one rank play together; mixed ranks, missing cards and duplicates don't.
private func multiCardPlays() {
    let ctx = "multi"
    var t = idiotTable(hands: ["7C 7D 9H 4S", "3C"], pile: "6C")
    expectEvents(play(&t, "7C 7D", by: 0, ctx), ["played(0:7C,7D/hand)"], ctx)
    check(t.pile == cs("6C 7C 7D") && t.hands[0] == cs("9H 4S"), "\(ctx): pile order and hand")
    let start = idiotTable(hands: ["7C 7D 9H 4S", "3C"], pile: "6C")
    expectThrow(start, .play(cs("7C 9H")), by: 0, .illegalPlay, "\(ctx): mixed ranks")
    expectThrow(start, .play(cs("7C 7C")), by: 0, .illegalPlay, "\(ctx): a card twice")
    expectThrow(start, .play(cs("7C 7S")), by: 0, .illegalPlay, "\(ctx): a card not held")
    expectThrow(start, .play([]), by: 0, .illegalPlay, "\(ctx): no cards")
    expectThrow(start, .play(cs("4S")), by: 0, .illegalPlay, "\(ctx): too low")
    expectThrow(start, .play(cs("7C")), by: 1, .notYourTurn, "\(ctx): wrong seat")
}

/// Playing from hand refills to 3 while the stock lasts (including a short stock); a big hand doesn't draw.
private func handRefill() {
    let ctx = "refill"
    var one = idiotTable(hands: ["5C 6C 7C", "3C"], stock: "8C 9C AC KC", pile: "")
    expectEvents(play(&one, "5C", by: 0, ctx + " one"), ["played(0:5C/hand)", "drew(0:1)"], ctx + " one")
    check(one.hands[0] == cs("6C 7C KC") && one.stock == cs("8C 9C AC"), "\(ctx): drew from the end of the stock: \(one.hands[0])")
    var three = idiotTable(hands: ["5C 5D 5H", "3C"], stock: "8C 9C AC KC", pile: "")
    expectEvents(play(&three, "5C 5D 5H", by: 0, ctx + " three"), ["played(0:5C,5D,5H/hand)", "drew(0:3)"], ctx + " three")
    var short = idiotTable(hands: ["5C 5D 7H", "3C"], stock: "8C", pile: "")
    expectEvents(play(&short, "5C 5D", by: 0, ctx + " short"), ["played(0:5C,5D/hand)", "drew(0:1)"], ctx + " short")
    check(short.hands[0].count == 2 && short.stock.isEmpty, "\(ctx): a short stock is used up")
    var none = idiotTable(hands: ["5C 6C 7C", "3C"], stock: "", pile: "")
    expectEvents(play(&none, "5C", by: 0, ctx + " no stock"), ["played(0:5C/hand)"], ctx + " no stock")
    var big = idiotTable(hands: ["5C 6C 7C 8C 9C", "3C"], stock: "AC KC", pile: "")
    expectEvents(play(&big, "5C", by: 0, ctx + " big hand"), ["played(0:5C/hand)"], ctx + " big hand")
    check(big.hands[0].count == 4 && big.stock.count == 2, "\(ctx): a hand over 3 doesn't draw")
}

/// Face-up cards need an empty hand and stock; face-down cards need those and no face-up.
private func zonesAreLocked() {
    let ctx = "zones"
    let withHand = idiotTable(hands: ["5C", "3C"], faceUp: ["KC", "4C"], faceDown: ["2C 3D 4D", "5D 6D 7D"])
    check(withHand.zoneInPlay(forSeat: 0) == .hand, "\(ctx): hand first")
    expectThrow(withHand, .play(cs("KC")), by: 0, .illegalPlay, "\(ctx): face-up while the hand has cards")
    expectThrow(withHand, .playBlind(index: 0), by: 0, .illegalPlay, "\(ctx): blind while the hand has cards")
    let midDraw = idiotTable(hands: ["", "3C"], faceUp: ["KC", "4C"], stock: "5D")
    check(midDraw.zoneInPlay(forSeat: 0) == nil, "\(ctx): empty hand with a stock left has no zone")
    let up = idiotTable(hands: ["", "3C"], faceUp: ["KC KD", "4C"], faceDown: ["2C 3D 4D", "5D 6D 7D"], pile: "9C")
    check(up.zoneInPlay(forSeat: 0) == .faceUp && up.legalCards(forSeat: 0) == cs("KC KD"), "\(ctx): face-up in play")
    expectThrow(up, .playBlind(index: 0), by: 0, .illegalPlay, "\(ctx): blind while face-up cards remain")
    var t = up
    expectEvents(play(&t, "KC KD", by: 0, ctx), ["played(0:KC,KD/faceUp)"], ctx + " face-up pair")
    check(t.faceUp[0].isEmpty && t.zoneInPlay(forSeat: 0) == .faceDown, "\(ctx): the face-down cards come next")
    // A seat that picks the pile up goes back to the hand zone even with nothing else behind the stock.
    var pickup = idiotTable(hands: ["", "3C"], faceUp: ["4C", "4D"], faceDown: ["2C 3D 4D", "5D 6D 7D"], pile: "KC")
    expectEvents(apply(&pickup, .pickUp, by: 0, ctx), ["pickedUp(0:1)"], ctx + " pick-up from face-up")
    check(pickup.zoneInPlay(forSeat: 0) == .hand && pickup.hands[0] == cs("KC"), "\(ctx): back to the hand zone")
}

/// Blind cards play one at a time; a card that doesn't fit is picked up with the whole pile.
private func blindPlays() {
    let ctx = "blind"
    var legal = idiotTable(hands: ["", "3C"], faceDown: ["7C 8C 2D", "5D 6D 7D"], pile: "6H")
    expectEvents(apply(&legal, .playBlind(index: 1), by: 0, ctx), ["blind(0:1:8C:ok)"], ctx + " legal")
    check(legal.pile == cs("6H 8C") && legal.faceDown[0] == slots("7C - 2D") && legal.currentSeat == 1, "\(ctx): legal card on the pile, slot emptied: \(legal.faceDown[0])")
    var bad = idiotTable(hands: ["", "3C"], faceDown: ["7C 8C 2D", "5D 6D 7D"], pile: "KH 9S")
    expectEvents(apply(&bad, .playBlind(index: 0), by: 0, ctx), ["blind(0:0:7C:bad)", "pickedUp(0:3)"], ctx + " illegal")
    check(bad.pile.isEmpty && sameCards(bad.hands[0], cs("KH 9S 7C")) && bad.faceDown[0] == slots("- 8C 2D"), "\(ctx): flipped card and pile in hand")
    check(bad.currentSeat == 1 && bad.zoneInPlay(forSeat: 0) == .hand, "\(ctx): turn passes, seat 0 holds cards again")
    var ten = idiotTable(hands: ["", "3C"], faceDown: ["10C 8C -", "5D 6D 7D"], pile: "KH")
    expectEvents(apply(&ten, .playBlind(index: 0), by: 0, ctx), ["blind(0:0:10C:ok)", "burned(0:ten)"], ctx + " ten")
    check(ten.actor == 0 && ten.pile.isEmpty, "\(ctx): a blind 10 burns and the seat goes again")
    var two = idiotTable(hands: ["", "3C", "4C"], faceDown: ["2C - -", "5D 6D 7D", ""], pile: "KH")
    expectEvents(apply(&two, .playBlind(index: 0), by: 0, ctx), ["blind(0:0:2C:ok)", "reset(0)", "finished(0:1)"], ctx + " last card, a 2")
    check(two.currentSeat == 1, "\(ctx): a seat going out on a 2 passes the turn")
    // Four of a kind through a blind card.
    var four = idiotTable(hands: ["", "3C"], faceDown: ["5S 8C -", "5D 6D 7D"], pile: "5C 5D 5H")
    expectEvents(apply(&four, .playBlind(index: 0), by: 0, ctx), ["blind(0:0:5S:ok)", "burned(0:fourOfAKind)"], ctx + " four")
    let t = idiotTable(hands: ["", "3C"], faceDown: ["7C - 2D", "5D 6D 7D"], pile: "6H")
    expectThrow(t, .playBlind(index: 1), by: 0, .illegalPlay, "\(ctx): an empty slot")
    expectThrow(t, .playBlind(index: 3), by: 0, .illegalPlay, "\(ctx): index out of range")
    expectThrow(t, .playBlind(index: -1), by: 0, .illegalPlay, "\(ctx): negative index")
    expectThrow(t, .play(cs("7C")), by: 0, .illegalPlay, "\(ctx): play() in the blind zone")
    expectThrow(t, .pickUp, by: 0, .illegalPickUp, "\(ctx): the blind seat can't just pick up")
}

/// Pick-up is only for a seat with nothing playable, and it passes the turn.
private func mustPickUp() {
    let ctx = "pick up"
    var t = idiotTable(hands: ["3C 4D 5H", "AC 7C 8C"], pile: "KS")
    check(t.mustPickUp(forSeat: 0) && !t.mustPickUp(forSeat: 1), "\(ctx): must pick up when everything is too low")
    check(t.legalCards(forSeat: 0).isEmpty, "\(ctx): no legal cards")
    let steps = apply(&t, .pickUp, by: 0, ctx)
    expectEvents(steps, ["pickedUp(0:1)"], ctx)
    check(t.hands[0] == cs("3C 4D 5H KS") && t.pile.isEmpty && t.currentSeat == 1 && t.requirement == nil, "\(ctx): pile in hand, next seat, requirement empty")
    // The only plain card is too low: still must pick up. A 2 or 10 in hand means no pick-up.
    check(idiotTable(hands: ["4C", "3C"], pile: "KC").mustPickUp(forSeat: 0), "\(ctx): a lone low card must pick up")
    check(!idiotTable(hands: ["4C 2D", "3C"], pile: "KC").mustPickUp(forSeat: 0), "\(ctx): a 2 saves the seat")
    check(!idiotTable(hands: ["4C 10D", "3C"], pile: "KC").mustPickUp(forSeat: 0), "\(ctx): a 10 saves the seat")
    check(!idiotTable(hands: ["4C", "3C"], pile: "").mustPickUp(forSeat: 0), "\(ctx): never with an empty pile")
    // Face-up zone: picks up when none of its cards play.
    let up = idiotTable(hands: ["", "3C"], faceUp: ["4C 5C", "3D"], pile: "KC")
    check(up.mustPickUp(forSeat: 0), "\(ctx): face-up cards too low")
    expectThrow(idiotTable(hands: ["4C 9C", "3C"], pile: "5D"), .pickUp, by: 0, .illegalPickUp, "\(ctx): a legal play exists")
    expectThrow(idiotTable(hands: ["4C 9C", "3C"], pile: ""), .pickUp, by: 0, .illegalPickUp, "\(ctx): an empty pile")
}

/// Going out: on an ordinary play, on a 10 (no replay), and skipping seats that are already out.
private func goingOut() {
    let ctx = "going out"
    var ten = idiotTable(hands: ["10D", "3C 4C", "5C 6C"], pile: "KS")
    expectEvents(play(&ten, "10D", by: 0, ctx + " ten"), ["played(0:10D/hand)", "burned(0:ten)", "finished(0:1)"], ctx + " ten")
    check(ten.currentSeat == 1 && ten.finishOrder == [0] && ten.pile.isEmpty, "\(ctx): out on a 10 doesn't replay")

    var t = idiotTable(hands: ["9C", "", "3C 4C", "5C 6C"], pile: "5S", finishOrder: [1])
    t.faceUp[1] = []
    expectEvents(play(&t, "9C", by: 0, ctx + " skip"), ["played(0:9C/hand)", "finished(0:2)"], ctx + " skip")
    check(t.currentSeat == 2, "\(ctx): seat 1 is out, so seat 2 is next")

    var wrap = idiotTable(hands: ["3C 4C", "5C 6C", "7C", ""], pile: "5S", current: 2, finishOrder: [3])
    expectEvents(play(&wrap, "7C", by: 2, ctx + " wrap"), ["played(2:7C/hand)", "finished(2:2)"], ctx + " wrap")
    check(wrap.currentSeat == 0, "\(ctx): the turn wraps past the out seat")

    // Out on the last face-up card / last blind card.
    var faceUp = idiotTable(hands: ["", "3C 4C", "5C 6C"], faceUp: ["QC", "", ""], pile: "5S")
    expectEvents(play(&faceUp, "QC", by: 0, ctx + " face-up"), ["played(0:QC/faceUp)", "finished(0:1)"], ctx + " face-up")
    var blind = idiotTable(hands: ["", "3C 4C", "5C 6C"], faceDown: ["- - AC", "", ""], pile: "5S")
    expectEvents(apply(&blind, .playBlind(index: 2), by: 0, ctx), ["blind(0:2:AC:ok)", "finished(0:1)"], ctx + " blind")
    // Playing the last hand card with a stock and face-up cards left doesn't go out.
    var notOut = idiotTable(hands: ["9C", "3C 4C"], faceUp: ["QC", ""], stock: "", pile: "5S")
    expectEvents(play(&notOut, "9C", by: 0, ctx + " not out"), ["played(0:9C/hand)"], ctx + " not out")
}

/// The game ends the moment one seat is left; that seat is the Idiot and places last.
private func gameOverPlacing() {
    let ctx = "game over"
    var two = idiotTable(hands: ["9C", "3C 4C"], pile: "5S")
    let steps = play(&two, "9C", by: 0, ctx)
    expectEvents(steps, ["played(0:9C/hand)", "finished(0:1)", "gameOver(1)"], ctx)
    check(two.phase == .gameOver && two.idiotSeat == 1 && two.finishOrder == [0, 1] && two.actor == nil, "\(ctx): 2 players")
    check(steps.last?.after == two, "\(ctx): last step is the final table")
    expectThrow(two, .play(cs("3C")), by: 1, .wrongPhase, "\(ctx): no play after game over")

    var three = idiotTable(hands: ["", "3C", "8H"], pile: "5S", current: 2, finishOrder: [0])
    expectEvents(play(&three, "8H", by: 2, ctx + " three"), ["played(2:8H/hand)", "finished(2:2)", "gameOver(1)"], ctx + " three")
    check(three.idiotSeat == 1 && three.finishOrder == [0, 2, 1], "\(ctx): finish order \(three.finishOrder)")

    var burnOut = idiotTable(hands: ["10C", "3C 4C"], pile: "5S")
    expectEvents(play(&burnOut, "10C", by: 0, ctx + " burn"), ["played(0:10C/hand)", "burned(0:ten)", "finished(0:1)", "gameOver(1)"], ctx + " burn")
}

/// Wrong phase, wrong seat, malformed decisions: every one throws and leaves the table alone.
private func illegalDecisions() {
    let ctx = "illegal"
    let playing = idiotTable(hands: ["3C 4C", "5C 6C"], pile: "")
    expectThrow(playing, .ready, by: 0, .wrongPhase, "\(ctx): ready while playing")
    expectThrow(playing, .swap(hand: c("3C"), up: c("4C")), by: 0, .wrongPhase, "\(ctx): swap while playing")
    expectThrow(playing, .play(cs("5C")), by: 1, .notYourTurn, "\(ctx): a play out of turn")
    expectThrow(playing, .play(cs("3C")), by: 7, .notYourTurn, "\(ctx): a seat that doesn't exist")
    expectThrow(playing, .playBlind(index: 0), by: 1, .notYourTurn, "\(ctx): blind out of turn")
    expectThrow(playing, .pickUp, by: 1, .notYourTurn, "\(ctx): pick-up out of turn")
    var over = idiotTable(hands: ["3C", ""], pile: "")
    over.phase = .gameOver
    expectThrow(over, .ready, by: 0, .wrongPhase, "\(ctx): ready after game over")
    expectThrow(over, .pickUp, by: 0, .wrongPhase, "\(ctx): pick-up after game over")
    // Codable round trip for every decision shape.
    let decisions: [IdiotDecision] = [.swap(hand: c("3C"), up: c("KD")), .ready, .play(cs("5C 5D")), .playBlind(index: 2), .pickUp]
    for decision in decisions {
        let data = try? JSONEncoder().encode(decision)
        check(data.flatMap { try? JSONDecoder().decode(IdiotDecision.self, from: $0) } == decision, "\(ctx): JSON round trip of \(decision)")
    }
}
