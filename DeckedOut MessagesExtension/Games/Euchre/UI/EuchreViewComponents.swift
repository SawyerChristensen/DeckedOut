//
//  EuchreViewComponents.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// Where the game view looks up a card's or marker's position (SPEC §5). Anchors are `CribbageCardAnchor`s in the
/// `CribbageSpace` coordinate space, reported through `reportsCribbageAnchor`.
enum EuchreFrameSlot: Hashable {
    case playerCard(Int)                        // keyed by card.id, so sorting never retargets a flight
    case opponentSlot(seat: Int, index: Int)    // a face-down fan's slot
    case trickSlot(seat: Int)                   // where that seat's card lies in the trick
    case kittySlot                              // the face-down kitty stack in the middle of the table
    case upCard                                 // the face-up card on top of the kitty during bidding
    case teamLane(relativeTeam: Int)            // the scoreboard marker a won trick sweeps to
}

/// A card travelling between two anchors in the top overlay layer.
struct EuchreFlyingCard: Identifiable {
    let id: Int
    let card: Card
    let backName: String? // nil = the local player's own deck
    var center: CGPoint
    var angle: Angle
    var height: CGFloat
    var flip: Double      // 0 face up, 180 face down
    var opacity: Double = 1
}
