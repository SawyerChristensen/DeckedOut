import Foundation

private let longBack = "cardBackSwitzerland" // 19 characters, the longest shipped back name

/// Random legal games per player count, checking every invariant after every step (SPEC §2.4 + A23).
func runFuzz(gamesPerCount: Int) {
    var eventCounts: [String: Int] = [:]
    var winsAfter: [String: Int] = [:]
    for n in 2...4 {
        var totalHands = 0, maxHands = 0, totalDecisions = 0, maxURL = 0, turns = 0
        var ownCounts = 0, ownCountsShown = 0 // a hand counted in someone else's turn, and its owner being shown that count
        var turnsShown = 0, turnsMissed = 0   // other seats' turns a returning player is shown, and those too old for the payload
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
            let seats = n == 2 ? SeatedLobby.headToHeadSeats : (0..<n).map { _ in UUID() }
            var recorded: [RecordedTurn] = []                  // what the next payload carries on, as TableSession keeps it
            var lastShown = Array(repeating: 0, count: n)      // per seat: the newest turn it has been shown (or sent)
            var countedIn: [Int: [Int]] = [:]                  // turn number -> the seats whose hands that turn counted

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
                    check(table.isWellFormed, "\(ctx): the table sent with turn \(turnNumber) isn't well formed")
                    recorded = Array((recorded + [RecordedTurn(seat: turnSeat, decisions: turnDecisions, start: turnStart, steps: turnSteps)])
                        .suffix(CribbageV2GameState.turnLimit(seatCount: n)))
                    maxURL = max(maxURL, checkPayload(sessionID: sessionID, seats: seats, turnNumber: turnNumber, table: table,
                                                      recorded: recorded, context: "\(ctx) turn \(turnNumber)"))

                    // Catch-up: the sender watched its own turn. Whoever acts next opens this message and is shown every
                    // turn it carries that they haven't seen; once the game is over everybody opens the last one.
                    countedIn[turnNumber] = turnSteps.compactMap { step in
                        if case .showHand(let seat, _, _) = step.event { return seat }
                        return nil
                    }
                    lastShown[turnSeat] = turnNumber
                    let window = (turnNumber - recorded.count + 1)...turnNumber
                    for opener in table.actor.map({ [$0] }) ?? Array(0..<n) where opener != turnSeat {
                        for turn in window where turn > lastShown[opener] {
                            turnsShown += 1
                            if countedIn[turn]?.contains(opener) == true { ownCountsShown += 1 }
                        }
                        turnsMissed += max(0, window.lowerBound - 1 - lastShown[opener])
                        lastShown[opener] = turnNumber
                    }
                    ownCounts += countedIn[turnNumber]?.filter { $0 != turnSeat }.count ?? 0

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
        print(String(format: "catch-up n=%d: opening only on their own turn, players were shown %d of %d counts of their own hand made in another seat's turn, and %.1f%% of the other seats' turns",
                     n, ownCountsShown, ownCounts, 100 * Double(turnsShown) / Double(max(turnsShown + turnsMissed, 1))))
        check(ownCountsShown == ownCounts, "fuzz n=\(n): \(ownCounts - ownCountsShown) hand counts were never shown to the hand's owner")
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

/// A turn as `TableSession` remembers it for the next payload, with the steps it made.
private struct RecordedTurn {
    let seat: Int
    let decisions: [CribbageDecision]
    let start: CribbageTable
    let steps: [CribbageStep]
}

/// Encodes the message a device would send after the newest of `recorded`, decodes it, replays every turn it carries,
/// and returns the message URL length.
private func checkPayload(sessionID: UUID, seats: [UUID], turnNumber: Int, table: CribbageTable, recorded: [RecordedTurn], context: String) -> Int {
    let state = CribbageV2GameState(sessionID: sessionID, turnNumber: turnNumber, seats: seats,
                                    seatCardBacks: Array(repeating: longBack, count: seats.count), table: table,
                                    turnStartTable: recorded.first?.start, turns: recorded.map { SeatedTurn(seat: $0.seat, decisions: $0.decisions) },
                                    senderSeat: recorded.last?.seat, chatSize: seats.count)
    guard let data = try? JSONEncoder().encode(state), let decoded = try? JSONDecoder().decode(CribbageV2GameState.self, from: data) else {
        check(false, "\(context): payload round trip failed"); return 0
    }
    check(decoded.isWellFormed, "\(context): the decoded payload isn't well formed")
    check(decoded.table == table && decoded.turnStartTable == recorded.first?.start && decoded.turns == state.turns, "\(context): payload changed")
    let replayed = decoded.replayedTurns()
    check(replayed.count == recorded.count, "\(context): \(replayed.count) of \(recorded.count) carried turns replay")
    for (turn, expected) in zip(replayed, recorded) {
        check(turn.seat == expected.seat && turn.start == expected.start && turn.steps == expected.steps && !turn.steps.isEmpty,
              "\(context): replay of turn \(turn.number) from the decoded message differs")
    }
    check(replayed.last?.number == turnNumber, "\(context): the newest replayed turn isn't numbered \(turnNumber)")
    return messageURLLength(isHeadToHead: decoded.isHeadToHead, stateData: data)
}
