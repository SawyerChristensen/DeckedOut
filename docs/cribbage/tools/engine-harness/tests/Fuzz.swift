import Foundation

private let longBack = "cardBackSwitzerland" // 19 characters, the longest shipped back name

/// Random legal games per player count, checking every invariant after every step (SPEC §2.4 + A23).
func runFuzz(gamesPerCount: Int) {
    var eventCounts: [String: Int] = [:]
    var winsAfter: [String: Int] = [:]
    for n in 2...4 {
        var totalHands = 0, maxHands = 0, totalDecisions = 0, maxURL = 0, turns = 0
        for game in 0..<gamesPerCount {
            let seed = UInt64(game) &* 2_654_435_761 &+ UInt64(n) // < 2^53, JSON-safe
            let strategy = game % 3                               // 0 random, 1 lowest card, 2 greediest peg
            var rng = SplitMix64(state: seed ^ 0xC0FFEE)
            var table = CribbageTable.newGame(playerCount: n, seed: seed)
            let ctx = "fuzz n=\(n) seed=\(seed)"
            checkInvariants(table, "\(ctx) deal")

            var history: [(CribbageDecision, Int)] = []
            var allSteps: [CribbageStep] = []
            var turnStart = table, turnSeat = table.actor ?? 0
            var turnDecisions: [CribbageDecision] = [], turnSteps: [CribbageStep] = []
            var turnNumber = 0
            let sessionID = UUID()
            let seats = (0..<4).map { _ in UUID() }

            while let actor = table.actor {
                guard history.count < 5000, table.handNumber <= 40 else { check(false, "\(ctx): did not terminate"); break }
                let decision = pickDecision(table, seat: actor, strategy: strategy, rng: &rng)
                let before = table
                let steps: [CribbageStep]
                do { steps = try table.apply(decision, by: actor) } catch { check(false, "\(ctx): legal \(decision) threw \(error)"); break }

                check(!steps.isEmpty, "\(ctx): no steps")
                check(steps.last?.after == table, "\(ctx): last step's table ≠ final table")
                if case .discard = decision, table.phase == .discarding, table.handNumber == before.handNumber {
                    check(steps.count == 1, "\(ctx): a discard that isn't the last returned \(steps.count) steps")
                }
                var previous = before.scores
                for (i, step) in steps.enumerated() {
                    checkInvariants(step.after, "\(ctx) step \(describe(step.event))")
                    check(zip(previous, step.after.scores).allSatisfy { $0 <= $1 }, "\(ctx): score went down")
                    previous = step.after.scores
                    eventCounts[kind(step.event), default: 0] += 1
                    if case .played(_, _, 31, _) = step.event { eventCounts["thirtyOne", default: 0] += 1 }
                    if case .gameWon = step.event, i > 0 { winsAfter[kind(steps[i - 1].event), default: 0] += 1 }
                }

                history.append((decision, actor))
                allSteps += steps
                turnDecisions.append(decision)
                turnSteps += steps

                if table.actor != turnSeat { //the turn ends: this is where a message would be sent
                    turns += 1
                    turnNumber += 1
                    check(CribbageTable.replay(from: turnStart, decisions: turnDecisions, by: turnSeat, expecting: table) == turnSteps,
                          "\(ctx): replay of turn \(turnNumber) differs")
                    maxURL = max(maxURL, checkPayload(n: n, sessionID: sessionID, seats: Array(seats.prefix(n)), turnNumber: turnNumber,
                                                      seat: turnSeat, table: table, start: turnStart, decisions: turnDecisions,
                                                      expectedSteps: turnSteps, context: "\(ctx) turn \(turnNumber)"))
                    turnStart = table
                    turnDecisions = []
                    turnSteps = []
                    if let next = table.actor { turnSeat = next }
                }
            }
            check(table.phase == .gameOver, "\(ctx): game didn't finish")

            // Determinism: the same seed and decisions give the same steps and table.
            var again = CribbageTable.newGame(playerCount: n, seed: seed)
            var againSteps: [CribbageStep] = []
            for (decision, seat) in history { againSteps += (try? again.apply(decision, by: seat)) ?? [] }
            check(again == table && againSteps == allSteps, "\(ctx): not deterministic")

            totalHands += table.handNumber + 1
            maxHands = max(maxHands, table.handNumber + 1)
            totalDecisions += history.count
        }
        let games = Double(gamesPerCount)
        print(String(format: "fuzz n=%d: %d games, %.1f hands avg (max %d), %.0f decisions avg, %.1f messages avg, longest message URL %d chars",
                     n, gamesPerCount, Double(totalHands) / games, maxHands, Double(totalDecisions) / games, Double(turns) / games, maxURL))
        check(maxHands <= 40, "fuzz n=\(n): a game took \(maxHands) hands")
        check(maxURL < 4000, "fuzz n=\(n): a message URL reached \(maxURL) characters")
    }
    print("fuzz event coverage: \(eventCounts.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))")
    print("fuzz wins by preceding event: \(winsAfter.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))")
    for required in ["discard", "cut", "heels", "play", "go", "goPoint", "last", "reset", "hand", "crib", "deal", "won", "thirtyOne"] {
        check((eventCounts[required] ?? 0) > 0, "fuzz never produced \(required)")
    }
    for winningMoment in ["heels", "play", "goPoint", "last", "hand", "crib"] {
        check((winsAfter[winningMoment] ?? 0) > 0, "fuzz never won on \(winningMoment)")
    }
}

private func pickDecision(_ table: CribbageTable, seat: Int, strategy: Int, rng: inout SplitMix64) -> CribbageDecision {
    if table.phase == .discarding {
        return .discard(Array(table.hands[seat].shuffled(using: &rng).prefix(table.cardsToDiscard)))
    }
    let legal = table.legalPlays(forSeat: seat)
    switch strategy {
    case 1:
        return .play(legal.min { CribbageScorer.countingValue($0) < CribbageScorer.countingValue($1) }!)
    case 2:
        let scored = legal.map { ($0, CribbageScorer.scorePlay(sequence: table.countCards + [$0]).total) }
        let best = scored.map(\.1).max()!
        return .play(scored.filter { $0.1 == best }.randomElement(using: &rng)!.0)
    default:
        return .play(legal.randomElement(using: &rng)!)
    }
}

/// Encodes the turn exactly as a message would carry it, decodes it, replays it, and returns the message URL length.
private func checkPayload(n: Int, sessionID: UUID, seats: [UUID], turnNumber: Int, seat: Int, table: CribbageTable, start: CribbageTable,
                          decisions: [CribbageDecision], expectedSteps: [CribbageStep], context: String) -> Int {
    let encoder = JSONEncoder(), decoder = JSONDecoder()
    if n == 2 {
        let state = CribbageGameState(schemaVersion: CribbageGameState.currentSchemaVersion, sessionID: sessionID, turnNumber: turnNumber,
                                      senderSeat: seat, table: table, turnStartTable: start, turnDecisions: decisions,
                                      senderCardBack: longBack, receiverCardBack: longBack)
        guard let data = try? encoder.encode(state), let decoded = try? decoder.decode(CribbageGameState.self, from: data) else {
            check(false, "\(context): V1 payload round trip failed"); return 0
        }
        check(decoded.table == table && decoded.turnStartTable == start && decoded.turnDecisions == decisions, "\(context): V1 payload changed")
        check((try? decoder.decode(CribbageV2GameState.self, from: data)) == nil, "\(context): V1 payload decoded as V2")
        let steps = decoded.turnStartTable.flatMap { CribbageTable.replay(from: $0, decisions: decoded.turnDecisions, by: decoded.senderSeat, expecting: decoded.table) }
        check(steps == expectedSteps && !(steps ?? []).isEmpty, "\(context): replay from the decoded V1 message differs")
        return messageURLLength(is1v1: true, stateData: data)
    } else {
        let state = CribbageV2GameState(schemaVersion: CribbageGameState.currentSchemaVersion, sessionID: sessionID, turnNumber: turnNumber,
                                        seats: seats, seatCardBacks: Array(repeating: longBack, count: n), table: table,
                                        turnStartTable: start, turnDecisions: decisions, lastActorSeat: seat)
        guard let data = try? encoder.encode(state), let decoded = try? decoder.decode(CribbageV2GameState.self, from: data) else {
            check(false, "\(context): V2 payload round trip failed"); return 0
        }
        check(decoded.table == table && decoded.turnStartTable == start && decoded.turnDecisions == decisions, "\(context): V2 payload changed")
        check((try? decoder.decode(CribbageGameState.self, from: data)) == nil, "\(context): V2 payload decoded as V1")
        let steps = decoded.turnStartTable.flatMap { CribbageTable.replay(from: $0, decisions: decoded.turnDecisions, by: decoded.lastActorSeat ?? -1, expecting: decoded.table) }
        check(steps == expectedSteps && !(steps ?? []).isEmpty, "\(context): replay from the decoded V2 message differs")
        return messageURLLength(is1v1: false, stateData: data)
    }
}
