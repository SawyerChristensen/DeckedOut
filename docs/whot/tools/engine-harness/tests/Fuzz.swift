import Foundation

/// Fuzzes `gamesPerCount` games at each player count 2-5 with random-legal decisions, checking invariants (SPEC
/// §2.5) after every step, determinism, JSON round-trip equality, and replay equality for every turn.
func runFuzz(gamesPerCount: Int) {
    for playerCount in 2...5 {
        for game in 0..<gamesPerCount {
            runOneFuzzGame(playerCount: playerCount, seed: UInt64(playerCount) &* 1_000_003 &+ UInt64(game))
        }
    }
}

private func runOneFuzzGame(playerCount: Int, seed: UInt64) {
    let context = "fuzz p\(playerCount) seed \(seed)"
    var rng = HarnessRNG(state: seed ^ 0xD1B5_4A32_D192_ED03)
    var table = WhotTable.newGame(playerCount: playerCount, seed: seed)
    checkInvariants(table, "\(context): initial deal", final: true)

    let maxDecisions = 6000 // generous multiple of a real game's length; catches non-termination without masking long volleys
    var decisionCount = 0
    while table.phase == .playing, decisionCount < maxDecisions {
        decisionCount += 1
        guard let seat = table.actor else { break }
        let before = table

        let decision: WhotDecision
        let legal = table.legalPlays(forSeat: seat)
        if legal.isEmpty {
            check(table.mustDraw(forSeat: seat), "\(context): no legal plays but mustDraw is false")
            decision = .draw
        } else {
            let card = legal[Int(rng.next() % UInt64(legal.count))]
            let calledSuit: WhotSuit? = card.isWhot ? WhotSuit.allCases[Int(rng.next() % UInt64(WhotSuit.allCases.count))] : nil
            decision = .play(card: card, calledSuit: calledSuit)
        }

        // Every legal decision must succeed.
        let steps = apply(&table, decision, by: seat, "\(context) decision \(decisionCount)")
        check(!steps.isEmpty, "\(context): a legal decision produced no steps")
        for step in steps {
            checkInvariants(step.after, "\(context) decision \(decisionCount) step \(describe(step.event))", final: step.event == steps.last?.event)
        }
        checkInvariants(table, "\(context) decision \(decisionCount) final", final: true)

        // Determinism: replaying the same decision from the same starting table reaches the same result.
        var replayOne = before
        let replaySteps = try? replayOne.apply(decision, by: seat)
        check(replayOne == table, "\(context): re-applying the same decision from the same table diverged")
        check(replaySteps?.map { $0.event } == steps.map { $0.event }, "\(context): re-applying the same decision produced different events")

        // JSON round trip.
        if let data = try? JSONEncoder().encode(table), let decoded = try? JSONDecoder().decode(WhotTable.self, from: data) {
            check(decoded == table, "\(context): JSON round trip changed the table")
        } else {
            check(false, "\(context): JSON encode/decode failed")
        }

        // Replay from `before` with just this one decision reaches `table` and reports the same events.
        if let replayed = WhotTable.replay(from: before, decisions: [decision], by: seat, expecting: table) {
            check(replayed.map { $0.event } == steps.map { $0.event }, "\(context): WhotTable.replay events differ from the real steps")
        } else {
            check(false, "\(context): WhotTable.replay failed to reproduce a real turn")
        }
    }

    check(decisionCount < maxDecisions, "\(context): game didn't terminate within \(maxDecisions) decisions")
    if decisionCount < maxDecisions {
        checkInvariants(table, "\(context): final", final: true)
        check(table.phase == .gameOver, "\(context): loop ended without the game being over")
    }
}
