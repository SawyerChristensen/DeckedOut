import Foundation

// Named scenarios for the Vändtia rules (SPEC §10): each face-down card turns face up when the face-up card on it is
// played, nothing is played blind, and a seat may pick up the pile instead of playing.
func runVandtiaScenarios() {
    vandtiaNewGame()
    vandtiaSwapKeepsSlots()
    vandtiaTurnsUpCoveredCards()
    vandtiaTurnedUpCardsPlay()
    vandtiaBurnsAfterTurningUp()
    vandtiaChoosesToPickUp()
    vandtiaDecoding()
    print("Vändtia scenarios done (\(failures) failures so far)")
}

/// The same deal as Idiot for the same seed, plus the variant and every face-up card on its own face-down slot.
private func vandtiaNewGame() {
    for players in 2...5 {
        let ctx = "vändtia new game \(players)p"
        let idiot = IdiotTable.newGame(playerCount: players, seed: 42)
        let vandtia = IdiotTable.newGame(playerCount: players, seed: 42, variant: .vandtia)
        check(vandtia.hands == idiot.hands && vandtia.faceUp == idiot.faceUp && vandtia.faceDown == idiot.faceDown
              && vandtia.stock == idiot.stock, "\(ctx): the deal differs from Idiot's")
        check(vandtia.rules == .vandtia && vandtia.faceUpSlots == Array(repeating: [0, 1, 2], count: players), "\(ctx): variant/slots")
        check(vandtia != idiot, "\(ctx): a Vändtia table equals an Idiot table")
    }
    let idiot = IdiotTable.newGame(playerCount: 3, seed: 1)
    check(idiot.rules == .idiot && idiot.variant == .idiot && idiot.faceUpSlots == nil, "vändtia new game: Idiot is the default")
    check(idiotTable(hands: ["3C", "4C"]).rules == .idiot, "vändtia new game: no variant means Idiot")
}

/// A swap trades cards in place, so each face-up card keeps the slot it sits on.
private func vandtiaSwapKeepsSlots() {
    let ctx = "vändtia swap"
    var t = idiotTable(phase: .swapping, hands: ["4C 5C 6C", "7C 8C 9C"], faceUp: ["KC QC JC", "3D 4D 5D"],
                       faceDown: ["2C 2D 2H", "2S 3S 4S"], variant: .vandtia, faceUpSlots: ["0 1 2", "0 1 2"])
    expectEvents(apply(&t, .swap(hand: c("5C"), up: c("QC")), by: 0, ctx), ["swapped(0:5C<>QC)"], ctx)
    check(t.faceUp[0] == cs("KC 5C JC") && t.faceUpSlots?[0] == [0, 1, 2], "\(ctx): \(t.faceUp[0]) on \(String(describing: t.faceUpSlots?[0]))")
}

/// Playing a face-up card turns up the card under it, which joins the face-up cards on the same slot.
private func vandtiaTurnsUpCoveredCards() {
    let ctx = "vändtia turn up"
    let start = idiotTable(hands: ["", "3C"], faceUp: ["KC 4D 9S", "4C"], faceDown: ["2C 3D 7H", "5D - -"], pile: "9C",
                           variant: .vandtia, faceUpSlots: ["0 1 2", "0"])
    check(start.zoneInPlay(forSeat: 0) == .faceUp && start.legalCards(forSeat: 0) == cs("KC 9S"), "\(ctx): face-up in play")
    expectThrow(start, .playBlind(index: 0), by: 0, .illegalPlay, "\(ctx): no blind play while the card is covered")

    var one = start
    expectEvents(play(&one, "KC", by: 0, ctx), ["played(0:KC/faceUp)", "turnedUp(0:0:2C)"], ctx + " one")
    check(one.faceUp[0] == cs("4D 9S 2C") && one.faceUpSlots?[0] == [1, 2, 0] && one.faceDown[0] == slots("- 3D 7H"),
          "\(ctx): \(one.faceUp[0]) on \(String(describing: one.faceUpSlots?[0])), face-down \(one.faceDown[0])")
    check(one.pile == cs("9C KC") && one.currentSeat == 1, "\(ctx): pile and turn")

    // Two face-up cards played together turn up both cards under them, in the order they were played.
    var pair = idiotTable(hands: ["", "3C"], faceUp: ["KC KD 9S", "4C"], faceDown: ["2C 3D 7H", "5D - -"], pile: "9C",
                          variant: .vandtia, faceUpSlots: ["0 1 2", "0"])
    expectEvents(play(&pair, "KD KC", by: 0, ctx), ["played(0:KD,KC/faceUp)", "turnedUp(0:1:3D)", "turnedUp(0:0:2C)"], ctx + " pair")
    check(pair.faceUp[0] == cs("9S 3D 2C") && pair.faceUpSlots?[0] == [2, 1, 0] && pair.faceDown[0] == slots("- - 7H"),
          "\(ctx): pair left \(pair.faceUp[0]) on \(String(describing: pair.faceUpSlots?[0]))")

    // The same table under Idiot rules leaves the face-down cards where they are.
    var idiot = start
    idiot.variant = .idiot
    idiot.faceUpSlots = nil
    expectEvents(play(&idiot, "KC", by: 0, ctx), ["played(0:KC/faceUp)"], ctx + " Idiot")
    check(idiot.faceDown[0] == slots("2C 3D 7H"), "\(ctx): Idiot turned a card up")
}

/// A turned-up card plays like any face-up card, turns nothing up (its slot is bare), and can be the last card.
private func vandtiaTurnedUpCardsPlay() {
    let ctx = "vändtia turned-up"
    var t = idiotTable(hands: ["", "3C 4C", "5C 6C"], faceUp: ["9S 2C", "", ""], faceDown: ["- - 7H", "", ""], pile: "8D",
                       variant: .vandtia, faceUpSlots: ["2 0", "", ""])
    // 9S covers 7H; 2C was turned up from slot 0 earlier.
    expectEvents(play(&t, "2C", by: 0, ctx), ["played(0:2C/faceUp)", "reset(0)"], ctx + " bare slot")
    check(t.faceUp[0] == cs("9S") && t.faceUpSlots?[0] == [2] && t.faceDown[0] == slots("- - 7H"), "\(ctx): nothing turned up")

    var last = idiotTable(hands: ["", "3C 4C", "5C 6C"], faceUp: ["AC", "", ""], faceDown: ["- - -", "", ""], pile: "5S",
                          variant: .vandtia, faceUpSlots: ["1", "", ""])
    expectEvents(play(&last, "AC", by: 0, ctx), ["played(0:AC/faceUp)", "finished(0:1)"], ctx + " out")
    check(last.isOut(0) && last.currentSeat == 1, "\(ctx): out on a turned-up card")

    // The last face-up card turns up the last face-down card, so the seat is still in, playing face-up.
    var final = idiotTable(hands: ["", "3C 4C"], faceUp: ["KC", ""], faceDown: ["- 8D -", ""], pile: "5S",
                           variant: .vandtia, faceUpSlots: ["1", ""])
    expectEvents(play(&final, "KC", by: 0, ctx), ["played(0:KC/faceUp)", "turnedUp(0:1:8D)"], ctx + " last cover")
    check(!final.isOut(0) && final.zoneInPlay(forSeat: 0) == .faceUp && final.faceUp[0] == cs("8D"), "\(ctx): never blind")
}

/// A face-up 10 or a completed four of a kind turns up the card under it first, then burns, and the seat goes again.
private func vandtiaBurnsAfterTurningUp() {
    let ctx = "vändtia burn"
    var ten = idiotTable(hands: ["", "3C"], faceUp: ["10C 5D", "4C"], faceDown: ["8C - 4S", "5H - -"], pile: "KH",
                         variant: .vandtia, faceUpSlots: ["0 2", "0"])
    expectEvents(play(&ten, "10C", by: 0, ctx), ["played(0:10C/faceUp)", "turnedUp(0:0:8C)", "burned(0:ten)"], ctx + " ten")
    check(ten.actor == 0 && ten.pile.isEmpty && ten.faceUp[0] == cs("5D 8C"), "\(ctx): the seat goes again with \(ten.faceUp[0])")

    var four = idiotTable(hands: ["", "3C"], faceUp: ["5H 5S 9C", "4C"], faceDown: ["JC QC KC", "5D - -"], pile: "5C 5D",
                          variant: .vandtia, faceUpSlots: ["0 1 2", "0"])
    expectEvents(play(&four, "5H 5S", by: 0, ctx),
                 ["played(0:5H,5S/faceUp)", "turnedUp(0:0:JC)", "turnedUp(0:1:QC)", "burned(0:fourOfAKind)"], ctx + " four")
    check(four.actor == 0 && four.faceUp[0] == cs("9C JC QC") && four.faceUpSlots?[0] == [2, 0, 1], "\(ctx): four left \(four.faceUp[0])")
}

/// Vändtia lets a seat take the pile even with a legal play, from hand or face-up; never an empty pile.
private func vandtiaChoosesToPickUp() {
    let ctx = "vändtia pick up"
    var hand = idiotTable(hands: ["4C 9C", "3C"], pile: "5D", variant: .vandtia)
    check(!hand.mustPickUp(forSeat: 0) && hand.canPickUp(forSeat: 0), "\(ctx): may pick up with a legal play")
    expectEvents(apply(&hand, .pickUp, by: 0, ctx), ["pickedUp(0:1)"], ctx + " hand")
    check(hand.hands[0] == cs("4C 9C 5D") && hand.pile.isEmpty && hand.currentSeat == 1, "\(ctx): pile in hand, next seat")

    var up = idiotTable(hands: ["", "3C"], faceUp: ["KC", "4C"], faceDown: ["2C - -", "5D - -"], pile: "9C",
                        variant: .vandtia, faceUpSlots: ["0", "0"])
    expectEvents(apply(&up, .pickUp, by: 0, ctx), ["pickedUp(0:1)"], ctx + " face-up")
    check(up.zoneInPlay(forSeat: 0) == .hand && up.faceUp[0] == cs("KC") && up.faceDown[0] == slots("2C - -"), "\(ctx): row untouched")

    expectThrow(idiotTable(hands: ["4C 9C", "3C"], pile: "", variant: .vandtia), .pickUp, by: 0, .illegalPickUp, "\(ctx): an empty pile")
    expectThrow(idiotTable(hands: ["4C 9C", "3C"], pile: "5D"), .pickUp, by: 0, .illegalPickUp, "\(ctx): Idiot still forbids it")
    check(idiotTable(hands: ["4C", "3C"], pile: "KC", variant: .vandtia).mustPickUp(forSeat: 0), "\(ctx): must still pick up when nothing plays")
}

/// Vändtia tables round-trip through JSON; a table from before variants (no `variant` key) reads as Idiot.
private func vandtiaDecoding() {
    let ctx = "vändtia decoding"
    let encoder = JSONEncoder(), decoder = JSONDecoder()
    var table = IdiotTable.newGame(playerCount: 4, seed: 9, variant: .vandtia)
    _ = try? table.apply(.ready, by: 0)
    check((try? decoder.decode(IdiotTable.self, from: encoder.encode(table))) == table, "\(ctx): round trip")

    var object = try! JSONSerialization.jsonObject(with: encoder.encode(IdiotTable.newGame(playerCount: 2, seed: 9))) as! [String: Any]
    object["variant"] = nil
    let old = try? decoder.decode(IdiotTable.self, from: JSONSerialization.data(withJSONObject: object))
    check(old?.variant == nil && old?.rules == .idiot && old?.faceUpSlots == nil, "\(ctx): a pre-variant table reads as Idiot")
}
