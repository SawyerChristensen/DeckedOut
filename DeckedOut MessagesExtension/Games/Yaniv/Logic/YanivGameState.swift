//
//  YanivGameState.swift
//  DeckedOut
//

import Foundation

// The message payload. Foundation-only (like YanivEngine) so the engine harness can size-check real payloads.
//
// Yaniv has no V1 (1v1) payload: even a 1v1 chat starts a two-seat lobby that fills when the other player joins.
// Rules for changing this: bump `currentSchemaVersion` when older apps can no longer play a payload correctly,
// and make every new field Optional so older payloads still decode.

struct YanivV2GameState: Codable, V2GameState {
    static let currentSchemaVersion = 1

    let schemaVersion: Int
    let sessionID: UUID
    let turnNumber: Int
    let seats: [UUID]                      // 2...5 slots; unfilled ones are YanivManager.unclaimedSeat
    let seatCardBacks: [String]?           // parallel to seats
    let table: YanivTable                  // authoritative, after the sender's turn
    let turnStartTable: YanivTable?        // the table when the sender's turn began; nil on invite/join messages
    let turnDecisions: [YanivDecision]     // what the sender chose this turn, in order; [] on invite/join messages
    let lastActorSeat: Int?                // seat that made turnDecisions; nil for invite/join messages

    // `V2GameState`/`BasicGameState` (MessagesViewController.swift) declare `deck`/`discardPile`/`hands` as
    // `[Card]`/`[[Card]]` exactly, not generic over the card type. `YanivTable`'s stock/discard/hands are all
    // `[YanivCard]`, not `[Card]`, so these exist only to satisfy the protocol and MVC's generic caption/summary
    // fallbacks — Yaniv never exercises them (real captions are wired in MessagesViewController.swift), same
    // workaround as Whot's `WhotV2GameState`.
    var deck: [Card] { [] }
    var discardPile: [Card] { [] }
    var hands: [[Card]] { [] }
    var currentSeatIndex: Int { table.actor ?? 0 }

    enum CodingKeys: String, CodingKey {
        case schemaVersion, sessionID, turnNumber, seats, seatCardBacks, table, turnStartTable, turnDecisions, lastActorSeat
    }
}

extension YanivV2GameState {
    // Tolerant decoding: a decision or start table this version can't read only costs the animation, never the game.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = (try? c.decodeIfPresent(Int.self, forKey: .schemaVersion)) ?? 1
        sessionID = try c.decode(UUID.self, forKey: .sessionID)
        turnNumber = try c.decode(Int.self, forKey: .turnNumber)
        seats = try c.decode([UUID].self, forKey: .seats)
        seatCardBacks = try? c.decodeIfPresent([String].self, forKey: .seatCardBacks)
        table = try c.decode(YanivTable.self, forKey: .table)
        turnStartTable = (try? c.decodeIfPresent(YanivTable.self, forKey: .turnStartTable)) ?? nil
        turnDecisions = (try? c.decode([YanivDecision].self, forKey: .turnDecisions)) ?? []
        lastActorSeat = try? c.decodeIfPresent(Int.self, forKey: .lastActorSeat)
    }
}
