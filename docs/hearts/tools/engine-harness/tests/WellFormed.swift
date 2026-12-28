import Foundation

// The payload's own check (`HeartsTable.isWellFormed`, HeartsGameState.swift). A message is plain JSON that anyone
// in the chat can alter, so a table that passes must be safe to show and to play on: nothing here may trap.

func runWellFormed(games: Int) {
    malformedTablesAreRejected()
    mutationFuzz(games: games)
}

/// Hand-made breakages of an otherwise good table, each of which used to index out of range or trap.
private func malformedTablesAreRejected() {
    let ctx = "malformed"
    let good = HeartsTable.newGame(seed: 21)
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
    // Totals a game can really show, so the rejections below are for the reason they name.
    accepted("one hand's points") { $0["handNumber"] = 1; $0["scores"] = [13, 5, 5, 3] }
    accepted("a moon shot") { $0["handNumber"] = 1; $0["scores"] = [0, 26, 26, 26] }
    accepted("a tie for the lowest past the target") { $0["handNumber"] = 5; $0["scores"] = [104, 20, 3, 3] }

    rejected("a negative hand number") { $0["handNumber"] = -1 }
    rejected("a hand number past the limit") { $0["handNumber"] = HeartsTable.handLimit + 1 }
    rejected("two scores") { $0["scores"] = [0, 0] }
    rejected("five scores") { $0["scores"] = [0, 0, 0, 0, 0] }
    rejected("a score that would overflow") { $0["scores"] = [Int.max, 0, 0, 0] }
    rejected("a negative score") { $0["scores"] = [-5, 0, 0, 0] }
    rejected("points before any hand was played") { $0["scores"] = [26, 0, 0, 0] }
    rejected("totals no hands add up to") { $0["handNumber"] = 1; $0["scores"] = [10, 5, 5, 5] }
    rejected("totals of more hands than were played") { $0["handNumber"] = 1; $0["scores"] = [26, 26, 26, 26] }
    rejected("totals of one hand and half a moon") { $0["handNumber"] = 1; $0["scores"] = [26, 26, 0, 0] }
    rejected("a hand dealt after the game was decided") { $0["handNumber"] = 5; $0["scores"] = [104, 20, 4, 2] }
    rejected("three hands") { $0["hands"] = Array(($0["hands"] as! [Any]).prefix(3)) }
    rejected("a short hand") { var hands = $0["hands"] as! [[Int]]; hands[2].removeLast(); $0["hands"] = hands }
    rejected("a card held twice") { var hands = $0["hands"] as! [[Int]]; hands[0][0] = hands[1][0]; $0["hands"] = hands }
    rejected("three hand-point entries") { $0["handPoints"] = [0, 0, 0] }
    rejected("hand points while passing") { $0["handPoints"] = [1, 0, 0, 0] }
    rejected("a dealer out of range") { $0["dealer"] = 4 }
    rejected("a trick leader out of range") { $0["trickLeader"] = -1 }
    rejected("a trick number out of range") { $0["trickNumber"] = 14 }
    rejected("a winner while passing") { $0["winningSeat"] = 2 }
    rejected("a target of zero") { $0["targetScore"] = 0 }
    rejected("a three-seat trick") { $0["currentTrick"] = [NSNull(), NSNull(), NSNull()] }
    rejected("three pass slots") { $0["passes"] = [NSNull(), NSNull(), NSNull()] }
    rejected("a pass of two cards") { var passes = $0["passes"] as! [Any]; passes[1] = Array(($0["hands"] as! [[Int]])[1].prefix(2)); $0["passes"] = passes }
    rejected("a pass of someone else's cards") { var passes = $0["passes"] as! [Any]; passes[1] = Array(($0["hands"] as! [[Int]])[2].prefix(3)); $0["passes"] = passes }
    rejected("a pass out of turn") { var passes = $0["passes"] as! [Any]; passes[3] = Array(($0["hands"] as! [[Int]])[3].prefix(3)); $0["passes"] = passes }
    rejected("play with every hand full and nobody holding the lead") { $0["phase"] = "playing"; $0["trickLeader"] = (good.hands.firstIndex { $0.contains(c("2C")) }! + 1) % 4 }
    rejected("game over with cards still out") { $0["phase"] = "gameOver"; $0["winningSeat"] = 0 }

    // A pass direction never traps, whatever the hand number, nor the pass order, whatever the dealer.
    var odd = heartsTable(handNumber: -3, hands: ["", "", "", ""], trickLeader: 0)
    check(odd.passDirection == .right && !odd.isWellFormed, "\(ctx): hand -3 direction \(odd.passDirection)")
    odd.handNumber = 7
    check(odd.passDirection == .hold, "\(ctx): hand 7 direction \(odd.passDirection)")
    for dealer in [Int.max, Int.min, -1, 5] {
        odd.dealer = dealer
        check(odd.passOrder.sorted() == [0, 1, 2, 3] && !odd.isWellFormed, "\(ctx): dealer \(dealer) pass order \(odd.passOrder)")
    }
    odd.dealer = 2
    check(odd.passOrder == [3, 0, 1, 2], "\(ctx): dealer 2 pass order \(odd.passOrder)")
}

/// Tables from real games, broken at random. Whatever still passes `isWellFormed` is then played on with random
/// legal decisions: a trap anywhere would take the whole harness down, and every table along the way must pass too.
private func mutationFuzz(games: Int) {
    var rng = HarnessRNG(state: 0xBAD5EED)
    var mutated = 0, undecodable = 0, accepted = 0, playedOn = 0
    let nasty = [-1, 0, 1, 2, 3, 4, 5, 12, 13, 14, 26, 27, 51, 52, 99, 100, 101, 1000, 100_000, 100_001, Int.max, Int.min]
    let sampleGames = max(40, games / 10)

    for game in 0..<sampleGames {
        // A resting table from somewhere in a random game.
        var table = HeartsTable.newGame(seed: UInt64(game) &* 40_503 &+ 17, targetScore: game % 3 == 0 ? 30 : 100)
        let stopAfter = Int(rng.next() % 400)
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
            _ = broken.passDirection
            _ = broken.passOrder
            guard broken.isWellFormed else { continue }
            accepted += 1
            for seat in 0..<4 { _ = broken.legalPlays(forSeat: seat); _ = broken.passTarget(fromSeat: seat) }
            var decisions = 0
            while decisions < 150, let actor = broken.actor {
                do { _ = try broken.apply(randomDecision(broken, seat: actor, rng: &rng), by: actor) } catch {
                    check(false, "mutation fuzz: a well-formed table refused a legal decision (\(error))"); break
                }
                if broken.handNumber > HeartsTable.handLimit { break } //the one table play can leave that isn't: past the limit
                check(broken.isWellFormed, "mutation fuzz: playing on a well-formed table left one that isn't")
                decisions += 1
            }
            if !broken.isOver, broken.handNumber <= HeartsTable.handLimit { check(broken.actor != nil, "mutation fuzz: a well-formed table waits on nobody") }
            playedOn += decisions
        }
    }
    print("well-formed: \(mutated) broken tables, \(undecodable) undecodable, \(accepted) still well formed and played on for \(playedOn) decisions")
    check(accepted > 0 && accepted < mutated - undecodable, "mutation fuzz: accepted \(accepted) of \(mutated - undecodable) decodable tables")
}

private func randomDecision(_ table: HeartsTable, seat: Int, rng: inout HarnessRNG) -> HeartsDecision {
    if table.phase == .passing { return .pass(Array(table.hands[seat].shuffled(using: &rng).prefix(3))) }
    return .play(table.legalPlays(forSeat: seat).randomElement(using: &rng)!)
}

private func jsonObject(_ table: HeartsTable) -> [String: Any]? {
    guard let data = try? JSONEncoder().encode(table) else { return nil }
    return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
}

private func decodeTable(_ json: [String: Any]) -> HeartsTable? {
    guard let data = try? JSONSerialization.data(withJSONObject: json) else { return nil }
    return try? JSONDecoder().decode(HeartsTable.self, from: data)
}

/// One random breakage: a counter set to an awkward number, an array resized, a card moved, copied or swapped.
private func mutate(_ json: inout [String: Any], nasty: [Int], rng: inout HarnessRNG) {
    func pick<T>(_ items: [T]) -> T { items[Int(rng.next() % UInt64(items.count))] }
    switch rng.next() % 10 {
    case 0:
        json[pick(["handNumber", "dealer", "trickLeader", "trickNumber", "targetScore", "winningSeat", "seed"])] = abs(pick(nasty) % 1_000_000_007)
    case 1:
        json[pick(["handNumber", "dealer", "trickLeader", "trickNumber", "targetScore", "winningSeat"])] = pick(nasty)
    case 2:
        json["phase"] = pick(["passing", "playing", "gameOver"])
    case 3:
        let key = pick(["scores", "handPoints"])
        guard var values = json[key] as? [Int], !values.isEmpty else { return }
        values[Int(rng.next() % UInt64(values.count))] = pick(nasty)
        json[key] = values
    case 4:
        let key = pick(["scores", "handPoints", "hands", "passes", "receivedCards", "currentTrick"])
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
    case 7: // a pass appears, of that seat's cards or of anything
        guard var passes = json["passes"] as? [Any], let hands = json["hands"] as? [[Int]], passes.count == 4, hands.count == 4 else { return }
        let seat = Int(rng.next() % 4)
        passes[seat] = rng.next() % 2 == 0 ? Array(hands[seat].prefix(3)) : [Int(rng.next() % 52), Int(rng.next() % 52), Int(rng.next() % 52)]
        json["passes"] = passes
    case 8: // a card appears on the table, or leaves it
        guard var trick = json["currentTrick"] as? [Any], trick.count == 4 else { return }
        trick[Int(rng.next() % 4)] = rng.next() % 2 == 0 ? Int(rng.next() % 52) as Any : NSNull()
        json["currentTrick"] = trick
    default:
        guard var received = json["receivedCards"] as? [[Int]], received.count == 4 else { return }
        received[Int(rng.next() % 4)] = rng.next() % 2 == 0 ? [] : [Int(rng.next() % 52), Int(rng.next() % 52), Int(rng.next() % 52)]
        json["receivedCards"] = received
    }
}
