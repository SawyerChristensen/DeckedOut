import Foundation

/// The message URL exactly as MessagesViewController builds it.
func messageURLLength(stateData: Data) -> Int {
    var components = URLComponents()
    components.queryItems = [
        URLQueryItem(name: "is1v1", value: "false"),
        URLQueryItem(name: "gameType", value: "whot2"),
        URLQueryItem(name: "gameState", value: stateData.base64EncodedString())]
    return components.url?.absoluteString.count ?? .max
}

/// Payload size (SPEC §3.3) and decoding tolerance. A message carries the table, the table its oldest turn began
/// on, and as many turns as `turnLimit` allows; the longest turn is a chain of Hold Ons.
func runPayloadChecks() {
    let encoder = JSONEncoder(), decoder = JSONDecoder()
    let back = "cardBackSwitzerland"
    var worst = 0

    for n in 2...5 {
        let limit = WhotV2GameState.turnLimit(seatCount: n)
        for game in 0..<40 {
            var rng = HarnessRNG(state: UInt64(n) &* 977 &+ UInt64(game))
            var table = WhotTable.newGame(playerCount: n, seed: (1 << 53) - 1 - UInt64(game))
            var starts: [WhotTable] = [], turns: [SeatedTurn<WhotDecision>] = []
            var turnStart = table, decisions: [WhotDecision] = []
            while let actor = table.actor {
                let legal = table.legalPlays(forSeat: actor)
                let decision: WhotDecision
                // Hold Ons first: they are what makes a turn long.
                if let card = legal.first(where: { $0.number == 1 }) ?? legal.randomElement(using: &rng) {
                    decision = .play(card: card, calledSuit: card.isWhot ? .circle : nil)
                } else {
                    decision = .draw
                }
                guard (try? table.apply(decision, by: actor)) != nil else { check(false, "payload: a legal decision was refused"); break }
                decisions.append(decision)
                guard table.actor != actor else { continue }
                starts.append(turnStart)
                turns.append(SeatedTurn(seat: actor, decisions: decisions))
                turnStart = table
                decisions = []

                let carried = Array(turns.suffix(limit))
                let state = WhotV2GameState(sessionID: UUID(), turnNumber: 9_999, seats: (0..<n).map { _ in UUID() },
                                            seatCardBacks: Array(repeating: back, count: n), table: table,
                                            turnStartTable: starts[starts.count - carried.count], turns: carried, senderSeat: actor, chatSize: n)
                let data = try! encoder.encode(state)
                let length = messageURLLength(stateData: data)
                worst = max(worst, length)
                check(length < 4000, "payload: \(n)-seat turn URL is \(length) characters")
                check(state.isWellFormed, "payload: a \(n)-seat message from real play isn't well formed")

                if game == 0 {
                    let decoded = try? decoder.decode(WhotV2GameState.self, from: data)
                    check(decoded?.table == table && decoded?.turnStartTable == state.turnStartTable && decoded?.turns == carried && decoded?.seats == state.seats,
                          "payload: \(n)-seat round trip")
                    // What a receiving device does with it: replay every carried turn from the start table.
                    var replay = state.turnStartTable!
                    for turn in carried { for decision in turn.decisions { _ = try? replay.apply(decision, by: turn.seat) } }
                    check(replay == table, "payload: \(n)-seat carried turns don't replay to the table")
                }
            }
        }
    }
    print("payload: worst-case URL \(worst) chars over 2-5 seats (Apple's limit is 5000, our budget 4000)")

    // Invite: no start table, no turns; unclaimed seats round trip.
    let unclaimed = SeatedLobby.unclaimedSeat
    let invite = WhotV2GameState(sessionID: UUID(), turnNumber: 0, seats: [UUID(), unclaimed, unclaimed],
                                 seatCardBacks: [back, "cardBackRed", "cardBackRed"], table: .newGame(playerCount: 3, seed: 7),
                                 senderSeat: 0, chatSize: 3)
    let decodedInvite = try? decoder.decode(WhotV2GameState.self, from: encoder.encode(invite))
    check(decodedInvite?.table == invite.table && decodedInvite?.turnStartTable == nil && decodedInvite?.openSeatCount == 2 && decodedInvite?.isWellFormed == true,
          "payload: invite round trip")

    // Tolerance: unknown turns, a broken start table and a missing schema version still decode (the turn just won't animate).
    var object = try! JSONSerialization.jsonObject(with: encoder.encode(invite)) as! [String: Any]
    object["turns"] = "garbage"
    object["turnStartTable"] = ["not": "a table"]
    object["schemaVersion"] = nil
    let tolerant = try? decoder.decode(WhotV2GameState.self, from: JSONSerialization.data(withJSONObject: object))
    check(tolerant?.turns == [] && tolerant?.turnStartTable == nil && tolerant?.schemaVersion == 1 && tolerant?.seats.count == 3,
          "payload: tolerant decoding")

    // A table whose seats and hands disagree never passes, whatever the envelope says.
    let mismatched = WhotV2GameState(sessionID: UUID(), turnNumber: 0, seats: [UUID(), unclaimed], seatCardBacks: nil,
                                     table: .newGame(playerCount: 3, seed: 7), senderSeat: 0, chatSize: 3)
    check(!mismatched.isWellFormed, "payload: two seats on a three-hand table passed isWellFormed")
}
