//
//  IdiotGameState.swift
//  DeckedOut
//

import Foundation

// The message payload is the one every table game sends (`SeatedEnvelope`, Utility/SeatedTable.swift), holding an
// `IdiotTable`: two fixed seats and no lobby in a two-person conversation, a lobby of 3 to 5 seats in a group.
// Foundation-only (like IdiotEngine) so the engine harness can check and size real payloads.
//
// Rules for changing it: bump `schemaVersion` when older apps can no longer play a payload correctly, and make
// every new field of the table or a decision Optional so older payloads still decode. A new rule variant, phase,
// zone or decision is such a change: an older app can't decode the value at all, and only the higher
// `schemaVersion` lets it ask for the update instead of calling the message unreadable.

typealias IdiotV2GameState = SeatedEnvelope<IdiotTable>

extension IdiotStep: SeatedStep {}

extension IdiotTable: SeatedTable {
    static var schemaVersion: Int { 1 }
    var seatCount: Int { playerCount }
    var isOver: Bool { phase == .gameOver }

    /// Everything the engine, the views and the bubble index is the size the seat count says, every card is held
    /// once, and the table is one a game can actually reach at rest: a message is plain JSON that anyone in the chat
    /// can alter, and a table that passes this must be safe to show and to play on to the end.
    var isWellFormed: Bool {
        guard (2...5).contains(playerCount), hands.count == playerCount, faceUp.count == playerCount,
              faceDown.count == playerCount, ready.count == playerCount else { return false }
        let seatRange = 0..<playerCount
        guard faceDown.allSatisfy({ $0.count == 3 }), faceUp.allSatisfy({ $0.count <= 3 }) else { return false }
        guard seatRange.contains(currentSeat), idiotSeat.map({ seatRange.contains($0) }) ?? true else { return false }
        guard finishOrder.allSatisfy({ seatRange.contains($0) }), Set(finishOrder).count == finishOrder.count else { return false }

        let cards = hands.flatMap { $0 } + faceUp.flatMap { $0 } + faceDown.flatMap { $0.compactMap { $0 } } + stock + pile
        guard Set(cards.map(\.id)).count == cards.count else { return false }

        // Vändtia keeps each face-up card on a face-down slot, and never leaves a face-down card bare; Idiot has no slots.
        if rules.turnsUpCoveredCards {
            guard let slots = faceUpSlots, slots.count == playerCount else { return false }
            for seat in seatRange {
                guard slots[seat].count == faceUp[seat].count, Set(slots[seat]).count == slots[seat].count,
                      slots[seat].allSatisfy({ (0...2).contains($0) }) else { return false }
                guard (0...2).allSatisfy({ faceDown[seat][$0] == nil || slots[seat].contains($0) }) else { return false }
            }
        } else if faceUpSlots != nil {
            return false
        }

        let seatsLeft = seatRange.filter { !isOut($0) }
        switch phase {
        case .swapping:
            // The deal, untouched but for who holds which of their own six cards; the seats declare in order.
            let declared = ready.prefix { $0 }.count
            guard declared < playerCount, !ready.dropFirst(declared).contains(true) else { return false }
            guard pile.isEmpty, finishOrder.isEmpty, idiotSeat == nil, stock.count == 52 - 9 * playerCount else { return false }
            return hands.allSatisfy { $0.count == 3 } && faceUp.allSatisfy { $0.count == 3 }
                && faceDown.allSatisfy { $0.allSatisfy { $0 != nil } }
        case .playing:
            guard ready.allSatisfy({ $0 }), idiotSeat == nil, seatsLeft.count >= 2 else { return false }
            guard Set(finishOrder) == Set(seatRange).subtracting(seatsLeft) else { return false }
            // Hands are topped up to three while there is a stock, so nobody is left without a card to play from.
            guard stock.isEmpty || hands.allSatisfy({ $0.count >= 3 }) else { return false }
            guard seatsLeft.contains(currentSeat), zoneInPlay(forSeat: currentSeat) != nil else { return false }
            // A 10 or four of a kind burns the pile the moment it lands, so neither is ever left lying on it.
            guard !pile.contains(where: { $0.rank == .ten }) else { return false }
            if pile.count >= 4, let top = pile.last?.rank, pile.suffix(4).allSatisfy({ $0.rank == top }) { return false }
            return true
        case .gameOver:
            guard let idiot = idiotSeat, seatsLeft == [idiot] else { return false }
            return finishOrder.count == playerCount && finishOrder.last == idiot
        }
    }
}
