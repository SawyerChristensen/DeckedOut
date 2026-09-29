import Foundation

/// The message URL exactly as MessagesViewController builds it.
func messageURLLength(stateData: Data) -> Int {
    var components = URLComponents()
    components.queryItems = [
        URLQueryItem(name: "is1v1", value: "false"),
        URLQueryItem(name: "gameType", value: "whot"),
        URLQueryItem(name: "gameState", value: stateData.base64EncodedString())]
    return components.url?.absoluteString.count ?? .max
}

/// Payload size (SPEC §3.3) and decoding tolerance. The worst case is early-game: a full `table` plus
/// `turnStartTable`, both carrying nearly the whole 54-card deck.
func runPayloadChecks() {
    let encoder = JSONEncoder(), decoder = JSONDecoder()
    let back = "cardBackSwitzerland"
    var worst = 0

    for n in 2...5 {
        // A fresh deal, then a chain of decisions from the first actor (Hold On chains are the longest a turn gets).
        let start = WhotTable.newGame(playerCount: n, seed: (1 << 53) - 1)
        var table = start
        var decisions: [WhotDecision] = []
        var actor = table.actor!
        while table.actor == actor, table.phase == .playing, decisions.count < 12 {
            let legal = table.legalPlays(forSeat: actor)
            let decision: WhotDecision
            if let card = legal.first {
                decision = .play(card: card, calledSuit: card.isWhot ? .circle : nil)
            } else {
                decision = .draw
            }
            guard (try? table.apply(decision, by: actor)) != nil else { break }
            decisions.append(decision)
            actor = table.actor ?? actor
        }

        let state = WhotV2GameState(schemaVersion: 1, sessionID: UUID(), turnNumber: 9_999, seats: (0..<n).map { _ in UUID() },
                                    seatCardBacks: Array(repeating: back, count: n), table: table, turnStartTable: start,
                                    turnDecisions: decisions, lastActorSeat: start.actor)
        let data = try! encoder.encode(state)
        let length = messageURLLength(stateData: data)
        worst = max(worst, length)
        check(length < 4000, "payload: \(n)-seat turn URL is \(length) characters")

        let decoded = try? decoder.decode(WhotV2GameState.self, from: data)
        check(decoded?.table == table && decoded?.turnStartTable == start && decoded?.turnDecisions == decisions && decoded?.seats == state.seats,
              "payload: \(n)-seat round trip")
    }
    print("payload: worst-case URL \(worst) chars over 2-5 seats (Apple's limit is 5000, our budget 4000)")

    // Invite: no start table, no decisions; unclaimed seats round trip.
    let unclaimed = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
    let invite = WhotV2GameState(schemaVersion: 1, sessionID: UUID(), turnNumber: 0, seats: [UUID(), unclaimed, unclaimed],
                                 seatCardBacks: [back, "cardBackRed", "cardBackRed"], table: .newGame(playerCount: 3, seed: 7),
                                 turnStartTable: nil, turnDecisions: [], lastActorSeat: nil)
    let decodedInvite = try? decoder.decode(WhotV2GameState.self, from: encoder.encode(invite))
    check(decodedInvite?.table == invite.table && decodedInvite?.turnStartTable == nil && decodedInvite?.seats.filter { $0 == unclaimed }.count == 2,
          "payload: invite round trip")

    // Tolerance: an unknown decision, a broken start table and a missing schema version still decode (the turn just won't animate).
    var object = try! JSONSerialization.jsonObject(with: encoder.encode(invite)) as! [String: Any]
    object["turnDecisions"] = "garbage"
    object["turnStartTable"] = ["not": "a table"]
    object["schemaVersion"] = nil
    let tolerant = try? decoder.decode(WhotV2GameState.self, from: JSONSerialization.data(withJSONObject: object))
    check(tolerant?.turnDecisions == [] && tolerant?.turnStartTable == nil && tolerant?.schemaVersion == 1 && tolerant?.seats.count == 3,
          "payload: tolerant decoding")
}
