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
    var isDown = false    // shows the viewer's face, though its back is another seat's
}

/// A button that answers taps in the `room` around what it draws, and gives that room back to the layout: a small
/// control is a 44-point target and its row looks and measures the same.
struct EuchreButton<Label: View>: View {
    let room: EdgeInsets
    let action: () -> Void
    @ViewBuilder let label: () -> Label

    var body: some View {
        Button(action: action) {
            label()
                .padding(room)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(EdgeInsets(top: -room.top, leading: -room.leading, bottom: -room.bottom, trailing: -room.trailing))
    }
}

enum EuchreTapRoom {
    /// What a length lacks on each side to be a 44-point target.
    static func beside(_ length: CGFloat) -> CGFloat { max(0, (44 - length) / 2) }
}
