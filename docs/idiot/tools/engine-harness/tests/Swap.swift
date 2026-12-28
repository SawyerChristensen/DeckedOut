import Foundation

/// The swap turn as the app plays it (IdiotSwap.swift): the player rearranges their six cards freely, and Ready
/// sends only the swaps that are left. Every way of laying three of the six cards face up must be reached with the
/// engine's own `.swap`, in as few decisions as it takes, and never with more than a swap turn can carry.
func runSwapChecks() {
    var most = 0, arrangements = 0
    for variant in [IdiotVariant.idiot, .vandtia] {
        for players in [2, 5] {
            let table = IdiotTable.newGame(playerCount: players, seed: 97 &+ UInt64(players), variant: variant)
            let seat = table.actor!
            let six = table.hands[seat] + table.faceUp[seat]
            let ctx = "swap \(variant.rawValue) \(players)p"

            for a in 0..<6 { for b in 0..<6 where b != a { for c in 0..<6 where c != a && c != b {
                let faceUp = [six[a], six[b], six[c]]
                let hand = six.filter { !faceUp.contains($0) }
                let wanted = IdiotSwapArrangement(hand: hand.reversed(), faceUp: faceUp)
                arrangements += 1
                check(table.isRearrangement(wanted, forSeat: seat), "\(ctx): \(faceUp.map(name)) isn't taken for a rearrangement")
                guard let decisions = table.exchanges(to: wanted, forSeat: seat) else {
                    check(false, "\(ctx): no swaps found for \(faceUp.map(name))")
                    continue
                }
                var played = table
                for decision in decisions { _ = apply(&played, decision, by: seat, ctx) }
                check(played.faceUp[seat] == faceUp && sameCards(played.hands[seat], hand), "\(ctx): swaps for \(faceUp.map(name)) gave \(played.faceUp[seat].map(name))")
                check(played.faceUpSlots == table.faceUpSlots && played.faceDown == table.faceDown, "\(ctx): a swap moved a face-down card or a slot")
                check(played.isWellFormed, "\(ctx): a swapped table isn't well formed")

                // One swap for a card that comes up from the hand; a card that only changes place goes through the hand, at one more.
                let moved = (0..<3).filter { faceUp[$0] != table.faceUp[seat][$0] }
                let fromHand = moved.filter { !table.faceUp[seat].contains(faceUp[$0]) }.count
                check(decisions.count >= moved.count && decisions.count <= moved.count + max(1, moved.count - fromHand),
                      "\(ctx): \(decisions.count) swaps to change \(moved.count) places (\(fromHand) from the hand)")
                check(decisions.isEmpty == (faceUp == table.faceUp[seat]), "\(ctx): swaps for the cards as dealt")
                most = max(most, decisions.count)
            } } }

            // Cards that aren't the seat's own six, a card twice, or a row of the wrong size: refused.
            let other = table.hands[(seat + 1) % players]
            let dealt = IdiotSwapArrangement(hand: table.hands[seat], faceUp: table.faceUp[seat])
            var foreign = dealt; foreign.hand[0] = other[0]
            var twice = dealt; twice.hand[0] = twice.faceUp[0]
            var short = dealt; short.faceUp.removeLast()
            var long = dealt; long.hand.append(other[0])
            for (what, broken) in [("another seat's card", foreign), ("a card twice", twice), ("a short row", short), ("a long hand", long)] {
                check(!table.isRearrangement(broken, forSeat: seat) && table.exchanges(to: broken, forSeat: seat) == nil, "\(ctx): \(what) was accepted")
            }
            check(table.exchanges(to: dealt, forSeat: 9) == nil, "\(ctx): a seat that doesn't exist was accepted")
        }
    }
    print("swap: \(arrangements) arrangements reached, at most \(most) swaps for one")
    check(most <= 5, "swap: an arrangement took \(most) swaps")
}
