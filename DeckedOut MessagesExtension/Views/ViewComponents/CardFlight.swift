//
//  CardFlight.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 12/28/26.
//

import SwiftUI

/// How a card flies to the discard pile when it isn't dragged there: an opponent's, or the player's own played for them.
/// In Cribbage, every card that leaves a hand for the count or the crib.
///
/// It goes a little past the pile (3%), comes back, and is over the moment it's in place. Only then does the game move the
/// card to the pile, and only then is the slap played.
enum CardFlight {
    private static let response = 0.45
    private static let damping = 0.74
    fileprivate static let spring = Spring(response: response, dampingRatio: damping)

    /// Seconds a discard is in the air: until its spring is exactly at the pile for the second time, on the way back. All that
    /// is left of its bounce after that is a tenth of a point.
    static let discard = (2 * .pi - acos(damping)) / (2 * .pi / response * (1 - damping * damping).squareRoot())

    /// Animates `changes` as a discard's flight, and calls `landed` when it's over. That is the animation's own word for it,
    /// not a wait of the same length: an animation starts a few frames late when there is a lot to draw, and a card that is
    /// taken over by the pile's before it's there jumps the rest of the way.
    @MainActor static func toDiscard(speed: Double, _ changes: () -> Void, landed: @escaping @MainActor () -> Void) {
        withAnimation(Animation(DiscardFlight()).speed(speed), completionCriteria: .logicallyComplete, changes) {
            MainActor.assumeIsolated(landed)
        }
    }
}

/// A spring that ends when the card is back on the pile. SwiftUI's own is either called complete before it has come back, or
/// a second after anyone could see it move.
private struct DiscardFlight: CustomAnimation {
    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        time < CardFlight.discard ? CardFlight.spring.value(target: value, time: time) : nil
    }
}
