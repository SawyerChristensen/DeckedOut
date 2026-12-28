import Foundation

// The payload's own check (`SpadesTable.isWellFormed`, SpadesGameState.swift). A message is plain JSON that anyone
// in the chat can alter, so a table that passes must be safe to show and to play on: nothing here may trap.

func runWellFormed(games: Int) {
    malformedTablesAreRejected()
    mutationFuzz(games: games)
}

/// Hand-made breakages of an otherwise good table. Each used to index out of range or trap somewhere, or would
/// leave the table waiting on a seat with nothing to play.
private func malformedTablesAreRejected() {
    let ctx = "malformed"
    let fresh = SpadesTable.newGame(seed: 21)
    check(fresh.isWellFormed, "\(ctx): a fresh deal isn't well formed")

    // Mid-hand: everyone has bid, one trick is done and two cards are on the table.
    var playing = fresh
    var rng = HarnessRNG(state: 21)
    for _ in 0..<4 { if let actor = playing.actor { _ = try? playing.apply(.bid(.tricks(3)), by: actor) } }
    for _ in 0..<6 {
        if let actor = playing.actor, let card = playing.legalPlays(forSeat: actor).randomElement(using: &rng) { _ = try? playing.apply(.play(card), by: actor) }
    }
    let onTable = playing.currentTrick.compactMap { $0 }.count
    check(playing.isWellFormed && playing.phase == .playing && playing.tricksWon.reduce(0, +) == 1 && onTable == 2,
          "\(ctx): the mid-hand table isn't the one the cases below assume")

    func rejected(_ what: String, from good: SpadesTable, _ change: (inout SpadesTable) -> Void) {
        var table = good
        change(&table)
        check(!table.isWellFormed, "\(ctx): \(what) passed isWellFormed")
    }
    func accepted(_ what: String, from good: SpadesTable, _ change: (inout SpadesTable) -> Void) {
        var table = good
        change(&table)
        check(table.isWellFormed, "\(ctx): \(what) didn't pass isWellFormed")
    }
    let noCards: [[Card]] = [[], [], [], []]

    // Tables a game can really show, so the rejections below are for the reason they name.
    accepted("scores and bags from a long game", from: fresh) { $0.handNumber = 7; $0.scores = [-250, 480]; $0.bags = [9, 0] }
    accepted("a finished game", from: fresh) { $0.phase = .gameOver; $0.hands = noCards; $0.winningTeam = 1; $0.scores = [320, 510] }
    check(SpadesTable.newGame(seed: 21, targetScore: 200).isWellFormed, "\(ctx): a 200-point game isn't well formed")
    check(!SpadesTable.newGame(seed: 21, targetScore: 0).isWellFormed, "\(ctx): a target of zero passed isWellFormed")

    rejected("a trick leader past the seats", from: fresh) { $0.trickLeader = 5 }
    rejected("a negative trick leader", from: playing) { $0.trickLeader = -1 }
    rejected("a dealer past the seats", from: fresh) { $0.dealer = 4 }
    rejected("a negative dealer", from: fresh) { $0.dealer = -1 }
    rejected("a negative hand number", from: fresh) { $0.handNumber = -1 }
    rejected("a hand number that would overflow", from: fresh) { $0.handNumber = Int.max }
    rejected("one score", from: fresh) { $0.scores = [0] }
    rejected("three scores", from: fresh) { $0.scores = [0, 0, 0] }
    rejected("a score that would overflow", from: fresh) { $0.scores = [Int.max, 0] }
    rejected("one bag count", from: fresh) { $0.bags = [0] }
    rejected("negative bags", from: fresh) { $0.bags = [-1, 0] }
    rejected("bags that would overflow", from: fresh) { $0.bags = [Int.max, 0] }
    rejected("three hands", from: fresh) { $0.hands.removeLast() }
    rejected("a short hand while bidding", from: fresh) { $0.hands[2].removeLast() }
    rejected("a card held twice", from: fresh) { $0.hands[0][0] = $0.hands[1][0] }
    rejected("three bids", from: fresh) { $0.bids = [nil, nil, nil] }
    rejected("a bid of 14", from: fresh) { $0.bids[1] = .tricks(14) }
    rejected("a bid of 0 tricks", from: fresh) { $0.bids[1] = .tricks(0) }
    rejected("three trick counts", from: fresh) { $0.tricksWon = [0, 0, 0] }
    rejected("a trick taken while bidding", from: fresh) { $0.tricksWon = [1, 0, 0, 0] }
    rejected("a card on the table while bidding", from: fresh) { $0.currentTrick[1] = $0.hands[1].removeLast() }
    rejected("a three-seat trick", from: fresh) { $0.currentTrick = [nil, nil, nil] }
    rejected("a winner while bidding", from: fresh) { $0.winningTeam = 0 }
    rejected("play before everyone has bid", from: fresh) { $0.phase = .playing }
    rejected("game over with cards still out", from: fresh) { $0.phase = .gameOver; $0.winningTeam = 0 }
    rejected("game over without a winner", from: fresh) { $0.phase = .gameOver; $0.hands = noCards }
    rejected("a winning team past the teams", from: fresh) { $0.phase = .gameOver; $0.hands = noCards; $0.winningTeam = 2 }

    rejected("a negative trick count", from: playing) { $0.tricksWon[0] = -1 }
    rejected("fourteen tricks to one seat", from: playing) { $0.tricksWon = [14, 0, 0, 0] }
    rejected("more tricks than a hand has", from: playing) { $0.tricksWon = [7, 7, 0, 0] }
    rejected("a bid missing during play", from: playing) { $0.bids[2] = nil }
    rejected("play resting on a hand whose thirteen tricks are taken", from: playing) {
        $0.hands = noCards; $0.currentTrick = [nil, nil, nil, nil]; $0.tricksWon = [13, 0, 0, 0]
    }
    rejected("a hand one card short", from: playing) { $0.hands[0].removeLast() }
    rejected("a hand one card long", from: playing) {
        let live = Set($0.hands.joined().map(\.id) + $0.currentTrick.compactMap { $0?.id })
        if let spare = SpadesTable.shuffledDeck(seed: $0.seed, hand: $0.handNumber).first(where: { !live.contains($0.id) }) { $0.hands[0].append(spare) }
    }
    rejected("a card both on the table and in a hand", from: playing) {
        guard let seat = $0.currentTrick.firstIndex(where: { $0 != nil }) else { return }
        $0.currentTrick[seat] = $0.hands[(seat + 2) % 4][0]
    }
    rejected("a card taken back off the table", from: playing) {
        guard let seat = $0.currentTrick.firstIndex(where: { $0 != nil }) else { return }
        $0.currentTrick[seat] = nil
    }
}

/// Tables from real games, broken at random as JSON. Every table a real game rests on must pass. Whatever still
/// passes after being broken is read the way the views and the bubble read a table, offered every decision any seat
/// could try, and then played on with legal decisions: a trap anywhere would take the whole harness down.
private func mutationFuzz(games: Int) {
    var rng = HarnessRNG(state: 0xBAD5EED)
    var real = 0, mutated = 0, undecodable = 0, accepted = 0, playedOn = 0
    let nasty = [-1, 0, 1, 2, 3, 4, 5, 12, 13, 14, 51, 52, 99, 100, 499, 500, 1000, 1001, 10_000_000, 10_000_001, Int.max, Int.min]
    let sampleGames = max(40, games / 10)

    for game in 0..<sampleGames {
        // A resting table from somewhere in a random game.
        var table = SpadesTable.newGame(seed: UInt64(game) &* 40_503 &+ 17, targetScore: game % 3 == 0 ? 150 : SpadesTable.standardTargetScore)
        let stopAfter = Int(rng.next() % 500)
        var taken = 0
        while taken < stopAfter, let actor = table.actor {
            _ = try? table.apply(randomDecision(table, seat: actor, rng: &rng), by: actor)
            real += 1
            check(table.isWellFormed, "mutation fuzz: game \(game) rests on a table that isn't well formed after \(taken + 1) decisions")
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
            readAsTheViewsDo(broken)
            for seat in 0..<4 {
                for bid in [SpadesBid.nilBid] + (0...14).map({ SpadesBid.tricks($0) }) { var copy = broken; _ = try? copy.apply(.bid(bid), by: seat) }
                for card in broken.hands[seat] { var copy = broken; _ = try? copy.apply(.play(card), by: seat) }
            }
            // Play can only leave the checked ranges from right beside their ends, where no real game is.
            let farFromLimits = broken.handNumber < 900_000 && broken.bags.allSatisfy { $0 < 900 }
                && broken.scores.allSatisfy { abs($0) < 9_000_000 }
            var decisions = 0
            while decisions < 150, let actor = broken.actor {
                if broken.phase == .playing, broken.legalPlays(forSeat: actor).isEmpty {
                    check(false, "mutation fuzz: a well-formed table waits on seat \(actor), which has nothing to play"); break
                }
                do { _ = try broken.apply(randomDecision(broken, seat: actor, rng: &rng), by: actor) } catch {
                    check(false, "mutation fuzz: a well-formed table refused a legal decision (\(error))"); break
                }
                readAsTheViewsDo(broken)
                if farFromLimits { check(broken.isWellFormed, "mutation fuzz: playing on a well-formed table left one that isn't") }
                decisions += 1
            }
            if farFromLimits, !broken.isOver { check(broken.actor != nil, "mutation fuzz: a well-formed table waits on nobody") }
            playedOn += decisions
        }
    }
    print("well-formed: \(real) real tables; \(mutated) broken tables, \(undecodable) undecodable, \(accepted) still well formed and played on for \(playedOn) decisions")
    check(accepted > 0 && accepted < mutated - undecodable, "mutation fuzz: accepted \(accepted) of \(mutated - undecodable) decodable tables")
}

/// Everything the game view, the score board and the bubble index or compute from a table.
private func readAsTheViewsDo(_ table: SpadesTable) {
    _ = table.actor; _ = table.ledSuit; _ = table.biddingOrder; _ = table.isOver
    for team in 0..<2 {
        _ = table.scores[team]; _ = table.bags[team]
        for seat in [team, team + 2] { _ = table.bids[seat]; _ = table.tricksWon[seat] }
    }
    for seat in 0..<4 {
        _ = table.hands[seat].count; _ = table.currentTrick[seat]; _ = table.legalPlays(forSeat: seat)
        _ = table.canBid(seat); _ = table.team(ofSeat: seat)
    }
}

private func randomDecision(_ table: SpadesTable, seat: Int, rng: inout HarnessRNG) -> SpadesDecision {
    if table.phase == .bidding { return .bid(rng.next() % 8 == 0 ? .nilBid : .tricks(1 + Int(rng.next() % 6))) }
    return .play(table.legalPlays(forSeat: seat).randomElement(using: &rng)!)
}

private func jsonObject(_ table: SpadesTable) -> [String: Any]? {
    guard let data = try? JSONEncoder().encode(table) else { return nil }
    return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
}

private func decodeTable(_ json: [String: Any]) -> SpadesTable? {
    guard let data = try? JSONSerialization.data(withJSONObject: json) else { return nil }
    return try? JSONDecoder().decode(SpadesTable.self, from: data)
}

/// One random breakage: a counter set to an awkward number, an array resized, a card moved, copied or swapped,
/// a bid changed, a card put on the table or taken off it.
private func mutate(_ json: inout [String: Any], nasty: [Int], rng: inout HarnessRNG) {
    func pick<T>(_ items: [T]) -> T { items[Int(rng.next() % UInt64(items.count))] }
    switch rng.next() % 10 {
    case 0:
        json[pick(["handNumber", "dealer", "trickLeader", "targetScore", "winningTeam", "seed"])] = abs(pick(nasty) % 1_000_000_007)
    case 1:
        json[pick(["handNumber", "dealer", "trickLeader", "targetScore", "winningTeam"])] = pick(nasty)
    case 2:
        json["phase"] = pick(["bidding", "playing", "gameOver"])
    case 3:
        let key = pick(["scores", "bags", "tricksWon"])
        guard var values = json[key] as? [Int], !values.isEmpty else { return }
        values[Int(rng.next() % UInt64(values.count))] = pick(nasty)
        json[key] = values
    case 4:
        let key = pick(["scores", "bags", "tricksWon", "hands", "bids", "currentTrick"])
        guard var values = json[key] as? [Any], !values.isEmpty else { return }
        if rng.next() % 2 == 0 { values.removeLast() } else { values.append(values[0]) }
        json[key] = values
    case 5: // a card changes into another, possibly one that is already somewhere
        guard var hands = json["hands"] as? [[Int]] else { return }
        let seat = Int(rng.next() % UInt64(max(hands.count, 1)))
        guard hands.indices.contains(seat), !hands[seat].isEmpty else { return }
        hands[seat][Int(rng.next() % UInt64(hands[seat].count))] = Int(rng.next() % 56) - 2
        json["hands"] = hands
    case 6: // a card moves between hands, or two swap
        guard var hands = json["hands"] as? [[Int]], hands.count == 4 else { return }
        let from = Int(rng.next() % 4), to = Int(rng.next() % 4)
        guard !hands[from].isEmpty, !hands[to].isEmpty else { return }
        let a = Int(rng.next() % UInt64(hands[from].count)), b = Int(rng.next() % UInt64(hands[to].count))
        if rng.next() % 2 == 0 {
            hands[to].append(hands[from].remove(at: a))
        } else {
            let moved = hands[from][a]
            hands[from][a] = hands[to][b]
            hands[to][b] = moved
        }
        json["hands"] = hands
    case 7: // a bid appears, changes or goes
        guard var bids = json["bids"] as? [Any], bids.count == 4 else { return }
        let choices: [Any] = [NSNull(), ["nilBid": [String: Any]()], ["tricks": ["_0": pick(nasty)]], ["tricks": ["_0": 1 + Int(rng.next() % 13)]]]
        bids[Int(rng.next() % 4)] = pick(choices)
        json["bids"] = bids
    case 8: // a card appears on the table, or leaves it
        guard var trick = json["currentTrick"] as? [Any], trick.count == 4 else { return }
        trick[Int(rng.next() % 4)] = rng.next() % 2 == 0 ? Int(rng.next() % 52) as Any : NSNull()
        json["currentTrick"] = trick
    default: // every hand is emptied, as at the end of a game, or one of them is
        guard var hands = json["hands"] as? [[Int]], hands.count == 4 else { return }
        if rng.next() % 2 == 0 { hands = [[], [], [], []] } else { hands[Int(rng.next() % 4)] = [] }
        json["hands"] = hands
    }
}
