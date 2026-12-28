import Foundation

// The payload's own check (`YanivTable.isWellFormed`, YanivGameState.swift). A message is plain JSON that anyone
// in the chat can alter, so a table that passes must be safe to show and to play on: nothing here may trap.

func runWellFormed(games: Int) {
    malformedTablesAreRejected()
    strayCardsNeverTrap()
    mutationFuzz(games: games)
}

/// Hand-made breakages of an otherwise good table, each of which used to index out of range, trap or overflow.
private func malformedTablesAreRejected() {
    let ctx = "malformed"
    let good = YanivTable.newGame(playerCount: 4, seed: 21)
    check(good.isWellFormed, "\(ctx): a fresh deal isn't well formed")

    func rejected(_ what: String, _ change: (inout [String: Any]) -> Void) {
        guard var json = jsonObject(good) else { check(false, "\(ctx): couldn't encode"); return }
        change(&json)
        guard let table = decodeTable(json) else { return } //not even decodable: never reaches a view
        check(!table.isWellFormed, "\(ctx): \(what) passed isWellFormed")
    }
    func accepted(_ what: String, _ change: (inout [String: Any]) -> Void) {
        guard var json = jsonObject(good) else { check(false, "\(ctx): couldn't encode"); return }
        change(&json)
        check(decodeTable(json)?.isWellFormed == true, "\(ctx): \(what) didn't pass isWellFormed")
    }
    func hands(_ json: [String: Any]) -> [[Int]] { json["hands"] as? [[Int]] ?? [] }
    func ints(_ json: [String: Any], _ key: String) -> [Int] { json[key] as? [Int] ?? [] }
    /// Seat 3 out of the game: its cards go back into the stock and its score over the limit.
    func eliminateSeat3(_ json: inout [String: Any]) {
        var dealt = hands(json)
        json["stock"] = ints(json, "stock") + dealt[3]
        dealt[3] = []
        json["hands"] = dealt
        json["activeSeats"] = [true, true, true, false]
        json["scores"] = [10, 20, 30, 215]
    }

    // Tables a game can really show, so the rejections below are for the reason they name.
    accepted("scores under the limit") { $0["scores"] = [0, 199, 50, 100] }
    accepted("a later round") { $0["roundNumber"] = 40 }
    accepted("a seat that is out") { eliminateSeat3(&$0) }
    accepted("other rules") { $0["rules"] = ["callLimit": 7, "eliminationScore": 100, "lowestBustWins": true] }
    accepted("a two-card play on the pile") { json in
        var stock = ints(json, "stock")
        json["discardPile"] = ints(json, "discardPile") + [stock.removeLast()]
        json["stock"] = stock
        json["lastPlayCount"] = 2
    }

    rejected("one seat") { $0["playerCount"] = 1 }
    rejected("six seats") { $0["playerCount"] = 6 }
    rejected("a seat count the arrays don't have") { $0["playerCount"] = 3 }
    rejected("three scores") { $0["scores"] = [0, 0, 0] }
    rejected("three active flags") { $0["activeSeats"] = [true, true, true] }
    rejected("three hands") { $0["hands"] = Array(hands($0).prefix(3)) }
    rejected("a negative round") { $0["roundNumber"] = -1 }
    rejected("a round past the limit") { $0["roundNumber"] = YanivTable.roundLimit + 1 }
    rejected("a round that would overflow") { $0["roundNumber"] = Int.max }
    rejected("a current seat out of range") { $0["currentSeat"] = 4 }
    rejected("a negative current seat") { $0["currentSeat"] = -1 }
    rejected("a negative score") { $0["scores"] = [-1, 0, 0, 0] }
    rejected("a score that would overflow") { $0["scores"] = [Int.max, 0, 0, 0] }
    rejected("a seat in the game over the limit") { $0["scores"] = [201, 0, 0, 0] }
    rejected("a seat in the game resting on the limit") { $0["scores"] = [200, 0, 0, 0] }
    rejected("a seat out of the game under the limit") { eliminateSeat3(&$0); $0["scores"] = [10, 20, 30, 150] }
    rejected("a seat out of the game holding cards") { $0["activeSeats"] = [true, true, true, false]; $0["scores"] = [0, 0, 0, 215] }
    rejected("the seat to act out of the game") { json in
        var dealt = hands(json)
        json["stock"] = ints(json, "stock") + dealt[1]
        dealt[1] = []
        json["hands"] = dealt
        json["activeSeats"] = [true, false, true, true]
        json["scores"] = [0, 230, 0, 0]
    }
    rejected("one seat left and still playing") { json in
        var dealt = hands(json)
        json["stock"] = ints(json, "stock") + dealt[0] + dealt[2] + dealt[3]
        dealt[0] = []; dealt[2] = []; dealt[3] = []
        json["hands"] = dealt
        json["activeSeats"] = [false, true, false, false]
        json["scores"] = [210, 0, 220, 230]
    }
    rejected("a winner while playing") { $0["winningSeat"] = 2 }
    accepted("a play laid by a seat") { $0["lastPlaySeat"] = 3 }
    rejected("a play laid by a seat out of range") { $0["lastPlaySeat"] = 4 }
    rejected("a play laid by a negative seat") { $0["lastPlaySeat"] = -1 }
    rejected("game over with four seats in") { $0["phase"] = "gameOver"; $0["winningSeat"] = 0 }
    rejected("a call limit below zero") { $0["rules"] = ["callLimit": -1, "eliminationScore": 200, "lowestBustWins": false] }
    rejected("a call limit no hand is over") { $0["rules"] = ["callLimit": 51, "eliminationScore": 200, "lowestBustWins": false] }
    rejected("a limit of zero") { $0["rules"] = ["callLimit": 5, "eliminationScore": 0, "lowestBustWins": false] }
    rejected("a limit that would overflow") { $0["rules"] = ["callLimit": 5, "eliminationScore": Int.max, "lowestBustWins": false] }
    rejected("a card held twice") { var dealt = hands($0); dealt[0][0] = dealt[1][0]; $0["hands"] = dealt }
    rejected("a card no deck has") { var dealt = hands($0); dealt[0][0] = 54; $0["hands"] = dealt }
    rejected("a negative card") { var dealt = hands($0); dealt[0][0] = -1; $0["hands"] = dealt }
    rejected("a missing card") { $0["stock"] = Array(ints($0, "stock").dropLast()) }
    rejected("a hand of six") { json in
        var dealt = hands(json), stock = ints(json, "stock")
        dealt[0].append(stock.removeLast())
        json["hands"] = dealt
        json["stock"] = stock
    }
    rejected("an empty hand in the game") { json in
        var dealt = hands(json)
        json["stock"] = ints(json, "stock") + dealt[2]
        dealt[2] = []
        json["hands"] = dealt
    }
    rejected("no play on the pile") { $0["lastPlayCount"] = 0 }
    rejected("a negative play") { $0["lastPlayCount"] = -3 }
    rejected("a play of more cards than the pile holds") { $0["lastPlayCount"] = 2 }
    rejected("a play of six cards") { json in
        var stock = ints(json, "stock")
        json["discardPile"] = ints(json, "discardPile") + Array(stock.suffix(5))
        stock.removeLast(5)
        json["stock"] = stock
        json["lastPlayCount"] = 6
    }
    rejected("an empty pile") { json in
        json["stock"] = ints(json, "stock") + ints(json, "discardPile")
        json["discardPile"] = [Int]()
        json["lastPlayCount"] = 0
    }

    // A finished game: one seat left, and it won; or, under rules without `lowestBustWins`, nobody left and no winner.
    var over = yanivTable(hands: ["3H", "KH"], discard: "6D", scores: [10, 195], current: 0)
    _ = try? over.apply(.callYaniv, by: 0)
    check(over.phase == .gameOver && over.winningSeat == 0, "\(ctx): the scenario didn't end the game")
    func finished(_ what: String, expected: Bool, _ change: (inout YanivTable) -> Void) {
        // The scenario table holds three cards; give it the rest of the deck so only the change is judged.
        var table = over
        let held = Set((table.hands.joined() + table.discardPile).map(\.id))
        table.stock = YanivCard.canonicalDeck.filter { !held.contains($0.id) }
        change(&table)
        check(table.isWellFormed == expected, "\(ctx): \(what) \(expected ? "didn't pass" : "passed") isWellFormed")
    }
    finished("a finished game", expected: true) { _ in }
    finished("a finished game nobody won, under the standard rules", expected: false) { $0.activeSeats = [false, false]; $0.winningSeat = nil }
    finished("a finished game with the wrong winner", expected: false) { $0.winningSeat = 1 }
    finished("a finished game with no winner and a seat left", expected: false) { $0.winningSeat = nil }
    finished("a finished game with a winner out of range", expected: false) { $0.winningSeat = 9 }
    finished("a finished game with both seats in", expected: false) { $0.activeSeats = [true, true] }

    // Rules without `lowestBustWins` do end that way: the same game with nobody left is one the engine leaves.
    var noWinner = yanivTable(hands: ["3H", "5H"], discard: "6D", scores: [198, 180], current: 1,
                              rules: YanivRules(callLimit: 5, eliminationScore: 200, lowestBustWins: false))
    _ = try? noWinner.apply(.callYaniv, by: 1)
    let held = Set((noWinner.hands.joined() + noWinner.discardPile).map(\.id))
    noWinner.stock = YanivCard.canonicalDeck.filter { !held.contains($0.id) }
    check(noWinner.phase == .gameOver && noWinner.winningSeat == nil && noWinner.activeSeats == [false, false] && noWinner.isWellFormed,
          "\(ctx): a game nobody won, under rules that end that way, didn't pass isWellFormed")
}

/// A card id no deck has can still arrive inside a decision. It is refused, and reading it never traps.
private func strayCardsNeverTrap() {
    let ctx = "stray cards"
    let table = YanivTable.newGame(playerCount: 3, seed: 4)
    guard let actor = table.actor else { check(false, "\(ctx): nobody to act"); return }
    for id in [-1, 54, 99, Int.max, Int.min] {
        let stray = YanivCard(id: id)
        check(stray.card == nil && stray.pointValue == 0 && !stray.imageName.isEmpty, "\(ctx): card \(id) reads as a real one")
        _ = YanivTable.isValidCombo([stray, table.hands[actor][0]])
        _ = YanivTable.laidOrder(of: [stray, table.hands[actor][0], table.hands[actor][1]])
        expectThrow(table, .discardAndDraw(discard: [stray], source: .stock), by: actor, .cardsNotInHand, "\(ctx): card \(id)")
    }
    expectThrow(table, .callYaniv, by: 7, .notActiveSeat, "\(ctx): a seat out of range")
    expectThrow(table, .callYaniv, by: -1, .notActiveSeat, "\(ctx): a negative seat")
}

/// Tables from real games, broken at random. Whatever still passes `isWellFormed` is then played on with random
/// legal decisions: a trap anywhere would take the whole harness down, and every table along the way must pass too.
private func mutationFuzz(games: Int) {
    var rng = HarnessRNG(state: 0xBAD5EED)
    var mutated = 0, undecodable = 0, accepted = 0, playedOn = 0
    let nasty = [-1, 0, 1, 2, 3, 4, 5, 6, 7, 20, 49, 50, 51, 52, 53, 54, 99, 100, 199, 200, 201, 250, 1000, 100_000, 100_001, Int.max, Int.min]
    let sampleGames = max(40, games / 5)

    for game in 0..<sampleGames {
        // A resting table from somewhere in a random game.
        var table = YanivTable.newGame(playerCount: 2 + game % 4, seed: UInt64(game) &* 40_503 &+ 17)
        let stopAfter = Int(rng.next() % 600)
        var taken = 0
        while taken < stopAfter, let actor = table.actor {
            _ = try? table.apply(randomDecision(table, seat: actor, rng: &rng), by: actor)
            taken += 1
        }
        check(table.isWellFormed, "mutation fuzz: a table from a real game isn't well formed")
        guard let base = jsonObject(table) else { check(false, "mutation fuzz: couldn't encode"); continue }

        for _ in 0..<60 {
            var json = base
            for _ in 0..<(1 + Int(rng.next() % 3)) { mutate(&json, nasty: nasty, rng: &rng) }
            mutated += 1
            guard var broken = decodeTable(json) else { undecodable += 1; continue }
            // None of these may trap, well formed or not: the transcript and the session read them before deciding.
            _ = broken.actor
            _ = broken.lastPlay.count
            _ = broken.isOver
            guard broken.isWellFormed else { continue }
            accepted += 1
            for seat in 0..<broken.playerCount { _ = broken.handValue(forSeat: seat); _ = broken.canCallYaniv(forSeat: seat); _ = broken.next(after: seat) }
            var decisions = 0
            while decisions < 150, let actor = broken.actor {
                do { _ = try broken.apply(randomDecision(broken, seat: actor, rng: &rng), by: actor) } catch {
                    check(false, "mutation fuzz: a well-formed table refused a legal decision (\(error))"); break
                }
                if broken.roundNumber > YanivTable.roundLimit { break } //the one table play can leave that isn't: past the limit
                check(broken.isWellFormed, "mutation fuzz: playing on a well-formed table left one that isn't")
                decisions += 1
            }
            if !broken.isOver, broken.roundNumber <= YanivTable.roundLimit { check(broken.actor != nil, "mutation fuzz: a well-formed table waits on nobody") }
            playedOn += decisions
        }
    }
    print("well-formed: \(mutated) broken tables, \(undecodable) undecodable, \(accepted) still well formed and played on for \(playedOn) decisions")
    check(accepted > 0 && accepted < mutated - undecodable, "mutation fuzz: accepted \(accepted) of \(mutated - undecodable) decodable tables")
}

/// A legal decision: a call when the hand allows it (half the time), else a random card or the first pair of a rank,
/// drawn from anywhere.
private func randomDecision(_ table: YanivTable, seat: Int, rng: inout HarnessRNG) -> YanivDecision {
    if table.canCallYaniv(forSeat: seat), rng.next() % 2 == 0 { return .callYaniv }
    let hand = table.hands[seat]
    var discard = [hand[Int(rng.next() % UInt64(hand.count))]]
    if rng.next() % 3 == 0, let mate = hand.first(where: { $0.id != discard[0].id && YanivTable.isValidCombo([discard[0], $0]) }) { discard.append(mate) }
    return .discardAndDraw(discard: discard, source: [.stock, .pickupFirst, .pickupLast][Int(rng.next() % 3)])
}

private func jsonObject(_ table: YanivTable) -> [String: Any]? {
    guard let data = try? JSONEncoder().encode(table) else { return nil }
    return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
}

private func decodeTable(_ json: [String: Any]) -> YanivTable? {
    guard let data = try? JSONSerialization.data(withJSONObject: json) else { return nil }
    return try? JSONDecoder().decode(YanivTable.self, from: data)
}

/// One random breakage: a counter set to an awkward number, an array resized, a card moved, copied or swapped.
private func mutate(_ json: inout [String: Any], nasty: [Int], rng: inout HarnessRNG) {
    func pick<T>(_ items: [T]) -> T { items[Int(rng.next() % UInt64(items.count))] }
    let counters = ["roundNumber", "currentSeat", "lastPlayCount", "playerCount", "winningSeat", "lastPlaySeat"]
    let piles = ["stock", "discardPile"]
    switch rng.next() % 12 {
    case 0:
        json[pick(counters + ["seed"])] = abs(pick(nasty) % 1_000_000_007)
    case 1:
        json[pick(counters)] = pick(nasty)
    case 2:
        json["phase"] = pick(["playing", "gameOver"])
    case 3:
        guard var scores = json["scores"] as? [Int], !scores.isEmpty else { return }
        scores[Int(rng.next() % UInt64(scores.count))] = pick(nasty)
        json["scores"] = scores
    case 4:
        guard var active = json["activeSeats"] as? [Bool], !active.isEmpty else { return }
        active[Int(rng.next() % UInt64(active.count))].toggle()
        json["activeSeats"] = active
    case 5:
        let key = pick(["scores", "activeSeats", "hands"])
        guard var values = json[key] as? [Any], !values.isEmpty else { return }
        if rng.next() % 2 == 0 { values.removeLast() } else { values.append(values[0]) }
        json[key] = values
    case 6:
        guard var rules = json["rules"] as? [String: Any] else { return }
        rules[pick(["callLimit", "eliminationScore"])] = pick(nasty)
        json["rules"] = rules
    case 7:
        guard var rules = json["rules"] as? [String: Any] else { return }
        rules["lowestBustWins"] = rng.next() % 2 == 0
        json["rules"] = rules
    case 8:
        // A card moved from a pile into a hand, or back.
        guard var hands = json["hands"] as? [[Int]], !hands.isEmpty else { return }
        let key = pick(piles), seat = Int(rng.next() % UInt64(hands.count))
        guard var pile = json[key] as? [Int] else { return }
        if rng.next() % 2 == 0, !pile.isEmpty { hands[seat].append(pile.removeLast()) } else if !hands[seat].isEmpty { pile.append(hands[seat].removeLast()) }
        json["hands"] = hands
        json[key] = pile
    case 9:
        // A card copied, or replaced by one no deck has.
        guard var hands = json["hands"] as? [[Int]], let seat = hands.indices.randomElement(using: &rng), !hands[seat].isEmpty else { return }
        hands[seat][0] = rng.next() % 2 == 0 ? pick(nasty) : (hands[(seat + 1) % hands.count].first ?? 0)
        json["hands"] = hands
    case 10:
        // Cards moved between the stock and the pile.
        guard var stock = json["stock"] as? [Int], var pile = json["discardPile"] as? [Int] else { return }
        let count = Int(rng.next() % 8)
        if rng.next() % 2 == 0 { pile.append(contentsOf: stock.suffix(count)); stock.removeLast(min(count, stock.count)) }
        else { stock.append(contentsOf: pile.suffix(count)); pile.removeLast(min(count, pile.count)) }
        json["stock"] = stock
        json["discardPile"] = pile
    default:
        // A seat put out of the game, or let back in, with the score and hand that go with it.
        guard var active = json["activeSeats"] as? [Bool], var scores = json["scores"] as? [Int], var hands = json["hands"] as? [[Int]],
              var stock = json["stock"] as? [Int], active.count == scores.count, active.count == hands.count, !active.isEmpty else { return }
        let seat = Int(rng.next() % UInt64(active.count))
        if active[seat] {
            active[seat] = false
            scores[seat] = 201 + Int(rng.next() % 50)
            stock.append(contentsOf: hands[seat])
            hands[seat] = []
        } else {
            active[seat] = true
            scores[seat] = Int(rng.next() % 200)
            hands[seat] = Array(stock.suffix(5))
            stock.removeLast(min(5, stock.count))
        }
        json["activeSeats"] = active
        json["scores"] = scores
        json["hands"] = hands
        json["stock"] = stock
    }
}
