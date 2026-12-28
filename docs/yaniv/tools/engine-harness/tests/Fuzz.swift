import Foundation

/// Random legal games over 2-5 players, checking every invariant after every step (SPEC §2.5), plus determinism,
/// JSON round trip of `YanivTable`, replay equality for every turn, and rejection of random illegal decisions. Two
/// styles: uniformly random legal decisions, and a greedy strategy that sheds the biggest/costliest combo each turn
/// and calls Yaniv the moment it's legal, so calls (and eliminations) actually occur rather than just endless
/// discard-and-draw. Every fourth game is played to other rules (a call at 7, out over 100, and nobody winning
/// when everyone goes over together), so the rules a table carries are exercised and not only the standard ones.
func runFuzz(gamesPerCount: Int) {
    let variant = YanivRules(callLimit: 7, eliminationScore: 100, lowestBustWins: false)
    var allBustGames = 0, noWinnerGames = 0, halvings = 0
    var eventCounts: [String: Int] = [:]
    var totals: [String: (games: Int, rounds: Int, decisions: Int, maxRounds: Int, calls: Int, asafs: Int)] = [:]
    var illegalTried = 0
    let roundCap = 400
    let encoder = JSONEncoder(), decoder = JSONDecoder()

    for greedy in [false, true] {
        for players in 2...5 {
            let label = "\(greedy ? "greedy" : "random") \(players)p"
            for game in 0..<gamesPerCount {
                let seed = UInt64(game) &* 2_654_435_761 &+ UInt64(players) &* 1_000_003 &+ (greedy ? 77 : 0) // < 2^53, JSON-safe
                var rng = HarnessRNG(state: seed ^ 0xC0FFEE)
                let rules = game % 4 == 3 ? variant : YanivRules.standard
                var table = YanivTable.newGame(playerCount: players, seed: seed, rules: rules)
                let ctx = "fuzz \(label) seed=\(seed)"
                checkInvariants(table, "\(ctx) deal", final: true)

                var history: [(YanivDecision, Int)] = []
                var allSteps: [YanivStep] = []
                var calls = 0, asafs = 0
                var turns = 0

                while let actor = table.actor {
                    guard table.roundNumber < roundCap else { break }
                    let choice = pickDecision(table, seat: actor, greedy: greedy, rng: &rng)
                    let pre = table
                    check(pre.activeSeats[actor], "\(ctx): actor \(actor) isn't active")

                    illegalTried += tryIllegal(pre, seat: actor, rng: &rng, ctx)

                    let steps: [YanivStep]
                    do { steps = try table.apply(choice, by: actor) } catch {
                        check(false, "\(ctx): legal \(describe(choice)) threw \(error)"); break
                    }
                    check(!steps.isEmpty, "\(ctx): no steps")
                    check(steps.last?.after == table, "\(ctx): last step's table != final table")

                    var before = pre
                    for (index, step) in steps.enumerated() {
                        eventCounts[kind(step.event), default: 0] += 1
                        switch step.event {
                        case .discarded(let seat, let cards):
                            check(seat == actor && sameCards(cards, choice.discard), "\(ctx): discarded event mismatch")
                            check(cards == YanivTable.laidOrder(of: choice.discard) && step.after.lastPlay == cards, "\(ctx): the pile holds \(names(step.after.lastPlay)) for a discard of \(names(choice.discard))")
                            check(step.after.hands[seat].count == before.hands[seat].count - cards.count, "\(ctx): discard bookkeeping")
                            check(step.after.lastPlaySeat == seat, "\(ctx): the play on the pile is credited to seat \(String(describing: step.after.lastPlaySeat))")
                        case .drew(let seat, let source, _):
                            check(seat == actor && source == choice.source, "\(ctx): drew event mismatch")
                            check(step.after.hands[seat].count == before.hands[seat].count + 1, "\(ctx): draw bookkeeping")
                        case .stockReshuffled:
                            check(before.stock.isEmpty, "\(ctx): reshuffled without an empty stock")
                        case .roundScored(let result):
                            calls += 1
                            if result.isAsaf { asafs += 1 }
                            halvings += result.halved.count
                            checkRoundScoring(result, before: before, after: step.after, ctx)
                        case .roundBegan(let round, let seat):
                            check(round == step.after.roundNumber && seat == step.after.currentSeat, "\(ctx): roundBegan bookkeeping")
                            check(step.after.hands.indices.allSatisfy { step.after.activeSeats[$0] ? step.after.hands[$0].count == 5 : step.after.hands[$0].isEmpty },
                                  "\(ctx): fresh deal sizes \(step.after.hands.map(\.count))")
                            check(step.after.discardPile.count == 1 && step.after.lastPlayCount == 1 && step.after.lastPlaySeat == nil, "\(ctx): fresh discard pile")
                        case .gameOver(let winner):
                            check(step.after.winningSeat == winner && step.after.phase == .gameOver, "\(ctx): gameOver bookkeeping")
                        }
                        checkInvariants(step.after, "\(ctx) step \(describe(step.event))", final: index == steps.count - 1)
                        before = step.after
                    }

                    history.append((choice, actor))
                    allSteps += steps
                    turns += 1
                    check(YanivTable.replay(from: pre, decisions: [choice], by: actor, expecting: table) == steps, "\(ctx): replay of turn \(turns) differs")
                    if let data = try? encoder.encode(table), let decoded = try? decoder.decode(YanivTable.self, from: data) {
                        check(decoded == table, "\(ctx): JSON round trip changed the table")
                    } else {
                        check(false, "\(ctx): JSON round trip of the table failed")
                    }
                }

                let capped = table.phase != .gameOver
                check(!capped, "\(ctx): game did not finish within \(roundCap) rounds")
                if !capped {
                    if table.activeSeats.allSatisfy({ !$0 }) || table.scores.allSatisfy({ $0 > rules.eliminationScore }) { allBustGames += 1 }
                    check(rules.lowestBustWins ? table.winningSeat != nil : true, "\(ctx): no winner although the lowest score wins")
                    if table.winningSeat == nil { noWinnerGames += 1 }
                    var again = YanivTable.newGame(playerCount: players, seed: seed, rules: rules)
                    var againSteps: [YanivStep] = []
                    for (choice, seat) in history { againSteps += (try? again.apply(choice, by: seat)) ?? [] }
                    check(again == table && againSteps == allSteps, "\(ctx): not deterministic")
                    let survivors = (0..<players).filter { table.activeSeats[$0] }
                    check(survivors.count <= 1 && table.winningSeat == survivors.first, "\(ctx): finished with survivors \(survivors), winner \(String(describing: table.winningSeat))")
                }
                var total = totals[label] ?? (0, 0, 0, 0, 0, 0)
                total.games += 1
                total.rounds += table.roundNumber
                total.decisions += history.count
                total.maxRounds = max(total.maxRounds, table.roundNumber)
                total.calls += calls
                total.asafs += asafs
                totals[label] = total
            }
        }
    }

    for label in totals.keys.sorted() {
        let t = totals[label]!
        print(String(format: "fuzz %@: %d games, %.1f rounds avg (max %d), %.0f messages avg, %.2f calls/game, %.2f asafs/game",
                     label, t.games, Double(t.rounds) / Double(t.games), t.maxRounds, Double(t.decisions) / Double(t.games),
                     Double(t.calls) / Double(t.games), Double(t.asafs) / Double(t.games)))
    }
    print("fuzz: \(halvings) scores halved, \(allBustGames) games ended with every seat over the limit, \(noWinnerGames) of them without a winner (the other rules)")
    check(halvings > 0, "fuzz never halved a score")
    print("fuzz event coverage: \(eventCounts.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", ")); \(illegalTried) illegal decisions rejected")
    for required in ["discarded", "drew", "roundScored", "roundBegan", "gameOver", "stockReshuffled"] {
        check((eventCounts[required] ?? 0) > 0, "fuzz never produced \(required)")
    }
}

/// SPEC §2.5 scoring invariants for one scored round.
private func checkRoundScoring(_ result: YanivRoundResult, before: YanivTable, after: YanivTable, _ ctx: String) {
    let activeBefore = (0..<before.playerCount).filter { before.activeSeats[$0] }
    check(result.handTotals.indices.allSatisfy { i in activeBefore.contains(i) == (result.handTotals[i] != nil) },
          "\(ctx): handTotals active/inactive mismatch")
    check(result.deltas.indices.allSatisfy { i in activeBefore.contains(i) == (result.deltas[i] != nil) },
          "\(ctx): deltas active/inactive mismatch")
    check(result.scoresAfter == after.scores, "\(ctx): scoresAfter vs after.scores")
    let rules = before.rules
    for i in activeBefore {
        // A score is halved only by points that land it exactly on a halving score, and a seat is out only over the limit.
        let delta = result.deltas[i] ?? 0
        let raw = before.scores[i] + delta
        let isHalved = delta > 0 && rules.halvingScores.contains(raw)
        check(result.halved.contains(i) == isHalved, "\(ctx): seat \(i) halved \(result.halved.contains(i)) at \(before.scores[i]) + \(delta)")
        check(result.scoresAfter[i] == (isHalved ? raw / 2 : raw), "\(ctx): running total for seat \(i) doesn't reconcile: \(before.scores[i]) + \(delta) → \(result.scoresAfter[i])")
        let wentOver = !isHalved && raw > rules.eliminationScore
        if wentOver && after.activeSeats[i] {
            check(rules.lowestBustWins && activeBefore.allSatisfy { $0 == i || !after.activeSeats[$0] }, "\(ctx): seat \(i) is over the limit and still in")
            check(!result.newlyEliminated.contains(i), "\(ctx): the seat that won on the lowest score is listed as eliminated")
        } else {
            check(result.newlyEliminated.contains(i) == wentOver, "\(ctx): seat \(i) eliminated \(result.newlyEliminated.contains(i)) at \(raw)")
            check(after.activeSeats[i] == !wentOver, "\(ctx): seat \(i) active \(after.activeSeats[i]) at \(raw)")
        }
    }
    check(result.halved == result.halved.sorted() && result.newlyEliminated == result.newlyEliminated.sorted(), "\(ctx): seats out of order")
    let callerBeatsEveryone = activeBefore.allSatisfy { $0 == result.callerSeat || result.handTotals[$0]! > result.handTotals[result.callerSeat]! }
    check(result.isAsaf == !callerBeatsEveryone, "\(ctx): isAsaf \(result.isAsaf) vs computed \(!callerBeatsEveryone)")
    for i in activeBefore where i != result.callerSeat {
        check(result.deltas[i] == result.handTotals[i], "\(ctx): non-caller \(i) delta should equal its own total")
    }
    check(result.deltas[result.callerSeat] == (result.isAsaf ? result.handTotals[result.callerSeat]! + 30 : 0), "\(ctx): caller delta")
    for i in result.newlyEliminated {
        // Hands only clear once `newRound()` runs (SPEC §2.5); when this same call ends the game instead, the
        // eliminated seat's cards are simply never touched again.
        check(!after.activeSeats[i], "\(ctx): newly eliminated seat \(i) not actually eliminated")
    }
}

/// Every valid combo (by id-subset) of a hand of at most 5 cards — cheap since Yaniv hands never grow past the deal.
private func legalCombos(_ hand: [YanivCard]) -> [[YanivCard]] {
    var result: [[YanivCard]] = []
    let n = hand.count
    for mask in 1..<(1 << n) {
        var subset: [YanivCard] = []
        for i in 0..<n where mask & (1 << i) != 0 { subset.append(hand[i]) }
        if YanivTable.isValidCombo(subset) { result.append(subset) }
    }
    return result
}

/// A decision built from the engine's own legal combos: random, or (greedy) the biggest/costliest combo available,
/// calling Yaniv the moment it's legal and picking up a cheap end over the stock when one's on offer.
private func pickDecision(_ table: YanivTable, seat: Int, greedy: Bool, rng: inout HarnessRNG) -> YanivDecision {
    if table.canCallYaniv(forSeat: seat), (greedy || Bool.random(using: &rng)) {
        return .callYaniv
    }
    let combos = legalCombos(table.hands[seat])
    check(!combos.isEmpty, "a hand has no legal combo")
    let combo: [YanivCard]
    if greedy {
        combo = combos.max { lhs, rhs in
            let lv = (lhs.count, lhs.reduce(0) { $0 + $1.pointValue })
            let rv = (rhs.count, rhs.reduce(0) { $0 + $1.pointValue })
            return lv.0 != rv.0 ? lv.0 < rv.0 : lv.1 < rv.1
        }!
    } else {
        // Picked in any order, as a player taps them: a run still lies in rank order, a set as picked.
        combo = combos.randomElement(using: &rng)!.shuffled(using: &rng)
    }
    let previousPlay = table.lastPlay
    let source: YanivDrawSource
    if greedy {
        let cheapest = [(YanivDrawSource.pickupFirst, previousPlay.first!.pointValue), (.pickupLast, previousPlay.last!.pointValue)]
            .min { $0.1 < $1.1 }!
        source = cheapest.1 <= 2 ? cheapest.0 : .stock
    } else {
        source = [.stock, .pickupFirst, .pickupLast].randomElement(using: &rng)!
    }
    return .discardAndDraw(discard: combo, source: source)
}

/// Tries a few decisions that must be illegal from `table`; returns how many were tried.
private func tryIllegal(_ table: YanivTable, seat: Int, rng: inout HarnessRNG, _ ctx: String) -> Int {
    var tried = 0
    if let wrongSeat = (0..<table.playerCount).first(where: { $0 != seat && table.activeSeats[$0] }) {
        expectThrow(table, .callYaniv, by: wrongSeat, .notYourTurn, "\(ctx): wrong seat")
        tried += 1
    }
    if let stranger = YanivCard.canonicalDeck.first(where: { candidate in !table.hands[seat].contains { $0.id == candidate.id } }) {
        expectThrow(table, .discardAndDraw(discard: [stranger], source: .stock), by: seat, .cardsNotInHand, "\(ctx): a card not in hand")
        tried += 1
    }
    if table.hands[seat].count >= 2 {
        let pair = [table.hands[seat][0], table.hands[seat][1]]
        if !YanivTable.isValidCombo(pair) {
            expectThrow(table, .discardAndDraw(discard: pair, source: .stock), by: seat, .invalidCombo, "\(ctx): invalid 2-card combo")
            tried += 1
        }
    }
    if !table.canCallYaniv(forSeat: seat) {
        expectThrow(table, .callYaniv, by: seat, .notLowEnoughToCall, "\(ctx): call while over the threshold")
        tried += 1
    }
    return tried
}
