//
//  IdiotGameState.swift
//  DeckedOut
//

import Foundation

// The message payload. Foundation-only (like IdiotEngine) so the engine harness can size-check real payloads.
//
// Idiot has no V1 (1v1) payload: even a 1v1 chat starts a two-seat lobby that fills when the other player joins.
// Rules for changing this: bump `currentSchemaVersion` when older apps can no longer play a payload correctly,
// and make every new field Optional so older payloads still decode.

struct IdiotV2GameState: Codable, V2GameState {
    static let currentSchemaVersion = 1

    let schemaVersion: Int
    let sessionID: UUID
    let turnNumber: Int
    let seats: [UUID]                      // 2...5 slots; unfilled ones are IdiotManager.unclaimedSeat
    let seatCardBacks: [String]?           // parallel to seats
    let table: IdiotTable                  // authoritative, after the sender's turn
    let turnStartTable: IdiotTable?        // the table when the sender's turn began; nil on invite/join messages
    let turnDecisions: [IdiotDecision]     // what the sender chose this turn, in order; [] on invite/join messages
    let lastActorSeat: Int?                // seat that made turnDecisions; nil for invite/join messages

    var deck: [Card] { table.stock }       // the draw pile; nothing in the app mutates it through this
    var discardPile: [Card] { [] }         // keeps MVC's generic summary-caption fallback (no "Discarded X of Y")
    var hands: [[Card]] { table.hands }
    var currentSeatIndex: Int { table.actor ?? 0 }

    enum CodingKeys: String, CodingKey {
        case schemaVersion, sessionID, turnNumber, seats, seatCardBacks, table, turnStartTable, turnDecisions, lastActorSeat
    }
}

extension IdiotV2GameState {
    // Tolerant decoding: a decision or start table this version can't read only costs the animation, never the game.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = (try? c.decodeIfPresent(Int.self, forKey: .schemaVersion)) ?? 1
        sessionID = try c.decode(UUID.self, forKey: .sessionID)
        turnNumber = try c.decode(Int.self, forKey: .turnNumber)
        seats = try c.decode([UUID].self, forKey: .seats)
        seatCardBacks = try? c.decodeIfPresent([String].self, forKey: .seatCardBacks)
        table = try c.decode(IdiotTable.self, forKey: .table)
        turnStartTable = (try? c.decodeIfPresent(IdiotTable.self, forKey: .turnStartTable)) ?? nil
        turnDecisions = (try? c.decode([IdiotDecision].self, forKey: .turnDecisions)) ?? []
        lastActorSeat = try? c.decodeIfPresent(Int.self, forKey: .lastActorSeat)
    }
}
