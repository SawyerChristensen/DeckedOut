//
//  EuchreGameState.swift
//  DeckedOut
//

import Foundation

// The message payload. Foundation-only (like EuchreEngine) so the engine harness can size-check real payloads.
//
// Euchre needs exactly 4 players, so there is no V1 (1v1) payload: even a 1v1 chat starts a lobby that fills as
// people join. Rules for changing this: bump `currentSchemaVersion` when older apps can no longer play a payload
// correctly, and make every new field Optional so older payloads still decode.

struct EuchreV2GameState: Codable, V2GameState {
    static let currentSchemaVersion = 1

    let schemaVersion: Int
    let sessionID: UUID
    let turnNumber: Int
    let seats: [UUID]                      // always 4 slots; unfilled ones are EuchreManager.unclaimedSeat
    let seatCardBacks: [String]?           // parallel to seats
    let table: EuchreTable                 // authoritative, after the sender's turn
    let turnStartTable: EuchreTable?       // the table when the sender's turn began; nil on invite/join messages
    let turnDecisions: [EuchreDecision]    // what the sender chose this turn, in order; [] on invite/join messages
    let lastActorSeat: Int?                // seat that made turnDecisions; nil for invite/join messages

    var deck: [Card] { [] }                // Euchre has no draw pile: the kitty is dead and only the up-card is public (in `table.upCard`)
    var discardPile: [Card] { [] }         // keeps MVC's generic summary-caption fallback (no "Discarded X of Y")
    var hands: [[Card]] { table.hands }
    var currentSeatIndex: Int { table.actor ?? 0 }

    enum CodingKeys: String, CodingKey {
        case schemaVersion, sessionID, turnNumber, seats, seatCardBacks, table, turnStartTable, turnDecisions, lastActorSeat
    }
}

extension EuchreV2GameState {
    // Tolerant decoding: a decision or start table this version can't read only costs the animation, never the game.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = (try? c.decodeIfPresent(Int.self, forKey: .schemaVersion)) ?? 1
        sessionID = try c.decode(UUID.self, forKey: .sessionID)
        turnNumber = try c.decode(Int.self, forKey: .turnNumber)
        seats = try c.decode([UUID].self, forKey: .seats)
        seatCardBacks = try? c.decodeIfPresent([String].self, forKey: .seatCardBacks)
        table = try c.decode(EuchreTable.self, forKey: .table)
        turnStartTable = (try? c.decodeIfPresent(EuchreTable.self, forKey: .turnStartTable)) ?? nil
        turnDecisions = (try? c.decode([EuchreDecision].self, forKey: .turnDecisions)) ?? []
        lastActorSeat = try? c.decodeIfPresent(Int.self, forKey: .lastActorSeat)
    }
}
