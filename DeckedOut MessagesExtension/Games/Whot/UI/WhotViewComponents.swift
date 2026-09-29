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
