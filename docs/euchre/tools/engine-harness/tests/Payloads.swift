import Foundation

// A payload is JSON that anyone in the conversation can alter, and `EuchreTable` decodes whatever has the right
// types. `isWellFormed` (EuchreGameState.swift) is what stands between such a table and the engine's
// force-unwraps and the views' array indexing. Two things are checked here:
//   - named malformed tables, each one field away from a real one, are all refused;
//   - any altered table that is NOT refused can be played to the end with every derived value read on the way.
//     A trap anywhere stops the harness, which is the failure.

func runPayloadChecks(samples: [EuchreTable]) {
    namedMalformedTables()
    mutatedTables(samples)
}

private func namedMalformedTables() {
    let ctx = "malformed"
    let bidding = EuchreTable.newGame(seed: 11)
    check(bidding.isWellFormed, "\(ctx): a fresh deal is refused")

    var discard = bidding
    _ = try? discard.apply(.call(suit: bidding.upCard!.suit, alone: false), by: 1)
    check(discard.phase == .dealerDiscard && discard.isWellFormed, "\(ctx): a real discard table is refused")

    var playing = discard
    _ = try? playing.apply(.discard(playing.hands[0][0]), by: 0)
    check(playing.phase == .playing && playing.isWellFormed, "\(ctx): a real play table is refused")
    var midTrick = playing
    _ = try? midTrick.apply(.play(midTrick.legalPlays(forSeat: 1)[0]), by: 1)
    check(midTrick.isWellFormed && midTrick.currentTrick[1] != nil, "\(ctx): a real table inside a trick is refused")

    func refused(_ name: String, from base: EuchreTable, _ change: (inout EuchreTable) -> Void) {
        var table = base
        change(&table)
        check(!table.isWellFormed, "\(ctx): accepted a table with \(name)")
    }

    // Lengths: the engine and the views index these by seat or team.
    refused("three hands", from: bidding) { $0.hands.removeLast() }
    refused("five hands", from: bidding) { $0.hands.append([]) }
    refused("a three-slot trick", from: playing) { $0.currentTrick.removeLast() }
    refused("three trick counts", from: playing) { $0.tricksWon.removeLast() }
    refused("no scores", from: bidding) { $0.scores = [] }
    refused("three scores", from: bidding) { $0.scores.append(0) }

    // Ranges: seats, counters and scores.
    refused("dealer 4", from: bidding) { $0.dealer = 4 }
    refused("dealer -1", from: bidding) { $0.dealer = -1 }
    refused("trick leader 7", from: playing) { $0.trickLeader = 7 }
    refused("maker 9", from: playing) { $0.maker = 9 }
    refused("maker at the edge of Int", from: playing) { $0.maker = .max }
    refused("four passes", from: bidding) { $0.passesThisRound = 4 }
    refused("a negative pass count", from: bidding) { $0.passesThisRound = -1 }
    refused("a negative hand number", from: bidding) { $0.handNumber = -1 }
    refused("a hand number at the edge of Int", from: bidding) { $0.handNumber = .max }
    refused("a hand number at the limit", from: bidding) { $0.handNumber = EuchreTable.handLimit }
    refused("a trick count at the edge of Int", from: playing) { $0.tricksWon[0] = .max }
    refused("a negative trick count", from: playing) { $0.tricksWon[2] = -1 }
    refused("six tricks", from: playing) { $0.tricksWon = [2, 2, 1, 1] }
    refused("a negative score", from: bidding) { $0.scores[0] = -3 }
    refused("a score at the target with the game still going", from: bidding) { $0.scores[1] = $0.targetScore }
    refused("a score at the edge of Int", from: playing) { $0.scores[0] = .max }

    // Cards.
    refused("a card held twice", from: bidding) { $0.hands[1][0] = $0.hands[2][0] }
    refused("the up-card also in a hand", from: bidding) { $0.hands[3][4] = $0.upCard! }
    refused("a card that isn't in the Euchre deck", from: bidding) { $0.hands[0][0] = Card(suit: .hearts, rank: .two) }
    refused("a four-card hand while bidding", from: bidding) { $0.hands[2].removeLast() }
    refused("a seven-card hand", from: discard) { $0.hands[0].append($0.kitty[0]); $0.kitty.removeFirst() }
    refused("a five-card kitty", from: playing) { $0.kitty += [Card(suit: .spades, rank: .two)] }

    // What each phase needs.
    refused("no up-card while bidding", from: bidding) { $0.upCard = nil }
    refused("trump named while bidding", from: bidding) { $0.trump = .spades; $0.maker = 1 }
    refused("a trick won while bidding", from: bidding) { $0.tricksWon[1] = 1 }
    refused("a dealer with five cards to discard from", from: discard) { $0.kitty.append($0.hands[0].removeLast()) }
    refused("a discard without trump", from: discard) { $0.trump = nil }
    refused("a discard while the dealer sits out", from: discard) { $0.alone = true; $0.maker = 2 }
    refused("play without trump", from: playing) { $0.trump = nil }
    refused("play without a maker", from: playing) { $0.maker = nil }
    refused("a sitting-out seat leading", from: playing) { $0.alone = true; $0.maker = ($0.trickLeader + 2) % 4 }
    refused("a card on the table without the leader's", from: midTrick) { $0.currentTrick[1] = nil; $0.currentTrick[3] = $0.hands[3].removeLast() }
    refused("a hand one card short", from: playing) { $0.kitty.append($0.hands[2].removeLast()); $0.kitty.removeFirst() }
    refused("a finished trick left on the table", from: playing) {
        for seat in 0..<4 { $0.currentTrick[seat] = $0.hands[seat].removeLast() }
    }
    refused("five tricks won and the hand not scored", from: playing) { $0.tricksWon = [5, 0, 0, 0]; $0.hands = [[], [], [], []] }
    refused("a sitting-out seat's card on the table", from: midTrick) {
        $0.alone = true; $0.maker = 3 // seat 1, who led, now sits out
    }

    // The end of the game.
    refused("game over with no winner", from: bidding) { $0.phase = .gameOver }
    refused("winning team 2", from: bidding) { $0.phase = .gameOver; $0.winningTeam = 2; $0.scores = [10, 0] }
    refused("a winner under the target", from: bidding) { $0.phase = .gameOver; $0.winningTeam = 0; $0.scores = [9, 3] }
    refused("both teams at the target", from: bidding) { $0.phase = .gameOver; $0.winningTeam = 0; $0.scores = [10, 10] }
    refused("a winner with the game still going", from: bidding) { $0.winningTeam = 1 }

    // The target is a constant of the game, so it only shows up through JSON.
    for target in [0, -1, 1_001, Int.max] {
        check(recoded(bidding) { $0["targetScore"] = target }.map { !$0.isWellFormed } ?? true, "\(ctx): accepted target score \(target)")
    }
    check(recoded(bidding) { $0["targetScore"] = 5 }?.isWellFormed == true, "\(ctx): a game to 5 is refused")
    check(recoded(bidding) { $0.removeValue(forKey: "pickedUp") }?.isWellFormed == true, "\(ctx): a table with no picked-up card key is refused")

    // The last hand number a payload may carry is still a table the engine can deal on from: the count starts over,
    // so the deal after it is one every device accepts (a message with the number pushed that far is the only way there).
    var lastHand = bidding
    lastHand.handNumber = EuchreTable.handLimit - 1
    check(lastHand.isWellFormed, "\(ctx): the last hand number is refused")
    var thrownIn = lastHand
    for pass in 0..<8 { _ = try? thrownIn.apply(.pass, by: (lastHand.dealer + 1 + pass) % 4) }
    check(thrownIn.handNumber == 0 && thrownIn.dealer == (lastHand.dealer + 1) % 4 && thrownIn.phase == .biddingRound1 && thrownIn.isWellFormed,
          "\(ctx): the deal after the last hand number is hand \(thrownIn.handNumber), well-formed \(thrownIn.isWellFormed)")
}

/// `table` as JSON with `change` applied, decoded again; nil when it no longer decodes.
private func recoded(_ table: EuchreTable, _ change: (inout [String: Any]) -> Void) -> EuchreTable? {
    guard let data = try? JSONEncoder().encode(table),
          var object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
    change(&object)
    guard let altered = try? JSONSerialization.data(withJSONObject: object) else { return nil }
    return try? JSONDecoder().decode(EuchreTable.self, from: altered)
}

/// Alters real tables' JSON a few fields at a time. What still decodes and passes the shape check must play.
private func mutatedTables(_ samples: [EuchreTable]) {
    var rng = HarnessRNG(state: 0x5EED_F00D)
    var undecodable = 0, refused = 0, accepted = 0, unchanged = 0, decisions = 0
    func int(_ values: [Int]) -> Int { values.randomElement(using: &rng)! }
    func card() -> Int { Int.random(in: 0..<52, using: &rng) }

    for (index, sample) in samples.enumerated() {
        for round in 0..<6 {
            let altered = recoded(sample) { object in
                for _ in 0...(round % 3) {
                    switch Int.random(in: 0..<16, using: &rng) {
                    case 0: object["dealer"] = int([-1, 0, 1, 2, 3, 4, 99])
                    case 1: object["trickLeader"] = int([-1, 0, 1, 2, 3, 4, 1 << 40])
                    case 2: object["passesThisRound"] = int([-1, 0, 1, 2, 3, 4, 50])
                    case 3: object["handNumber"] = int([-1, 0, 1, 7, 90_000, 99_999, 100_000, Int.max])
                    case 4: object["targetScore"] = int([-1, 0, 1, 5, 10, 11, 1_001, Int.max])
                    case 5: object["maker"] = [NSNull(), -1, 0, 1, 2, 3, 4, Int.max].randomElement(using: &rng)!
                    case 6: object["winningTeam"] = [NSNull(), -1, 0, 1, 2].randomElement(using: &rng)!
                    case 7: object["trump"] = [NSNull(), 0, 1, 2, 3].randomElement(using: &rng)!
                    case 8: object["phase"] = ["biddingRound1", "biddingRound2", "dealerDiscard", "playing", "gameOver"].randomElement(using: &rng)!
                    case 9: object["alone"] = Bool.random(using: &rng)
                    case 10: object["upCard"] = Bool.random(using: &rng) ? NSNull() : card() as Any
                    case 11:
                        guard var scores = object["scores"] as? [Int] else { break }
                        if Int.random(in: 0..<5, using: &rng) == 0 { scores.removeLast() } else if !scores.isEmpty {
                            scores[Int.random(in: 0..<scores.count, using: &rng)] = int([-1, 0, 3, 4, 9, 10, 13, 14, Int.max])
                        }
                        object["scores"] = scores
                    case 12:
                        guard var tricks = object["tricksWon"] as? [Int] else { break }
                        if Int.random(in: 0..<5, using: &rng) == 0 { tricks.append(0) } else if !tricks.isEmpty {
                            tricks[Int.random(in: 0..<tricks.count, using: &rng)] = int([-1, 0, 1, 2, 4, 5, 6, Int.max])
                        }
                        object["tricksWon"] = tricks
                    case 13:
                        guard var trick = object["currentTrick"] as? [Any] else { break }
                        if Int.random(in: 0..<5, using: &rng) == 0 { trick.removeLast() } else if !trick.isEmpty {
                            trick[Int.random(in: 0..<trick.count, using: &rng)] = Bool.random(using: &rng) ? NSNull() : card() as Any
                        }
                        object["currentTrick"] = trick
                    case 14:
                        guard var hands = object["hands"] as? [[Int]], !hands.isEmpty else { break }
                        let seat = Int.random(in: 0..<hands.count, using: &rng)
                        switch Int.random(in: 0..<5, using: &rng) {
                        case 0: hands.remove(at: seat)
                        case 1: hands[seat].append(card())
                        case 2: if !hands[seat].isEmpty { hands[seat].removeLast() }
                        case 3: if !hands[seat].isEmpty { hands[(seat + 1) % hands.count].append(hands[seat].removeLast()) }
                        default: if !hands[seat].isEmpty { hands[seat][0] = card() }
                        }
                        object["hands"] = hands
                    default:
                        guard var kitty = object["kitty"] as? [Int] else { break }
                        if Bool.random(using: &rng) { kitty.append(card()) } else if !kitty.isEmpty { kitty.removeLast() }
                        object["kitty"] = kitty
                    }
                }
            }
            guard let table = altered else { undecodable += 1; continue }
            guard table.isWellFormed else { refused += 1; continue }
            if table == sample { unchanged += 1 } else { accepted += 1 }
            decisions += playOut(table, "mutated table \(index).\(round)", rng: &rng)
        }
    }
    print("payloads: \(samples.count) real tables altered 6 ways each: \(undecodable) no longer decode, \(refused) refused by the shape check, \(accepted) accepted and played on (\(decisions) decisions), \(unchanged) left as they were")
    check(refused > samples.count && accepted > samples.count / 4, "payloads: the alterations didn't exercise both sides of the shape check")
}

/// Plays a table on with random legal decisions, reading everything the engine and the views derive from it.
/// Returns how many decisions it took. A well-formed table must always have a move, and stay well-formed.
private func playOut(_ start: EuchreTable, _ ctx: String, rng: inout HarnessRNG) -> Int {
    var table = start
    var decisions = 0
    while let actor = table.actor, decisions < 1500 {
        readEverything(table)
        let decision: EuchreDecision
        switch table.phase {
        case .biddingRound1, .biddingRound2:
            let calls = table.legalCalls(forSeat: actor)
            guard let suit = calls.randomElement(using: &rng) else { check(false, "\(ctx): bidder \(actor) has no legal call"); return decisions }
            decision = Bool.random(using: &rng) ? .pass : .call(suit: suit, alone: Int.random(in: 0..<4, using: &rng) == 0)
        case .dealerDiscard:
            guard let card = table.hands[actor].randomElement(using: &rng) else { check(false, "\(ctx): the dealer has nothing to discard"); return decisions }
            decision = .discard(card)
        case .playing, .gameOver:
            guard let card = table.legalPlays(forSeat: actor).randomElement(using: &rng) else { check(false, "\(ctx): seat \(actor) has no legal play"); return decisions }
            decision = .play(card)
        }
        do { _ = try table.apply(decision, by: actor) } catch { check(false, "\(ctx): legal \(decision) threw \(error)"); return decisions }
        check(table.isWellFormed, "\(ctx): \(decision) led from a well-formed table to a malformed one")
        decisions += 1
    }
    readEverything(table)
    check(table.phase == .gameOver || decisions == 1500, "\(ctx): nobody to act and the game isn't over")
    return decisions
}

private func readEverything(_ table: EuchreTable) {
    var sink = 0
    sink += table.trickNumber + table.trickSize + (table.sitOut ?? 0) + (table.ledSuit?.rawValue ?? 0)
    for seat in -1...4 { sink += table.legalPlays(forSeat: seat).count + table.legalCalls(forSeat: seat).count }
    for seat in 0..<4 { sink += table.hands[seat].count + (table.currentTrick[seat]?.id ?? 0) + table.tricksWon[seat] }
    for team in 0..<2 { sink += table.scores[team] + table.tricksWon[team] + table.tricksWon[team + 2] }
    if let winner = table.winningTeam { sink += table.scores[winner] - table.scores[1 - winner] }
    check(sink > .min, "unreachable")
}
