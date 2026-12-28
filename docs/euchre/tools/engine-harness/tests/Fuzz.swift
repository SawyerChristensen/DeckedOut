import Foundation

/// Random legal games, checking every invariant after every step (SPEC §2.4), plus determinism, JSON round
/// trip of `EuchreTable`, replay equality for every turn, the payload's shape check on every table a message
/// would carry, and the engine's trick/follow rules against an independent implementation. Each game picks a
/// bidding temperament so throw-ins, alone hands and quick calls all show up. `targetScore` is the score the
/// games are played to; `samples` collects some of the tables a message would carry.
func runFuzz(gamesPerCount: Int, targetScore: Int = EuchreTable.winningScore, samples: inout [EuchreTable]) {
    var eventCounts: [String: Int] = [:]
    var totalHands = 0, maxHands = 0, totalDecisions = 0, turns = 0
    let encoder = JSONEncoder(), decoder = JSONDecoder()

    for game in 0..<gamesPerCount {
        let seed = UInt64(game) &* 2_654_435_761 &+ 1 // < 2^53, JSON-safe
        var rng = HarnessRNG(state: seed ^ 0xC0FFEE)
        let temperament = Temperament.allCases[game % Temperament.allCases.count]
        var table = EuchreTable.newGame(seed: seed, targetScore: targetScore)
        let ctx = "fuzz to \(targetScore) seed=\(seed)"
        check(table.isWellFormed, "\(ctx): the first deal isn't a well-formed payload table")
        checkInvariants(table, "\(ctx) deal")

        var history: [(EuchreDecision, Int)] = []
        var allSteps: [EuchreStep] = []
        var turnStart = table, turnSeat = table.actor ?? 0
        var turnDecisions: [EuchreDecision] = [], turnSteps: [EuchreStep] = []
        var turnNumber = 0
        var previousScores = table.scores

        while let actor = table.actor {
            guard history.count < 10000, table.handNumber <= 200 else { check(false, "\(ctx): did not terminate"); break }
            let decision = pickDecision(table, seat: actor, temperament: temperament, rng: &rng)
            let before = table
            let steps: [EuchreStep]
            do { steps = try table.apply(decision, by: actor) } catch { check(false, "\(ctx): legal \(decision) threw \(error)"); break }

            check(!steps.isEmpty, "\(ctx): no steps")
            check(steps.last?.after == table, "\(ctx): last step's table != final table")
            check(table.isWellFormed, "\(ctx): the table after \(decision) isn't a well-formed payload table (\(table.phase))")
            checkDecision(decision, by: actor, from: before, steps: steps, ctx: ctx, counts: &eventCounts)

            for step in steps {
                checkInvariants(step.after, "\(ctx) step \(describe(step.event))", event: step.event)
                eventCounts[kind(step.event), default: 0] += 1
                if case .handScored = step.event {} else {
                    check(step.after.scores == previousScores, "\(ctx): scores changed on \(kind(step.event))")
                }
                previousScores = step.after.scores
            }
            if case .gameWon = steps.last!.event, steps.count > 1 { eventCounts["wonAfter_\(kind(steps[steps.count - 2].event))", default: 0] += 1 }

            history.append((decision, actor))
            allSteps += steps
            turnDecisions.append(decision)
            turnSteps += steps

            if table.actor != turnSeat { // the turn ends: this is where a message would be sent
                turns += 1
                turnNumber += 1
                check(EuchreTable.replay(from: turnStart, decisions: turnDecisions, by: turnSeat, expecting: table) == turnSteps,
                      "\(ctx): replay of turn \(turnNumber) differs")
                if let data = try? encoder.encode(table), let decoded = try? decoder.decode(EuchreTable.self, from: data) {
                    check(decoded == table, "\(ctx): JSON round trip changed the table")
                } else {
                    check(false, "\(ctx): JSON round trip of the table failed")
                }
                if turns % 23 == 0, samples.count < 4000 { samples.append(table) }
                turnStart = table
                turnDecisions = []
                turnSteps = []
                if let next = table.actor { turnSeat = next }
            }
        }
        check(table.phase == .gameOver, "\(ctx): game didn't finish")

        // Determinism: the same seed and decisions give the same steps and table.
        var again = EuchreTable.newGame(seed: seed, targetScore: targetScore)
        var againSteps: [EuchreStep] = []
        for (decision, seat) in history { againSteps += (try? again.apply(decision, by: seat)) ?? [] }
        check(again == table && againSteps == allSteps, "\(ctx): not deterministic")

        totalHands += table.handNumber + 1
        maxHands = max(maxHands, table.handNumber + 1)
        totalDecisions += history.count
    }

    let games = Double(gamesPerCount)
    print(String(format: "fuzz to %d: %d games, %.1f hands avg (max %d), %.0f decisions avg, %.1f messages avg",
                 targetScore, gamesPerCount, Double(totalHands) / games, maxHands, Double(totalDecisions) / games, Double(turns) / games))
    // SPEC §2.4 allows up to 80 hands for random play (10 points at ~1-2 a hand); a game past that has stalled.
    check(maxHands <= 80, "fuzz: a game took \(maxHands) hands")
    guard targetScore == EuchreTable.winningScore else { return } // the coverage below is asked of the standard game
    print("fuzz event coverage: \(eventCounts.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))")
    for required in ["passed", "called", "upCardTurnedDown", "pickedUp", "discarded", "thrownIn", "play", "trickWon",
                     "handScored", "newDeal", "gameWon", "call1", "call2", "callAlone", "dealerSitsOut", "euchre", "made", "march", "loneMarch", "loneMade"] {
        check((eventCounts[required] ?? 0) > 0, "fuzz never produced \(required)")
    }
    // gameWon can only ever directly follow handScored.
    check(eventCounts.keys.filter { $0.hasPrefix("wonAfter_") }.allSatisfy { $0 == "wonAfter_handScored" }, "fuzz won right after an unexpected event")
}

/// How eagerly a game's bidders call and go alone; the low-`pass` ones make throw-ins routine.
private enum Temperament: CaseIterable {
    case timid, balanced, bold

    var passChance: Double {
        switch self {
        case .timid: return 0.93
        case .balanced: return 0.6
        case .bold: return 0.2
        }
    }
}

private func pickDecision(_ table: EuchreTable, seat: Int, temperament: Temperament, rng: inout HarnessRNG) -> EuchreDecision {
    func chance(_ p: Double) -> Bool { Double.random(in: 0..<1, using: &rng) < p }
    switch table.phase {
    case .biddingRound1, .biddingRound2:
        if chance(temperament.passChance) { return .pass }
        return .call(suit: table.legalCalls(forSeat: seat).randomElement(using: &rng)!, alone: chance(0.3))
    case .dealerDiscard:
        return .discard(table.hands[seat].randomElement(using: &rng)!)
    default:
        return .play(table.legalPlays(forSeat: seat).randomElement(using: &rng)!)
    }
}

/// Checks one decision's steps against `before` and tallies what kinds of hands the fuzz has seen.
private func checkDecision(_ decision: EuchreDecision, by seat: Int, from before: EuchreTable, steps: [EuchreStep], ctx: String,
                           counts: inout [String: Int]) {
    for step in steps {
        switch step.event {
        case .called(_, _, let alone, let round):
            counts["call\(round)", default: 0] += 1
            if alone { counts["callAlone", default: 0] += 1 }
            if alone && step.after.sitOut == step.after.dealer && round == 1 { counts["dealerSitsOut", default: 0] += 1 }
        case .pickedUp(let s, let card):
            check(s == before.dealer && before.upCard == card && step.after.pickedUp == card && step.after.hands[s].contains(card),
                  "\(ctx): pickup of \(name(card)) by seat \(s) isn't the dealer taking the up-card on record")
        case .played(let s, _):
            check(s != step.after.sitOut, "\(ctx): the sitting-out seat played")
            check(step.after.pickedUp == before.pickedUp, "\(ctx): the record of the picked-up card changed during the play")
        case .newDeal(let dealer):
            check(step.after.pickedUp == nil, "\(ctx): a new deal kept the last hand's picked-up card")
            check(dealer == (before.dealer + 1) % 4 && step.after.handNumber == before.handNumber + 1,
                  "\(ctx): newDeal dealer \(dealer) after dealer \(before.dealer), hand \(before.handNumber) → \(step.after.handNumber)")
        case .trickWon(let winner, let cards):
            let trump = step.after.trump!
            check(cards.compactMap { $0 }.count == step.after.trickSize, "\(ctx): trick has \(cards.compactMap { $0 }.count) cards, size \(step.after.trickSize)")
            if let out = step.after.sitOut { check(cards[out] == nil, "\(ctx): sitting-out slot filled") }
            let led = referenceEffectiveSuit(cards[before.trickLeader]!, trump: trump)
            check(referenceWinner(trick: cards, trump: trump, led: led) == winner, "\(ctx): trick winner \(winner) disagrees with the reference")
        case .handScored(let r):
            let team = r.scoringTeam
            check(step.after.scores[1 - team] == before.scores[1 - team], "\(ctx): the other team's score moved")
            check(step.after.scores[team] == before.scores[team] + r.points, "\(ctx): score moved by \(step.after.scores[team] - before.scores[team]), result says \(r.points)")
            check(r.euchred == (r.makerTricks < 3) && r.makerTricks + r.defenderTricks == 5, "\(ctx): result \(r)")
            check(r.euchred ? (r.points == 2 && team != r.maker % 2)
                            : (team == r.maker % 2 && (r.makerTricks < 5 ? r.points == 1 : r.points == (r.alone ? 4 : 2))), "\(ctx): points \(r)")
            if r.euchred { counts["euchre", default: 0] += 1 }
            else if r.makerTricks == 5 { counts[r.alone ? "loneMarch" : "march", default: 0] += 1 }
            else { counts[r.alone ? "loneMade" : "made", default: 0] += 1 }
        default: break
        }
    }
    // The legal-play rule agrees with an independent read of the rules.
    if case .play = decision, let trump = before.trump, let led = before.currentTrick[before.trickLeader] {
        let ledSuit = referenceEffectiveSuit(led, trump: trump)
        let hand = before.hands[seat]
        let following = hand.filter { referenceEffectiveSuit($0, trump: trump) == ledSuit }
        let expected = before.currentTrick.allSatisfy({ $0 == nil }) || following.isEmpty ? hand : following
        check(sameCards(before.legalPlays(forSeat: seat), expected), "\(ctx): legal plays disagree with the reference for seat \(seat)")
    }
}
