import Foundation

/// The message URL exactly as MessagesViewController builds it.
func messageURLLength(stateData: Data) -> Int {
    var components = URLComponents()
    components.queryItems = [
        URLQueryItem(name: "is1v1", value: "false"),
        URLQueryItem(name: "gameType", value: "yaniv"),
        URLQueryItem(name: "gameState", value: stateData.base64EncodedString())]
    return components.url?.absoluteString.count ?? .max
}

/// Payload size (SPEC §3.3) and decoding tolerance. Yaniv sends exactly one decision per message, but `discardPile`
/// is full chronological history that only shrinks on a reshuffle — the worst case is late in a long round, just
/// before the stock runs out, so this plays many single-card discard-and-draw turns per player count rather than
/// just the first one.
func runPayloadChecks() {
    let encoder = JSONEncoder(), decoder = JSONDecoder()
    let back = "cardBackSwitzerland"
    var worst = 0

    for n in 2...5 {
        var table = YanivTable.newGame(playerCount: n, seed: (1 << 53) - 1)
        for _ in 0..<80 {
            guard table.phase == .playing, let actor = table.actor, let card = table.hands[actor].first else { break }
            let start = table
            let decision = YanivDecision.discardAndDraw(discard: [card], source: .stock)
            guard (try? table.apply(decision, by: actor)) != nil else { break }

            let state = YanivV2GameState(schemaVersion: 1, sessionID: UUID(), turnNumber: 9_999, seats: (0..<n).map { _ in UUID() },
                                         seatCardBacks: Array(repeating: back, count: n), table: table, turnStartTable: start,
                                         turnDecisions: [decision], lastActorSeat: actor)
            let data = try! encoder.encode(state)
            let length = messageURLLength(stateData: data)
            worst = max(worst, length)
            check(length < 4000, "payload: \(n)-seat turn URL is \(length) characters")

            let decoded = try? decoder.decode(YanivV2GameState.self, from: data)
            check(decoded?.table == table && decoded?.turnStartTable == start && decoded?.turnDecisions == [decision] && decoded?.seats == state.seats,
                  "payload: \(n)-seat round trip")
        }
    }
    print("payload: worst-case URL \(worst) chars over 2-5 seats (Apple's limit is 5000, our budget 4000)")

    // Invite: no start table, no decisions; unclaimed seats round trip.
    let unclaimed = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
    let invite = YanivV2GameState(schemaVersion: 1, sessionID: UUID(), turnNumber: 0, seats: [UUID(), unclaimed, unclaimed],
                                  seatCardBacks: [back, "cardBackRed", "cardBackRed"], table: .newGame(playerCount: 3, seed: 7),
                                  turnStartTable: nil, turnDecisions: [], lastActorSeat: nil)
    let decodedInvite = try? decoder.decode(YanivV2GameState.self, from: encoder.encode(invite))
    check(decodedInvite?.table == invite.table && decodedInvite?.turnStartTable == nil && decodedInvite?.seats.filter { $0 == unclaimed }.count == 2,
          "payload: invite round trip")

    // Tolerance: an unknown decision, a broken start table and a missing schema version still decode (the turn just won't animate).
    var object = try! JSONSerialization.jsonObject(with: encoder.encode(invite)) as! [String: Any]
    object["turnDecisions"] = "garbage"
    object["turnStartTable"] = ["not": "a table"]
    object["schemaVersion"] = nil
    let tolerant = try? decoder.decode(YanivV2GameState.self, from: JSONSerialization.data(withJSONObject: object))
    check(tolerant?.turnDecisions == [] && tolerant?.turnStartTable == nil && tolerant?.schemaVersion == 1 && tolerant?.seats.count == 3,
          "payload: tolerant decoding")
}
