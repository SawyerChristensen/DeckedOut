import Foundation

// The payload's own check (`IdiotTable.isWellFormed`, IdiotGameState.swift). A message is plain JSON that anyone
// in the chat can alter, so a table that passes must be safe to show and to play on: nothing here may trap.

func runWellFormed(games: Int) {
    malformedTablesAreRejected()
    mutationFuzz(games: games)
}

/// A decision that is legal for `seat` on a well-formed table: mostly the lowest rank the pile takes, so games end.
func harnessDecision(_ table: IdiotTable, seat: Int, rng: inout HarnessRNG) -> IdiotDecision {
    if table.phase == .swapping {
        if rng.next() % 3 == 0, let hand = table.hands[seat].randomElement(using: &rng), let up = table.faceUp[seat].randomElement(using: &rng) {
            return .swap(hand: hand, up: up)
        }
        return .ready
    }
    if table.zoneInPlay(forSeat: seat) == .faceDown {
        let open = table.faceDown[seat].indices.filter { table.faceDown[seat][$0] != nil }
        return .playBlind(index: open.randomElement(using: &rng) ?? 0)
    }
    if table.mustPickUp(forSeat: seat) { return .pickUp }
    if table.canPickUp(forSeat: seat), rng.next() % 12 == 0 { return .pickUp }
    let legal = table.legalCards(forSeat: seat)
    guard let any = legal.randomElement(using: &rng) else { return .pickUp }
    let lowest = legal.min { (IdiotTable.isSpecial($0.rank) ? 1 : 0, idiotStrength($0.rank)) < (IdiotTable.isSpecial($1.rank) ? 1 : 0, idiotStrength($1.rank)) } ?? any
    let rank = rng.next() % 4 == 0 ? any.rank : lowest.rank
    let sameRank = legal.filter { $0.rank == rank }
    return .play(Array(sameRank.prefix(1 + Int(rng.next() % UInt64(sameRank.count)))))
}

/// Hand-made breakages of otherwise good tables (dealt, in play, finished), under both rule sets.
private func malformedTablesAreRejected() {
    for variant in [IdiotVariant.idiot, .vandtia] {
        let ctx = "malformed \(variant.rawValue)"
        let dealt = IdiotTable.newGame(playerCount: 4, seed: 21, variant: variant)
        check(dealt.isWellFormed, "\(ctx): a fresh deal isn't well formed")

        // The same game once play has begun, with the stock gone, and at its end.
        var rng = HarnessRNG(state: 0x5EA7)
        var table = dealt
        var playing: IdiotTable?, late: IdiotTable?
        while let actor = table.actor {
            _ = apply(&table, harnessDecision(table, seat: actor, rng: &rng), by: actor, ctx)
            if playing == nil, table.phase == .playing, table.pile.count >= 2 { playing = table }
            if late == nil, table.phase == .playing, table.stock.isEmpty, !table.pile.isEmpty { late = table }
        }
        let finished = table
        guard let playing, let late else { check(false, "\(ctx): the sample game never reached play"); continue }
        check(playing.isWellFormed && late.isWellFormed && finished.isWellFormed, "\(ctx): a table from a real game isn't well formed")
        check(finished.phase == .gameOver, "\(ctx): the sample game didn't finish")

        func rejected(_ what: String, from good: IdiotTable, _ change: (inout [String: Any]) -> Void) {
            guard var json = jsonObject(good) else { check(false, "\(ctx): couldn't encode"); return }
            change(&json)
            guard let table = decodeTable(json) else { return } //not even decodable: never reaches a view
            check(!table.isWellFormed, "\(ctx): \(what) passed isWellFormed")
        }
        func rows(_ json: [String: Any], _ key: String) -> [[Any]] { json[key] as! [[Any]] }

        // Sizes and seats.
        rejected("one seat", from: dealt) { $0["playerCount"] = 1 }
        rejected("six seats", from: dealt) { $0["playerCount"] = 6 }
        rejected("a seat count the arrays don't have", from: dealt) { $0["playerCount"] = 3 }
        rejected("three hands", from: dealt) { $0["hands"] = Array(rows($0, "hands").dropLast()) }
        rejected("three face-up rows", from: dealt) { $0["faceUp"] = Array(rows($0, "faceUp").dropLast()) }
        rejected("three face-down rows", from: dealt) { $0["faceDown"] = Array(rows($0, "faceDown").dropLast()) }
        rejected("five face-down rows", from: dealt) { $0["faceDown"] = rows($0, "faceDown") + [[NSNull(), NSNull(), NSNull()]] }
        rejected("three ready flags", from: dealt) { $0["ready"] = [false, false, false] }
        rejected("a face-down row of two", from: dealt) { var r = rows($0, "faceDown"); r[1].removeLast(); $0["faceDown"] = r }
        rejected("a face-down row of four", from: late) { var r = rows($0, "faceDown"); r[1].append(NSNull()); $0["faceDown"] = r }
        rejected("a face-up row of four", from: late) { var r = rows($0, "faceUp"); r[0] = Array(rows($0, "hands")[0].prefix(1)) + r[0] + r[0] + r[0]; $0["faceUp"] = r }
        rejected("a current seat past the table", from: playing) { $0["currentSeat"] = 4 }
        rejected("a negative current seat", from: playing) { $0["currentSeat"] = -1 }
        rejected("an Idiot seat past the table", from: finished) { $0["idiotSeat"] = 7 }
        rejected("a finish order naming a seat that doesn't exist", from: finished) { $0["finishOrder"] = [0, 1, 2, 9] }
        rejected("a seat finishing twice", from: finished) { var order = $0["finishOrder"] as! [Int]; order[1] = order[0]; $0["finishOrder"] = order }

        // Cards.
        rejected("a card held twice", from: dealt) { var r = rows($0, "hands"); r[0][0] = r[1][0]; $0["hands"] = r }
        rejected("a hand card that is also in the stock", from: dealt) { var r = rows($0, "hands"); r[2][1] = ($0["stock"] as! [Any])[0]; $0["hands"] = r }
        rejected("a face-down card that is also face up", from: dealt) { var r = rows($0, "faceDown"); r[3][0] = rows($0, "faceUp")[3][0]; $0["faceDown"] = r }

        // The swap phase is the deal, untouched but for a seat's own six cards.
        rejected("a short hand while swapping", from: dealt) { var r = rows($0, "hands"); r[2].removeLast(); $0["hands"] = r }
        rejected("a short face-up row while swapping", from: dealt) { var r = rows($0, "faceUp"); r[2].removeLast(); $0["faceUp"] = r }
        rejected("a face-down card gone while swapping", from: dealt) { var r = rows($0, "faceDown"); r[0][1] = NSNull(); $0["faceDown"] = r }
        rejected("a short stock while swapping", from: dealt) { $0["stock"] = Array(($0["stock"] as! [Any]).dropLast()) }
        rejected("a pile while swapping", from: dealt) { var stock = $0["stock"] as! [Any]; $0["pile"] = [stock.removeLast()]; $0["stock"] = stock }
        rejected("seats ready out of order", from: dealt) { $0["ready"] = [false, true, false, false] }
        rejected("everyone ready while swapping", from: dealt) { $0["ready"] = [true, true, true, true] }
        rejected("an Idiot while swapping", from: dealt) { $0["idiotSeat"] = 2 }
        rejected("a seat out while swapping", from: dealt) { $0["finishOrder"] = [1] }

        // Play.
        rejected("play before everyone was ready", from: playing) { $0["ready"] = [true, true, false, true] }
        rejected("an Idiot while playing", from: playing) { $0["idiotSeat"] = 0 }
        rejected("a 10 lying on the pile", from: late) { var pile = $0["pile"] as! [Any]; pile.insert(c("10S").id, at: 0); $0["pile"] = pile; $0["hands"] = rows($0, "hands").map { $0.filter { ($0 as! Int) != c("10S").id } } }
        rejected("a two-card hand with a stock left", from: playing) { var r = rows($0, "hands"); let seat = r.firstIndex { $0.count == 3 }!; r[seat].removeLast(); $0["hands"] = r }
        rejected("a seat out that never finished", from: late) { json in
            var hands = rows(json, "hands"), up = rows(json, "faceUp"), down = rows(json, "faceDown")
            let seat = (late.currentSeat + 1) % 4
            hands[seat] = []; up[seat] = []; down[seat] = [NSNull(), NSNull(), NSNull()]
            json["hands"] = hands; json["faceUp"] = up; json["faceDown"] = down
            if variant == .vandtia { var slots = rows(json, "faceUpSlots"); slots[seat] = []; json["faceUpSlots"] = slots }
        }
        rejected("a seat in the finish order that still holds cards", from: late) { $0["finishOrder"] = ($0["finishOrder"] as! [Int]) + [late.currentSeat] }
        rejected("play with one seat left", from: finished) { $0["phase"] = "playing"; $0["idiotSeat"] = nil; $0["currentSeat"] = finished.idiotSeat! }
        rejected("the turn of a seat that is out", from: finished) { $0["phase"] = "playing"; $0["idiotSeat"] = nil; $0["currentSeat"] = (finished.idiotSeat! + 1) % 4 }

        // The end.
        rejected("game over with several seats holding cards", from: late) { $0["phase"] = "gameOver"; $0["idiotSeat"] = late.currentSeat }
        rejected("game over with no Idiot", from: finished) { $0["idiotSeat"] = nil }
        rejected("game over with the wrong Idiot", from: finished) { $0["idiotSeat"] = (finished.idiotSeat! + 1) % 4 }
        rejected("game over with a short finish order", from: finished) { $0["finishOrder"] = Array(($0["finishOrder"] as! [Int]).dropLast()) }
        rejected("game over with the Idiot not placed last", from: finished) { $0["finishOrder"] = Array(($0["finishOrder"] as! [Int]).reversed()) }

        // The rule set and its slots.
        if variant == .vandtia {
            rejected("Vändtia without slots", from: dealt) { $0["faceUpSlots"] = nil }
            rejected("three slot rows", from: dealt) { $0["faceUpSlots"] = Array(rows($0, "faceUpSlots").dropLast()) }
            rejected("two face-up cards on one slot", from: dealt) { var r = rows($0, "faceUpSlots"); r[1] = [0, 0, 2]; $0["faceUpSlots"] = r }
            rejected("a slot that doesn't exist", from: dealt) { var r = rows($0, "faceUpSlots"); r[1] = [0, 1, 3]; $0["faceUpSlots"] = r }
            rejected("fewer slots than face-up cards", from: dealt) { var r = rows($0, "faceUpSlots"); r[2] = [0, 1]; $0["faceUpSlots"] = r }
            rejected("a face-down card with nothing on it", from: dealt) { var up = rows($0, "faceUp"), r = rows($0, "faceUpSlots"); up[0].removeLast(); r[0].removeLast(); $0["faceUp"] = up; $0["faceUpSlots"] = r; $0["phase"] = "playing"; $0["ready"] = [true, true, true, true] }
            rejected("Vändtia slots on a table that says Idiot", from: dealt) { $0["variant"] = "idiot" }
        } else {
            rejected("slots on an Idiot table", from: dealt) { $0["faceUpSlots"] = [[0, 1, 2], [0, 1, 2], [0, 1, 2], [0, 1, 2]] }
            rejected("an Idiot table that says Vändtia", from: dealt) { $0["variant"] = "vandtia" }
        }
    }
}

/// Tables from real games, broken at random. Whatever still passes `isWellFormed` is then played on with legal
/// decisions: a trap anywhere would take the whole harness down, and every table along the way must pass too.
private func mutationFuzz(games: Int) {
    var rng = HarnessRNG(state: 0xBAD5EED)
    var mutated = 0, undecodable = 0, accepted = 0, playedOn = 0, finished = 0
    let nasty = [-1, 0, 1, 2, 3, 4, 5, 6, 12, 13, 14, 26, 27, 51, 52, 99, 1000, 100_001, Int.max, Int.min]
    let sampleGames = max(40, games / 5)

    for game in 0..<sampleGames {
        // A resting table from somewhere in a random game.
        let players = 2 + game % 4
        var table = IdiotTable.newGame(playerCount: players, seed: UInt64(game) &* 40_503 &+ 17, variant: game % 2 == 0 ? .idiot : .vandtia)
        let stopAfter = Int(rng.next() % 160)
        var taken = 0
        while taken < stopAfter, let actor = table.actor {
            _ = try? table.apply(harnessDecision(table, seat: actor, rng: &rng), by: actor)
            taken += 1
        }
        guard let base = jsonObject(table) else { check(false, "mutation fuzz: couldn't encode"); continue }

        for _ in 0..<60 {
            var json = base
            for _ in 0..<(1 + Int(rng.next() % 3)) { mutate(&json, nasty: nasty, rng: &rng) }
            mutated += 1
            guard var broken = decodeTable(json) else { undecodable += 1; continue }
            guard broken.isWellFormed else { continue }
            accepted += 1
            // Everything a view or the bubble reads of a table it was handed.
            _ = broken.requirement
            for seat in 0..<broken.playerCount {
                _ = broken.zoneInPlay(forSeat: seat); _ = broken.legalCards(forSeat: seat); _ = broken.legalPlayRanks(forSeat: seat)
                _ = broken.mustPickUp(forSeat: seat); _ = broken.canPickUp(forSeat: seat); _ = broken.isOut(seat); _ = broken.nextSeat(after: seat)
            }
            var decisions = 0
            while decisions < 600, let actor = broken.actor {
                do { _ = try broken.apply(harnessDecision(broken, seat: actor, rng: &rng), by: actor) } catch {
                    check(false, "mutation fuzz: a well-formed table refused a legal decision (\(error))"); break
                }
                check(broken.isWellFormed, "mutation fuzz: playing on a well-formed table left one that isn't")
                decisions += 1
            }
            if broken.isOver { finished += 1 } else { check(broken.actor != nil, "mutation fuzz: a well-formed table waits on nobody") }
            playedOn += decisions
        }
    }
    print("well-formed: \(mutated) broken tables, \(undecodable) undecodable, \(accepted) still well formed and played on for \(playedOn) decisions (\(finished) to the end)")
    check(accepted > 0 && accepted < mutated - undecodable, "mutation fuzz: accepted \(accepted) of \(mutated - undecodable) decodable tables")
    check(finished > 0, "mutation fuzz: no accepted table was played to the end")
}

private func jsonObject(_ table: IdiotTable) -> [String: Any]? {
    guard let data = try? JSONEncoder().encode(table) else { return nil }
    return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
}

private func decodeTable(_ json: [String: Any]) -> IdiotTable? {
    guard let data = try? JSONSerialization.data(withJSONObject: json) else { return nil }
    return try? JSONDecoder().decode(IdiotTable.self, from: data)
}

/// One random breakage: a counter set to an awkward number, an array resized, a card moved, copied or changed,
/// a seat emptied, the rule set or its slots swapped.
private func mutate(_ json: inout [String: Any], nasty: [Int], rng: inout HarnessRNG) {
    func pick<T>(_ items: [T]) -> T { items[Int(rng.next() % UInt64(items.count))] }
    func index(_ count: Int) -> Int { Int(rng.next() % UInt64(max(count, 1))) }
    let cardRows = ["hands", "faceUp"]
    switch rng.next() % 13 {
    case 0:
        json[pick(["playerCount", "currentSeat", "idiotSeat"])] = pick(nasty)
    case 1:
        json["seed"] = abs(pick(nasty) % 1_000_000_007)
    case 2:
        json["phase"] = pick(["swapping", "playing", "gameOver"])
    case 3:
        if rng.next() % 2 == 0 { json["variant"] = pick(["idiot", "vandtia"]) } else { json["variant"] = nil }
        if rng.next() % 2 == 0 { json["faceUpSlots"] = rng.next() % 2 == 0 ? nil : Array(repeating: [0, 1, 2], count: (json["hands"] as? [Any])?.count ?? 2) }
    case 4:
        guard var ready = json["ready"] as? [Bool], !ready.isEmpty else { return }
        ready[index(ready.count)].toggle()
        json["ready"] = ready
    case 5:
        let key = pick(["hands", "faceUp", "faceDown", "ready", "faceUpSlots", "finishOrder", "stock", "pile"])
        guard var values = json[key] as? [Any], !values.isEmpty else { return }
        if rng.next() % 2 == 0 { values.removeLast() } else { values.append(values[0]) }
        json[key] = values
    case 6: // a card changes into another, possibly one that is already somewhere, possibly none at all
        let key = pick(cardRows)
        guard var rows = json[key] as? [[Int]], !rows.isEmpty else { return }
        let seat = index(rows.count)
        guard !rows[seat].isEmpty else { return }
        rows[seat][index(rows[seat].count)] = Int(rng.next() % 56) - 2
        json[key] = rows
    case 7: // a card moves from one seat's row to another row, or to the pile or the stock
        let from = pick(cardRows)
        guard var rows = json[from] as? [[Int]], !rows.isEmpty else { return }
        let seat = index(rows.count)
        guard !rows[seat].isEmpty else { return }
        let card = rows[seat].remove(at: index(rows[seat].count))
        json[from] = rows
        let to = pick(["hands", "faceUp", "pile", "stock"])
        if var flat = json[to] as? [Int] {
            flat.append(card)
            json[to] = flat
        } else if var target = json[to] as? [[Int]], !target.isEmpty {
            target[index(target.count)].append(card)
            json[to] = target
        }
    case 8: // the pile or the stock gains a card, loses one, or goes
        let key = pick(["pile", "stock"])
        guard var cards = json[key] as? [Int] else { return }
        switch rng.next() % 3 {
        case 0:  cards.append(Int(rng.next() % 52))
        case 1:  if !cards.isEmpty { cards.removeLast() }
        default: cards = []
        }
        json[key] = cards
    case 9: // a face-down card goes, or one appears
        guard var rows = json["faceDown"] as? [[Any]], !rows.isEmpty else { return }
        let seat = index(rows.count)
        guard !rows[seat].isEmpty else { return }
        rows[seat][index(rows[seat].count)] = rng.next() % 2 == 0 ? NSNull() : Int(rng.next() % 52) as Any
        json["faceDown"] = rows
    case 10:
        guard var order = json["finishOrder"] as? [Int] else { return }
        if rng.next() % 3 == 0, !order.isEmpty { order.removeLast() } else { order.append(pick([0, 1, 2, 3, 4, 5, -1])) }
        json["finishOrder"] = order
    case 11:
        guard var rows = json["faceUpSlots"] as? [[Int]], !rows.isEmpty else { return }
        let seat = index(rows.count)
        if rows[seat].isEmpty || rng.next() % 3 == 0 { rows[seat].append(pick([0, 1, 2, 3, -1])) } else { rows[seat][index(rows[seat].count)] = pick([0, 1, 2, 3, -1]) }
        json["faceUpSlots"] = rows
    default: // a seat is emptied, sometimes with its place noted
        guard var hands = json["hands"] as? [[Int]], var up = json["faceUp"] as? [[Int]], var down = json["faceDown"] as? [[Any]],
              hands.count == up.count, up.count == down.count, !hands.isEmpty else { return }
        let seat = index(hands.count)
        hands[seat] = []; up[seat] = []; down[seat] = [NSNull(), NSNull(), NSNull()]
        json["hands"] = hands; json["faceUp"] = up; json["faceDown"] = down
        if var slots = json["faceUpSlots"] as? [[Int]], slots.indices.contains(seat) { slots[seat] = []; json["faceUpSlots"] = slots }
        if rng.next() % 2 == 0, let order = json["finishOrder"] as? [Int] { json["finishOrder"] = order + [seat] }
    }
}
