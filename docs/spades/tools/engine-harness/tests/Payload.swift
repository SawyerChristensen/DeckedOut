import Foundation

// The message itself (`SeatedEnvelope<SpadesTable>`, SPEC §3.1): how long its URL gets, and that the turns it
// carries replay to the table it carries. Messages allows a URL of 5000 characters; SPEC §9 keeps Spades under 4000.

private typealias Envelope = SeatedEnvelope<SpadesTable>

func runPayload(games: Int) {
    let sampleGames = max(20, games / 50)
    let turnLimit = Envelope.turnLimit(seatCount: 4)
    let backs = Array(repeating: String(repeating: "W", count: 41), count: 4) // longer than any card back's name
    let seats = (0..<4).map { _ in UUID() }
    let session = UUID()
    let encoder = JSONEncoder()
    var rng = HarnessRNG(state: 0x5EED)
    var messages = 0, longest = 0
    var longestEnvelope: Envelope? = nil

    /// ?is1v1=…&gameType=…&gameState=<base64>, counted as the table harness counts it.
    func urlLength(_ envelope: Envelope) -> Int? {
        (try? encoder.encode(envelope)).map { 40 + ($0.count + 2) / 3 * 4 }
    }

    for game in 0..<sampleGames {
        var table = SpadesTable.newGame(seed: (1 << 53) - 1 - UInt64(game)) // the longest seeds a game can have
        var recorded: [(seat: Int, decisions: [SpadesDecision], start: SpadesTable)] = []
        var turnStart = table, turnSeat = table.actor ?? 0
        var turnDecisions: [SpadesDecision] = []
        var turnNumber = 0

        while let actor = table.actor, table.handNumber < 40 {
            let decision: SpadesDecision = table.phase == .bidding
                ? .bid(rng.next() % 6 == 0 ? .nilBid : .tricks(1 + Int(rng.next() % 5)))
                : .play(table.legalPlays(forSeat: actor).randomElement(using: &rng)!)
            guard (try? table.apply(decision, by: actor)) != nil else { check(false, "payload: a legal decision was refused"); break }
            turnDecisions.append(decision)
            guard table.actor != turnSeat else { continue } // a trick's winner leads in the same turn

            // The turn ends: this is the message the session sends, with the last few turns and the table they began on.
            turnNumber += 1
            recorded = Array((recorded + [(turnSeat, turnDecisions, turnStart)]).suffix(turnLimit))
            let envelope = Envelope(sessionID: session, turnNumber: turnNumber, seats: seats, seatCardBacks: backs, table: table,
                                    turnStartTable: recorded.first?.start,
                                    turns: recorded.map { SeatedTurn(seat: $0.seat, decisions: $0.decisions) },
                                    senderSeat: turnSeat, chatSize: 6)
            check(envelope.isWellFormed, "payload: game \(game) turn \(turnNumber) isn't well formed")
            check(envelope.replayedTurns().count == recorded.count, "payload: game \(game) turn \(turnNumber): the turns the message carries don't replay to its table")
            if let length = urlLength(envelope) {
                messages += 1
                if length > longest { longest = length; longestEnvelope = envelope }
            } else {
                check(false, "payload: game \(game) turn \(turnNumber) didn't encode")
            }
            turnStart = table
            turnDecisions = []
            if let next = table.actor { turnSeat = next }
        }
    }

    // The same message with every number at the far end of what `isWellFormed` accepts.
    var inflated = 0
    if let envelope = longestEnvelope {
        func farEnd(_ table: SpadesTable) -> SpadesTable {
            var table = table
            table.scores = [-10_000_000, -10_000_000]
            table.bags = [1_000, 1_000]
            table.handNumber = 1_000_000
            return table
        }
        let extreme = Envelope(sessionID: session, turnNumber: 1_000_000, seats: seats, seatCardBacks: backs, table: farEnd(envelope.table),
                               turnStartTable: envelope.turnStartTable.map(farEnd), turns: envelope.turns, senderSeat: envelope.senderSeat, chatSize: 1_000)
        check(extreme.isWellFormed, "payload: the far end of the accepted ranges isn't well formed")
        inflated = urlLength(extreme) ?? Int.max
    }

    print("payload: \(messages) messages from \(sampleGames) games, longest URL ≈ \(longest) characters, \(inflated) with every number at its limit (allowed: 4000)")
    check(messages > 0 && longest > 0, "payload: nothing was measured")
    check(longest < 4000, "payload: the longest URL is \(longest) characters")
    check(inflated < 4000, "payload: the longest URL with every number at its limit is \(inflated) characters")
}
