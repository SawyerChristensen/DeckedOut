//
//  SeatedTable.swift
//  DeckedOut
//
//  What the games built on a table engine have in common on the wire: the shape of a rules engine,
//  and the one message payload they all send. Foundation-only, like the engines themselves.
//
//  The session that loads and sends these is `TableSession` (Utility/TableSession.swift).
//

import Foundation

// MARK: - A rules engine

/// One thing that happened at the table, and the table once it had.
protocol SeatedStep: Equatable {
    associatedtype Table
    var after: Table { get }
}

/// A whole game as plain data: seat-indexed, deterministic, and free of UI. Everything a session needs
/// from a game's rules.
protocol SeatedTable: Codable, Equatable {
    associatedtype Decision: Codable & Equatable
    associatedtype Step: SeatedStep where Step.Table == Self

    /// Bumped when older apps can no longer play a payload correctly. Every field added to a table or
    /// a decision later must be Optional, so older payloads still decode.
    static var schemaVersion: Int { get }
    var seatCount: Int { get }
    /// The seat whose decision the game is waiting on; nil once the game is over.
    var actor: Int? { get }
    var isOver: Bool { get }

    /// Every array has an entry per seat and every index is in range: a payload is plain JSON that anyone in the
    /// chat can alter, and a table that fails this is never shown or played.
    var isWellFormed: Bool { get }

    mutating func apply(_ decision: Decision, by seat: Int) throws -> [Step]
}

/// One seat's turn: everything it decided before the turn passed to someone else.
struct SeatedTurn<Decision: Codable & Equatable>: Codable, Equatable {
    let seat: Int
    let decisions: [Decision]
}

// MARK: - Seats

enum SeatedLobby {
    /// A seat nobody has taken yet.
    static let unclaimedSeat = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!

    /// The two seats of a game in a two-person chat. Nobody joins such a game: a device knows its seat
    /// from who sent the message (`SeatedEnvelope.localIdentity`), which holds on every device a person
    /// owns and after a reinstall. A participant identifier does neither, as Messages scopes it to one
    /// installation.
    static let headToHeadSeats = [
        UUID(uuidString: "00000000-0000-0000-0000-0000000000A1")!,
        UUID(uuidString: "00000000-0000-0000-0000-0000000000B2")!,
    ]

    /// The order seats are taken in: the creator sits just after the seat that acts first, and the seat
    /// that acts first goes last. So the game always begins with whoever filled the table, and their
    /// first move is the message that tells everyone it has started.
    static func claimOrder(seatCount: Int, firstActor: Int) -> [Int] {
        guard seatCount > 0 else { return [] }
        return (1...seatCount).map { ((firstActor + $0) % seatCount + seatCount) % seatCount }
    }
}

// MARK: - The payload

/// The message payload of every game built on a table engine.
///
/// Rules for changing it: every new field is Optional, so payloads from older apps still decode.
struct SeatedEnvelope<Table: SeatedTable>: Codable {
    static var currentSchemaVersion: Int { Table.schemaVersion }

    let schemaVersion: Int
    let sessionID: UUID
    let turnNumber: Int
    let seats: [UUID]                      // one per seat; unfilled ones are SeatedLobby.unclaimedSeat
    let seatCardBacks: [String]?           // parallel to seats
    let table: Table                       // authoritative, after the sender's turn
    let turnStartTable: Table?             // the table before the oldest turn in `turns`; nil on invite/join messages
    let turns: [SeatedTurn<Table.Decision>] // the most recent turns, oldest first, ending with the sender's; [] on invite/join messages
    let senderSeat: Int?                   // seat of whoever sent this message (invites and joins too)
    let chatSize: Int?                     // people in the conversation when the game was made

    enum CodingKeys: String, CodingKey {
        case schemaVersion, sessionID, turnNumber, seats, seatCardBacks, table, turnStartTable, turns, senderSeat, chatSize
    }

    init(schemaVersion: Int = Table.schemaVersion, sessionID: UUID, turnNumber: Int, seats: [UUID], seatCardBacks: [String]?,
         table: Table, turnStartTable: Table? = nil, turns: [SeatedTurn<Table.Decision>] = [],
         senderSeat: Int? = nil, chatSize: Int? = nil) {
        self.schemaVersion = schemaVersion
        self.sessionID = sessionID
        self.turnNumber = turnNumber
        self.seats = seats
        self.seatCardBacks = seatCardBacks
        self.table = table
        self.turnStartTable = turnStartTable
        self.turns = turns
        self.senderSeat = senderSeat
        self.chatSize = chatSize
    }

    // Tolerant decoding: a turn or start table this version can't read only costs the animation, never the game.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = (try? c.decodeIfPresent(Int.self, forKey: .schemaVersion)) ?? 1
        sessionID = try c.decode(UUID.self, forKey: .sessionID)
        turnNumber = try c.decode(Int.self, forKey: .turnNumber)
        seats = try c.decode([UUID].self, forKey: .seats)
        seatCardBacks = (try? c.decodeIfPresent([String].self, forKey: .seatCardBacks)) ?? nil
        table = try c.decode(Table.self, forKey: .table)
        turnStartTable = (try? c.decodeIfPresent(Table.self, forKey: .turnStartTable)) ?? nil
        turns = (try? c.decode([SeatedTurn<Table.Decision>].self, forKey: .turns)) ?? []
        senderSeat = (try? c.decodeIfPresent(Int.self, forKey: .senderSeat)) ?? nil
        chatSize = (try? c.decodeIfPresent(Int.self, forKey: .chatSize)) ?? nil
    }
}

extension SeatedEnvelope {
    /// A two-person chat's game: both seats are known from who sent what, and there is no lobby.
    var isHeadToHead: Bool { seats == SeatedLobby.headToHeadSeats }
    var hasOpenSeat: Bool { seats.contains(SeatedLobby.unclaimedSeat) }
    var openSeatCount: Int { seats.filter { $0 == SeatedLobby.unclaimedSeat }.count }
    var claimedSeatCount: Int { seats.count - openSeatCount }

    /// Every seat belongs to somebody in the chat, and the chat has nobody to spare: whoever is still
    /// missing is the only person who could take the last seat.
    var isClosedTable: Bool { chatSize == seats.count }
    /// One seat left and one person left to take it: they take it with the Join button and no message of its own.
    var lastSeatNeedsNoMessage: Bool { openSeatCount == 1 && isClosedTable }

    /// The seat that took the last turn, and what it decided; nil and [] on invite/join messages.
    var lastActorSeat: Int? { turns.last?.seat }
    var turnDecisions: [Table.Decision] { turns.last?.decisions ?? [] }

    /// How many turns a payload carries. A player who comes back when it is their turn again is shown everything
    /// since their own last move, and what was left of that move if they closed before it had played out. In a
    /// trick game up to two tricks' worth of other seats can come between (the lead, the others, then the winner on
    /// the leader's left leads and the rest follow): 2 x (seats - 1) turns, and the player's own. Head to head the
    /// seats take turns: the other's and the player's own.
    static func turnLimit(seatCount: Int) -> Int { seatCount <= 2 ? 2 : 2 * seatCount - 1 }

    /// Seats, card backs and table agree with each other.
    var isWellFormed: Bool {
        // Every number this code adds to is bounded here, so a doctored payload can't overflow one (a trap, which
        // would take the extension down for everyone who opens the bubble).
        guard seats.count == table.seatCount, seats.count >= 2, (0...1_000_000).contains(turnNumber),
              chatSize.map({ (1...1_000).contains($0) }) ?? true, table.isWellFormed else { return false }
        // Who sent it and whose turns it carries are seats of this table: bubbles name people by these numbers.
        guard senderSeat.map({ seats.indices.contains($0) }) ?? true, turns.count <= Self.turnLimit(seatCount: seats.count),
              turns.allSatisfy({ seats.indices.contains($0.seat) }) else { return false }
        if isHeadToHead { return senderSeat.map { (0...1).contains($0) } ?? false }
        return !seats.contains { SeatedLobby.headToHeadSeats.contains($0) }
    }

    var cardBacks: [String] {
        var backs = seatCardBacks ?? []
        if backs.count < seats.count {
            backs.append(contentsOf: Array(repeating: "cardBackRed", count: seats.count - backs.count))
        }
        return Array(backs.prefix(seats.count))
    }

    /// The card back of whoever sent this message: the creator's on an invite, the joiner's on a join. Seats don't
    /// fill in index order, so the bubble can't work it out by counting.
    var senderCardBack: String? {
        guard let seat = senderSeat, cardBacks.indices.contains(seat) else { return nil }
        return cardBacks[seat]
    }

    /// The bubble shows the invite: seats are still open, or it is the first message of a head-to-head game
    /// (which has no seats to fill, and still has to read as an invitation to the person it was sent to).
    var showsInvite: Bool { hasOpenSeat || (isHeadToHead && turnNumber == 0) }

    /// Who this device is at the table: the identifier to look for in `seats`.
    ///
    /// In a group that is the device's own participant identifier, which it wrote into a seat by
    /// joining. Head to head it is the seat of whoever sent the message, or the other one.
    func localIdentity(for participant: UUID, isFromMe: Bool) -> UUID {
        guard isHeadToHead, let sender = senderSeat, (0...1).contains(sender) else { return participant }
        return seats[isFromMe ? sender : 1 - sender]
    }

    /// The seat this device has, if any.
    func seat(for participant: UUID, isFromMe: Bool) -> Int? {
        seats.firstIndex(of: localIdentity(for: participant, isFromMe: isFromMe))
    }

    /// The seat the next person to join takes.
    var nextOpenSeat: Int? {
        SeatedLobby.claimOrder(seatCount: seats.count, firstActor: table.actor ?? 0)
            .first { seats.indices.contains($0) && seats[$0] == SeatedLobby.unclaimedSeat }
    }

    /// This lobby with `participant` in the next open seat. Joining is not a decision: the table is untouched.
    func joined(by participant: UUID, cardBack: String) -> SeatedEnvelope? {
        guard !isHeadToHead, schemaVersion <= Table.schemaVersion, !seats.contains(participant), let open = nextOpenSeat else { return nil }
        var newSeats = seats
        newSeats[open] = participant
        var backs = cardBacks
        backs[open] = cardBack
        return SeatedEnvelope(sessionID: sessionID, turnNumber: turnNumber + 1, seats: newSeats, seatCardBacks: backs,
                              table: table, senderSeat: open, chatSize: chatSize)
    }

    /// One recorded turn played out again: the table it began on, and what happened.
    struct ReplayedTurn {
        let number: Int        // the turn number of the message that sent it
        let seat: Int
        let decisions: [Table.Decision]
        let start: Table
        let steps: [Table.Step]
    }

    /// The recorded turns, re-simulated from `turnStartTable`; [] if there are none, or if they don't lead to `table`
    /// (then the table is simply shown as sent).
    func replayedTurns() -> [ReplayedTurn] {
        guard let start = turnStartTable, !turns.isEmpty, start.seatCount == seats.count, start.isWellFormed,
              turns.allSatisfy({ seats.indices.contains($0.seat) }) else { return [] }
        var current = start
        var replayed: [ReplayedTurn] = []
        for (index, turn) in turns.enumerated() {
            let turnStart = current
            var steps: [Table.Step] = []
            for decision in turn.decisions {
                guard let more = try? current.apply(decision, by: turn.seat) else { return [] }
                steps += more
            }
            replayed.append(ReplayedTurn(number: turnNumber - (turns.count - 1 - index), seat: turn.seat, decisions: turn.decisions, start: turnStart, steps: steps))
        }
        return current == table ? replayed : []
    }

    /// Whether `self` is a later turn of the game `earlier` belongs to, with the same people in the same
    /// seats. A later turn of a different seating is the other side of a join race, not this game's future.
    func continues(_ earlier: SeatedEnvelope) -> Bool {
        guard sessionID == earlier.sessionID, turnNumber > earlier.turnNumber, seats.count == earlier.seats.count else { return false }
        return zip(earlier.seats, seats).allSatisfy { $0 == SeatedLobby.unclaimedSeat || $0 == $1 }
    }
}
