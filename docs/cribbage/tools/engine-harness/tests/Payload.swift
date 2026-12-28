import Foundation

/// The message URL exactly as MessagesViewController builds it.
func messageURLLength(isHeadToHead: Bool, stateData: Data) -> Int {
    var components = URLComponents()
    components.queryItems = [
        URLQueryItem(name: "is1v1", value: String(isHeadToHead)),
        URLQueryItem(name: "gameType", value: "cribbage"),
        URLQueryItem(name: "gameState", value: stateData.base64EncodedString())]
    return components.url?.absoluteString.count ?? .max
}

/// Payload size (SPEC A5), decoding tolerance (A3), who sits where, and what a malformed payload is refused for.
func runPayloadChecks() {
    let encoder = JSONEncoder(), decoder = JSONDecoder()
    let back = "cardBackSwitzerland"

    // Worst case per table size: two over-full tables and as many turns as a payload carries, each as long as a turn
    // can be (a discard, then all four cards laid while everyone else is go).
    let longTurn: [CribbageDecision] = [.discard(cs("10S 10H"))] + Array(repeating: .play(c("KD")), count: 4)
    var lengths: [String] = []
    for players in 2...4 {
        let table = overfullTable(players: players)
        let seats = players == 2 ? SeatedLobby.headToHeadSeats : (0..<players).map { _ in UUID() }
        let turns = (0..<CribbageV2GameState.turnLimit(seatCount: players)).map { SeatedTurn(seat: $0 % players, decisions: longTurn) }
        let state = CribbageV2GameState(sessionID: UUID(), turnNumber: 9_999, seats: seats, seatCardBacks: Array(repeating: back, count: players),
                                        table: table, turnStartTable: table, turns: turns, senderSeat: players - 1, chatSize: 32)
        let length = messageURLLength(isHeadToHead: players == 2, stateData: try! encoder.encode(state))
        check(length < 4000, "payload: worst-case \(players)-seat URL is \(length) characters")
        lengths.append("\(players) seats \(length)")
    }
    print("payload: worst-case URL lengths: \(lengths.joined(separator: ", ")) chars (Apple's limit is 5000)")

    // Head to head: the invite carries no turns, and each device finds its seat from who sent the message.
    let invite = CribbageV2GameState(sessionID: UUID(), turnNumber: 0, seats: SeatedLobby.headToHeadSeats, seatCardBacks: [back, back],
                                     table: .newGame(playerCount: 2, seed: (1 << 53) - 1), senderSeat: 0, chatSize: 2)
    let inviteData = try! encoder.encode(invite)
    let decodedInvite = try? decoder.decode(CribbageV2GameState.self, from: inviteData)
    check(decodedInvite?.table == invite.table && decodedInvite?.turnStartTable == nil && decodedInvite?.turns == [], "payload: invite round trip")
    check(decodedInvite?.isWellFormed == true && decodedInvite?.isHeadToHead == true && decodedInvite?.hasOpenSeat == false, "payload: a head-to-head invite is well formed and has no open seat")
    let stranger = UUID()
    check(decodedInvite?.seat(for: stranger, isFromMe: true) == 0 && decodedInvite?.seat(for: stranger, isFromMe: false) == 1,
          "payload: head to head, the sender has the sender's seat and the other device the other one")
    check(invite.table.actor == 1, "payload: head to head, the invited player (not the sender in seat 0) acts first")

    // A group lobby: the creator sits just after the seat that acts first, which is the last to fill.
    for players in 3...4 {
        let table = CribbageTable.newGame(playerCount: players, seed: 7)
        let order = SeatedLobby.claimOrder(seatCount: players, firstActor: table.actor ?? 0)
        var seats = Array(repeating: SeatedLobby.unclaimedSeat, count: players)
        seats[order[0]] = UUID()
        var lobby = CribbageV2GameState(sessionID: UUID(), turnNumber: 0, seats: seats, seatCardBacks: nil, table: table, senderSeat: order[0], chatSize: players)
        check(lobby.isWellFormed && lobby.hasOpenSeat, "payload: a \(players)-seat lobby is well formed")
        var taken = [order[0]]
        while let seat = lobby.nextOpenSeat, let joined = lobby.joined(by: UUID(), cardBack: back) {
            taken.append(seat)
            lobby = joined
        }
        check(taken == order && taken.last == table.actor && !lobby.hasOpenSeat, "payload: \(players) seats fill in \(taken), the first to act last")
    }

    // Tolerance: an unknown decision or an unreadable start table still decodes (the turns just won't animate),
    // and a missing schema version reads as 1.
    let played = CribbageV2GameState(sessionID: UUID(), turnNumber: 3, seats: SeatedLobby.headToHeadSeats, seatCardBacks: [back, back],
                                     table: invite.table, turnStartTable: invite.table, turns: [SeatedTurn(seat: 1, decisions: longTurn)],
                                     senderSeat: 1, chatSize: 2)
    var object = try! JSONSerialization.jsonObject(with: try! encoder.encode(played)) as! [String: Any]
    object["turns"] = [["seat": 1, "decisions": [["pass": [String: Any]()]]]]
    object["turnStartTable"] = ["not": "a table"]
    object["schemaVersion"] = nil
    let tolerant = try? decoder.decode(CribbageV2GameState.self, from: JSONSerialization.data(withJSONObject: object))
    check(tolerant?.turns == [] && tolerant?.turnStartTable == nil && tolerant?.schemaVersion == 1 && tolerant?.table == invite.table,
          "payload: tolerant decoding")
    check(tolerant?.replayedTurns().isEmpty == true, "payload: turns that can't be read aren't replayed")

    // Turns that don't lead to the table sent are not replayed: the table is shown as sent.
    check(played.replayedTurns().isEmpty, "payload: turns that don't lead to the table were replayed")

    runMalformedTableChecks()
}

/// A payload is plain JSON that anyone in the chat can alter: every table that would trap or stall a view, the
/// engine or the bubble is refused by `isWellFormed` before it gets that far.
private func runMalformedTableChecks() {
    let fresh = CribbageTable.newGame(playerCount: 3, seed: 11)
    var pegging = CribbageTable.newGame(playerCount: 2, seed: 11)
    while pegging.phase == .discarding, let seat = pegging.actor {
        _ = try? pegging.apply(.discard(Array(pegging.hands[seat].prefix(pegging.cardsToDiscard))), by: seat)
    }
    check(fresh.isWellFormed && pegging.isWellFormed && pegging.phase == .pegging, "malformed: the tables the checks start from are well formed")

    func refused(_ name: String, from base: CribbageTable, _ change: (inout CribbageTable) -> Void) {
        var table = base
        change(&table)
        check(!table.isWellFormed, "malformed: a table with \(name) passed isWellFormed")
        // It must also survive the JSON round trip a real payload takes, and still be refused.
        if let data = try? JSONEncoder().encode(table), let decoded = try? JSONDecoder().decode(CribbageTable.self, from: data) {
            check(!decoded.isWellFormed, "malformed: a decoded table with \(name) passed isWellFormed")
        }
    }

    refused("one hand too few", from: fresh) { $0.hands.removeLast() }
    refused("one kept hand too few", from: fresh) { $0.keptHands.removeLast() }
    refused("no played piles", from: fresh) { $0.playedCards = [] }
    refused("a short go list", from: fresh) { $0.saidGo = [false] }
    refused("a score per seat missing", from: fresh) { $0.scores.removeLast() }
    refused("a back peg missing", from: fresh) { $0.previousScores = [] }
    refused("a dealer out of range", from: fresh) { $0.dealer = 3 }
    refused("a negative dealer", from: fresh) { $0.dealer = -1 }
    refused("a negative hand number", from: fresh) { $0.handNumber = -1 }
    refused("an absurd hand number", from: fresh) { $0.handNumber = .max }
    refused("a score over 121", from: fresh) { $0.scores[0] = 122 }
    refused("a negative score", from: fresh) { $0.scores[0] = -5; $0.previousScores[0] = -5 }
    refused("a back peg ahead of the front one", from: fresh) { $0.previousScores[1] = 9 }
    refused("a winner out of range", from: fresh) { $0.winningTeam = 3 }
    refused("a card held twice", from: fresh) { $0.hands[1][0] = $0.hands[0][0] }
    refused("an oversized hand", from: fresh) { table in
        let extra = Array(table.deck.prefix(20))
        table.hands[0] += extra
    }
    refused("a short hand that hasn't discarded", from: fresh) { $0.hands[0].removeLast() }
    refused("everyone discarded but no starter", from: fresh) { table in
        for seat in 0..<3 { table.hands[seat].removeLast(); table.keptHands[seat] = table.hands[seat] }
    }
    refused("a starter while discarding", from: fresh) { $0.starter = $0.cutCard }
    refused("the game over without a winner", from: fresh) { $0.phase = .gameOver }

    refused("nobody to play", from: pegging) { $0.nextToPlay = nil }
    refused("the next seat out of range", from: pegging) { $0.nextToPlay = 2 }
    refused("the last player out of range", from: pegging) { $0.lastPlayer = -1 }
    refused("no starter during the play", from: pegging) { $0.starter = nil }
    refused("a kept hand missing during the play", from: pegging) { $0.keptHands[0] = [] }
    refused("an oversized crib", from: pegging) { table in
        let extra = Array(table.deck.prefix(3))
        table.crib += extra
    }
    refused("a count over 31", from: pegging) { $0.count = 32 }
    refused("a seat to play that can't", from: pegging) { table in
        guard let seat = table.nextToPlay else { return }
        table.hands[seat] = []
    }

    // Tables that index nothing out of range and still can't come from the engine: the pile, the show panel and
    // the board would be drawing cards and scores that contradict each other.
    var played = pegging
    if let seat = played.actor, let card = played.legalPlays(forSeat: seat).first { _ = try? played.apply(.play(card), by: seat) }
    check(played.isWellFormed && played.countCards.count == 1 && played.phase == .pegging, "malformed: the table after one card is well formed")

    refused("a hand number no game reaches", from: fresh) { $0.handNumber = 999 }
    refused("more hands finished than points pegged", from: fresh) { $0.handNumber = 4 }
    refused("the cut card also in a hand", from: fresh) { $0.hands[0][0] = $0.cutCard }
    refused("a card played while discarding", from: fresh) { table in
        table.playedCards[0] = [table.hands[0].removeLast()]
    }
    refused("a starter that isn't the cut card", from: pegging) { $0.starter = $0.deck.first }
    refused("a winner while the hand is being played", from: pegging) { $0.winningTeam = 0 }
    refused("121 points and nobody the winner", from: pegging) { $0.scores[0] = 121; $0.previousScores[0] = 100 }
    refused("the game over at 0-0", from: pegging) { $0.phase = .gameOver; $0.winningTeam = 0; $0.nextToPlay = nil }
    refused("every score at 121", from: pegging) { table in
        table.scores = [121, 121]
        table.previousScores = [100, 100]
        table.winningTeam = 0
        table.phase = .gameOver
        table.nextToPlay = nil
    }
    refused("a kept hand of one card four times", from: pegging) { $0.keptHands[0] = Array(repeating: $0.keptHands[0][0], count: 4) }
    refused("a kept hand that isn't the cards held", from: pegging) { table in
        table.keptHands[0] = Array(table.deck.prefix(4))
    }
    refused("a count with no cards", from: pegging) { $0.count = 20 }
    refused("a last player before any card", from: pegging) { $0.lastPlayer = 0 }
    refused("a hand refilled from the deck during the play", from: played) { table in
        guard let seat = table.lastPlayer, let card = table.deck.first else { return }
        table.hands[seat].append(card)
    }
    refused("a count card repeated", from: played) { table in
        table.countCards += table.countCards
        table.count *= 2
    }
    refused("a count card nobody played", from: played) { table in
        guard let card = table.deck.first(where: { CribbageScorer.countingValue($0) == table.count }) else { return }
        table.countCards = [card]
    }
    refused("a count that isn't its cards' total", from: played) { $0.count += 1 }
    refused("a card played and nobody the last player", from: played) { $0.lastPlayer = nil }
    refused("the newest card laid by another seat", from: played) { table in
        guard let last = table.lastPlayer else { return }
        table.lastPlayer = 1 - last
    }

    // The envelope: seats and table have to agree, and the two fixed head-to-head seats never appear in a lobby.
    func envelope(seats: [UUID], table: CribbageTable, senderSeat: Int?) -> CribbageV2GameState {
        CribbageV2GameState(sessionID: UUID(), turnNumber: 1, seats: seats, seatCardBacks: nil, table: table, senderSeat: senderSeat, chatSize: seats.count)
    }
    check(!envelope(seats: SeatedLobby.headToHeadSeats, table: fresh, senderSeat: 0).isWellFormed, "malformed: two seats on a three-hand table passed")
    check(!envelope(seats: SeatedLobby.headToHeadSeats, table: pegging, senderSeat: nil).isWellFormed, "malformed: head to head without a sender seat passed")
    check(!envelope(seats: [UUID(), SeatedLobby.headToHeadSeats[0], UUID()], table: fresh, senderSeat: 0).isWellFormed, "malformed: a head-to-head seat in a lobby passed")
    check(envelope(seats: SeatedLobby.headToHeadSeats, table: pegging, senderSeat: 1).isWellFormed, "malformed: a sound head-to-head payload was refused")
}

/// A table with every field at its longest plausible encoding: more cards than can coexist, two-digit ids, three-digit scores.
private func overfullTable(players: Int) -> CribbageTable {
    let twoDigit = (10..<52).map { Card(suit: Suit(rawValue: $0 / 13)!, rank: Rank(rawValue: $0 % 13)!) }
    var cards = twoDigit.makeIterator()
    func take(_ count: Int) -> [Card] { (0..<count).map { _ in cards.next() ?? c("KD") } }

    var table = CribbageTable.newGame(playerCount: players, seed: (1 << 53) - 1)
    table.handNumber = 40
    table.hands = (0..<players).map { _ in take(table.handSize) }
    table.keptHands = (0..<players).map { _ in take(4) }
    table.playedCards = (0..<players).map { _ in take(4) }
    table.crib = take(4)
    table.countCards = take(players == 2 ? 8 : 13)
    table.count = 31
    table.cutCard = c("QD")
    table.starter = c("QD")
    table.nextToPlay = players - 1
    table.lastPlayer = players - 1
    table.saidGo = Array(repeating: true, count: players)
    table.scores = Array(repeating: 120, count: table.teamCount)
    table.previousScores = Array(repeating: 119, count: table.teamCount)
    table.winningTeam = table.teamCount - 1
    return table
}
