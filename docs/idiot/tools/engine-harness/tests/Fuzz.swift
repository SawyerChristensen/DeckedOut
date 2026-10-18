import Foundation

/// Random legal games over 2-5 players, checking every invariant after every step (SPEC §2.4), plus determinism,
/// JSON round trip of `IdiotTable`, and replay equality for every turn. Two styles: uniformly random legal
/// decisions (which can loop for a long time through pick-ups) and a lowest-card-first bias that ends fast. Every
/// style runs under both rule variants (Idiot, Vändtia).
func runFuzz(gamesPerCount: Int) {
    var eventCounts: [IdiotVariant: [String: Int]] = [:]
    let decisionCap = 50000
    var totals: [String: (games: Int, capped: Int, decisions: Int, turns: Int, maxDecisions: Int)] = [:]
    var burnReasons: [String: Int] = [:]
    var places: [Int: Int] = [:]
    let encoder = JSONEncoder(), decoder = JSONDecoder()

    for variant in [IdiotVariant.idiot, .vandtia] {
        for lowestFirst in [false, true] {
            for players in 2...5 {
                let label = "\(variant.rawValue) \(lowestFirst ? "lowest-first" : "random") \(players)p"
                for game in 0..<gamesPerCount {
                    let seed = UInt64(game) &* 2_654_435_761 &+ UInt64(players) &* 1_000_003 &+ (lowestFirst ? 77 : 0) // < 2^53, JSON-safe
                    var rng = HarnessRNG(state: seed ^ 0xC0FFEE)
                    var table = IdiotTable.newGame(playerCount: players, seed: seed, variant: variant)
                    let ctx = "fuzz \(label) seed=\(seed)"
                    var burned: [Card] = []
                    checkInvariants(table, burned: burned, "\(ctx) deal", final: true)

                    var history: [(IdiotDecision, Int)] = []
                    var allSteps: [IdiotStep] = []
                    var turnStart = table, turnSeat = table.actor ?? 0
                    var turnDecisions: [IdiotDecision] = [], turnSteps: [IdiotStep] = []
                    var turns = 0

                    while let actor = table.actor {
                        guard history.count < decisionCap else { break }
                        let decision = pickDecision(table, seat: actor, lowestFirst: lowestFirst, rng: &rng)
                        let pre = table
                        let steps: [IdiotStep]
                        do { steps = try table.apply(decision, by: actor) } catch { check(false, "\(ctx): legal \(decision) threw \(error)"); break }

                        check(!steps.isEmpty, "\(ctx): no steps")
                        check(steps.last?.after == table, "\(ctx): last step's table != final table")

                        var before = pre
                        for (index, step) in steps.enumerated() {
                            eventCounts[variant, default: [:]][kind(step.event), default: 0] += 1
                            switch step.event {
                            case .burned(_, let reason):
                                burned += before.pile
                                burnReasons[reason.rawValue, default: 0] += 1
                                check(step.after.pile.isEmpty, "\(ctx): a burn left cards on the pile")
                            case .drew(let seat, let count):
                                check((1...3).contains(count) && step.after.hands[seat].count == before.hands[seat].count + count
                                      && step.after.stock.count == before.stock.count - count, "\(ctx): draw bookkeeping")
                                check(step.after.hands[seat].count == 3 || step.after.stock.isEmpty, "\(ctx): drew short of 3 with cards left in the stock")
                            case .pickedUp(let seat, let count):
                                check(step.after.pile.isEmpty && step.after.hands[seat].count == before.hands[seat].count + count, "\(ctx): pick-up bookkeeping")
                            case .finished(_, let place):
                                places[place, default: 0] += 1
                            case .reset:
                                check(step.after.requirement == nil, "\(ctx): requirement after a 2")
                            case .turnedUp(let seat, let index, let card):
                                check(before.faceDown[seat][index] == card && step.after.faceDown[seat][index] == nil
                                      && step.after.faceUp[seat].last == card && step.after.faceUpSlots?[seat].last == index,
                                      "\(ctx): turned-up card bookkeeping")
                            default: break
                            }
                            checkInvariants(step.after, burned: burned, "\(ctx) step \(describe(step.event))", final: index == steps.count - 1)
                            before = step.after
                        }
                        // After playing from hand, the hand is back to 3 unless the stock ran dry.
                        if case .play = decision, pre.zoneInPlay(forSeat: actor) == .hand, !pre.stock.isEmpty {
                            check(table.hands[actor].count >= 3 || table.stock.isEmpty, "\(ctx): hand \(table.hands[actor].count) after a play with stock left")
                        }
                        if case .swap = decision { check(table.phase == .swapping, "\(ctx): a swap ended the swap phase") }

                        history.append((decision, actor))
                        allSteps += steps
                        turnDecisions.append(decision)
                        turnSteps += steps

                        if table.actor != turnSeat { // the turn ends: this is where a message would be sent
                            turns += 1
                            check(IdiotTable.replay(from: turnStart, decisions: turnDecisions, by: turnSeat, expecting: table) == turnSteps,
                                  "\(ctx): replay of turn \(turns) differs")
                            if let data = try? encoder.encode(table), let decoded = try? decoder.decode(IdiotTable.self, from: data) {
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

                    let capped = table.phase != .gameOver
                    if !capped {
                        check(table.finishOrder.count == players, "\(ctx): finishOrder \(table.finishOrder)")
                        // Determinism: the same seed and decisions give the same steps and table.
                        var again = IdiotTable.newGame(playerCount: players, seed: seed, variant: variant)
                        var againSteps: [IdiotStep] = []
                        for (decision, seat) in history { againSteps += (try? again.apply(decision, by: seat)) ?? [] }
                        check(again == table && againSteps == allSteps, "\(ctx): not deterministic")
                    }
                    var total = totals[label] ?? (0, 0, 0, 0, 0)
                    total.games += 1
                    total.capped += capped ? 1 : 0
                    total.decisions += history.count
                    total.turns += turns
                    total.maxDecisions = max(total.maxDecisions, history.count)
                    totals[label] = total
                }
            }
        }
    }

    for label in totals.keys.sorted() {
        let t = totals[label]!
        print(String(format: "fuzz %@: %d games, %d hit the %d-decision cap, %.0f decisions avg (max %d), %.0f messages avg",
                     label, t.games, t.capped, decisionCap, Double(t.decisions) / Double(t.games), t.maxDecisions, Double(t.turns) / Double(t.games)))
        // SPEC §2.4: random play must end within the cap for at least 99.9% of games; lowest-first play must always end.
        let allowed = label.contains("lowest-first") ? 0 : t.games / 1000
        check(t.capped <= allowed, "fuzz \(label): \(t.capped) of \(t.games) games did not finish within \(decisionCap) decisions")
    }
    for variant in [IdiotVariant.idiot, .vandtia] {
        let counts = eventCounts[variant] ?? [:]
        print("fuzz \(variant.rawValue) event coverage: \(counts.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))")
        // Idiot plays its face-down cards blind; Vändtia turns them up instead and never plays blind.
        let ownEvent = variant == .idiot ? "blind" : "turnedUp", otherEvent = variant == .idiot ? "turnedUp" : "blind"
        for required in ["swapped", "ready", "playBegan", "played", ownEvent, "drew", "reset", "burned", "pickedUp", "finished", "gameOver"] {
            check((counts[required] ?? 0) > 0, "fuzz \(variant.rawValue) never produced \(required)")
        }
        check(counts[otherEvent] == nil, "fuzz \(variant.rawValue) produced \(otherEvent)")
    }
    print("fuzz burns by reason: \(burnReasons.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))")
    check(burnReasons["ten"] ?? 0 > 0 && burnReasons["fourOfAKind"] ?? 0 > 0, "fuzz burn reasons \(burnReasons)")
}

/// A random decision that is legal for `seat`. `lowestFirst` plays the lowest legal rank (all cards of it) four
/// times in five and never swaps, which finishes games quickly (pure lowest-first can cycle forever); the random
/// style plays a random legal rank and a random count, and in Vändtia picks up the pile by choice one time in twenty.
private func pickDecision(_ table: IdiotTable, seat: Int, lowestFirst: Bool, rng: inout HarnessRNG) -> IdiotDecision {
    if table.phase == .swapping {
        if !lowestFirst, Int.random(in: 0..<3, using: &rng) == 0 {
            return .swap(hand: table.hands[seat].randomElement(using: &rng)!, up: table.faceUp[seat].randomElement(using: &rng)!)
        }
        return .ready
    }
    guard let zone = table.zoneInPlay(forSeat: seat) else { fatalError("actor \(seat) has no zone") }
    if zone == .faceDown {
        let open = table.faceDown[seat].indices.filter { table.faceDown[seat][$0] != nil }
        return .playBlind(index: open.randomElement(using: &rng)!)
    }
    if table.mustPickUp(forSeat: seat) { return .pickUp }
    if !lowestFirst, table.canPickUp(forSeat: seat), Int.random(in: 0..<20, using: &rng) == 0 { return .pickUp }
    let legal = table.legalCards(forSeat: seat)
    let rank: Rank
    let greedy = lowestFirst && Int.random(in: 0..<5, using: &rng) != 0
    if greedy {
        rank = legal.map(\.rank).min { a, b in
            (IdiotTable.isSpecial(a) ? 1 : 0, idiotStrength(a)) < (IdiotTable.isSpecial(b) ? 1 : 0, idiotStrength(b))
        }!
    } else {
        rank = legal.randomElement(using: &rng)!.rank
    }
    let sameRank = legal.filter { $0.rank == rank }
    if greedy { return .play(sameRank) }
    return .play(Array(sameRank.shuffled(using: &rng).prefix(Int.random(in: 1...sameRank.count, using: &rng))))
}
