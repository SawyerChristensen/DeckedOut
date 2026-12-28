import Foundation

// The payload's own check (`ScopaTable.isWellFormed`, ScopaGameState.swift). A message is plain JSON that anyone
// in the chat can alter, so a table that passes must be safe to show and to play on: nothing here may trap.

func runWellFormed(games: Int) {
    malformedTablesAreRejected()
    mutationFuzz(games: games)
}

/// A real table a few plays into a game, with a capture pile on the table's books.
private func midRound(players: Int, seed: UInt64, plays: Int) -> ScopaTable {
    var table = ScopaTable.newGame(playerCount: players, seed: seed)
    var rng = HarnessRNG(state: seed ^ 0xFEED)
    var made = 0
    while made < plays, let actor = table.actor {
        _ = try? table.apply(randomDecision(table, seat: actor, rng: &rng), by: actor)
        made += 1
    }
    return table
}

/// Hand-made breakages of an otherwise good table, each one field away from a real one.
private func malformedTablesAreRejected() {
    let ctx = "malformed"
    for players in 2...4 {
        let fresh = ScopaTable.newGame(playerCount: players, seed: 21)
        check(fresh.isWellFormed, "\(ctx): a fresh \(players)-seat deal is refused")
    }
    let fresh = ScopaTable.newGame(playerCount: 3, seed: 21)
    // A table with captures made, and one in a later round (so it carries the last round's results).
    var playing = midRound(players: 3, seed: 21, plays: 14)
    var guardCount = 0
    while playing.lastCapturer == nil, guardCount < 20 { playing = midRound(players: 3, seed: 21, plays: 15 + guardCount); guardCount += 1 }
    check(playing.isWellFormed && playing.lastCapturer != nil && playing.phase == .playing, "\(ctx): a real table mid-round is refused")
    let later = midRound(players: 2, seed: 5, plays: 40)
    check(later.isWellFormed && later.roundNumber == 1 && later.lastRound != nil, "\(ctx): a real table in the second round is refused (round \(later.roundNumber))")
    let finished = midRound(players: 2, seed: 5, plays: 5_000)
    check(finished.isWellFormed && finished.phase == .gameOver, "\(ctx): a real finished game is refused")

    func refused(_ what: String, from base: ScopaTable, _ change: (inout ScopaTable) -> Void) {
        var table = base
        change(&table)
        check(!table.isWellFormed, "\(ctx): accepted a table with \(what)")
    }

    // Lengths: the engine, the views and the bubble index these by seat or team.
    refused("two hands at a three-seat table", from: fresh) { $0.hands.removeLast() }
    refused("four hands at a three-seat table", from: fresh) { $0.hands.append([]) }
    refused("two capture piles", from: fresh) { $0.captured.removeLast() }
    refused("two scopa tallies", from: fresh) { $0.scope.removeLast() }
    refused("no scores", from: fresh) { $0.scores = [] }
    refused("two scores for three sides", from: fresh) { $0.scores.removeLast() }
    refused("four scores for three sides", from: fresh) { $0.scores.append(0) }

    // Ranges: seats, counters and scores.
    refused("dealer 3 of 3", from: fresh) { $0.dealer = 3 }
    refused("dealer -1", from: fresh) { $0.dealer = -1 }
    refused("a dealer who isn't the round's", from: fresh) { $0.dealer = 1 }
    refused("the seat to act out of range", from: fresh) { $0.currentSeat = 3 }
    refused("the seat to act at the edge of Int", from: fresh) { $0.currentSeat = .max }
    refused("the wrong seat to act", from: fresh) { $0.currentSeat = 2 }
    refused("a negative round number", from: fresh) { $0.roundNumber = -1 }
    refused("a round number at the edge of Int", from: fresh) { $0.roundNumber = .max }
    refused("a round number past the limit", from: fresh) { $0.roundNumber = ScopaTable.roundLimit + 1 }
    refused("a later round with no results of the one before", from: fresh) { $0.roundNumber = 3; $0.dealer = 0 }
    refused("points before any round was scored", from: fresh) { $0.scores[0] = 3 }
    refused("a negative score", from: later) { $0.scores[0] = -1 }
    refused("a score at the edge of Int", from: later) { $0.scores[0] = .max }
    refused("more points than a round can give", from: later) { $0.scores[1] = ScopaTable.roundScoreLimit + $0.scores[1] + 1 }
    refused("a target of zero", from: fresh) { $0.targetScore = 0 }
    refused("a negative target", from: fresh) { $0.targetScore = -11 }
    refused("a target at the edge of Int", from: fresh) { $0.targetScore = .max }
    refused("a last capturer out of range", from: playing) { $0.lastCapturer = 3 }
    refused("a last capturer with nothing captured", from: fresh) { $0.lastCapturer = 0 }
    refused("captures with nobody having captured", from: playing) { $0.lastCapturer = nil }
    refused("a negative scopa tally", from: playing) { $0.scope[0] = -1 }
    refused("more scopas than captures", from: playing) { $0.scope[$0.lastCapturer!] = 19 }
    refused("a scopa tally at the edge of Int", from: playing) { $0.scope[$0.lastCapturer!] = .max }
    refused("a scopa without a capture", from: fresh) { $0.scope[1] = 1 }

    // Cards: the 40 of the deck, each in one place.
    refused("a card held twice", from: fresh) { $0.hands[1][0] = $0.hands[2][0] }
    refused("a table card also in a hand", from: fresh) { $0.hands[0][0] = $0.tableCards[0] }
    refused("an 8 in a hand", from: fresh) { $0.hands[0][0] = Card(suit: .hearts, rank: .eight) }
    refused("a card missing from the stock", from: fresh) { $0.stock.removeLast() }
    refused("a card too many", from: fresh) { $0.stock.append($0.stock[0]) }
    refused("a pile of one card", from: playing) { let seat = $0.lastCapturer!; $0.tableCards += $0.captured[seat].dropFirst(); $0.captured[seat] = Array($0.captured[seat].prefix(1)) }

    // What a table at rest looks like: hands played down in turn order, the stock in whole deals.
    refused("a four-card hand", from: fresh) { $0.hands[1].append($0.stock.removeLast()) }
    refused("a hand played out of turn", from: fresh) { $0.tableCards.append($0.hands[0].removeLast()) }
    refused("every hand empty with cards in the stock", from: fresh) { for seat in 0..<3 { $0.tableCards += $0.hands[seat]; $0.hands[seat] = [] } }
    refused("a stock that isn't whole deals", from: fresh) { $0.tableCards.append($0.stock.removeLast()) }
    refused("a stock with the first deal still in it", from: fresh) { for seat in 0..<3 { $0.stock += $0.hands[seat]; $0.hands[seat] = [] } }
    refused("a table between rounds", from: playing) { $0.phase = .roundOver }

    // The end of the game, and a game that should have ended.
    refused("game over with no winner", from: finished) { $0.winningTeam = nil }
    refused("a winning team out of range", from: finished) { $0.winningTeam = 2 }
    refused("the losing side named the winner", from: finished) { $0.winningTeam = 1 - $0.winningTeam! }
    refused("a winner under the target", from: finished) { $0.targetScore = $0.scores.max()! + 1 }
    refused("both sides level at the end", from: finished) { $0.scores = [$0.scores.max()!, $0.scores.max()!] }
    refused("game over with cards still out", from: fresh) { $0.phase = .gameOver; $0.winningTeam = 0 }
    refused("game over without the last round's results", from: finished) { $0.lastRound = nil }
    refused("a winner with the game still going", from: playing) { $0.winningTeam = 1 }
    refused("one side past the target with the game still going", from: later) { $0.scores = [$0.targetScore, 0] }

    // The last round's results are drawn straight from the payload.
    refused("results for one side too few", from: later) { $0.lastRound?.teams.removeLast() }
    refused("results for one side too many", from: later) { let extra = $0.lastRound!.teams[0]; $0.lastRound?.teams.append(extra) }
    refused("a results total that isn't the sum of its points", from: later) { $0.lastRound?.teams[0].total += 1 }
    refused("a round total above the running score", from: later) { $0.lastRound?.teams[0].scope += 30; $0.lastRound?.teams[0].total += 30 }
    refused("a card count at the edge of Int", from: later) { $0.lastRound?.teams[0].cards = .max }
    refused("results whose cards don't add up to the deck", from: later) { $0.lastRound?.teams[0].cards += 1 }
    refused("the seven of coins on both sides", from: later) {
        let teams = $0.lastRound!.teams.map { row -> ScopaTeamRound in
            var team = row
            team.hasSettebello = true
            team.settebello = 1
            team.total = team.carte + team.denari + 1 + team.primieraPoint + team.scope
            return team
        }
        $0.lastRound = ScopaRoundResult(teams: teams)
    }
    refused("a point for cards to both sides", from: later) {
        let teams = $0.lastRound!.teams.map { row -> ScopaTeamRound in
            var team = row
            team.total += 1 - team.carte
            team.carte = 1
            return team
        }
        $0.lastRound = ScopaRoundResult(teams: teams)
    }
    refused("a primiera no four cards add up to", from: later) { $0.lastRound?.teams[0].primiera = 500 }

    // What only shows up through JSON: the seat count, the phase, and a target the game was made with.
    check(recoded(fresh) { $0["playerCount"] = 5 }.map { !$0.isWellFormed } ?? true, "\(ctx): accepted five seats")
    check(recoded(fresh) { $0["playerCount"] = 1 }.map { !$0.isWellFormed } ?? true, "\(ctx): accepted one seat")
    check(recoded(fresh) { $0["playerCount"] = 2 }.map { !$0.isWellFormed } ?? true, "\(ctx): accepted a seat count the arrays don't have")
    check(recoded(fresh) { $0["phase"] = "dealing" } == nil, "\(ctx): a phase this version doesn't know decoded")
    check(recoded(fresh) { $0["targetScore"] = 7 }?.isWellFormed == true, "\(ctx): a game to 7 is refused")
    check(recoded(fresh) { $0["targetScore"] = 1_001 }.map { !$0.isWellFormed } ?? true, "\(ctx): accepted a target of 1001")
    check(recoded(fresh) { $0["hands"] = [[0, 1, 2], [3, 4, 5], [99, 6, 7]] } == nil, "\(ctx): a card that doesn't exist decoded")
}

/// Tables from real games, broken at random. Whatever still passes `isWellFormed` is then played on with random
/// legal decisions: a trap anywhere would take the whole harness down, and every table along the way must pass too.
private func mutationFuzz(games: Int) {
    var rng = HarnessRNG(state: 0xBAD5EED)
    var mutated = 0, undecodable = 0, accepted = 0, playedOn = 0, pastLimit = 0
    let nasty = [-1, 0, 1, 2, 3, 4, 5, 9, 10, 11, 12, 21, 22, 39, 40, 41, 99, 1000, 1001, 100_000, 100_001, Int.max, Int.min]
    let sampleGames = max(60, games / 5)

    for game in 0..<sampleGames {
        // A resting table from somewhere in a random game.
        let players = 2 + game % 3
        var table = ScopaTable.newGame(playerCount: players, seed: UInt64(game) &* 40_503 &+ 17, targetScore: game % 4 == 0 ? 5 : scopaTargetScore)
        let stopAfter = Int(rng.next() % 220)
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
            _ = broken.actor
            _ = broken.teamCount
            _ = broken.isLastPlayOfRound
            guard broken.isWellFormed else { continue }
            accepted += 1
            readEverything(broken)
            var decisions = 0
            while decisions < 120, let actor = broken.actor {
                do { _ = try broken.apply(randomDecision(broken, seat: actor, rng: &rng), by: actor) } catch {
                    check(false, "mutation fuzz: a well-formed table refused a legal decision (\(error))"); break
                }
                // A game altered to sit at the round limit runs past it and is refused from then on: nothing reads it.
                if broken.roundNumber > ScopaTable.roundLimit { pastLimit += 1; break }
                check(broken.isWellFormed, "mutation fuzz: playing on a well-formed table left one that isn't (\(summary(broken)))")
                readEverything(broken)
                decisions += 1
            }
            if !broken.isOver { check(broken.actor != nil, "mutation fuzz: a well-formed table waits on nobody") }
            playedOn += decisions
        }
    }
    print("well-formed: \(mutated) broken tables, \(undecodable) undecodable, \(accepted) still well formed and played on for \(playedOn) decisions (\(pastLimit) ran past the round limit)")
    check(accepted > 0 && accepted < mutated - undecodable, "mutation fuzz: accepted \(accepted) of \(mutated - undecodable) decodable tables")
}

private func summary(_ table: ScopaTable) -> String {
    "\(table.playerCount) seats, \(table.phase), round \(table.roundNumber), dealer \(table.dealer), to act \(table.currentSeat), scores \(table.scores) to \(table.targetScore), "
        + "hands \(table.hands.map(\.count)), table \(table.tableCards.count), stock \(table.stock.count), piles \(table.captured.map(\.count)), scope \(table.scope), "
        + "last capturer \(String(describing: table.lastCapturer)), winner \(String(describing: table.winningTeam)), "
        + "last round \(table.lastRound.map { $0.teams.map { "\($0.cards)c \($0.coins)d \($0.total)p" }.joined(separator: " / ") } ?? "none")"
}

/// What the views and the bubble read from a table, by seat and by team, the way they index it.
private func readEverything(_ table: ScopaTable) {
    var sum = 0
    for seat in 0..<table.seatCount {
        sum += table.hands[seat].count + table.captured[seat].count + table.scope[seat] + table.scores[table.team(of: seat)]
        for card in table.hands[seat] { sum += table.captureOptions(for: card).count }
    }
    for team in 0..<table.teamCount {
        sum += table.scores[team]
        if let round = table.lastRound { sum += round.teams[team].total + round.teams[team].cards }
    }
    if let winner = table.winningTeam { sum += table.scores[winner] }
    if let last = table.lastCapturer { sum += table.captured[last].count }
    check(sum >= 0, "reading a well-formed table overflowed")
}

private func randomDecision(_ table: ScopaTable, seat: Int, rng: inout HarnessRNG) -> ScopaDecision {
    let card = table.hands[seat].randomElement(using: &rng)!
    return ScopaDecision(card: card, captures: table.captureOptions(for: card).randomElement(using: &rng)!)
}

private func jsonObject(_ table: ScopaTable) -> [String: Any]? {
    guard let data = try? JSONEncoder().encode(table) else { return nil }
    return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
}

private func decodeTable(_ json: [String: Any]) -> ScopaTable? {
    guard let data = try? JSONSerialization.data(withJSONObject: json) else { return nil }
    return try? JSONDecoder().decode(ScopaTable.self, from: data)
}

/// `table` as JSON with `change` applied, decoded again; nil when it no longer decodes.
private func recoded(_ table: ScopaTable, _ change: (inout [String: Any]) -> Void) -> ScopaTable? {
    guard var json = jsonObject(table) else { return nil }
    change(&json)
    return decodeTable(json)
}

/// One random breakage: a counter set to an awkward number, an array resized, a card moved, copied or changed.
private func mutate(_ json: inout [String: Any], nasty: [Int], rng: inout HarnessRNG) {
    func pick<T>(_ items: [T]) -> T { items[Int(rng.next() % UInt64(items.count))] }
    let counters = ["playerCount", "roundNumber", "dealer", "currentSeat", "lastCapturer", "winningTeam", "targetScore"]
    let piles = ["hands", "captured"]
    switch rng.next() % 10 {
    case 0:
        json[pick(counters + ["seed"])] = abs(pick(nasty) % 1_000_000_007)
    case 1:
        json[pick(counters)] = pick(nasty)
    case 2:
        json["phase"] = pick(["playing", "roundOver", "gameOver"])
    case 3:
        let key = pick(["scores", "scope"])
        guard var values = json[key] as? [Int], !values.isEmpty else { return }
        values[Int(rng.next() % UInt64(values.count))] = pick(nasty)
        json[key] = values
    case 4:
        let key = pick(["scores", "scope", "hands", "captured", "tableCards", "stock"])
        guard var values = json[key] as? [Any], !values.isEmpty else { return }
        if rng.next() % 2 == 0 { values.removeLast() } else { values.append(values[0]) }
        json[key] = values
    case 5: // a card changes into another, possibly one that is already somewhere or isn't in the deck
        let key = pick(["tableCards", "stock"])
        guard var cards = json[key] as? [Int], !cards.isEmpty else { return }
        cards[Int(rng.next() % UInt64(cards.count))] = Int(rng.next() % 56) - 2
        json[key] = cards
    case 6: // a card moves between two seats' hands or piles
        let key = pick(piles)
        guard var zones = json[key] as? [[Int]], zones.count >= 2 else { return }
        let from = Int(rng.next() % UInt64(zones.count)), to = Int(rng.next() % UInt64(zones.count))
        guard !zones[from].isEmpty else { return }
        zones[to].append(zones[from].remove(at: Int(rng.next() % UInt64(zones[from].count))))
        json[key] = zones
    case 7: // a card moves from one zone to another: a play nobody made
        guard var table = json["tableCards"] as? [Int], var hands = json["hands"] as? [[Int]], !hands.isEmpty else { return }
        let seat = Int(rng.next() % UInt64(hands.count))
        if rng.next() % 2 == 0, !hands[seat].isEmpty {
            table.append(hands[seat].removeLast())
        } else if !table.isEmpty {
            hands[seat].append(table.removeLast())
        }
        json["tableCards"] = table
        json["hands"] = hands
    case 8: // the last round's results: gone, or a number in them changed
        guard var round = json["lastRound"] as? [String: Any], var teams = round["teams"] as? [[String: Any]], !teams.isEmpty else {
            json["lastRound"] = nil
            return
        }
        if rng.next() % 4 == 0 { json["lastRound"] = nil; return }
        let team = Int(rng.next() % UInt64(teams.count))
        teams[team][pick(["cards", "coins", "scope", "carte", "denari", "settebello", "primieraPoint", "total", "primiera"])] = pick(nasty)
        round["teams"] = rng.next() % 5 == 0 ? Array(teams.dropLast()) : teams
        json["lastRound"] = round
    default: // the whole stock dealt out, or taken back
        guard var stock = json["stock"] as? [Int], var captured = json["captured"] as? [[Int]], !captured.isEmpty else { return }
        if rng.next() % 2 == 0 {
            captured[0] += stock
            stock = []
        } else {
            stock += captured[0]
            captured[0] = []
        }
        json["stock"] = stock
        json["captured"] = captured
    }
}
