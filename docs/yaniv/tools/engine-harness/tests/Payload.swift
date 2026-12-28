import Foundation

/// The message URL exactly as MessagesViewController builds it.
func messageURLLength(stateData: Data) -> Int {
    var components = URLComponents()
    components.queryItems = [
        URLQueryItem(name: "is1v1", value: "false"),
        URLQueryItem(name: "gameType", value: "yaniv2"),
        URLQueryItem(name: "gameState", value: stateData.base64EncodedString())]
    return components.url?.absoluteString.count ?? .max
}

/// Payload size (SPEC §3.3) and decoding tolerance, on the payload the game really sends: `SeatedEnvelope<YanivTable>`
/// with the table, the table the oldest carried turn began on, and as many turns as the envelope carries
/// (`turnLimit`). A turn is one decision, or a Yaniv call and the first discard of the round it began. The whole
/// deck is in every table (hands, stock and pile always add up to 54 cards), so the size hardly moves through a game.
func runPayloadChecks() {
    let encoder = JSONEncoder(), decoder = JSONDecoder()
    let back = "cardBackSwitzerland"
    var worst = 0

    for n in 2...5 {
        var rng = HarnessRNG(state: UInt64(n) &* 9_176)
        var table = YanivTable.newGame(playerCount: n, seed: (1 << 53) - 1)
        let limit = YanivV2GameState.turnLimit(seatCount: n)
        var turns: [(start: YanivTable, turn: SeatedTurn<YanivDecision>)] = []
        var sent = 0

        while sent < 400 {
            guard let actor = table.actor else {
                // The game ended: deal another, so every table size is measured over the same number of messages.
                table = YanivTable.newGame(playerCount: n, seed: (1 << 53) - 1 - UInt64(sent))
                turns = []
                continue
            }
            // One seat's turn: a call that starts the caller's own next round travels with the discard after it.
            let start = table
            var decisions: [YanivDecision] = []
            while table.actor == actor {
                let hand = table.hands[actor]
                let fiveCardRun = hand.count == 5 && YanivTable.isValidCombo(hand) ? hand : nil
                let decision: YanivDecision = table.canCallYaniv(forSeat: actor) && decisions.isEmpty && rng.next() % 3 == 0
                    ? .callYaniv
                    : .discardAndDraw(discard: fiveCardRun ?? [hand[Int(rng.next() % UInt64(hand.count))]],
                                      source: [.stock, .pickupFirst, .pickupLast][Int(rng.next() % 3)])
                guard (try? table.apply(decision, by: actor)) != nil else { check(false, "payload: a legal decision was refused"); return }
                decisions.append(decision)
            }
            turns.append((start, SeatedTurn(seat: actor, decisions: decisions)))
            if turns.count > limit { turns.removeFirst() }
            sent += 1

            let state = YanivV2GameState(sessionID: UUID(), turnNumber: 9_999, seats: (0..<n).map { _ in UUID() },
                                         seatCardBacks: Array(repeating: back, count: n), table: table, turnStartTable: turns[0].start,
                                         turns: turns.map(\.turn), senderSeat: actor, chatSize: 32)
            check(state.isWellFormed, "payload: a \(n)-seat message isn't well formed")
            guard let data = try? encoder.encode(state) else { check(false, "payload: encoding failed"); return }
            let length = messageURLLength(stateData: data)
            worst = max(worst, length)
            check(length < 4000, "payload: \(n)-seat turn URL is \(length) characters")

            let decoded = try? decoder.decode(YanivV2GameState.self, from: data)
            check(decoded?.table == table && decoded?.turnStartTable == turns[0].start && decoded?.turns == turns.map(\.turn) && decoded?.seats == state.seats,
                  "payload: \(n)-seat round trip")
            // Every device plays the carried turns out again and must arrive at the table that was sent.
            let replayed = decoded?.replayedTurns() ?? []
            check(replayed.count == turns.count && replayed.last?.steps.last?.after == table, "payload: \(n)-seat replay of \(turns.count) turns")
        }
    }
    print("payload: worst-case URL \(worst) chars over 2-5 seats (Apple's limit is 5000, our budget 4000)")

    // Invite: no start table, no turns; unclaimed seats round trip.
    let invite = YanivV2GameState(sessionID: UUID(), turnNumber: 0, seats: [UUID(), SeatedLobby.unclaimedSeat, SeatedLobby.unclaimedSeat],
                                  seatCardBacks: [back, "cardBackRed", "cardBackRed"], table: .newGame(playerCount: 3, seed: 7),
                                  senderSeat: 0, chatSize: 3)
    guard let inviteData = try? encoder.encode(invite) else { check(false, "payload: encoding the invite failed"); return }
    let decodedInvite = try? decoder.decode(YanivV2GameState.self, from: inviteData)
    check(decodedInvite?.table == invite.table && decodedInvite?.turnStartTable == nil && decodedInvite?.openSeatCount == 2 && decodedInvite?.showsInvite == true,
          "payload: invite round trip")
    check(decodedInvite?.isWellFormed == true && decodedInvite?.replayedTurns().isEmpty == true, "payload: the invite is well formed and has no turns")

    // Tolerance: unreadable turns, a broken start table and a missing schema version still decode (the turn just won't animate).
    guard var object = (try? JSONSerialization.jsonObject(with: inviteData)) as? [String: Any] else { check(false, "payload: invite isn't an object"); return }
    object["turns"] = "garbage"
    object["turnStartTable"] = ["not": "a table"]
    object["schemaVersion"] = nil
    let tolerant = (try? JSONSerialization.data(withJSONObject: object)).flatMap { try? decoder.decode(YanivV2GameState.self, from: $0) }
    check(tolerant?.turns == [] && tolerant?.turnStartTable == nil && tolerant?.schemaVersion == 1 && tolerant?.seats.count == 3,
          "payload: tolerant decoding")

    // A table that isn't one never becomes a game: the bubble and the session both ask the envelope first.
    object["turns"] = []
    object["turnStartTable"] = nil
    if var brokenTable = object["table"] as? [String: Any] {
        brokenTable["currentSeat"] = 7
        object["table"] = brokenTable
        let broken = (try? JSONSerialization.data(withJSONObject: object)).flatMap { try? decoder.decode(YanivV2GameState.self, from: $0) }
        check(broken != nil && broken?.isWellFormed == false, "payload: a table with a seat out of range passed")
    } else {
        check(false, "payload: the invite has no table")
    }

    check(decodedInvite?.roundCaller == nil, "payload: an invite names a caller")
    runRoundCallerChecks()
}

/// A resting 54-card table with these hands (card ids), the rest of the deck in the pile (one card) and the stock.
func dealtTable(hands: [[Int]], scores: [Int], current: Int) -> YanivTable {
    var table = YanivTable.newGame(playerCount: hands.count, seed: 7)
    let held = Set(hands.joined())
    let rest = (0..<54).filter { !held.contains($0) }.map(YanivCard.init(id:))
    table.hands = hands.map { $0.map(YanivCard.init(id:)) }
    table.discardPile = [rest[0]]
    table.lastPlayCount = 1
    table.stock = Array(rest.dropFirst())
    table.scores = scores
    table.currentSeat = current
    return table
}

/// `roundCaller` is what the bubble's "called Yaniv!" line is made from, read straight off a payload. The envelope's
/// own check refuses a recorded turn that names a seat outside the table, and `roundCaller` keeps its own bound all
/// the same: whatever number a message puts there, the caller is a seat at the table or nobody, because the bubble
/// does arithmetic on it (seat names count from the viewer's own seat).
func runRoundCallerChecks() {
    let encoder = JSONEncoder(), decoder = JSONDecoder()
    func sent(_ state: YanivV2GameState) -> YanivV2GameState? {
        (try? encoder.encode(state)).flatMap { try? decoder.decode(YanivV2GameState.self, from: $0) }
    }
    let people = [UUID(), UUID(), UUID()]

    // Seat 1 calls with 3 against 30 and 20, wins the round, and makes the first discard of the next: one turn.
    let start = dealtTable(hands: [[9, 10, 11], [0, 1], [22, 23]], scores: [0, 0, 0], current: 1)
    var table = start
    guard (try? table.apply(.callYaniv, by: 1)) != nil, table.actor == 1, let first = table.hands[1].first,
          (try? table.apply(.discardAndDraw(discard: [first], source: .stock), by: 1)) != nil else {
        check(false, "caller: the scenario's own turn was refused")
        return
    }
    let decisions: [YanivDecision] = [.callYaniv, .discardAndDraw(discard: [first], source: .stock)]
    func message(turnSeat: Int, decisions: [YanivDecision] = decisions) -> YanivV2GameState {
        YanivV2GameState(sessionID: UUID(), turnNumber: 9, seats: people, seatCardBacks: nil, table: table, turnStartTable: start,
                         turns: [SeatedTurn(seat: turnSeat, decisions: decisions)], senderSeat: 1, chatSize: 3)
    }

    let real = sent(message(turnSeat: 1))
    check(real?.isWellFormed == true && real?.replayedTurns().count == 1, "caller: the real message isn't well formed or doesn't replay")
    check(real?.roundCaller == 1, "caller: the seat that called isn't named (\(String(describing: real?.roundCaller)))")

    for seat in [Int.max, Int.min, Int.max - 1, Int.min + 1, -1, 3, 5, 1_000] {
        let doctored = sent(message(turnSeat: seat))
        check(doctored != nil && doctored?.lastActorSeat == seat, "caller: seat \(seat) didn't survive the wire")
        check(doctored?.roundCaller == nil, "caller: a turn by seat \(seat), which isn't at the table, names a caller")
        check(doctored?.isWellFormed == false, "caller: the envelope takes a turn by seat \(seat), which isn't at the table")
        check(doctored?.replayedTurns().isEmpty == true, "caller: a turn by seat \(seat) was replayed")
    }

    // A turn without a call names nobody, whoever took it.
    let plain = sent(message(turnSeat: 1, decisions: [decisions[1]]))
    check(plain?.roundCaller == nil, "caller: a turn without a call names a caller")

    // The call that ends the game is told by the result, not by a line about who called.
    let finalStart = dealtTable(hands: [[9, 10, 11], [52, 0]], scores: [190, 150], current: 1)
    var finished = finalStart
    guard (try? finished.apply(.callYaniv, by: 1)) != nil, finished.isOver else {
        check(false, "caller: the game-ending call didn't end the game")
        return
    }
    let last = sent(YanivV2GameState(sessionID: UUID(), turnNumber: 9, seats: SeatedLobby.headToHeadSeats, seatCardBacks: nil, table: finished,
                                     turnStartTable: finalStart, turns: [SeatedTurn(seat: 1, decisions: [.callYaniv])], senderSeat: 1, chatSize: 2))
    check(last?.isWellFormed == true && last?.roundCaller == nil, "caller: a finished game still names a caller")
}
