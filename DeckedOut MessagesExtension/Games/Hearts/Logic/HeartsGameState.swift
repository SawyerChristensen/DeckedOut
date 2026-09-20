//
//  HeartsGameState.swift
//  DeckedOut
//

import Foundation

// The message payload. Foundation-only (like HeartsEngine) so the engine harness can size-check real payloads.
//
// Hearts needs exactly 4 players, so there is no V1 (1v1) payload: even a 1v1 chat starts a lobby that fills as
// people join. Rules for changing this: bump `currentSchemaVersion` when older apps can no longer play a payload
// correctly, and make every new field Optional so older payloads still decode.

struct HeartsV2GameState: Codable, V2GameState {
    static let currentSchemaVersion = 1

    let schemaVersion: Int
    let sessionID: UUID
    let turnNumber: Int
    let seats: [UUID]                      // always 4 slots; unfilled ones are HeartsManager.unclaimedSeat
    let seatCardBacks: [String]?           // parallel to seats
    let table: HeartsTable                 // authoritative, after the sender's turn
    let turnStartTable: HeartsTable?       // the table when the sender's turn began; nil on invite/join messages
    let turnDecisions: [HeartsDecision]    // what the sender chose this turn, in order; [] on invite/join messages
    let lastActorSeat: Int?                // seat that made turnDecisions; nil for invite/join messages

    var deck: [Card] { [] }                // Hearts has no visible undealt stock
    var discardPile: [Card] { [] }         // keeps MVC's generic summary-caption fallback (no "Discarded X of Y")
    var hands: [[Card]] { table.hands }
    var currentSeatIndex: Int { table.actor ?? 0 }

    enum CodingKeys: String, CodingKey {
        case schemaVersion, sessionID, turnNumber, seats, seatCardBacks, table, turnStartTable, turnDecisions, lastActorSeat
    }
}

extension HeartsV2GameState {
    // Tolerant decoding: a decision or start table this version can't read only costs the animation, never the game.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = (try? c.decodeIfPresent(Int.self, forKey: .schemaVersion)) ?? 1
        sessionID = try c.decode(UUID.self, forKey: .sessionID)
        turnNumber = try c.decode(Int.self, forKey: .turnNumber)
        seats = try c.decode([UUID].self, forKey: .seats)
        seatCardBacks = try? c.decodeIfPresent([String].self, forKey: .seatCardBacks)
        table = try c.decode(HeartsTable.self, forKey: .table)
        turnStartTable = (try? c.decodeIfPresent(HeartsTable.self, forKey: .turnStartTable)) ?? nil
        turnDecisions = (try? c.decode([HeartsDecision].self, forKey: .turnDecisions)) ?? []
        lastActorSeat = try? c.decodeIfPresent(Int.self, forKey: .lastActorSeat)
    }
}
