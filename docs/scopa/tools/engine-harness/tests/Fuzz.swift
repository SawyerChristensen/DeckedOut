import Foundation

/// Random legal games over 2-4 players, checking every invariant after every step (SPEC §2.4), plus determinism,
/// JSON round trip of `ScopaTable`, replay equality for every turn, and rejection of random illegal decisions. Two
/// styles: uniformly random legal decisions, and a bias toward the biggest capture available.
func runFuzz(gamesPerCount: Int) {
    var eventCounts: [String: Int] = [:]
    var totals: [String: (games: Int, rounds: Int, decisions: Int, maxRounds: Int, scopas: Int)] = [:]
    var illegalTried = 0
    let roundCap = 200
    let encoder = JSONEncoder(), decoder = JSONDecoder()

    for greedy in [false, true] {
        for players in 2...4 {
            let label = "\(greedy ? "greedy" : "random") \(players)p"
            for game in 0..<gamesPerCount {
                let seed = UInt64(game) &* 2_654_435_761 &+ UInt64(players) &* 1_000_003 &+ (greedy ? 77 : 0) // < 2^53, JSON-safe
                var rng = HarnessRNG(state: seed ^ 0xC0FFEE)
                let target = [scopaTargetScore, scopaTargetScore, 7, 21][game % 4] // the table carries its own target
                var table = ScopaTable.newGame(playerCount: players, seed: seed, targetScore: target)
                let ctx = "fuzz \(label) seed=\(seed) to \(target)"
                checkInvariants(table, "\(ctx) deal", final: true)
                check(table.isWellFormed, "\(ctx): the deal isn't well formed")

                var history: [(ScopaDecision, Int)] = []
                var allSteps: [ScopaStep] = []
                var playsThisRound = 0
                var scopas = 0
                var turns = 0

                while let actor = table.actor {
                    guard table.roundNumber < roundCap else { break }
                    let choice = pickDecision(table, seat: actor, greedy: greedy, rng: &rng)
                    let pre = table
                    check(pre.isLegal(choice, by: actor), "\(ctx): isLegal rejects a decision built from captureOptions")

                    // Illegal variants must throw and leave the table untouched.
                    illegalTried += tryIllegal(pre, seat: actor, rng: &rng, ctx)

                    let steps: [ScopaStep]
                    do { steps = try table.apply(choice, by: actor) } catch { check(false, "\(ctx): legal \(describe(choice)) threw \(error)"); break }
                    check(!steps.isEmpty, "\(ctx): no steps")
                    check(steps.last?.after == table, "\(ctx): last step's table != final table")
                    playsThisRound += 1

                    var before = pre
                    for (index, step) in steps.enumerated() {
                        eventCounts[kind(step.event), default: 0] += 1
                        switch step.event {
                        case .captured(let seat, let card, let taken, let scopa):
                            check(seat == actor && card == choice.card && sameCards(taken, choice.captures), "\(ctx): captured event mismatch")
                            let expectedScopa = step.after.tableCards.isEmpty && playsThisRound < 36
                            check(scopa == expectedScopa, "\(ctx): scopa flag \(scopa), expected \(expectedScopa) (play \(playsThisRound))")
                            check(step.after.scope[seat] == before.scope[seat] + (scopa ? 1 : 0), "\(ctx): scope bookkeeping")
                            check(step.after.tableCards.count == before.tableCards.count - taken.count, "\(ctx): table bookkeeping")
                            check(step.after.captured[seat].count == before.captured[seat].count + 1 + taken.count && step.after.lastCapturer == seat, "\(ctx): captured bookkeeping")
                            scopas += scopa ? 1 : 0
                        case .trailed(let seat, let card):
                            check(seat == actor && card == choice.card && step.after.tableCards == before.tableCards + [card], "\(ctx): trailed bookkeeping")
                        case .dealt:
                            check(step.after.hands.allSatisfy { $0.count == 3 } && step.after.stock.count == before.stock.count - 3 * players, "\(ctx): deal bookkeeping")
                        case .sweptRemaining(let seat, let cards):
                            check(seat == before.lastCapturer && sameCards(cards, before.tableCards) && step.after.tableCards.isEmpty, "\(ctx): sweep bookkeeping")
                        case .roundScored(let result):
                            check(playsThisRound == 36, "\(ctx): round took \(playsThisRound) plays, expected 36")
                            checkRoundScoring(result, before: before, after: step.after, ctx)
                        case .roundBegan(let dealer, let round):
                            playsThisRound = 0
                            check(dealer == step.after.dealer && round == step.after.roundNumber && dealer == (before.dealer + 1) % players
                                  && round == before.roundNumber + 1, "\(ctx): roundBegan bookkeeping")
                        case .gameOver(let team):
                            check(step.after.winningTeam == team, "\(ctx): gameOver team")
                        }
                        check(step.after.scores.indices.allSatisfy { step.after.scores[$0] >= before.scores[$0] }, "\(ctx): a score went down")
                        checkInvariants(step.after, "\(ctx) step \(describe(step.event))", final: index == steps.count - 1)
                        // A table between rounds is never sent, so the payload's check refuses it; every table at rest passes.
                        if step.after.phase == .roundOver { check(!step.after.isWellFormed, "\(ctx): a table between rounds passes isWellFormed") }
                        before = step.after
                    }

                    check(table.isWellFormed, "\(ctx): the table after \(describe(choice)) isn't well formed (\(steps.map { describe($0.event) }))")
                    history.append((choice, actor))
                    allSteps += steps

                    // Every decision is one message, whoever acts next (after a round ends the same seat can lead again): replay it.
                    turns += 1
                    check(ScopaTable.replay(from: pre, decisions: [choice], by: actor, expecting: table) == steps, "\(ctx): replay of turn \(turns) differs")
                    if let data = try? encoder.encode(table), let decoded = try? decoder.decode(ScopaTable.self, from: data) {
                        check(decoded == table, "\(ctx): JSON round trip changed the table")
                    } else {
                        check(false, "\(ctx): JSON round trip of the table failed")
                    }
                }

                let capped = table.phase != .gameOver
                check(!capped, "\(ctx): game did not finish within \(roundCap) rounds")
                if !capped {
                    // Determinism: the same seed and decisions give the same steps and table.
                    var again = ScopaTable.newGame(playerCount: players, seed: seed, targetScore: target)
                    var againSteps: [ScopaStep] = []
                    for (choice, seat) in history { againSteps += (try? again.apply(choice, by: seat)) ?? [] }
                    check(again == table && againSteps == allSteps, "\(ctx): not deterministic")
                    check(table.winningTeam != nil && table.scores.max()! >= table.targetScore, "\(ctx): finished without a winner")
                }
                var total = totals[label] ?? (0, 0, 0, 0, 0)
                total.games += 1
                total.rounds += table.roundNumber + (capped ? 0 : 1)
                total.decisions += history.count
                total.maxRounds = max(total.maxRounds, table.roundNumber + 1)
                total.scopas += scopas
                totals[label] = total
            }
        }
    }

    for label in totals.keys.sorted() {
        let t = totals[label]!
        print(String(format: "fuzz %@: %d games, %.1f rounds avg (max %d), %.0f messages avg, %.2f scope/game",
                     label, t.games, Double(t.rounds) / Double(t.games), t.maxRounds, Double(t.decisions) / Double(t.games), Double(t.scopas) / Double(t.games)))
    }
    print("fuzz event coverage: \(eventCounts.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", ")); \(illegalTried) illegal decisions rejected")
    for required in ["roundBegan", "trailed", "captured", "dealt", "swept", "roundScored", "gameOver"] {
        check((eventCounts[required] ?? 0) > 0, "fuzz never produced \(required)")
    }
}

/// SPEC §2.4 scoring invariants for one scored round: each shared point goes to at most one team, the totals add up.
private func checkRoundScoring(_ result: ScopaRoundResult, before: ScopaTable, after: ScopaTable, _ ctx: String) {
    let rows = result.teams
    check(rows.count == after.teamCount, "\(ctx): \(rows.count) score rows")
    check(rows.map(\.carte).reduce(0, +) <= 1 && rows.map(\.denari).reduce(0, +) <= 1
          && rows.map(\.settebello).reduce(0, +) <= 1 && rows.map(\.primieraPoint).reduce(0, +) <= 1, "\(ctx): a shared point was awarded twice")
    let sevenCaptured = after.captured.contains { $0.contains(Card(suit: .diamonds, rank: .seven)) }
    check(rows.map(\.settebello).reduce(0, +) == (sevenCaptured ? 1 : 0), "\(ctx): settebello awarded \(rows.map(\.settebello).reduce(0, +)), captured \(sevenCaptured)")
    check(rows.allSatisfy { $0.total == $0.carte + $0.denari + $0.settebello + $0.primieraPoint + $0.scope }, "\(ctx): a total isn't the sum of its parts")
    check(rows.map(\.cards).reduce(0, +) == after.captured.reduce(0) { $0 + $1.count }, "\(ctx): card counts")
    check(rows.map(\.scope).reduce(0, +) == after.scope.reduce(0, +), "\(ctx): scope counts")
    for team in rows.indices {
        check(after.scores[team] == before.scores[team] + rows[team].total, "\(ctx): running score for team \(team)")
    }
}

/// A decision built from the engine's own options: a random card and a random legal capture (or, when greedy,
/// mostly the option that takes the most cards).
private func pickDecision(_ table: ScopaTable, seat: Int, greedy: Bool, rng: inout HarnessRNG) -> ScopaDecision {
    let card = table.hands[seat].randomElement(using: &rng)!
    let options = table.captureOptions(for: card)
    check(!options.isEmpty, "a card has no options")
    if greedy, Int.random(in: 0..<5, using: &rng) != 0 {
        // The card/option pair capturing the most cards.
        var best: (Card, [Card])? = nil
        for candidate in table.hands[seat] {
            for option in table.captureOptions(for: candidate) where option.count > (best?.1.count ?? -1) { best = (candidate, option) }
        }
        return ScopaDecision(card: best!.0, captures: best!.1)
    }
    return ScopaDecision(card: card, captures: options.randomElement(using: &rng)!)
}

/// Tries a few decisions that must be illegal from `table`; returns how many were tried.
private func tryIllegal(_ table: ScopaTable, seat: Int, rng: inout HarnessRNG, _ ctx: String) -> Int {
    var tried = 0
    let card = table.hands[seat].randomElement(using: &rng)!
    let options = table.captureOptions(for: card).map { $0.map(\.id).sorted() }
    // A random subset of the table cards that isn't one of the options.
    let mask = Int.random(in: 0..<(1 << table.tableCards.count), using: &rng)
    let subset = table.tableCards.enumerated().filter { mask & (1 << $0.offset) != 0 }.map(\.element)
    if !options.contains(subset.map(\.id).sorted()) {
        expectThrow(table, ScopaDecision(card: card, captures: subset), by: seat, .illegalCapture, "\(ctx): subset \(names(subset)) for \(name(card))")
        tried += 1
    }
    // A trail when a capture exists.
    if !options.contains([]) {
        expectThrow(table, ScopaDecision(card: card, captures: []), by: seat, .illegalCapture, "\(ctx): trailing \(name(card)) with a capture available")
        tried += 1
    }
    // The wrong seat, and a card nobody in this hand holds.
    expectThrow(table, ScopaDecision(card: card, captures: table.captureOptions(for: card)[0]), by: (seat + 1) % table.playerCount, .notYourTurn, "\(ctx): wrong seat")
    tried += 1
    if let stranger = scopaDeck().first(where: { !table.hands[seat].contains($0) }) {
        expectThrow(table, ScopaDecision(card: stranger, captures: []), by: seat, .cardNotInHand, "\(ctx): a card not in hand")
        tried += 1
    }
    return tried
}
