import Foundation

// The payload's own check (`WhotTable.isWellFormed`, WhotGameState.swift). A message is plain JSON that anyone in
// the chat can alter, so a table that passes must be safe to show and to play on: nothing here may trap, and a game
// played on from it must still end.

func runWellFormed(games: Int) {
    malformedTablesAreRejected()
    mutationFuzz(games: games)
}

/// Hand-made breakages of an otherwise good table.
private func malformedTablesAreRejected() {
    let ctx = "malformed"
    let fresh = WhotTable.newGame(playerCount: 3, seed: 21)
    check(fresh.isWellFormed, "\(ctx): a fresh deal isn't well formed")
    for count in 2...5 { check(WhotTable.newGame(playerCount: count, seed: 4).isWellFormed, "\(ctx): a fresh \(count)-seat deal isn't well formed") }

    // A table a few turns in, with plain cards on the pile.
    let good = table(hands: [[wc(.circle, 3), wc(.star, 4)], [wc(.triangle, 7), wc(.cross, 10)], [wc(.square, 11), whot(0)]],
                     discard: [wc(.circle, 10), wc(.circle, 7), wc(.cross, 7)], calledSuit: .cross, current: 1)
    check(good.isWellFormed, "\(ctx): the sample table isn't well formed")

    func rejected(_ what: String, from table: WhotTable? = nil, _ change: (inout [String: Any]) -> Void) {
        guard var json = jsonObject(table ?? good) else { check(false, "\(ctx): couldn't encode"); return }
        change(&json)
        guard let table = decodeTable(json) else { return } //not even decodable: never reaches a view
        check(!table.isWellFormed, "\(ctx): \(what) passed isWellFormed")
    }
    func accepted(_ what: String, from table: WhotTable? = nil, _ change: (inout [String: Any]) -> Void) {
        guard var json = jsonObject(table ?? good) else { check(false, "\(ctx): couldn't encode"); return }
        change(&json)
        check(decodeTable(json)?.isWellFormed == true, "\(ctx): \(what) didn't pass isWellFormed")
    }
    func moveCard(_ json: inout [String: Any], from: String, to: String) {
        var source = json[from] as! [Int], target = json[to] as! [Int]
        target.insert(source.removeFirst(), at: 0)
        json[from] = source
        json[to] = target
    }

    accepted("the turn at another seat") { $0["currentSeat"] = 0 }
    accepted("no turn-overs left") { $0["marketRefillsLeft"] = 0 }

    rejected("one seat") { $0["playerCount"] = 1 }
    rejected("six seats") { $0["playerCount"] = 6 }
    rejected("a seat count that isn't the hands'") { $0["playerCount"] = 4 }
    rejected("two hands at a three-seat table") { $0["hands"] = Array(($0["hands"] as! [Any]).prefix(2)) }
    rejected("a turn out of range") { $0["currentSeat"] = 3 }
    rejected("a negative turn") { $0["currentSeat"] = -1 }
    rejected("a card missing") { var stock = $0["stock"] as! [Int]; stock.removeLast(); $0["stock"] = stock }
    rejected("a card held twice") { var hands = $0["hands"] as! [[Int]]; hands[0][0] = hands[1][0]; $0["hands"] = hands }
    rejected("a card both held and in the market") { var stock = $0["stock"] as! [Int]; stock[0] = ($0["hands"] as! [[Int]])[0][0]; $0["stock"] = stock }
    rejected("an empty hand while playing") { var hands = $0["hands"] as! [[Int]]; var stock = $0["stock"] as! [Int]; stock += hands[1]; hands[1] = []; $0["hands"] = hands; $0["stock"] = stock }
    rejected("a winner while playing") { $0["winningSeat"] = 1 }
    rejected("more turn-overs than a game has") { $0["marketRefillsLeft"] = WhotTable.marketRefills + 1 }
    rejected("negative turn-overs") { $0["marketRefillsLeft"] = -1 }
    rejected("a shape the top card doesn't have") { $0["calledSuit"] = ((good.calledSuit!.rawValue + 1) % 5) }
    rejected("no shape asked for") { $0["calledSuit"] = nil }
    rejected("a penalty nobody played") { $0["pendingPenalty"] = ["kind": ["pickTwo": [String: Any]()], "amount": 2] }
    rejected("a card played before the first play", from: fresh) { $0["calledSuit"] = 0 }
    rejected("a short hand before the first play", from: fresh) { var hands = $0["hands"] as! [[Int]]; var stock = $0["stock"] as! [Int]; stock.append(hands[0].removeLast()); $0["hands"] = hands; $0["stock"] = stock }
    rejected("game over with everyone holding cards and a full market") { $0["phase"] = "gameOver"; $0["winningSeat"] = 0 }
    rejected("game over with no winner") { $0["phase"] = "gameOver" }

    // Penalties: owed to the 2s or 5s on top of the pile, two or three apiece.
    let two = lateTable(hands: [[wc(.star, 1)], [wc(.circle, 3)]], stock: [wc(.triangle, 4)], top: wc(.cross, 2), pendingPenalty: WhotPenalty(kind: .pickTwo, amount: 2))
    check(two.isWellFormed, "\(ctx): a Pick Two on a 2 isn't well formed")
    rejected("four owed to a single 2", from: two) { $0["pendingPenalty"] = ["kind": ["pickTwo": [String: Any]()], "amount": 4] }
    rejected("three owed to a 2", from: two) { $0["pendingPenalty"] = ["kind": ["pickTwo": [String: Any]()], "amount": 3] }
    rejected("a Pick Three on a 2", from: two) { $0["pendingPenalty"] = ["kind": ["pickThree": [String: Any]()], "amount": 3] }
    rejected("nothing owed", from: two) { $0["pendingPenalty"] = ["kind": ["pickTwo": [String: Any]()], "amount": 0] }
    rejected("a negative penalty", from: two) { $0["pendingPenalty"] = ["kind": ["pickTwo": [String: Any]()], "amount": -2] }
    rejected("a penalty that would overflow", from: two) { $0["pendingPenalty"] = ["kind": ["pickTwo": [String: Any]()], "amount": Int.max - 1] }
    rejected("a penalty after the game", from: two) { $0["phase"] = "gameOver"; $0["winningSeat"] = 0 }

    // A Whot on top names a shape while the game goes on.
    let named = lateTable(hands: [[wc(.star, 1)], [wc(.circle, 3)]], stock: [wc(.triangle, 4)], top: whot(0), calledSuit: .square)
    check(named.isWellFormed, "\(ctx): a Whot naming squares isn't well formed")
    rejected("a Whot on top with no shape named", from: named) { $0["calledSuit"] = nil }

    // The two endings.
    var out = lateTable(hands: [[wc(.cross, 1)], [wc(.circle, 3)]], stock: [wc(.triangle, 4)], top: wc(.cross, 7))
    _ = try? out.apply(.play(card: wc(.cross, 1), calledSuit: nil), by: 0)
    check(out.isOver && out.isWellFormed, "\(ctx): going out isn't well formed")
    rejected("a winner still holding cards with a market left", from: out) { $0["winningSeat"] = 1 }
    rejected("a winner out of range", from: out) { $0["winningSeat"] = 2 }
    rejected("a winner out of turn", from: out) { $0["currentSeat"] = 1 }

    var counted = lateTable(hands: [[wc(.circle, 13)], [wc(.star, 1), wc(.star, 2)], [wc(.triangle, 4)]], top: wc(.cross, 7), refillsLeft: 0)
    _ = try? counted.apply(.draw, by: 0)
    check(counted.isOver && counted.endedOnCount && counted.winningSeat == 1 && counted.isWellFormed, "\(ctx): ending on the count isn't well formed")
    rejected("a count won by a heavier hand", from: counted) { $0["winningSeat"] = 0 }
    rejected("a count won on the wrong tie-break", from: counted) { $0["winningSeat"] = 2 }
    rejected("a count with a turn-over still to come", from: counted) { $0["marketRefillsLeft"] = 1 }
    rejected("a count with cards in the market", from: counted) { moveCard(&$0, from: "discard", to: "stock") }
}

/// Tables from real games, broken at random. Whatever still passes `isWellFormed` is then played on with random
/// legal decisions: a trap anywhere would take the whole harness down, every table along the way must pass too,
/// and the game must still end within the bound.
private func mutationFuzz(games: Int) {
    var rng = HarnessRNG(state: 0xBAD5EED)
    var mutated = 0, undecodable = 0, accepted = 0, playedOn = 0
    let nasty = [-1, 0, 1, 2, 3, 4, 5, 6, 10, 15, 16, 53, 54, 99, 1000, Int.max, Int.min]
    let sampleGames = max(40, games / 5)

    for game in 0..<sampleGames {
        // A resting table from somewhere in a random game.
        let playerCount = 2 + game % 4
        var table = WhotTable.newGame(playerCount: playerCount, seed: UInt64(game) &* 40_503 &+ 17)
        let stopAfter = Int(rng.next() % 160)
        var taken = 0
        while taken < stopAfter, let actor = table.actor {
            _ = try? table.apply(randomDecision(table, seat: actor, rng: &rng), by: actor)
            taken += 1
        }
        guard let base = jsonObject(table) else { check(false, "mutation fuzz: couldn't encode"); continue }

        for _ in 0..<60 {
            var json = base
            for _ in 0..<(1 + Int(rng.next() % 3)) { mutate(&json, nasty: nasty, rng: &rng) }
            mutated += 1
            guard var broken = decodeTable(json) else { undecodable += 1; continue }
            // None of these may trap, well formed or not: the transcript and the session read them before deciding.
            _ = broken.topCard
            _ = broken.drawAmount
            _ = broken.endedOnCount
            for seat in -1...6 { _ = broken.legalPlays(forSeat: seat); _ = broken.mustDraw(forSeat: seat); _ = broken.handTotal(forSeat: seat) }
            guard broken.isWellFormed else { continue }
            accepted += 1
            let bound = decisionBound(playerCount: broken.playerCount)
            var decisions = 0
            while decisions <= bound, let actor = broken.actor {
                do { _ = try broken.apply(randomDecision(broken, seat: actor, rng: &rng), by: actor) } catch {
                    check(false, "mutation fuzz: a well-formed table refused a legal decision (\(error))"); break
                }
                check(broken.isWellFormed, "mutation fuzz: playing on a well-formed table left one that isn't")
                decisions += 1
            }
            check(broken.isOver, "mutation fuzz: a well-formed table's game didn't end within \(bound) decisions")
            playedOn += decisions
        }
    }
    print("well-formed: \(mutated) broken tables, \(undecodable) undecodable, \(accepted) still well formed and played on for \(playedOn) decisions")
    check(accepted > 0 && accepted < mutated - undecodable, "mutation fuzz: accepted \(accepted) of \(mutated - undecodable) decodable tables")
}

private func randomDecision(_ table: WhotTable, seat: Int, rng: inout HarnessRNG) -> WhotDecision {
    guard let card = table.legalPlays(forSeat: seat).randomElement(using: &rng) else { return .draw }
    return .play(card: card, calledSuit: card.isWhot ? WhotSuit.allCases.randomElement(using: &rng) : nil)
}

private func jsonObject(_ table: WhotTable) -> [String: Any]? {
    guard let data = try? JSONEncoder().encode(table) else { return nil }
    return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
}

private func decodeTable(_ json: [String: Any]) -> WhotTable? {
    guard let data = try? JSONSerialization.data(withJSONObject: json) else { return nil }
    return try? JSONDecoder().decode(WhotTable.self, from: data)
}

/// One random breakage: a counter set to an awkward number, a pile resized, a card moved, copied or changed.
private func mutate(_ json: inout [String: Any], nasty: [Int], rng: inout HarnessRNG) {
    func pick<T>(_ items: [T]) -> T { items[Int(rng.next() % UInt64(items.count))] }
    let piles = ["stock", "discard"]
    switch rng.next() % 10 {
    case 0:
        json[pick(["playerCount", "currentSeat", "winningSeat", "marketRefillsLeft", "calledSuit"])] = pick(nasty)
    case 1:
        json[pick(["playerCount", "currentSeat", "winningSeat", "marketRefillsLeft", "calledSuit"])] = Int(rng.next() % 6)
    case 2:
        json["phase"] = pick(["playing", "gameOver"])
    case 3:
        json[pick(["winningSeat", "calledSuit", "pendingPenalty"])] = nil
    case 4:
        json["pendingPenalty"] = ["kind": [pick(["pickTwo", "pickThree"]): [String: Any]()], "amount": rng.next() % 2 == 0 ? pick(nasty) : pick([2, 3, 4, 6, 8, 9, 10, 12, 15])]
    case 5: // a pile loses or gains a card
        let key = pick(piles)
        guard var cards = json[key] as? [Int] else { return }
        if rng.next() % 2 == 0, !cards.isEmpty { cards.removeLast() } else { cards.append(Int(rng.next() % 56) - 1) }
        json[key] = cards
    case 6: // a hand appears, disappears, or loses a card
        guard var hands = json["hands"] as? [[Int]], !hands.isEmpty else { return }
        switch rng.next() % 3 {
        case 0: hands.removeLast()
        case 1: hands.append(hands[0])
        default:
            let seat = Int(rng.next() % UInt64(hands.count))
            if !hands[seat].isEmpty { hands[seat].removeLast() }
        }
        json["hands"] = hands
    case 7: // a card moves from a pile into a hand or back: the count stays right, the table may not be
        guard var hands = json["hands"] as? [[Int]], !hands.isEmpty else { return }
        let key = pick(piles)
        guard var cards = json[key] as? [Int] else { return }
        let seat = Int(rng.next() % UInt64(hands.count))
        if rng.next() % 2 == 0, !cards.isEmpty {
            hands[seat].append(cards.remove(at: Int(rng.next() % UInt64(cards.count))))
        } else if !hands[seat].isEmpty {
            cards.insert(hands[seat].removeLast(), at: cards.isEmpty ? 0 : Int(rng.next() % UInt64(cards.count)))
        }
        json["hands"] = hands
        json[key] = cards
    case 8: // the market empties into the played cards, as it is late in a game
        guard let stock = json["stock"] as? [Int], let discard = json["discard"] as? [Int] else { return }
        json["discard"] = stock + discard
        json["stock"] = [Int]()
    default: // the pile is reordered: another card ends up on top
        guard var discard = json["discard"] as? [Int], discard.count > 1 else { return }
        discard.swapAt(discard.count - 1, Int(rng.next() % UInt64(discard.count - 1)))
        json["discard"] = discard
    }
}
