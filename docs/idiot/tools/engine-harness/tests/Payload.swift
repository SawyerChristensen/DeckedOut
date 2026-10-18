import Foundation

/// The message URL exactly as MessagesViewController builds it.
func messageURLLength(stateData: Data) -> Int {
    var components = URLComponents()
    components.queryItems = [
        URLQueryItem(name: "is1v1", value: "false"),
        URLQueryItem(name: "gameType", value: "idiot"),
        URLQueryItem(name: "gameState", value: stateData.base64EncodedString())]
    return components.url?.absoluteString.count ?? .max
}

/// Payload size (SPEC §3.3) and decoding tolerance. The worst case is the start of play at 5 seats: every card is
/// still live, and `table` and `turnStartTable` both carry all of them.
func runPayloadChecks() {
    let encoder = JSONEncoder(), decoder = JSONDecoder()
    let back = "cardBackSwitzerland"
    var worst = 0

    for variant in [IdiotVariant.idiot, .vandtia] {
        for n in 2...5 {
            // A fresh deal, then a full swap phase (each seat swaps once and readies) so `turnDecisions` is as long as it gets.
            let start = IdiotTable.newGame(playerCount: n, seed: (1 << 53) - 1, variant: variant)
            var table = start
            var decisions: [IdiotDecision] = []
            let seat = table.actor!
            decisions.append(.swap(hand: table.hands[seat][0], up: table.faceUp[seat][0]))
            decisions.append(.swap(hand: table.hands[seat][1], up: table.faceUp[seat][1]))
            decisions.append(.swap(hand: table.hands[seat][2], up: table.faceUp[seat][2]))
            decisions.append(.ready)
            for decision in decisions { _ = try! table.apply(decision, by: seat) }

            let state = IdiotV2GameState(schemaVersion: 1, sessionID: UUID(), turnNumber: 9_999, seats: (0..<n).map { _ in UUID() },
                                         seatCardBacks: Array(repeating: back, count: n), table: table, turnStartTable: start,
                                         turnDecisions: decisions, lastActorSeat: seat)
            let data = try! encoder.encode(state)
            let length = messageURLLength(stateData: data)
            worst = max(worst, length)
            check(length < 4000, "payload: \(variant.rawValue) \(n)-seat swap turn URL is \(length) characters")

            let decoded = try? decoder.decode(IdiotV2GameState.self, from: data)
            check(decoded?.table == table && decoded?.turnStartTable == start && decoded?.turnDecisions == decisions && decoded?.seats == state.seats,
                  "payload: \(variant.rawValue) \(n)-seat round trip")
            check(decoded?.deck == table.stock && decoded?.hands == table.hands, "payload: \(n)-seat derived fields")

            // Play: a 40-card-pile-worth of extra decisions doesn't exist (a turn is bounded), but a long burn chain does.
            var play = table
            var chain: [IdiotDecision] = []
            var actor = play.actor!
            let turnStart = play
            while play.actor == actor, play.phase == .playing, chain.count < 12 {
                let hand = play.legalCards(forSeat: actor)
                guard let card = hand.first else { break }
                let decision = IdiotDecision.play([card])
                guard (try? play.apply(decision, by: actor)) != nil else { break }
                chain.append(decision)
                actor = play.actor ?? actor
            }
            let playState = IdiotV2GameState(schemaVersion: 1, sessionID: UUID(), turnNumber: 9_999, seats: (0..<n).map { _ in UUID() },
                                             seatCardBacks: Array(repeating: back, count: n), table: play, turnStartTable: turnStart,
                                             turnDecisions: chain, lastActorSeat: turnStart.actor)
            let playLength = messageURLLength(stateData: try! encoder.encode(playState))
            worst = max(worst, playLength)
            check(playLength < 4000, "payload: \(n)-seat play turn URL is \(playLength) characters")
        }
    }
    print("payload: worst-case URL \(worst) chars over 2-5 seats and both variants (Apple's limit is 5000, our budget 4000)")

    // Invite: no start table, no decisions; unclaimed seats round trip.
    let unclaimed = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
    let invite = IdiotV2GameState(schemaVersion: 1, sessionID: UUID(), turnNumber: 0, seats: [UUID(), unclaimed, unclaimed],
                                  seatCardBacks: [back, "cardBackRed", "cardBackRed"], table: .newGame(playerCount: 3, seed: 7),
                                  turnStartTable: nil, turnDecisions: [], lastActorSeat: nil)
    let decodedInvite = try? decoder.decode(IdiotV2GameState.self, from: encoder.encode(invite))
    check(decodedInvite?.table == invite.table && decodedInvite?.turnStartTable == nil && decodedInvite?.seats.filter { $0 == unclaimed }.count == 2,
          "payload: invite round trip")

    // Tolerance: an unknown decision, a broken start table and a missing schema version still decode (the turn just won't animate).
    var object = try! JSONSerialization.jsonObject(with: encoder.encode(invite)) as! [String: Any]
    object["turnDecisions"] = "garbage"
    object["turnStartTable"] = ["not": "a table"]
    object["schemaVersion"] = nil
    let tolerant = try? decoder.decode(IdiotV2GameState.self, from: JSONSerialization.data(withJSONObject: object))
    check(tolerant?.turnDecisions == [] && tolerant?.turnStartTable == nil && tolerant?.schemaVersion == 1 && tolerant?.seats.count == 3,
          "payload: tolerant decoding")
}
