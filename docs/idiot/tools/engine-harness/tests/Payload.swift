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

private typealias Envelope = SeatedEnvelope<IdiotTable>
private typealias RecordedTurn = (seat: Int, decisions: [IdiotDecision], start: IdiotTable)

/// The message a seat sends after `turns` (the newest last), as TableSession builds it: the table, the table the
/// oldest carried turn began on, and at most `turnLimit` turns.
private func envelope(table: IdiotTable, turns: [RecordedTurn], seats: [UUID], turnNumber: Int) -> Envelope {
    let carried = Array(turns.suffix(Envelope.turnLimit(seatCount: seats.count)))
    return Envelope(sessionID: UUID(), turnNumber: turnNumber, seats: seats,
                    seatCardBacks: Array(repeating: "cardBackSwitzerland", count: seats.count), table: table,
                    turnStartTable: carried.first?.start, turns: carried.map { SeatedTurn(seat: $0.seat, decisions: $0.decisions) },
                    senderSeat: turns.last?.seat, chatSize: seats.count)
}

private func seats(_ count: Int) -> [UUID] {
    count == 2 ? SeatedLobby.headToHeadSeats : (0..<count).map { _ in UUID() }
}

/// Payload size (SPEC §3.3), round trips and decoding tolerance of the envelope every table game sends. A message
/// carries the table twice (now, and before the oldest turn it replays) and up to 2n-2 turns' decisions, so the
/// longest URLs come at 5 seats, early, while every card is still in play.
func runPayloadChecks(games: Int) {
    let encoder = JSONEncoder(), decoder = JSONDecoder()
    var worst = 0, worstLabel = "", messages = 0, replayed = 0

    func send(_ table: IdiotTable, _ turns: [RecordedTurn], _ seats: [UUID], _ label: String, checkReplay: Bool) {
        let state = envelope(table: table, turns: turns, seats: seats, turnNumber: 9_000 + turns.count)
        guard let data = try? encoder.encode(state) else { check(false, "payload: \(label) didn't encode"); return }
        messages += 1
        let length = messageURLLength(stateData: data)
        if length > worst { worst = length; worstLabel = label }
        check(length < 4000, "payload: \(label) URL is \(length) characters")
        guard checkReplay else { return }
        guard let decoded = try? decoder.decode(Envelope.self, from: data) else { check(false, "payload: \(label) didn't decode"); return }
        check(decoded.isWellFormed, "payload: \(label) isn't well formed once decoded")
        check(decoded.table == table && decoded.seats == seats && decoded.turns == state.turns && decoded.turnStartTable == state.turnStartTable,
              "payload: \(label) round trip")
        // The receiver plays the carried turns again from the start table and must arrive at the table that was sent.
        let turnsAgain = decoded.replayedTurns()
        check(turnsAgain.count == state.turns.count && (turnsAgain.last?.steps.last?.after ?? table) == table, "payload: \(label) doesn't replay to its table")
        replayed += 1
    }

    for variant in [IdiotVariant.idiot, .vandtia] {
        for n in 2...5 {
            let chat = seats(n)

            // The swap round at its longest: every seat makes the rearrangement that costs the most swaps, then play starts.
            var table = IdiotTable.newGame(playerCount: n, seed: (1 << 53) - 1, variant: variant)
            var turns: [RecordedTurn] = []
            var rng = HarnessRNG(state: UInt64(n) &* 31 &+ (variant == .idiot ? 0 : 7))
            while turns.count < 4 * n, let seat = table.actor {
                let start = table
                var decisions: [IdiotDecision] = []
                if table.phase == .swapping {
                    let six = table.hands[seat] + table.faceUp[seat]
                    var costliest: [IdiotDecision] = []
                    for a in 0..<6 { for b in 0..<6 where b != a { for c in 0..<6 where c != a && c != b {
                        let faceUp = [six[a], six[b], six[c]]
                        let swaps = table.exchanges(to: IdiotSwapArrangement(hand: six.filter { !faceUp.contains($0) }, faceUp: faceUp), forSeat: seat) ?? []
                        if swaps.count > costliest.count { costliest = swaps }
                    } } }
                    decisions = costliest + [.ready]
                    for decision in decisions { _ = apply(&table, decision, by: seat, "payload swap round") }
                }
                while table.actor == seat, table.phase == .playing {
                    let decision = harnessDecision(table, seat: seat, rng: &rng)
                    _ = apply(&table, decision, by: seat, "payload play")
                    decisions.append(decision)
                }
                turns.append((seat, decisions, start))
                send(table, turns, chat, "\(variant.rawValue) \(n)-seat longest swap round, turn \(turns.count)", checkReplay: true)
            }

            // Whole games, a message at the end of every turn, the swap turns made the way the app makes them.
            for game in 0..<max(12, games / 20) {
                var table = IdiotTable.newGame(playerCount: n, seed: UInt64(game) &* 7_919 &+ UInt64(n), variant: variant)
                var turns: [RecordedTurn] = []
                while let seat = table.actor, turns.count < 2_000 {
                    let start = table
                    var decisions: [IdiotDecision] = []
                    if table.phase == .swapping {
                        let six = (table.hands[seat] + table.faceUp[seat]).shuffled(using: &rng)
                        decisions = (table.exchanges(to: IdiotSwapArrangement(hand: Array(six.suffix(3)), faceUp: Array(six.prefix(3))), forSeat: seat) ?? []) + [.ready]
                        for decision in decisions { _ = apply(&table, decision, by: seat, "payload game swap") }
                    }
                    while table.actor == seat, table.phase == .playing {
                        let decision = harnessDecision(table, seat: seat, rng: &rng)
                        _ = apply(&table, decision, by: seat, "payload game play")
                        decisions.append(decision)
                    }
                    turns.append((seat, decisions, start))
                    send(table, turns, chat, "\(variant.rawValue) \(n)-seat game \(game) turn \(turns.count)", checkReplay: turns.count % 9 == 0 || table.isOver)
                }
                check(table.isOver, "payload: \(variant.rawValue) \(n)-seat game \(game) didn't finish in 2000 turns")
            }
        }
    }
    print("payload: \(messages) messages (\(replayed) decoded and replayed), worst-case URL \(worst) chars (\(worstLabel)); Apple's limit is 5000, our budget 4000")

    // Invite: no start table, no turns; unclaimed seats round trip, and a joiner takes the seat the lobby keeps for it.
    let creator = UUID(), joiner = UUID()
    let invite = Envelope(sessionID: UUID(), turnNumber: 0, seats: [SeatedLobby.unclaimedSeat, creator, SeatedLobby.unclaimedSeat],
                          seatCardBacks: ["cardBackRed", "cardBackSwitzerland", "cardBackRed"], table: .newGame(playerCount: 3, seed: 7),
                          senderSeat: 1, chatSize: 3)
    let decodedInvite = try? decoder.decode(Envelope.self, from: encoder.encode(invite))
    check(decodedInvite?.table == invite.table && decodedInvite?.turnStartTable == nil && decodedInvite?.turns.isEmpty == true
          && decodedInvite?.openSeatCount == 2 && decodedInvite?.isWellFormed == true, "payload: invite round trip")
    check(decodedInvite?.replayedTurns().isEmpty == true, "payload: an invite has nothing to replay")
    // The engine's first swap goes to seat 0, so that seat is left for whoever fills the table (their join carries the first move).
    check(SeatedLobby.claimOrder(seatCount: 3, firstActor: invite.table.actor!) == [1, 2, 0], "payload: claim order \(SeatedLobby.claimOrder(seatCount: 3, firstActor: 0))")
    let joined = invite.joined(by: joiner, cardBack: "cardBackRed")
    check(joined?.seats == [SeatedLobby.unclaimedSeat, creator, joiner] && joined?.turnNumber == 1, "payload: a join takes the next seat in the claim order")

    // Tolerance: turns or a start table this version can't read, and a missing schema version, still decode; the
    // turn just isn't animated. A table that isn't well formed is refused whole.
    var object = try! JSONSerialization.jsonObject(with: encoder.encode(invite)) as! [String: Any]
    object["turns"] = "garbage"
    object["turnStartTable"] = ["not": "a table"]
    object["schemaVersion"] = nil
    let tolerant = try? decoder.decode(Envelope.self, from: JSONSerialization.data(withJSONObject: object))
    check(tolerant?.turns.isEmpty == true && tolerant?.turnStartTable == nil && tolerant?.schemaVersion == 1 && tolerant?.seats.count == 3,
          "payload: tolerant decoding")
    var badTable = try! JSONSerialization.jsonObject(with: encoder.encode(invite)) as! [String: Any]
    var tableObject = badTable["table"] as! [String: Any]
    tableObject["hands"] = [[Int]]()
    badTable["table"] = tableObject
    let refused = try? decoder.decode(Envelope.self, from: JSONSerialization.data(withJSONObject: badTable))
    check(refused.map { !$0.isWellFormed } ?? true, "payload: a table with no hands passed the envelope's check")
    // A table for more or fewer people than the message seats is refused too.
    let mismatched = Envelope(sessionID: UUID(), turnNumber: 0, seats: [creator, SeatedLobby.unclaimedSeat], seatCardBacks: nil,
                              table: .newGame(playerCount: 3, seed: 7), senderSeat: 0, chatSize: 3)
    check(!mismatched.isWellFormed, "payload: three hands for two seats passed the envelope's check")
}
