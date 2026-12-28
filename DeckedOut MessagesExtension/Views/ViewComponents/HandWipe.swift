//
//  HandWipe.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 12/22/26.
//

import SwiftUI

/// Hides what the menu's hand passes over on its way up into a submenu, as it passes, and shows it
/// again as the hand comes back down.
///
/// The title used to fade on an animation of its own, a short one held back by a delay that put it
/// where the cards would be by then. Two animations timed to meet only meet while both start the same
/// way, and they didn't always: on a second visit to a submenu the hand got ahead (see
/// `Animation.startingFresh`), and the title was still on screen after the cards had gone past it.
///
/// So there's no second animation to time. This is `MenuFlipCard`'s rule again: `rise` runs on the
/// spring the hand rises on, set off by the same change, and what's hidden is read off how far the hand
/// has got. However that spring was started, held up or interrupted, the title is gone when the cards
/// are there.
private struct HandWipe: ViewModifier, Animatable {
    /// How far the hand has risen, in its own points: 0 at rest in the menu, `MenuCardWheel.selectionLift`
    /// once it's gone into the submenu. The very numbers the middle card's offset runs between, so the
    /// two animations are the same sum from the first frame to the last. A value on another scale (0 to 1)
    /// counts as settled sooner, and a tap in the meantime starts it from rest beside a card that's
    /// still running: a frame apart.
    var rise: CGFloat
    let isHandLarge: Bool

    var animatableData: CGFloat {
        get { rise }
        set { rise = newValue }
    }

    /// The part of the rise in which the hand covers everything this hides: the title at the top is
    /// under the cards by the start of it, and the buttons below it are still under them at the end.
    /// Set from recordings of the menu frame by frame. Any later and the buttons showed again, faintly,
    /// under the cards' lower edge as they left; any sooner and the title was fading before the cards
    /// had reached the ends of it.
    private static let crossing = 0.33...0.48
    /// The same for the large hand of a wide sheet, which goes further for the same part of the rise: it's over
    /// them sooner, and past them sooner.
    private static let largeCrossing = 0.29...0.42

    func body(content: Content) -> some View {
        let risen = rise / MenuCardWheel.selectionLift
        let crossing = isHandLarge ? Self.largeCrossing : Self.crossing
        let crossed = (risen - crossing.lowerBound) / (crossing.upperBound - crossing.lowerBound)
        content.opacity(1 - min(max(crossed, 0), 1))
    }
}

/// `HandWipe`, on the hand's own spring. Reads Reduce Motion itself, as the wheel does, since the menu
/// around it slows down by a different amount.
private struct HandWipeOnLift: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isLifted: Bool
    let isHandLarge: Bool

    func body(content: Content) -> some View {
        content
            .modifier(HandWipe(rise: isLifted ? MenuCardWheel.selectionLift : 0, isHandLarge: isHandLarge))
            .animation(MenuCardWheel.selectionAnimation(reduceMotion: reduceMotion, rising: isLifted), value: isLifted)
    }
}

extension View {
    /// Wiped away by the menu's hand as it rises into a submenu, and back as it comes down.
    func wipedAway(byHandLifted isLifted: Bool, isHandLarge: Bool) -> some View {
        modifier(HandWipeOnLift(isLifted: isLifted, isHandLarge: isHandLarge))
    }
}
