import Foundation

/// The message URL exactly as MessagesViewController builds it.
func messageURLLength(stateData: Data) -> Int {
    var components = URLComponents()
    components.queryItems = [
        URLQueryItem(name: "is1v1", value: "false"),
        URLQueryItem(name: "gameType", value: "scopa"),
        URLQueryItem(name: "gameState", value: stateData.base64EncodedString())]
    return components.url?.absoluteString.count ?? .max
}

/// Payload size (SPEC §3.3) and decoding tolerance. Every turn of a few full games is measured: the start of a round
/// carries all 40 cards in `table` and again in `turnStartTable`, and late in a round the capture piles are largest.
func runPayloadChecks() {
    let encoder = JSONEncoder(), decoder = JSONDecoder()
    let back = "cardBackSwitzerland"
    var worst = 0
    var worstAt = ""

    for n in 2...4 {
        for seed: UInt64 in [1, 42, (1 << 53) - 1] {
            var table = ScopaTable.newGame(playerCount: n, seed: seed)
            let seats = (0..<n).map { _ in UUID() }
            var turns = 0
            while table.phase == .playing, turns < 600 {
                let seat = table.actor!
                let start = table
                let card = table.hands[seat][Int(seed % UInt64(table.hands[seat].count))]
                let options = table.captureOptions(for: card)
                let decision = ScopaDecision(card: card, captures: options[Int(seed % UInt64(options.count))])
                _ = try! table.apply(decision, by: seat)
                turns += 1

                let state = ScopaV2GameState(schemaVersion: 1, sessionID: UUID(), turnNumber: 9_999, seats: seats,
                                             seatCardBacks: Array(repeating: back, count: n), table: table, turnStartTable: start,
                                             turnDecisions: [decision], lastActorSeat: seat)
                let data = try! encoder.encode(state)
                let length = messageURLLength(stateData: data)
                if length > worst { worst = length; worstAt = "\(n) seats, seed \(seed), turn \(turns)" }
                check(length < 4000, "payload: \(n)-seat turn \(turns) URL is \(length) characters")
                if turns == 1 {
                    let decoded = try? decoder.decode(ScopaV2GameState.self, from: data)
                    check(decoded?.table == table && decoded?.turnStartTable == start && decoded?.turnDecisions == [decision] && decoded?.seats == seats,
                          "payload: \(n)-seat round trip")
                    check(decoded?.deck == table.stock && decoded?.hands == table.hands, "payload: \(n)-seat derived fields")
                }
            }
        }
    }
    print("payload: worst-case URL \(worst) chars (\(worstAt)); Apple's limit is 5000, our budget 4000")

    // Invite: no start table, no decisions; unclaimed seats round trip.
    let unclaimed = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
    let invite = ScopaV2GameState(schemaVersion: 1, sessionID: UUID(), turnNumber: 0, seats: [UUID(), unclaimed, unclaimed],
                                  seatCardBacks: [back, "cardBackRed", "cardBackRed"], table: .newGame(playerCount: 3, seed: 7),
                                  turnStartTable: nil, turnDecisions: [], lastActorSeat: nil)
    let decodedInvite = try? decoder.decode(ScopaV2GameState.self, from: encoder.encode(invite))
    check(decodedInvite?.table == invite.table && decodedInvite?.turnStartTable == nil && decodedInvite?.seats.filter { $0 == unclaimed }.count == 2,
          "payload: invite round trip")

    // Tolerance: an unknown decision, a broken start table and a missing schema version still decode (the turn just won't animate).
    var object = try! JSONSerialization.jsonObject(with: encoder.encode(invite)) as! [String: Any]
    object["turnDecisions"] = "garbage"
    object["turnStartTable"] = ["not": "a table"]
    object["schemaVersion"] = nil
    let tolerant = try? decoder.decode(ScopaV2GameState.self, from: JSONSerialization.data(withJSONObject: object))
    check(tolerant?.turnDecisions == [] && tolerant?.turnStartTable == nil && tolerant?.schemaVersion == 1 && tolerant?.seats.count == 3,
          "payload: tolerant decoding")
}
