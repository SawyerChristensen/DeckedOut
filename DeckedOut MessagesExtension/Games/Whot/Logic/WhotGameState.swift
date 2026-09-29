//
//  WhotGameState.swift
//  DeckedOut
//

import Foundation

// The message payload. Foundation-only (like WhotEngine) so the engine harness can size-check real payloads.
//
// Whot has no V1 (1v1) payload: even a 1v1 chat starts a two-seat lobby that fills when the other player joins.
// Rules for changing this: bump `currentSchemaVersion` when older apps can no longer play a payload correctly,
// and make every new field Optional so older payloads still decode.

struct WhotV2GameState: Codable, V2GameState {
    static let currentSchemaVersion = 1

    let schemaVersion: Int
    let sessionID: UUID
    let turnNumber: Int
    let seats: [UUID]                      // 2...5 slots; unfilled ones are WhotManager.unclaimedSeat
    let seatCardBacks: [String]?           // parallel to seats
    let table: WhotTable                   // authoritative, after the sender's turn
    let turnStartTable: WhotTable?         // the table when the sender's turn began; nil on invite/join messages
    let turnDecisions: [WhotDecision]      // what the sender chose this turn, in order; [] on invite/join messages
    let lastActorSeat: Int?                // seat that made turnDecisions; nil for invite/join messages

    // `V2GameState`/`BasicGameState` (MessagesViewController.swift) declare `deck`/`discardPile`/`hands` as
    // `[Card]`/`[[Card]]` exactly, not generic over the card type — confirmed by reading the protocol declaration
    // directly. `WhotCard` is unrelated to `Card`, so there is no real value to hand back; these exist only so
    // MVC's generic caption/summary fallbacks compile, and Whot never exercises them (real captions are wired in
    // MessagesViewController.swift for every Whot case, same as Idiot/Scopa's discardPile workaround).
    var deck: [Card] { [] }
    var discardPile: [Card] { [] }
    var hands: [[Card]] { [] }
    var currentSeatIndex: Int { table.actor ?? 0 }

    enum CodingKeys: String, CodingKey {
        case schemaVersion, sessionID, turnNumber, seats, seatCardBacks, table, turnStartTable, turnDecisions, lastActorSeat
    }
}

extension WhotV2GameState {
    // Tolerant decoding: a decision or start table this version can't read only costs the animation, never the game.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = (try? c.decodeIfPresent(Int.self, forKey: .schemaVersion)) ?? 1
        sessionID = try c.decode(UUID.self, forKey: .sessionID)
        turnNumber = try c.decode(Int.self, forKey: .turnNumber)
        seats = try c.decode([UUID].self, forKey: .seats)
        seatCardBacks = try? c.decodeIfPresent([String].self, forKey: .seatCardBacks)
        table = try c.decode(WhotTable.self, forKey: .table)
        turnStartTable = (try? c.decodeIfPresent(WhotTable.self, forKey: .turnStartTable)) ?? nil
        turnDecisions = (try? c.decode([WhotDecision].self, forKey: .turnDecisions)) ?? []
        lastActorSeat = try? c.decodeIfPresent(Int.self, forKey: .lastActorSeat)
    }
}
