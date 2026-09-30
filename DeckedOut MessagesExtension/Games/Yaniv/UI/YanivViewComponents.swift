//
//  YanivViewComponents.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// Where the game view looks up a card's or marker's position (SPEC §5.3). Anchors are `CribbageCardAnchor`s in the
/// `CribbageSpace` coordinate space, reported through `reportsCribbageAnchor`.
enum YanivFrameSlot: Hashable {
    case handCard(Int)                          // viewer's hand card, keyed by card.id
    case discardCard(Int)                       // a card in the current `lastPlay` fan, keyed by card.id
    case opponentSlot(seat: Int, index: Int)    // a face-down hand fan's slot
    case stock
}

/// The dimmed tag a seat's plate shows once its score has crossed 200 (SPEC §0); the plate stays visible in the
/// fixed opponent layout rather than being removed.
struct YanivEliminatedBadge: View {
    var body: some View {
        Text("Eliminated", comment: "Yaniv badge on an opponent's plate once their score has crossed 200 and they're out of the game")
            .font(.caption2.weight(.bold))
            .foregroundStyle(.white.opacity(0.6))
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(Capsule().fill(Color.white.opacity(0.12)))
    }
}
