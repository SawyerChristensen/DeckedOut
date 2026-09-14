import Foundation

/// The message URL exactly as MessagesViewController builds it.
func messageURLLength(is1v1: Bool, stateData: Data) -> Int {
    var components = URLComponents()
    components.queryItems = [
        URLQueryItem(name: "is1v1", value: String(is1v1)),
        URLQueryItem(name: "gameType", value: "cribbage"),
        URLQueryItem(name: "gameState", value: stateData.base64EncodedString())]
    return components.url?.absoluteString.count ?? .max
}

/// Payload size (SPEC A5) and decoding tolerance (A3).
func runPayloadChecks() {
    let encoder = JSONEncoder(), decoder = JSONDecoder()
    let back = "cardBackSwitzerland"

    // Worst case V1: two over-full tables and 8 decisions.
    let v1Table = overfullTable(players: 2)
    let decisions: [CribbageDecision] = [.discard(cs("10S 10H"))] + Array(repeating: .play(c("KD")), count: 7)
    let v1 = CribbageGameState(schemaVersion: 1, sessionID: UUID(), turnNumber: 9_999, senderSeat: 1, table: v1Table, turnStartTable: v1Table,
                               turnDecisions: decisions, senderCardBack: back, receiverCardBack: back)
    let v1Data = try! encoder.encode(v1)
    let v1Length = messageURLLength(is1v1: true, stateData: v1Data)
    check(v1Length < 4000, "payload: worst-case V1 URL is \(v1Length) characters")

    // Worst case 4-seat V2.
    let v2Table = overfullTable(players: 4)
    let v2 = CribbageV2GameState(schemaVersion: 1, sessionID: UUID(), turnNumber: 9_999, seats: (0..<4).map { _ in UUID() },
                                 seatCardBacks: Array(repeating: back, count: 4), table: v2Table, turnStartTable: v2Table,
                                 turnDecisions: decisions, lastActorSeat: 3)
    let v2Data = try! encoder.encode(v2)
    let v2Length = messageURLLength(is1v1: false, stateData: v2Data)
    check(v2Length < 4000, "payload: worst-case 4-seat V2 URL is \(v2Length) characters")
    print("payload: worst-case V1 URL \(v1Length) chars, worst-case 4-seat V2 URL \(v2Length) chars (Apple's limit is 5000)")

    // The two payload versions never decode as each other.
    check((try? decoder.decode(CribbageV2GameState.self, from: v1Data)) == nil, "payload: V1 decoded as V2")
    check((try? decoder.decode(CribbageGameState.self, from: v2Data)) == nil, "payload: V2 decoded as V1")

    // Invite: no start table, no decisions.
    let invite = CribbageGameState(schemaVersion: 1, sessionID: UUID(), turnNumber: 0, senderSeat: 0,
                                   table: .newGame(playerCount: 2, seed: (1 << 53) - 1), turnStartTable: nil, turnDecisions: [],
                                   senderCardBack: back, receiverCardBack: nil)
    let inviteData = try! encoder.encode(invite)
    let decodedInvite = try? decoder.decode(CribbageGameState.self, from: inviteData)
    check(decodedInvite?.table == invite.table && decodedInvite?.turnStartTable == nil && decodedInvite?.receiverCardBack == nil, "payload: invite round trip")

    // Tolerance: an unknown decision and a missing schema version still decode (the turn just won't animate).
    var object = try! JSONSerialization.jsonObject(with: v1Data) as! [String: Any]
    object["turnDecisions"] = [["pass": [String: Any]()]]
    object["schemaVersion"] = nil
    let tolerant = try? decoder.decode(CribbageGameState.self, from: JSONSerialization.data(withJSONObject: object))
    check(tolerant?.turnDecisions == [] && tolerant?.schemaVersion == 1 && tolerant?.table == v1Table, "payload: tolerant V1 decoding")

    var v2Object = try! JSONSerialization.jsonObject(with: v2Data) as! [String: Any]
    v2Object["turnDecisions"] = "garbage"
    v2Object["turnStartTable"] = ["not": "a table"]
    let tolerantV2 = try? decoder.decode(CribbageV2GameState.self, from: JSONSerialization.data(withJSONObject: v2Object))
    check(tolerantV2?.turnDecisions == [] && tolerantV2?.turnStartTable == nil && tolerantV2?.seats.count == 4, "payload: tolerant V2 decoding")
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
