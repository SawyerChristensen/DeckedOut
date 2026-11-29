//
//  WheelTicker.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 11/14/26.
//

import SwiftUI

/// Hears a wheel of cards turning: calls `onCross` each time a card passes through the wheel's
/// middle — the menu's hand (`MenuCardWheel`). Mirrored from PocketPoker, which uses it for its
/// app's theme picker too.
///
/// `position` is where the wheel stands, in cards: whole numbers with a card in the middle,
/// fractional mid-swipe. It's handed in as the wheel's own model value and animated the way the
/// cards are, and being `Animatable` this is handed every value in between, frame by frame, rather
/// than only where the wheel is going. So a flick that glides on across five cards is heard five
/// times, each as its card crosses the middle, and not once at the end.
///
/// Heard only while `isLive` both before and after a card changes, so a wheel jumping on its own —
/// back onto the equipped theme as its picker opens — isn't heard as a run of cards.
///
/// Draws nothing; put it in a background, and once — not in each copy of a wheel drawn several times.
struct WheelTicker: View, Animatable {
    var position: Double
    var isLive = true
    let onCross: () -> Void

    var animatableData: Double {
        get { position }
        set { position = newValue }
    }

    private struct Middle: Equatable {
        let card: Double
        let isLive: Bool
    }

    var body: some View {
        Color.clear
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: Middle(card: position.rounded(), isLive: isLive)) { old, new in
                // One sound however many cards one frame skips past: a fast drag can cross two, and
                // two copies of the recording at once only sound like a louder one.
                guard old.isLive, new.isLive, old.card != new.card else { return }
                onCross()
            }
    }
}
