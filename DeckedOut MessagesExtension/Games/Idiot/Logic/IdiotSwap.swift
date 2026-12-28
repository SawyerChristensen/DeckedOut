//
//  IdiotSwap.swift
//  DeckedOut
//

import Foundation

/// A seat's hand and face-up row as the player has rearranged them during their swap turn. Nothing is decided
/// until Ready: only the exchanges still standing are sent, so swapping two cards and swapping them back sends
/// nothing, and a swap turn can never grow past a handful of decisions however long the player fiddles.
/// Foundation-only (like IdiotEngine) so the engine harness can check it.
struct IdiotSwapArrangement: Codable, Equatable {
    var hand: [Card]
    var faceUp: [Card] // in place: a card keeps the spot of the one it replaced
}

extension IdiotTable {
    /// Whether `arrangement` holds exactly the cards `seat` has in hand and face up, as many in each row as now.
    func isRearrangement(_ arrangement: IdiotSwapArrangement, forSeat seat: Int) -> Bool {
        guard hands.indices.contains(seat), faceUp.indices.contains(seat),
              arrangement.hand.count == hands[seat].count, arrangement.faceUp.count == faceUp[seat].count else { return false }
        let held = (hands[seat] + faceUp[seat]).map(\.id)
        let arranged = (arrangement.hand + arrangement.faceUp).map(\.id)
        return Set(arranged).count == arranged.count && Set(arranged) == Set(held)
    }

    /// The swaps that turn `seat`'s cards into `arrangement`: none where a face-up place already shows its card,
    /// one where the card comes from the hand, and two where it comes from another face-up place (it goes through
    /// the hand). Nil if `arrangement` isn't those cards.
    func exchanges(to arrangement: IdiotSwapArrangement, forSeat seat: Int) -> [IdiotDecision]? {
        guard isRearrangement(arrangement, forSeat: seat) else { return nil }
        var hand = hands[seat]
        var faceUp = faceUp[seat]
        var decisions: [IdiotDecision] = []

        func exchange(_ handIndex: Int, _ place: Int) {
            decisions.append(.swap(hand: hand[handIndex], up: faceUp[place]))
            let lifted = faceUp[place]
            faceUp[place] = hand[handIndex]
            hand[handIndex] = lifted
        }

        for place in faceUp.indices where faceUp[place] != arrangement.faceUp[place] {
            let wanted = arrangement.faceUp[place]
            if let elsewhere = faceUp.firstIndex(of: wanted) {
                // It lies on another place: lift it into the hand, putting down what belongs there if the hand has it.
                guard !hand.isEmpty else { return nil }
                exchange(hand.firstIndex(of: arrangement.faceUp[elsewhere]) ?? 0, elsewhere)
            }
            guard let handIndex = hand.firstIndex(of: wanted) else { return nil }
            exchange(handIndex, place)
        }
        return decisions
    }
}
