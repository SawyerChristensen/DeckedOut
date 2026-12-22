//
//  FreshAnimation.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 12/22/26.
//

import SwiftUI

extension Animation {
    /// This animation, run the same way every time it starts: on a clock of its own, whatever is still
    /// running on the value it animates.
    ///
    /// A spring is long over to the eye before SwiftUI counts it as finished: it's still settling, a
    /// fraction of a point at a time, for a second or two more. An animation that starts on the same
    /// value in that time doesn't start, it's merged into the one still running and carries on from that
    /// one's clock. That costs it two things, neither of them to do with how fast it's moving:
    ///
    /// * its `delay`, which the older animation's clock is long past. A hand of cards that turns over one
    ///   after another turns over all at once the second time.
    /// * the frames every new animation waits before it moves, and any the tap's own work adds to them.
    ///   It runs that much ahead of whatever started beside it from rest.
    ///
    /// Waiting for the older animation to finish can't be done from outside it, and cutting it short
    /// would show. So this one never merges. SwiftUI runs the two side by side and adds them up, the old
    /// one finishing its last fraction of a point underneath, and this one counts its time from the first
    /// frame it's drawn in, as an animation that starts from rest does.
    ///
    /// For a movement with a start and an end that's set off by a tap. Not for one that follows a finger
    /// (the wheel's settle): there, picking up the speed of the animation before it is the point.
    ///
    /// It goes on last, outside `delay` and `speed`: it's the outermost animation that's asked whether
    /// to merge, and a spring with either of those around it still says yes.
    var startingFresh: Animation {
        Animation(FreshAnimation(base: self))
    }
}

private struct FreshAnimation: CustomAnimation {
    let base: Animation

    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        // Beside an animation that's still running, the clock has been going since the tap by the time
        // the first frame is drawn. From rest it starts at that frame, so that's where this one starts it.
        let start = context.state[FirstFrame.self] ?? time
        context.state[FirstFrame.self] = start
        return base.animate(value: value, time: time - start, context: &context)
    }

    func velocity<V: VectorArithmetic>(value: V, time: TimeInterval, context: AnimationContext<V>) -> V? {
        base.velocity(value: value, time: time - (context.state[FirstFrame.self] ?? time), context: context)
    }

    // No `shouldMerge`: the default is never to, which is what this is for.
}

/// When, on the clock SwiftUI gives it, the animation was first asked for a value.
private struct FirstFrame: AnimationStateKey {
    static var defaultValue: TimeInterval? { nil }
}
