//
//  CribbageGameState.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/11/26.
//

import Foundation

// The message payloads. Foundation-only (like CribbageEngine) so the engine harness can size-check real payloads.
//
// Rules for changing these: bump `currentSchemaVersion` when older apps can no longer play a payload correctly,
// and make every new field Optional so older payloads still decode.

// V1: 1v1 snapshot. Seat 0 is the player who created the game; seat 1 is the other player.
struct CribbageGameState: Codable, BasicGameState {
    static let currentSchemaVersion = 1

    let schemaVersion: Int
    let sessionID: UUID
    let turnNumber: Int
    let senderSeat: Int                    // seat (0 or 1) of the player who sent this message
    let table: CribbageTable               // authoritative, after the sender's turn
    let turnStartTable: CribbageTable?     // the table when the sender's turn began; nil on the invite
    let turnDecisions: [CribbageDecision]  // what the sender chose this turn, in order; [] on the invite
    let senderCardBack: String?            // the card-back the sender has equipped
    let receiverCardBack: String?          // the sender's last-known back for the other player, so reopening your own message keeps their theme

    var deck: [Card] { table.deck }
    var discardPile: [Card] { [] }         // cribbage has no discard pile; keeps MVC's summary off "Discarded X of Y"

    enum CodingKeys: String, CodingKey {
        case schemaVersion, sessionID, turnNumber, senderSeat, table, turnStartTable, turnDecisions, senderCardBack, receiverCardBack
    }
}

extension CribbageGameState {
    // Tolerant decoding: a decision or start table this version can't read only costs the animation, never the game.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = (try? c.decodeIfPresent(Int.self, forKey: .schemaVersion)) ?? 1
        sessionID = try c.decode(UUID.self, forKey: .sessionID)
        turnNumber = try c.decode(Int.self, forKey: .turnNumber)
        senderSeat = try c.decode(Int.self, forKey: .senderSeat) //required: this is what keeps a V2 payload from decoding as V1
        table = try c.decode(CribbageTable.self, forKey: .table)
        turnStartTable = (try? c.decodeIfPresent(CribbageTable.self, forKey: .turnStartTable)) ?? nil
        turnDecisions = (try? c.decode([CribbageDecision].self, forKey: .turnDecisions)) ?? []
        senderCardBack = try? c.decodeIfPresent(String.self, forKey: .senderCardBack)
        receiverCardBack = try? c.decodeIfPresent(String.self, forKey: .receiverCardBack)
    }
}

// V2: Seat-based groupchat snapshot
struct CribbageV2GameState: Codable, V2GameState {
    let schemaVersion: Int
    let sessionID: UUID
    let turnNumber: Int
    let seats: [UUID]
    let seatCardBacks: [String]?           // parallel to seats
    let table: CribbageTable
    let turnStartTable: CribbageTable?
    let turnDecisions: [CribbageDecision]
    let lastActorSeat: Int?                // seat that made turnDecisions; nil for invite/join messages

    var deck: [Card] { table.deck }
    var discardPile: [Card] { [] }
    var hands: [[Card]] { table.hands }
    var currentSeatIndex: Int { table.actor ?? 0 }

    enum CodingKeys: String, CodingKey {
        case schemaVersion, sessionID, turnNumber, seats, seatCardBacks, table, turnStartTable, turnDecisions, lastActorSeat
    }
}

extension CribbageV2GameState {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = (try? c.decodeIfPresent(Int.self, forKey: .schemaVersion)) ?? 1
        sessionID = try c.decode(UUID.self, forKey: .sessionID)
        turnNumber = try c.decode(Int.self, forKey: .turnNumber)
        seats = try c.decode([UUID].self, forKey: .seats) //required: this is what keeps a V1 payload from decoding as V2
        seatCardBacks = try? c.decodeIfPresent([String].self, forKey: .seatCardBacks)
        table = try c.decode(CribbageTable.self, forKey: .table)
        turnStartTable = (try? c.decodeIfPresent(CribbageTable.self, forKey: .turnStartTable)) ?? nil
        turnDecisions = (try? c.decode([CribbageDecision].self, forKey: .turnDecisions)) ?? []
        lastActorSeat = try? c.decodeIfPresent(Int.self, forKey: .lastActorSeat)
    }
}
