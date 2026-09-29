//
//  WhotViewComponents.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// Where the game view looks up a card's or marker's position (SPEC §5.3). Anchors are `CribbageCardAnchor`s in the
/// `CribbageSpace` coordinate space, reported through `reportsCribbageAnchor`. Recorded but unused until W5c wires
/// step animations (flying cards), same as every prior game's static-table subtask.
enum WhotFrameSlot: Hashable {
    case handCard(Int)                       // viewer's hand card, keyed by card.id, so sorting never retargets a flight
    case discardTop                          // the pile's single face-up top card
    case stock
    case opponentSlot(seat: Int, index: Int) // a face-down hand fan's slot
}

/// One card mid-flight in W5c's overlay layer. Flips between a themed back and `WhotCardFaceView`'s programmatic
/// front the same way `CardView`'s `rotation` does (see `FlipOpacity`), since there's no shared `CardView` for a
/// `WhotCard`.
struct WhotFlyingCard: Identifiable {
    let id: Int
    let card: WhotCard
    let backName: String?     // nil for the viewer's own card (uses the equipped theme directly)
    var center: CGPoint
    var angle: Angle
    var height: CGFloat
    var flip: Double          // 0 = face up, 180 = face down
}

/// `.marketReshuffled`'s quick shimmer on the stock badge (SPEC §5.3): a brief brightness pulse, no card-level flight
/// since the discard pile only ever renders its single top card.
struct WhotStockEffect: Equatable {
    var glow: Double = 0
}
