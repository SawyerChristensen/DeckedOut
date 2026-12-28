import Foundation

/// The message URL exactly as MessagesViewController builds it.
func messageURLLength(stateData: Data, headToHead: Bool) -> Int {
    var components = URLComponents()
    components.queryItems = [
        URLQueryItem(name: "is1v1", value: headToHead ? "true" : "false"),
        URLQueryItem(name: "gameType", value: "scopa"),
        URLQueryItem(name: "gameState", value: stateData.base64EncodedString())]
    return components.url?.absoluteString.count ?? .max
}

/// Payload size (SPEC §3.3), round trips and decoding tolerance of the envelope every table game sends
/// (`SeatedEnvelope<ScopaTable>`). Every turn of a few full games is measured, each message carrying as many
/// recent turns as the session sends: the start of a round holds all 40 cards in `table` and again in
/// `turnStartTable`, and late in a round the capture piles are largest.
func runPayloadChecks() {
    typealias Turn = (seat: Int, decisions: [ScopaDecision], start: ScopaTable)
    let encoder = JSONEncoder(), decoder = JSONDecoder()
    let back = "cardBackSwitzerland"
    var worst = 0
    var worstAt = ""
    var multiDecisionTurns = 0

    for n in 2...4 {
        for seed: UInt64 in [1, 42, (1 << 53) - 1] {
            var table = ScopaTable.newGame(playerCount: n, seed: seed)
            let headToHead = n == 2
            let seats = headToHead ? SeatedLobby.headToHeadSeats : (0..<n).map { _ in UUID() }
            let limit = ScopaV2GameState.turnLimit(seatCount: n)
            var history: [Turn] = []
            var messages = 0

            while let seat = table.actor, messages < 600 {
                // One turn: the seat's decisions until the game waits on someone else (a round's last card and the
                // next round's first are one turn when the same seat plays both).
                let start = table
                var decisions: [ScopaDecision] = []
                while table.actor == seat {
                    let card = table.hands[seat][Int(seed % UInt64(table.hands[seat].count))]
                    let options = table.captureOptions(for: card)
                    let decision = ScopaDecision(card: card, captures: options[Int(seed % UInt64(options.count))])
                    _ = try! table.apply(decision, by: seat)
                    decisions.append(decision)
                }
                if decisions.count > 1 { multiDecisionTurns += 1 }
                history = Array((history + [(seat, decisions, start)]).suffix(limit))
                messages += 1

                let state = ScopaV2GameState(sessionID: UUID(), turnNumber: 9_999, seats: seats,
                                             seatCardBacks: Array(repeating: back, count: n), table: table,
                                             turnStartTable: history.first?.start,
                                             turns: history.map { SeatedTurn(seat: $0.seat, decisions: $0.decisions) },
                                             senderSeat: seat, chatSize: n)
                let data = try! encoder.encode(state)
                let length = messageURLLength(stateData: data, headToHead: headToHead)
                if length > worst { worst = length; worstAt = "\(n) seats, seed \(seed), message \(messages)" }
                check(length < 4000, "payload: \(n)-seat message \(messages) URL is \(length) characters")
                check(state.isWellFormed, "payload: \(n)-seat message \(messages) isn't well formed")
                if messages % 7 == 1 {
                    let decoded = try? decoder.decode(ScopaV2GameState.self, from: data)
                    check(decoded?.table == table && decoded?.turnStartTable == history.first?.start && decoded?.seats == seats
                          && decoded?.turns.count == history.count && decoded?.turnDecisions == decisions && decoded?.lastActorSeat == seat,
                          "payload: \(n)-seat round trip at message \(messages)")
                    // The receiver plays the recorded turns out again and must arrive at the table that was sent.
                    let replayed = decoded?.replayedTurns() ?? []
                    check(replayed.count == history.count && replayed.last?.steps.last?.after == table && replayed.first?.start == history.first?.start,
                          "payload: \(n)-seat message \(messages) replays \(replayed.count) of \(history.count) turns")
                }
            }
            check(table.phase == .gameOver, "payload: the \(n)-seat game with seed \(seed) didn't finish")
        }
    }
    check(multiDecisionTurns > 0, "payload: no turn held two decisions (a two-seat dealer ends a round and opens the next)")
    print("payload: worst-case URL \(worst) chars (\(worstAt)); Apple's limit is 5000, our budget 4000")

    // A group invite: no start table, no turns; open seats round trip and it reads as an invite.
    let creator = UUID()
    let invite = ScopaV2GameState(sessionID: UUID(), turnNumber: 0, seats: [SeatedLobby.unclaimedSeat, SeatedLobby.unclaimedSeat, creator],
                                  seatCardBacks: ["cardBackRed", "cardBackRed", back], table: .newGame(playerCount: 3, seed: 7),
                                  senderSeat: 2, chatSize: 3)
    let decodedInvite = try? decoder.decode(ScopaV2GameState.self, from: encoder.encode(invite))
    check(decodedInvite?.table == invite.table && decodedInvite?.turnStartTable == nil && decodedInvite?.openSeatCount == 2
          && decodedInvite?.isWellFormed == true && decodedInvite?.showsInvite == true && decodedInvite?.senderCardBack == back,
          "payload: invite round trip")
    // Seats fill so that the seat that plays first (the one after the dealer) is taken last.
    let joiner = UUID(), last = UUID()
    let joined = invite.joined(by: joiner, cardBack: back)
    let full = joined?.joined(by: last, cardBack: back)
    check(joined?.seats == [joiner, SeatedLobby.unclaimedSeat, creator] && full?.seats == [joiner, last, creator] && full?.table.actor == 1
          && full?.hasOpenSeat == false && full?.joined(by: UUID(), cardBack: back) == nil, "payload: join order \(String(describing: full?.seats))")

    // Two people: no lobby. Each device knows its seat from who sent the message, and the first message is the invite.
    let duel = ScopaV2GameState(sessionID: UUID(), turnNumber: 0, seats: SeatedLobby.headToHeadSeats, seatCardBacks: [back, "cardBackRed"],
                                table: .newGame(playerCount: 2, seed: 7), senderSeat: 0, chatSize: 2)
    let stranger = UUID()
    check(duel.isWellFormed && duel.isHeadToHead && duel.showsInvite && !duel.hasOpenSeat, "payload: head-to-head invite")
    check(duel.seat(for: stranger, isFromMe: true) == 0 && duel.seat(for: stranger, isFromMe: false) == 1 && duel.table.actor == 1,
          "payload: head-to-head seats (the receiver plays first)")

    // Tolerance: unknown turns, a broken start table and a missing schema version still decode (the turn just won't animate).
    var object = try! JSONSerialization.jsonObject(with: encoder.encode(invite)) as! [String: Any]
    object["turns"] = "garbage"
    object["turnStartTable"] = ["not": "a table"]
    object["schemaVersion"] = nil
    let tolerant = try? decoder.decode(ScopaV2GameState.self, from: JSONSerialization.data(withJSONObject: object))
    check(tolerant?.turns.isEmpty == true && tolerant?.turnStartTable == nil && tolerant?.schemaVersion == 1 && tolerant?.seats.count == 3
          && tolerant?.replayedTurns().isEmpty == true, "payload: tolerant decoding")

    // A table that doesn't hold together makes the whole message unreadable, and so do seats that don't match it.
    object = try! JSONSerialization.jsonObject(with: encoder.encode(invite)) as! [String: Any]
    object["seats"] = [creator.uuidString, SeatedLobby.unclaimedSeat.uuidString]
    let mismatched = try? decoder.decode(ScopaV2GameState.self, from: JSONSerialization.data(withJSONObject: object))
    check(mismatched != nil && mismatched?.isWellFormed == false, "payload: two seats for a three-seat table pass isWellFormed")
}
