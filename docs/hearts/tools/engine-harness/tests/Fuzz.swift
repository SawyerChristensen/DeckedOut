import Foundation

/// Random legal games, checking every invariant after every step (SPEC §2.4), plus determinism, JSON round
/// trip of `HeartsTable`, and replay equality for every turn.
func runFuzz(gamesPerCount: Int) {
    var eventCounts: [String: Int] = [:]
    var winsAfter: [String: Int] = [:]
    var directions: [Int: Int] = [:]
    var totalHands = 0, maxHands = 0, totalDecisions = 0, turns = 0
    var shortGames = 0, shortHands = 0
    let encoder = JSONEncoder(), decoder = JSONDecoder()

    for game in 0..<gamesPerCount {
        let seed = UInt64(game) &* 2_654_435_761 &+ 1 // < 2^53, JSON-safe
        var rng = HarnessRNG(state: seed ^ 0xC0FFEE)
        // One game in five is a short one, so the target a table carries is what ends it.
        let target = game % 5 == 4 ? 50 : HeartsTable.standardTargetScore
        var table = HeartsTable.newGame(seed: seed, targetScore: target)
        let ctx = "fuzz seed=\(seed)"
        // One game in four has a greedy seat that passes and plays its highest cards, so moon shots happen.
        let greedySeat: Int? = game % 4 == 0 ? (game / 4) % 4 : nil
        checkInvariants(table, "\(ctx) deal")
        check(table.isWellFormed, "\(ctx): the deal isn't well formed")

        var history: [(HeartsDecision, Int)] = []
        var allSteps: [HeartsStep] = []
        var turnStart = table, turnSeat = table.actor ?? 0
        var turnDecisions: [HeartsDecision] = [], turnSteps: [HeartsStep] = []
        var turnNumber = 0
        var previousScores = table.scores, previousBroken = table.heartsBroken
        var handHasPlayed = false

        while let actor = table.actor {
            guard history.count < 10000, table.handNumber <= 200 else { check(false, "\(ctx): did not terminate"); break }
            let decision = pickDecision(table, seat: actor, greedy: actor == greedySeat, rng: &rng)
            let pre = table
            let steps: [HeartsStep]
            do { steps = try table.apply(decision, by: actor) } catch { check(false, "\(ctx): legal \(decision) threw \(error)"); break }

            check(!steps.isEmpty, "\(ctx): no steps")
            check(steps.last?.after == table, "\(ctx): last step's table != final table")
            // Every table a message can carry passes the payload's own check, or the game would be unreadable.
            check(table.isWellFormed, "\(ctx): the table after \(decision) by seat \(actor) isn't well formed")

            if case .play(let card) = decision {
                if !handHasPlayed { check(card == c("2C"), "\(ctx): a hand opened with \(name(card)), not the 2♣"); handHasPlayed = true }
                if pre.currentTrick.allSatisfy({ $0 == nil }), pre.trickNumber > 0, card.suit == .hearts {
                    check(pre.heartsBroken || pre.hands[actor].allSatisfy { $0.suit == .hearts }, "\(ctx): led an unbroken heart")
                }
                if pre.trickNumber == 0, HeartsTable.pointValue(of: card) > 0 {
                    check(pre.hands[actor].allSatisfy { HeartsTable.pointValue(of: $0) > 0 }, "\(ctx): dumped \(name(card)) on trick 0 unforced")
                }
                if card == c("QS") { check(pre.heartsBroken == steps[0].after.heartsBroken, "\(ctx): the Q♠ changed heartsBroken") }
            }

            var before = pre
            for step in steps {
                checkInvariants(step.after, "\(ctx) step \(describe(step.event))", event: step.event)
                eventCounts[kind(step.event), default: 0] += 1

                switch step.event {
                case .exchanged(let received):
                    checkExchange(before: before, after: step.after, received: received, ctx)
                    directions[before.handNumber % 4, default: 0] += 1
                case .handScored(let result):
                    check(result.points.reduce(0, +) == 26, "\(ctx): hand points \(result.points) don't sum to 26")
                    check(result.totalsAfter == step.after.scores, "\(ctx): totalsAfter != scores")
                    check(zip(previousScores, result.scoreDelta).map(+).elementsEqual(step.after.scores), "\(ctx): scoreDelta doesn't add up")
                    check(step.after.scores.indices.allSatisfy { step.after.scores[$0] >= previousScores[$0] }, "\(ctx): a score decreased")
                    let low = result.totalsAfter.min()!
                    check(result.isTieBreak == (result.totalsAfter.max()! >= target && result.totalsAfter.filter { $0 == low }.count > 1),
                          "\(ctx): isTieBreak \(result.isTieBreak) for totals \(result.totalsAfter)")
                    if let moon = result.moonShooter {
                        eventCounts["moon", default: 0] += 1
                        check(result.points[moon] == 26 && result.scoreDelta[moon] == 0
                              && (0..<4).filter({ $0 != moon }).allSatisfy { result.scoreDelta[$0] == 26 }, "\(ctx): bad moon result \(result)")
                    } else {
                        check(result.scoreDelta == result.points, "\(ctx): delta != points without a moon")
                    }
                default:
                    check(step.after.scores == previousScores, "\(ctx): scores changed on \(kind(step.event))")
                }
                // heartsBroken is only monotonic within a hand; `deal()` legitimately resets it on `newDeal`.
                if case .newDeal = step.event { handHasPlayed = false } else {
                    check(!previousBroken || step.after.heartsBroken, "\(ctx): heartsBroken reverted to false")
                }
                previousScores = step.after.scores
                previousBroken = step.after.heartsBroken
                before = step.after
            }
            if steps.count > 1, case .handScored(let result) = steps[steps.count - 2].event {
                if case .newDeal = steps.last!.event {
                    check(result.isTieBreak == (previousScores.max()! >= target), "\(ctx): dealt on at \(previousScores) with isTieBreak \(result.isTieBreak)")
                    if result.isTieBreak { eventCounts["tieForLowest", default: 0] += 1 }
                } else {
                    check(!result.isTieBreak && previousScores.max()! >= target, "\(ctx): the game ended at \(previousScores), target \(target)")
                }
            }
            if case .gameWon = steps.last!.event, steps.count > 1 { winsAfter[kind(steps[steps.count - 2].event), default: 0] += 1 }

            history.append((decision, actor))
            allSteps += steps
            turnDecisions.append(decision)
            turnSteps += steps

            if table.actor != turnSeat { // the turn ends: this is where a message would be sent
                turns += 1
                turnNumber += 1
                check(HeartsTable.replay(from: turnStart, decisions: turnDecisions, by: turnSeat, expecting: table) == turnSteps,
                      "\(ctx): replay of turn \(turnNumber) differs")
                if let data = try? encoder.encode(table), let decoded = try? decoder.decode(HeartsTable.self, from: data) {
                    check(decoded == table, "\(ctx): JSON round trip changed the table")
                } else {
                    check(false, "\(ctx): JSON round trip of the table failed")
                }
                turnStart = table
                turnDecisions = []
                turnSteps = []
                if let next = table.actor { turnSeat = next }
            }
        }
        check(table.phase == .gameOver, "\(ctx): game didn't finish")
        check(table.targetScore == target && table.scores.max()! >= target, "\(ctx): finished at \(table.scores) with target \(target)")
        if target == 50 { shortGames += 1; shortHands += table.handNumber + 1 }

        // Determinism: the same seed and decisions give the same steps and table.
        var again = HeartsTable.newGame(seed: seed, targetScore: target)
        var againSteps: [HeartsStep] = []
        for (decision, seat) in history { againSteps += (try? again.apply(decision, by: seat)) ?? [] }
        check(again == table && againSteps == allSteps, "\(ctx): not deterministic")

        totalHands += table.handNumber + 1
        maxHands = max(maxHands, table.handNumber + 1)
        totalDecisions += history.count
    }

    let games = Double(gamesPerCount)
    print(String(format: "fuzz: %d games, %.1f hands avg (max %d), %.0f decisions avg, %.1f messages avg",
                 gamesPerCount, Double(totalHands) / games, maxHands, Double(totalDecisions) / games, Double(turns) / games))
    if shortGames > 0 { print(String(format: "fuzz: %d of them to 50, %.1f hands avg", shortGames, Double(shortHands) / Double(shortGames))) }
    // SPEC §2.4 expects roughly 5-10 hands (allow up to 60) for real play; random play plus the greedy seat
    // isn't real play, so the only hard limit is the loop's own runaway cap above.
    check(maxHands <= 200, "fuzz: a game took \(maxHands) hands")
    print("fuzz event coverage: \(eventCounts.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))")
    print("fuzz exchanges by direction (0 left, 1 right, 2 across): \(directions.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))")
    print("fuzz wins by preceding event: \(winsAfter.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))")
    for required in ["moon", "passed", "exchanged", "play", "trickWon", "handScored", "newDeal", "gameWon"] {
        check((eventCounts[required] ?? 0) > 0, "fuzz never produced \(required)")
    }
    check(directions.keys.sorted() == [0, 1, 2], "fuzz exchanges by direction \(directions)")
    // gameWon can only ever directly follow handScored, never a pass or a play.
    check((winsAfter["handScored"] ?? 0) > 0, "fuzz never won right after handScored")
    check(winsAfter.keys.allSatisfy { $0 == "handScored" }, "fuzz won right after an unexpected event: \(winsAfter.keys)")
}

/// The exchange is a permutation: sizes and the multiset of cards are unchanged, and each seat received
/// exactly what its source passed (`before` is the snapshot with the last seat's pass recorded).
private func checkExchange(before: HeartsTable, after: HeartsTable, received: [[Card]], _ ctx: String) {
    check(after.hands.allSatisfy { $0.count == 13 }, "\(ctx): hand sizes after the exchange")
    check(sameCards(Array(before.hands.joined()), Array(after.hands.joined())), "\(ctx): the exchange changed the set of cards")
    check(received == after.receivedCards, "\(ctx): exchanged event disagrees with receivedCards")
    for seat in 0..<4 {
        guard let passed = before.passes[seat], let target = before.passTarget(fromSeat: seat) else {
            check(false, "\(ctx): a seat hadn't passed at the exchange"); continue
        }
        check(after.receivedCards[target] == passed, "\(ctx): seat \(target) didn't receive seat \(seat)'s pass")
        check(passed.allSatisfy { after.hands[target].contains($0) && !after.hands[seat].contains($0) }, "\(ctx): passed cards didn't move from \(seat) to \(target)")
    }
}

/// Uniform random legal decisions. A greedy seat passes and plays its highest cards instead (strength with
/// aces high), which is enough to shoot the moon now and then.
private func pickDecision(_ table: HeartsTable, seat: Int, greedy: Bool, rng: inout HarnessRNG) -> HeartsDecision {
    func strength(_ card: Card) -> Int { card.rank == .ace ? 14 : card.rank.rawValue + 1 }
    if table.phase == .passing {
        if greedy { return .pass(Array(table.hands[seat].sorted { strength($0) < strength($1) }.prefix(3))) } // keep the aces
        return .pass(Array(table.hands[seat].shuffled(using: &rng).prefix(3)))
    }
    let legal = table.legalPlays(forSeat: seat)
    if greedy { return .play(legal.max { strength($0) < strength($1) }!) }
    return .play(legal.randomElement(using: &rng)!)
}
